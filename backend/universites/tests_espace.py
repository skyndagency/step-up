"""Espace privé : deux universités ne se voient pas ; une même université écrite de deux façons reste une seule."""
from django.core.files.base import ContentFile
from django.test import TestCase
from rest_framework.test import APIClient

from accounts.models import Inscription, Role, Statut, User
from auditoires.models import AcademicYear, Auditoire, Membership
from elections.models import Election
from elections.services import in_scope, scope_users
from paiements.models import Activity
from paiements.services import visible_for
from points.services import de_universite
from rendezvous.models import Responsable
from rendezvous.services import responsables
from sondages.services import pour_etudiant
from sondages.models import Sondage
from stages.flow import departments, snapshot
from valve.models import Notice
from . import espace
from . import services as S

KIN, KIS, SIGLE = "Université de Kinshasa", "Université de Kisangani", "UNIKIN"


class EspaceTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        def compte(n, role=Role.ETUDIANT, **d):
            return User.objects.create_user(email=f"{n}@example.com", password="Essai-2027-x", role=role, first_name=n, last_name="T", statut=Statut.ACTIF,
                                            **({"inscription": Inscription.VALIDEE} if role == Role.ETUDIANT else {}) | d)
        cls.admin = compte("admin", Role.SUPERADMIN)
        cls.kin, cls.sigle, cls.kis = compte("kin", universite=KIN), compte("sigle", universite="unikin"), compte("kis", universite=KIS)
        cls.attente = compte("attente", universite=KIN, inscription=Inscription.ATTENTE)
        cls.dep_kin = compte("depkin", Role.UNIVERSITE, organisation=SIGLE, universite=SIGLE)
        cls.dep_kis = compte("depkis", Role.UNIVERSITE, organisation=KIS, universite=KIS)
        cls.fiche = S.creer({"nom": KIN, "sigle": SIGLE}, cls.admin)
        S.relier(cls.fiche, SIGLE)

    def api(self, u):
        c = APIClient()
        c.force_authenticate(u)
        return c

    def avis(self, uni, titre):
        n = Notice(category="student", university=uni, title=titre, name="a.pdf", kind="pdf", mime="application/pdf", size=4)
        n.file.save("avis", ContentFile(b"%PDF"), save=False)
        n.save()
        self.addCleanup(n.file.storage.delete, n.file.name)
        return n

    def test_noms_relies_et_noms_differents(self):
        self.assertTrue(espace.meme("UNIKIN", "universite de KINSHASA"))
        self.assertTrue(espace.meme("Université de Kisangani", "UNIVERSITE DE KISANGANI"))
        self.assertFalse(espace.meme(KIN, KIS))
        self.assertFalse(espace.meme("", ""))
        self.assertFalse(espace.groupe("")(""))
        self.assertEqual(set(User.objects.filter(espace.filtre("universite", SIGLE), role=Role.ETUDIANT)), {self.kin, self.sigle, self.attente})
        self.assertFalse(User.objects.filter(espace.filtre("universite", ""), role=Role.ETUDIANT).exists())

    def test_valve_privee(self):
        n, autre = self.avis(SIGLE, "Avis de Kinshasa"), self.avis(KIS, "Avis de Kisangani")
        titres = lambda u: {x["title"] for x in self.api(u).get("/api/valve/sync/").data["notices"]}  # noqa: E731
        for u in (self.kin, self.sigle, self.dep_kin):
            self.assertEqual(titres(u), {"Avis de Kinshasa"}, u)
        self.assertEqual(titres(self.kis), {"Avis de Kisangani"})
        self.assertEqual(titres(self.attente), set())  # université déclarée, pas encore validée
        for u, code in ((self.kin, 200), (self.kis, 403), (self.attente, 403), (self.dep_kis, 403)):
            r = self.api(u).get(f"/api/valve/{n.pk}/fichier/")
            self.assertEqual(r.status_code, code, u)
            r.close()
        self.assertEqual(self.api(self.dep_kin).delete(f"/api/valve/{autre.pk}/").status_code, 403)

    def test_etudiants_et_stages(self):
        noms = lambda u: {s["prenom"] for s in snapshot(u)["students"]}  # noqa: E731
        self.assertEqual(noms(self.dep_kin), {"kin", "sigle", "attente"})
        self.assertEqual(noms(self.dep_kis), {"kis"})
        self.assertEqual(departments(KIN), [self.dep_kin])

    def test_elections_sondages_activites_points_rendez_vous(self):
        e = Election(scope="universite", scope_value=KIN)
        self.assertTrue(in_scope(self.sigle, e))
        self.assertFalse(in_scope(self.kis, e))
        self.assertEqual(set(scope_users(e)), {self.kin, self.sigle, self.attente})
        s = Sondage.objects.create(titre="Cantine", scope="universite", scope_value=SIGLE)
        self.assertIn(s, Sondage.objects.filter(pour_etudiant(self.kin)))
        self.assertNotIn(s, Sondage.objects.filter(pour_etudiant(self.kis)))
        Activity.objects.create(title="Journée", price=0, diffusion={"universites": [KIN]})
        self.assertEqual([len(visible_for(u, "universite")) for u in (self.kin, self.sigle, self.kis, self.attente)], [1, 1, 0, 0])
        self.assertEqual(set(User.objects.filter(de_universite(KIN), inscription=Inscription.VALIDEE, role=Role.ETUDIANT)), {self.kin, self.sigle})
        r = Responsable.objects.create(university=SIGLE, nom="Doyen")
        self.assertEqual([r in responsables(u) for u in (self.kin, self.kis, self.attente)], [True, False, False])

    def test_on_n_entre_pas_ailleurs_en_changeant_son_profil(self):
        moi = "/api/auth/me/"
        self.assertEqual(self.api(self.kis).patch(moi, {"universite": KIN}, format="json").status_code, 400)
        self.assertEqual(self.api(self.kis).patch(moi, {"universite": "universite de kisangani", "ville": "Kisangani"}, format="json").status_code, 200)
        self.assertEqual(self.api(self.attente).patch(moi, {"universite": KIS}, format="json").status_code, 200)  # avant validation : correction libre
        for k in ("universite", "organisation"):
            self.assertEqual(self.api(self.dep_kis).patch(moi, {k: KIN}, format="json").status_code, 400, k)
        r = self.api(self.kis).post("/api/auditoires/profile/", {"university": KIN, "filiere": "Droit", "promotion": "l1", "vacation": "jour"}, format="json")
        self.assertEqual(r.status_code, 403)
        self.kis.refresh_from_db()
        self.assertTrue(espace.meme(self.kis.universite, KIS))
        r = self.api(self.admin).patch(f"/api/auth/admin/users/{self.kis.pk}/", {"universite": KIN}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        aud = Auditoire.objects.create(year=AcademicYear.current(), key="k", university=SIGLE, filiere="Droit", promotion="l1")
        Membership.objects.create(auditoire=aud, student=self.kis, role="membre")
        for uni, code in ((KIS, 400), (SIGLE, 200)):
            self.assertEqual(self.api(self.admin).patch(f"/api/auth/admin/users/{self.kis.pk}/", {"universite": uni}, format="json").status_code, code)

    def test_chacun_voit_l_apparence_de_son_universite(self):
        def vue(u):
            r = self.api(u).get("/api/universites/apparence/")
            self.assertEqual(r.status_code, 200)
            return r.data["fiche"]
        self.assertIsNone(vue(self.kin))  # fiche encore en préparation
        S.modifier(self.fiche, {"couleur_principale": "#0A5C36"})
        S.poser_image(self.fiche, "logo", ContentFile(b"\x89PNG\r\n\x1a\n" + b"0" * 60, name="l.png"), "image/png")
        S.changer_statut(self.fiche, "active")
        membre = User.objects.create_user(email="membre@example.com", password="Essai-2027-x", role=Role.UNIVERSITE, statut=Statut.ACTIF, team_of=self.dep_kin)
        for u in (self.kin, self.sigle, self.dep_kin, membre):
            f = vue(u)
            self.assertEqual((f["sigle"], f["couleur_principale"]), (SIGLE, "#0A5C36"))
            self.assertTrue(f["logo"])
            self.assertFalse({"id", "statut", "appellations", "etudiants"} & set(f))
        for u in (self.kis, self.dep_kis, self.attente, self.admin):
            self.assertIsNone(vue(u), u.email)
        self.assertEqual(APIClient().get("/api/universites/apparence/").status_code, 401)
        S.changer_statut(self.fiche, "suspendue")
        self.assertIsNone(vue(self.kin))
