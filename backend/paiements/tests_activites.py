"""Activités : gratuité (réservation en un clic), diffusion dans les valves, affiche et photos, rappels."""
import shutil
import tempfile
from datetime import timedelta

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from notifications.models import Notification
from .models import Activity, Ticket
from .services import remind_all

MEDIA = tempfile.mkdtemp()
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 200


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class ActivityExtrasTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.unikin = make("a@example.com")
        self.unikin.universite = "Université de Kinshasa"
        self.unikin.save()
        self.autre = make("b@example.com")
        self.autre.universite = "UPN"
        self.autre.save()

    def as_(self, u):
        self.client.force_authenticate(u)

    def create(self, **kw):
        self.as_(self.coord)
        r = self.client.post("/api/paiements/admin/", {"title": "Journée carrière", "price": "0", **kw}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        return r.data

    def test_gratuite_reservation_en_un_clic_et_qr(self):
        a = self.create(capacity=1)
        self.assertTrue(a["free"])
        self.as_(self.unikin)
        self.assertEqual(self.client.post(f"/api/paiements/a/{a['code']}/pay/", {"method": "mobile_money"}, format="json").status_code, 400)
        r = self.client.post(f"/api/paiements/a/{a['code']}/reserve/")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(r.data["ticket"]["code"].startswith("K-"))
        self.assertEqual(self.client.post(f"/api/paiements/a/{a['code']}/reserve/").status_code, 200)  # déjà réservé
        self.as_(self.autre)
        self.assertEqual(self.client.post(f"/api/paiements/a/{a['code']}/reserve/").status_code, 409)  # complet
        # Le même scan à l'entrée
        self.as_(self.coord)
        t = Ticket.objects.get()
        s = self.client.post("/api/paiements/scan/", {"activity": a["id"], "code": t.code}, format="json")
        self.assertEqual(s.data["result"], "ok")

    def test_diffusion_par_universite_et_annonce(self):
        a = self.create(diffusion={"universites": ["Université de Kinshasa"]})
        # Annonce immédiate aux seules personnes visées
        self.assertTrue(Notification.objects.filter(user=self.unikin, title__startswith="Nouvelle activité").exists())
        self.assertFalse(Notification.objects.filter(user=self.autre).exists())
        self.as_(self.unikin)
        self.assertEqual([x["code"] for x in self.client.get("/api/paiements/diffusion/?lieu=universite").data["activities"]], [a["code"]])
        self.assertEqual(self.client.get("/api/paiements/diffusion/?lieu=publique").data["activities"], [])
        self.as_(self.autre)
        self.assertEqual(self.client.get("/api/paiements/diffusion/?lieu=universite").data["activities"], [])

    def test_affiche_et_photos(self):
        a = self.create(diffusion={"publique": True})
        url = f"/api/paiements/admin/{a['id']}/"
        bad = self.client.post(url + "affiche/", {"file": SimpleUploadedFile("x.jpg", b"pas une image")}, format="multipart")
        self.assertEqual(bad.status_code, 400)
        ok = self.client.post(url + "affiche/", {"file": SimpleUploadedFile("x.jpg", JPEG)}, format="multipart")
        self.assertTrue(ok.data["poster"])
        ph = self.client.post(url + "photos/", {"files": [SimpleUploadedFile("1.jpg", JPEG), SimpleUploadedFile("2.jpg", JPEG)], "caption": "Ouverture"}, format="multipart")
        self.assertEqual(len(ph.data["photos"]), 2)
        self.as_(self.unikin)
        img = self.client.get(f"/api/paiements/media/{a['code']}/photo/{ph.data['photos'][0]['id']}/")
        self.assertEqual((img.status_code, img["Content-Type"]), (200, "image/jpeg"))
        self.assertEqual(self.client.post(url + "photos/", {"files": [SimpleUploadedFile("1.jpg", JPEG)]}, format="multipart").status_code, 403)

    def test_rappels_periodiques_places_et_veille(self):
        a = self.create(diffusion={"publique": True}, reminder_hours=24, capacity=10,
                        starts_at=(timezone.now() + timedelta(days=5)).isoformat())
        act = Activity.objects.get(pk=a["id"])
        Notification.objects.all().delete()
        self.assertEqual(remind_all(), 0)  # annonce faite à la création : pas de rappel avant 24 h
        act.last_reminder_at = timezone.now() - timedelta(hours=25)
        act.save()
        self.assertEqual(remind_all(), 2)
        n = Notification.objects.filter(user=self.unikin).first()
        self.assertTrue(n.title.startswith("Rappel"))
        self.assertIn("places", n.body)
        # Un inscrit ne reçoit plus les rappels d'inscription, mais la veille
        self.as_(self.unikin)
        self.client.post(f"/api/paiements/a/{a['code']}/reserve/")
        Notification.objects.all().delete()
        act.refresh_from_db()
        act.starts_at, act.last_reminder_at = timezone.now() + timedelta(hours=20), timezone.now() - timedelta(hours=30)
        act.save()
        remind_all()
        self.assertTrue(Notification.objects.filter(user=self.unikin, title__startswith="C'est demain").exists())
        self.assertTrue(Notification.objects.filter(user=self.autre, title__startswith="Rappel").exists())
        self.assertFalse(Notification.objects.filter(user=self.unikin, title__startswith="Rappel").exists())
        remind_all()  # pas deux fois la veille
        self.assertEqual(Notification.objects.filter(user=self.unikin, title__startswith="C'est demain").count(), 1)

    def test_rappel_immediat_par_la_coordination(self):
        a = self.create()
        self.assertEqual(self.client.post(f"/api/paiements/admin/{a['id']}/rappel/").status_code, 400)  # aucune diffusion
        self.client.patch(f"/api/paiements/admin/{a['id']}/", {"diffusion": {"actualites": True}}, format="json")
        r = self.client.post(f"/api/paiements/admin/{a['id']}/rappel/")
        self.assertEqual(r.data["sent"], 2)
