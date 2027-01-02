"""Modules par université : fermé chez l'une, ouvert chez l'autre, et jamais en plein milieu d'une activité."""
from datetime import timedelta

from django.core.files.base import ContentFile
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from accounts.models import Inscription, Role, Statut, User
from elections.models import Election, Voter
from elections.services import scope_users
from rendezvous.models import RendezVous, Responsable
from sondages.models import Sondage
from sondages.services import concernes
from stages.models import StageRequest
from . import modules as M
from . import services as S
from .models import Universite

KIN, KIS = "Université de Kinshasa", "Université de Kisangani"
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 60


class ModulesTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        def compte(n, role=Role.ETUDIANT, **d):
            return User.objects.create_user(email=f"{n}@example.com", password="Essai-2027-x", role=role, first_name=n, last_name="T", statut=Statut.ACTIF,
                                            **({"inscription": Inscription.VALIDEE} if role == Role.ETUDIANT else {}) | d)
        cls.admin = compte("admin", Role.SUPERADMIN)
        cls.kin, cls.sigle, cls.kis = compte("kin", universite=KIN), compte("sigle", universite="unikin"), compte("kis", universite=KIS)
        cls.dep_kin = compte("depkin", Role.UNIVERSITE, organisation=KIN, universite=KIN)
        cls.dep_kis = compte("depkis", Role.UNIVERSITE, organisation=KIS, universite=KIS)
        cls.ent = compte("ent", Role.ENTREPRISE, organisation="Rawbank")
        cls.fiches = []
        for nom, sigle in ((KIN, "UNIKIN"), (KIS, "UNIKIS")):
            f = S.creer({"nom": nom, "sigle": sigle, "couleur_principale": "#0A5C36"}, cls.admin)
            S.relier(f, sigle)
            S.poser_image(f, "logo", ContentFile(PNG, name="l.png"), "image/png")
            cls.fiches.append(S.changer_statut(f, "active"))
        cls.f = cls.fiches[0]

    def api(self, u):
        c = APIClient()
        c.force_authenticate(u)
        return c

    def regler(self, module, ouvert, u=None):
        return self.api(u or self.admin).post(f"/api/universites/{self.f.pk}/modules/", {"module": module, "ouvert": ouvert}, format="json")

    def test_ferme_chez_l_une_ouvert_chez_l_autre(self):
        for module, url in (("sondages", "/api/sondages/"), ("elections", "/api/elections/"), ("rendezvous", "/api/rendez-vous/"), ("points", "/api/points/espace/points/")):
            self.assertEqual(self.api(self.kin).get(url).status_code, 200, url)
            r = self.regler(module, False)
            self.assertEqual(r.status_code, 200, r.data)
            self.assertFalse(next(m for m in r.data["modules"] if m["cle"] == module)["ouvert"])
            for u, code in ((self.kin, 403), (self.sigle, 403), (self.kis, 200)):
                self.assertEqual(self.api(u).get(url).status_code, code, (url, u.email))
            self.assertIn(M.MODULES[module], self.api(self.kin).get(url).data["detail"])
            self.assertEqual(self.regler(module, True).status_code, 200)
            self.assertEqual(self.api(self.kin).get(url).status_code, 200, url)

    def test_stage_ferme_la_lecture_commune_reste(self):
        self.assertEqual(self.regler("stage", False).status_code, 200)
        for u in (self.kin, self.dep_kin):
            self.assertEqual(self.api(u).get("/api/stages/sync/").status_code, 200)
            self.assertEqual(self.api(u).post("/api/stages/demande/", {}, format="json").status_code, 403)
        self.assertNotEqual(self.api(self.kis).post("/api/stages/demande/", {}, format="json").status_code, 403)
        self.assertEqual(self.api(self.ent).post("/api/stages/disponibilite/", {"open": True}, format="json").status_code, 200)

    def test_le_compte_recoit_ses_modules_fermes(self):
        self.regler("points", False)
        self.regler("sondages", False)
        vue = lambda u: self.api(u).get("/api/universites/apparence/").data["fiche"]["modules_fermes"]
        self.assertEqual((vue(self.kin), vue(self.dep_kin), vue(self.kis)), (["sondages", "points"], ["sondages", "points"], []))
        S.changer_statut(self.f, "suspendue")
        self.assertEqual(self.api(self.kin).get("/api/sondages/").status_code, 200)

    def test_personne_d_autre_ne_choisit(self):
        for u in (self.kin, self.dep_kin, self.ent):
            self.assertEqual(self.regler("points", False, u).status_code, 403)
        for m, o in (("valve", False), ("points", "non"), ("", True)):
            self.assertEqual(self.regler(m, o).status_code, 400)
        self.assertEqual(Universite.objects.get(pk=self.f.pk).modules_fermes, [])

    def test_ni_invites_ni_comptes_parmi_les_electeurs(self):
        self.regler("elections", False)
        self.regler("sondages", False)
        self.assertEqual(set(scope_users(Election(scope="tous"))), {self.kis})
        self.assertEqual(set(concernes(Sondage(scope="tous"))), {self.kis})

    def test_pas_de_fermeture_en_plein_milieu(self):
        jour, h = timezone.localdate(), timezone.now()
        d = StageRequest.objects.create(student=self.sigle, university="UNIKIN", company1=self.ent, company2=self.ent, debut=jour, fin=jour)
        r = self.regler("stage", False)
        self.assertEqual(r.status_code, 400)
        self.assertIn("demandes à traiter : 1", r.data["detail"])
        StageRequest.objects.filter(pk=d.pk).update(status="rejected")
        self.assertEqual(self.regler("stage", False).status_code, 200)
        resp = Responsable.objects.create(university=KIN, nom="Doyen")
        v = RendezVous.objects.create(student=self.kin, responsable=resp, university=KIN, motif="m", jour=jour + timedelta(1), heure="10:00")
        self.assertEqual(self.regler("rendezvous", False).status_code, 400)
        RendezVous.objects.filter(pk=v.pk).update(statut="annule")
        self.assertEqual(self.regler("rendezvous", False).status_code, 200)
        e = Election.objects.create(title="Comité", cand_start=h - timedelta(3), cand_end=h - timedelta(2), vote_start=h - timedelta(1), vote_end=h + timedelta(1))
        Voter.objects.create(election=e, user=self.kis, via="gratuit", token_hash="a")
        self.assertEqual(M.en_cours(self.f, "elections"), "")
        Voter.objects.create(election=e, user=self.kin, via="gratuit", token_hash="b")
        self.assertEqual(self.regler("elections", False).status_code, 400)
        Election.objects.filter(pk=e.pk).update(vote_end=h - timedelta(hours=1))
        self.assertEqual(self.regler("elections", False).status_code, 200)
