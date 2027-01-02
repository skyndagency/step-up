"""Espace administrateur : chaque université ne voit que la sienne, chaque membre que ses tâches."""
from datetime import timedelta

from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from accounts.models import AuditLog, Inscription, Role, Statut, User
from auditoires.models import AcademicYear, Auditoire, ChefCandidature, Membership
from rendezvous.models import RendezVous, Responsable
from stages.models import StageRequest
from . import services as S
from .models import Universite

KIN, KIS, A = "Université de Kinshasa", "Université de Kisangani", "/api/universites/administration/"


class AdministrationTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        def compte(n, role=Role.ETUDIANT, **d):
            return User.objects.create_user(email=f"{n}@example.com", password="Essai-2027-x", role=role, first_name=n.title(), last_name="Test", statut=Statut.ACTIF,
                                            **({"inscription": Inscription.VALIDEE, "filiere": "Droit", "promotion": "l1"} if role == Role.ETUDIANT else {}) | d)
        cls.admin = compte("admin", Role.SUPERADMIN)
        S.relier(S.creer({"nom": KIN, "sigle": "UNIKIN"}, cls.admin), "UNIKIN")
        cls.grace, cls.paul = compte("grace", universite=KIN), compte("paul", universite="unikin", promotion="m1", filiere="Médecine")
        cls.ruth, cls.joel = compte("ruth", universite=KIS), compte("joel", universite=KIN, inscription=Inscription.ATTENTE)
        cls.sans = compte("sans", universite="")
        cls.kin = compte("depkin", Role.UNIVERSITE, organisation=KIN, universite=KIN)
        cls.kis = compte("depkis", Role.UNIVERSITE, organisation=KIS, universite=KIS)
        cls.agent = compte("agent", Role.UNIVERSITE, team_of=cls.kin, tasks=["uni.cp.view"])
        an = AcademicYear.current()
        cls.aud = Auditoire.objects.create(year=an, key="a", university="UNIKIN", filiere="Droit", promotion="l1", chef=cls.grace)
        Auditoire.objects.create(year=an, key="b", university=KIN, filiere="Médecine", promotion="m1")
        Auditoire.objects.create(year=an, key="c", university=KIS, filiere="Droit", promotion="l1")
        Membership.objects.create(auditoire=cls.aud, student=cls.grace, role="chef")

    def lire(self, u, suite="", code=200):
        c = APIClient()
        c.force_authenticate(u)
        r = c.get(A + suite)
        self.assertEqual(r.status_code, code, (suite, r.data))
        return r.data

    def test_etudiants_de_son_universite_seulement(self):
        noms = lambda d: {e["nom"].split()[-1] for e in d["etudiants"]}
        d = self.lire(self.kin, "etudiants/")
        self.assertEqual((noms(d), d["comptes"], d["filieres"]), ({"Grace", "Paul"}, {"validee": 2, "attente": 1}, ["Droit", "Médecine"]))
        g = next(e for e in d["etudiants"] if "Grace" in e["nom"])
        self.assertEqual((g["matricule"], g["role"], g["auditoire"]), (self.grace.matricule, "Chef de promotion", "L1 / G1 Droit"))
        self.assertFalse({"email", "telephone"} & set(g))
        self.assertEqual(noms(self.lire(self.kis, "etudiants/")), {"Ruth"})
        for q, attendu in (("promotion=m1", {"Paul"}), ("filiere=droit", {"Grace"}), ("q=gra", {"Grace"}), (f"q={self.paul.matricule}", {"Paul"}), ("q=ruth", set())):
            self.assertEqual(noms(self.lire(self.kin, "etudiants/?" + q)), attendu, q)
        attente = self.lire(self.kin, "etudiants/?etat=attente")
        self.assertEqual((noms(attente), attente["etudiants"][0]["matricule"]), ({"Joel"}, ""))

    def test_vue_d_ensemble_et_choses_a_faire(self):
        jour = timezone.localdate()
        for uni, u in ((KIN, self.paul), (KIS, self.ruth)):
            StageRequest.objects.create(student=u, university=uni, company1=self.admin, company2=self.admin, debut=jour, fin=jour)
            r = Responsable.objects.create(university=uni, nom="Doyen")
            RendezVous.objects.create(student=u, responsable=r, university=uni, motif="m", jour=jour + timedelta(1), heure="10:00")
            ChefCandidature.objects.create(year=AcademicYear.current(), student=u, key="x")
        d = self.lire(self.kin)
        self.assertEqual((d["etudiants"]["valides"], d["etudiants"]["attente"], d["auditoires"]), (2, 1, {"total": 2, "sans_cp": 1}))
        self.assertEqual([p["id"] for p in d["etudiants"]["promotions"]], ["l1", "m1"])
        self.assertEqual([x["n"] for x in d["a_faire"]], [1, 1, 1, 1])
        Universite.objects.update(statut="active", modules_fermes=["stage"])
        self.assertNotIn("Demandes de stage", [x["texte"] for x in self.lire(self.kin)["a_faire"]])

    def test_auditoires(self):
        d = self.lire(self.kin, "auditoires/")["auditoires"]
        self.assertEqual([(a["nom"], a["chef"], a["membres"]) for a in d], [("L1 / G1 Droit", "Grace Test", 1), ("Master 1 Médecine", "", 0)])
        self.assertEqual(len(self.lire(self.kis, "auditoires/")["auditoires"]), 1)

    def test_journal_de_son_equipe(self):
        for u, a in ((self.kin, "Code généré"), (self.agent, "CP validé"), (self.kis, "Ailleurs"), (self.admin, "Admin")):
            AuditLog.objects.create(actor=u, action=a, ip="10.0.0.1")
        d = self.lire(self.kin, "journal/")["lignes"]
        self.assertEqual({x["action"] for x in d}, {"Code généré", "CP validé"})
        self.assertNotIn("ip", d[0])

    def test_droits(self):
        for suite in ("", "etudiants/", "auditoires/", "journal/"):
            for u in (self.grace, self.admin):
                self.lire(u, suite, 403)
        d = self.lire(self.agent)
        self.assertEqual(d["droits"], {"etudiants": False, "auditoires": True, "journal": False})
        self.assertNotIn("etudiants", d)
        self.assertEqual([x["lien"] for x in d["a_faire"]], ["#/universite/administration?tab=auditoires"])
        self.lire(self.agent, "auditoires/")
        self.lire(self.agent, "etudiants/", 403)
        self.lire(self.agent, "journal/", 403)
        neuf = User.objects.create_user(email="neuf@example.com", password="Essai-2027-x", role=Role.UNIVERSITE, statut=Statut.ACTIF)
        for suite in ("", "etudiants/", "auditoires/", "journal/"):
            self.lire(neuf, suite, 400)  # pas encore d'université : surtout pas les étudiants sans université
