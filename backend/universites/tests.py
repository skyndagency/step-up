"""Fiches Université : droits, saisie, noms reliés, statuts, images."""
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings

from accounts.models import AuditLog, Role
from accounts.tests import NO_THROTTLE, Base, make
from . import services as S
from .models import Appellation, Universite

MEDIA = tempfile.mkdtemp(prefix="stepup-media-")
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 60
U = "/api/universites/"


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class UniversitesTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.client.force_authenticate(self.admin)

    def etudiant(self, email, uni):
        u = make(email)
        u.universite = uni
        u.save()
        return u

    def creer(self, nom="Université de Kinshasa", **kw):
        r = self.client.post(U, {"nom": nom, "sigle": "UNIKIN", **kw}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        return r.data

    def image(self, pk, quoi="logo", data=PNG):
        return self.client.post(f"{U}{pk}/{quoi}/", {"fichier": SimpleUploadedFile("x.png", data)}, format="multipart")

    def test_reserve_au_super_administrateur(self):
        f = self.creer()
        for role in (Role.ETUDIANT, Role.UNIVERSITE, Role.ENTREPRISE, Role.COORDINATION):
            self.client.force_authenticate(make(f"{role}@example.com", role=role))
            for methode, url in (("get", U), ("post", U), ("get", f"{U}{f['id']}/"), ("patch", f"{U}{f['id']}/"), ("delete", f"{U}{f['id']}/"),
                                 ("post", f"{U}{f['id']}/statut/"), ("post", f"{U}{f['id']}/appellations/"), ("post", f"{U}{f['id']}/logo/")):
                self.assertEqual(getattr(self.client, methode)(url, {}, format="json").status_code, 403, (role, methode, url))
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(U).status_code, 401)
        self.admin.disabled_tasks = ["admin.ref.univ"]
        self.admin.save()
        self.client.force_authenticate(self.admin)
        self.assertEqual(self.client.get(U).status_code, 403)

    def test_comptes_recenses_malgre_l_ecriture(self):
        for i, nom in enumerate(["Université de Kinshasa", "UNIVERSITE DE KINSHASA ", "Unikin", "Université de Kisangani"]):
            self.etudiant(f"e{i}@example.com", nom)
        d = make("dept@example.com", role=Role.UNIVERSITE)
        d.organisation = "Université de Kinshasa"
        d.save()
        sans = {x["nom"]: x["etudiants"] for x in self.client.get(U).data["sans_fiche"]}
        self.assertEqual(sorted(sans.values()), [1, 1, 2])
        f = self.creer()
        self.assertEqual((f["etudiants"], f["comptes"], f["code"], f["statut"]), (2, 1, "unikin", "preparation"))
        r = self.client.post(f"{U}{f['id']}/appellations/", {"nom": "UNIKIN"}, format="json")
        self.assertEqual(r.data["etudiants"], 3)
        self.assertEqual([x["nom"] for x in self.client.get(U).data["sans_fiche"]], ["Université de Kisangani"])
        self.assertEqual(S.trouver("unikin").pk, f["id"])
        a = next(x for x in r.data["appellations"] if not x["officiel"])
        self.assertEqual(self.client.delete(f"{U}{f['id']}/appellations/{a['id']}/").data["etudiants"], 2)
        officiel = next(x for x in r.data["appellations"] if x["officiel"])
        self.assertEqual(self.client.delete(f"{U}{f['id']}/appellations/{officiel['id']}/").status_code, 400)

    def test_un_nom_une_seule_fiche(self):
        f = self.creer()
        self.assertEqual(self.client.post(U, {"nom": "universite de KINSHASA"}, format="json").status_code, 400)
        self.assertEqual(Universite.objects.count(), 1)
        g = self.creer("Université Pédagogique Nationale", sigle="UNIKIN")
        self.assertEqual(g["code"], "unikin-2")
        self.assertEqual(self.client.patch(f"{U}{g['id']}/", {"nom": "Université de Kinshasa"}, format="json").status_code, 400)
        self.assertEqual(Universite.objects.get(pk=g["id"]).nom, "Université Pédagogique Nationale")
        self.assertIn("code", self.client.patch(f"{U}{g['id']}/", {"code": "unikin"}, format="json").data["champs"])
        # nouveau nom : l'ancien continue de mener à la fiche
        self.client.patch(f"{U}{f['id']}/", {"nom": "Université de Kinshasa (UNIKIN)"}, format="json")
        self.assertEqual(S.trouver("Université de Kinshasa").pk, f["id"])

    def test_saisie_verifiee_champ_par_champ(self):
        f = self.creer()
        r = self.client.patch(f"{U}{f['id']}/", {"couleur_principale": "rouge", "email": "x", "site_web": "javascript:alert(1)", "code": "É", "nom": "a",
                                                "slogan": "x" * 161}, format="json")
        self.assertEqual(set(r.data["champs"]), {"couleur_principale", "email", "site_web", "code", "nom", "slogan"})
        r = self.client.patch(f"{U}{f['id']}/", {"couleur_principale": "#103b68", "site_web": "www.unikin.ac.cd"}, format="json")
        self.assertEqual((r.data["couleur_principale"], r.data["site_web"]), ("#103B68", "https://www.unikin.ac.cd"))
        self.assertEqual(r.data["sigle"], "UNIKIN")  # champ absent : inchangé
        n = AuditLog.objects.count()
        self.client.patch(f"{U}{f['id']}/", {"couleur_principale": "#103B68"}, format="json")
        self.assertEqual(AuditLog.objects.count(), n)  # rien de changé : rien au journal

    def test_statuts(self):
        f = self.creer()
        statut = lambda s: self.client.post(f"{U}{f['id']}/statut/", {"statut": s}, format="json")  # noqa: E731
        r = statut("active")
        self.assertEqual(r.status_code, 400)
        self.assertIn("le logo", r.data["detail"])
        self.assertEqual(self.image(f["id"]).status_code, 200)
        self.client.patch(f"{U}{f['id']}/", {"couleur_principale": "#103B68"}, format="json")
        self.assertEqual(statut("suspendue").status_code, 400)
        self.assertEqual(statut("active").data["statut"], "active")
        self.assertEqual(self.client.delete(f"{U}{f['id']}/").status_code, 400)
        self.assertEqual(self.client.patch(f"{U}{f['id']}/", {"couleur_principale": ""}, format="json").status_code, 400)
        self.assertEqual(self.client.post(f"{U}{f['id']}/logo/", {"retirer": True}, format="json").status_code, 400)
        self.assertEqual(statut("suspendue").data["statut"], "suspendue")
        self.assertEqual(statut("archivee").data["suites"], ["preparation"])

    def test_images(self):
        f = self.creer()
        self.assertEqual(self.image(f["id"], data=b"<svg onload=alert(1)>").status_code, 400)
        with self.captureOnCommitCallbacks(execute=True):
            a = self.image(f["id"]).data["logo"]
        self.client.force_authenticate(None)
        r = self.client.get("/api" + a)
        self.assertEqual((r.status_code, r["Content-Type"], b"".join(r.streaming_content)), (200, "image/png", PNG))
        self.assertEqual(self.client.get(f"{U}image/?t=1.logo.x").status_code, 404)
        self.client.force_authenticate(self.admin)
        ancien = Universite.objects.get(pk=f["id"]).logo
        with self.captureOnCommitCallbacks(execute=True):
            b = self.image(f["id"], data=PNG + b"1").data["logo"]
        self.assertNotEqual(a, b)
        self.assertFalse(ancien.storage.exists(ancien.name))
        self.assertEqual(self.client.get("/api" + a).status_code, 404)
        with self.captureOnCommitCallbacks(execute=True):
            self.assertEqual(self.image(f["id"], "banniere").status_code, 200)
            self.assertEqual(self.client.delete(f"{U}{f['id']}/").status_code, 204)
        self.assertFalse(Appellation.objects.exists())
