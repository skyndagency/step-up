"""Phase 3c : CV en ligne partagé et e-Valve (API /api/cv/… et /api/valve/…)."""
import io
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from valve.models import Notice

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 200
PDF = b"%PDF-1.4\n" + b"x" * 200
TMP = tempfile.mkdtemp()


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class CVTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(TMP, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.etu = make("etu@example.com")
        self.etu.first_name, self.etu.last_name = "Grâce", "Mbuyi"
        self.etu.save()
        self.other = make("autre@example.com")

    def as_(self, u):
        self.client.force_authenticate(u)

    def test_cv_enregistre_photo_signee_et_page_publique(self):
        self.as_(self.etu)
        cv = self.client.get("/api/cv/me/").data["cv"]
        self.assertEqual((cv["slug"], cv["updated_at"], cv["is_public"]), ("grace-mbuyi", None, False))
        url = self.client.post("/api/cv/me/photo/", {"photo": SimpleUploadedFile("p.jpg", JPEG, "image/jpeg")}, format="multipart").data["url"]
        self.assertTrue(url.startswith("/api/cv/photo/?t="))
        self.assertEqual(self.client.post("/api/cv/me/photo/", {"photo": SimpleUploadedFile("p.jpg", b"GIF89a....", "image/jpeg")}, format="multipart").status_code, 400)
        cv["personal"]["title"] = "Comptable junior"
        cv["passport_photo_url"] = url
        cv["version"], cv["versions"] = 1, [{"version": 1, "saved_at": "2026-12-17T10:00:00Z", "personal": cv["personal"], "passport_photo_url": url}]
        r = self.client.put("/api/cv/me/", {"cv": cv, "manual": True}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(r.data["cv"]["personal"]["title"], "Comptable junior")
        self.assertTrue(r.data["cv"]["passport_photo_url"].startswith("/api/cv/photo/?t="))
        self.client.force_authenticate(None)
        ph = self.client.get(r.data["cv"]["passport_photo_url"])
        self.assertEqual(ph.status_code, 200)
        ph.close()
        self.assertEqual(self.client.get("/api/cv/photo/?t=faux").status_code, 404)
        self.assertEqual(self.client.get("/api/cv/public/grace-mbuyi/").status_code, 404)  # privé
        self.as_(self.etu)
        self.client.post("/api/cv/me/visibilite/", {"is_public": True}, format="json")
        self.client.force_authenticate(None)
        pub = self.client.get("/api/cv/public/grace-mbuyi/")
        self.assertEqual(pub.status_code, 200)
        self.assertNotIn("versions", pub.data["cv"])
        # une photo d'un autre compte ne peut pas être reprise
        self.as_(self.other)
        o = self.client.get("/api/cv/me/").data["cv"]
        o["passport_photo_url"] = url
        self.assertIsNone(self.client.put("/api/cv/me/", {"cv": o}, format="json").data["cv"]["passport_photo_url"])
        self.assertEqual(self.client.post("/api/cv/me/adresse/", {"slug": "Grâce Mbuyi"}, format="json").status_code, 400)  # prise
        self.assertEqual(self.client.post("/api/cv/me/adresse/", {"slug": "mon-cv"}, format="json").data["cv"]["slug"], "mon-cv")

    def test_cv_reserve_aux_etudiants(self):
        self.as_(make("ent@example.com", role=Role.ENTREPRISE))
        self.assertEqual(self.client.get("/api/cv/me/").status_code, 403)


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class ValveTests(Base):
    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.dept = make("dept@example.com", role=Role.UNIVERSITE)
        self.dept.organisation = self.dept.universite = "Université de Kinshasa"
        self.dept.save()
        self.etu = make("etu@example.com")
        self.etu.universite = "Université de Kinshasa"
        self.etu.save()
        self.etu2 = make("etu2@example.com")
        self.etu2.universite = "Université de Lubumbashi"
        self.etu2.save()
        self.ent = make("ent@example.com", role=Role.ENTREPRISE)

    def as_(self, u):
        self.client.force_authenticate(u)

    def publish(self, u, cat, data=PDF, name="avis.pdf", code=201):
        self.as_(u)
        r = self.client.post("/api/valve/", {"category": cat, "title": "Calendrier des examens", "file": SimpleUploadedFile(name, data)}, format="multipart")
        self.assertEqual(r.status_code, code, r.data)
        return r.data

    def sync(self, u):
        self.as_(u)
        return self.client.get("/api/valve/sync/").data

    def test_public_et_student_valve(self):
        self.publish(self.ent, "public", code=403)
        self.publish(self.etu, "student", code=403)
        self.publish(self.coord, "public", data=JPEG, name="avis.pdf", code=400)  # contenu ≠ extension
        self.publish(self.coord, "public", name="avis.exe", code=400)
        pub = self.publish(self.coord, "public")["notice"]
        st = self.publish(self.dept, "student", data=JPEG, name="affiche.jpg")["notice"]
        self.assertEqual(len(self.sync(self.ent)["notices"]), 1)  # entreprise : Public Valve seulement
        self.assertEqual(len(self.sync(self.etu)["notices"]), 2)
        self.assertEqual(len(self.sync(self.etu2)["notices"]), 1)  # autre établissement
        self.as_(self.etu2)
        self.assertEqual(self.client.get(f"/api/valve/{st['srv']}/fichier/").status_code, 403)
        self.as_(self.etu)
        r = self.client.get(f"/api/valve/{st['srv']}/fichier/?download=1")
        self.assertEqual((r.status_code, r["Content-Type"]), (200, "image/jpeg"))
        r.close()
        self.assertTrue([n for n in self.sync(self.etu)["notices"] if n["id"] == st["id"]][0]["seen"])
        self.assertEqual(Notice.objects.get(pk=st["srv"]).downloads, 1)
        self.as_(self.dept)
        self.assertEqual(self.client.delete(f"/api/valve/{pub['srv']}/").status_code, 403)
        self.assertTrue(self.client.post(f"/api/valve/{st['srv']}/", {}, format="json").data["pinned"])
        self.assertEqual(self.client.delete(f"/api/valve/{st['srv']}/").status_code, 204)
        from notifications.models import Notification
        self.assertTrue(Notification.objects.filter(user=self.ent, kind="valve").exists())
        self.assertFalse(Notification.objects.filter(user=self.etu2, title__contains="Calendrier", body="Student Valve").exists())


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class CVJointTests(Base):
    def test_cv_joint_a_la_candidature(self):
        from jobs.flow import app_view
        from jobs.models import Application, Offer
        etu, ent = make("etu@example.com"), make("ent@example.com", role=Role.ENTREPRISE)
        o = Offer.objects.create(entreprise=ent, titre="Analyste", contrat="CDI", statut="publiee")
        a = Application.objects.create(offer=o, student=etu, letter="x", coord_status="validee")
        self.assertIsNone(app_view(a, ent)["cv"])  # CV jamais rempli
        self.client.force_authenticate(etu)
        cv = self.client.get("/api/cv/me/").data["cv"]
        cv["personal"]["title"] = "Analyste junior"
        self.client.put("/api/cv/me/", {"cv": cv}, format="json")
        out = app_view(a, ent)["cv"]
        self.assertEqual(out["personal"]["title"], "Analyste junior")
        self.assertNotIn("versions", out)


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class FormationCVTests(Base):
    def test_formation_badgee_ajoutee_au_cv_sur_accord(self):
        from datetime import timedelta
        from decimal import Decimal
        from django.utils import timezone
        from cv.services import close_finished_trainings
        from cv.models import CVProposal
        from paiements.models import Activity, Payment, Ticket
        coord, etu, etu2 = make("coord@example.com", role=Role.COORDINATION), make("etu@example.com"), make("etu2@example.com")
        a = Activity.objects.create(title="Excel pour l’entreprise", price=Decimal("0"), kind="formation", hours=Decimal("6"), modules=["Tableaux croisés", "Power Query"],
                                    starts_at=timezone.now() - timedelta(hours=8), place="Centre Wallonie-Bruxelles", created_by=coord)
        for u, badge in ((etu, True), (etu2, False)):
            p = Payment.objects.create(activity=a, user=u, amount=0, currency="CDF", method="gratuit", status="confirmed")
            Ticket.objects.create(activity=a, user=u, payment=p, scanned_at=timezone.now() if badge else None)
        self.assertEqual(close_finished_trainings(), 1)  # seul le participant badgé
        self.assertEqual(close_finished_trainings(), 0)  # une seule fois
        self.client.force_authenticate(etu)
        L = self.client.get("/api/cv/propositions/").data["proposals"]
        self.assertEqual(len(L), 1)
        self.assertIn("Durée : 6 h", L[0]["item"]["description"])
        r = self.client.post(f"/api/cv/propositions/{L[0]['id']}/", {"accept": True}, format="json")
        exp = [s for s in r.data["cv"]["sections"] if s["key"] == "experience"][0]["items"]
        self.assertEqual(exp[0]["role"], "Formation · Excel pour l’entreprise")
        self.assertIn("Modules : Tableaux croisés · Power Query", exp[0]["description"])
        self.assertEqual(self.client.post(f"/api/cv/propositions/{L[0]['id']}/", {"accept": True}, format="json").status_code, 400)
        self.assertEqual(CVProposal.objects.filter(user=etu2).count(), 0)
        # clôture manuelle par la Coordination : réservée aux activités académiques
        ev = Activity.objects.create(title="Gala", price=Decimal("0"), created_by=coord)
        self.client.force_authenticate(coord)
        self.assertEqual(self.client.post(f"/api/paiements/admin/{ev.id}/cloturer-formation/").status_code, 400)
