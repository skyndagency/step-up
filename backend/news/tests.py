"""Actualités partagées : publication, j'aime, commentaires, sondages, partages et aperçus publics."""
import shutil
import tempfile
from datetime import timedelta

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from accounts.tests_team import member
from notifications.models import Notification
from .models import News, PollVote, Share

MEDIA = tempfile.mkdtemp()
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 200
BODY = "Les candidatures à la Cohorte 1 sont ouvertes jusqu’au 15 janvier, dossier complet en ligne."


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class NewsTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.etu = make("etu@example.com")
        self.etu2 = make("etu2@example.com")
        self.ent = make("ent@example.com", role=Role.ENTREPRISE)

    def as_(self, u):
        self.client.force_authenticate(u)

    def publish(self, **kw):
        self.as_(self.coord)
        r = self.client.post("/api/news/", {"title": "Cohorte 1 ouverte", "category": "officielle", "body": BODY, **kw}, format="multipart")
        self.assertEqual(r.status_code, 200, r.data)
        return r.data["news"]

    def test_publication_reservee_brouillon_prive_et_couverture(self):
        self.as_(self.etu)
        self.assertEqual(self.client.post("/api/news/", {"title": "Pirate !!", "category": "officielle", "body": BODY}, format="multipart").status_code, 403)
        d = self.publish(status="brouillon")
        self.as_(self.etu)
        self.assertEqual(self.client.get("/api/news/sync/").data["news"], [])
        n = self.publish(id=d["id"], cover=SimpleUploadedFile("c.jpg", JPEG))
        self.assertTrue(n["cover_file_id"].startswith("srv:"))
        self.assertTrue(Notification.objects.filter(user=self.ent, kind="actualite").exists())  # tous les comptes
        self.as_(self.etu)
        self.assertEqual(len(self.client.get("/api/news/sync/").data["news"]), 1)
        self.assertEqual(self.client.get(f"/api/news/{n['srv']}/cover/").status_code, 200)
        m = member(self.coord, "com@stepup.example", ["coord.news.write"])
        self.as_(m)  # rédiger sans pouvoir publier
        self.assertEqual(self.client.post("/api/news/", {"title": "Brouillon du membre", "category": "officielle", "body": BODY}, format="multipart").status_code, 403)
        self.assertEqual(self.client.post("/api/news/", {"title": "Brouillon du membre", "category": "officielle", "body": BODY, "status": "brouillon"}, format="multipart").status_code, 200)

    def test_modifier_sans_la_tache_une_garde_la_une(self):
        n = self.publish(is_featured="1")
        m = member(self.coord, "com@stepup.example", ["coord.news.write", "coord.news.publish"])
        self.as_(m)
        r = self.client.post("/api/news/", {"id": n["id"], "title": "Cohorte 1 : dernier rappel", "category": "officielle", "body": BODY}, format="multipart")
        self.assertTrue(r.data["news"]["is_featured"])

    def test_brouillon_publie_entre_temps_et_une_voulue(self):
        n = self.publish()
        for _ in range(2):  # état voulu : deux coordinateurs simultanés ne s'annulent pas
            r = self.client.post(f"/api/news/{n['srv']}/", {"action": "feature", "value": True}, format="json")
            self.assertTrue(r.data["news"]["is_featured"])
        self.as_(member(self.coord, "red@stepup.example", ["coord.news.write"]))
        r = self.client.post("/api/news/", {"id": n["id"], "title": "Cohorte 1 : dernier rappel", "category": "officielle", "body": BODY, "status": "brouillon"}, format="multipart")
        self.assertEqual(r.status_code, 403)  # sans la tâche « publier », on ne la retire pas aux lecteurs

    def test_jaime_lecture_et_commentaires(self):
        n = self.publish()
        url = f"/api/news/{n['srv']}/"
        self.as_(self.etu)
        r = self.client.post(url, {"action": "like"}, format="json")
        self.client.post(url, {"action": "like"}, format="json")  # un seul j'aime par compte
        self.assertEqual((r.data["news"]["social"]["likes"], r.data["news"]["social"]["liked"]), (1, True))
        self.client.post(url, {"action": "view"}, format="json")
        c = self.client.post(url + "comments/", {"body": "Est-ce ouvert aux L2 ?"}, format="json")
        self.assertEqual(c.status_code, 201)
        self.assertTrue(Notification.objects.filter(user=self.coord, title__startswith="Nouveau commentaire").exists())
        self.as_(self.etu2)
        self.assertEqual(self.client.delete(url + f"comments/{c.data['id']}/").status_code, 403)  # pas le sien
        self.assertEqual(self.client.get("/api/news/sync/").data["news"][0]["social"]["comments"], 1)
        self.as_(self.coord)  # modération
        self.assertEqual(self.client.delete(url + f"comments/{c.data['id']}/").status_code, 204)
        self.assertEqual(self.client.get(url + "comments/").data["comments"], [])
        self.assertEqual(self.client.get("/api/news/sync/").data["news"][0]["views"], 1)

    def test_sondage_un_vote_resultats_apres_reponse_et_cloture(self):
        n = self.publish(title="Quel atelier en janvier ?", category="sondage", body="", options='["CV", "Entretien", "Excel"]',
                         poll_closes_at=(timezone.now() + timedelta(days=3)).isoformat())
        url = f"/api/news/{n['srv']}/"
        self.as_(self.etu)
        p = self.client.get("/api/news/sync/").data["news"][0]["poll"]
        self.assertFalse(p["show"])
        self.assertNotIn("votes", p["options"][0])  # résultats cachés avant de répondre
        o = [x["id"] for x in p["options"]]
        self.assertEqual(self.client.post(url, {"action": "vote", "options": o[:2]}, format="json").status_code, 400)  # choix unique
        r = self.client.post(url, {"action": "vote", "options": [o[1]]}, format="json")
        self.assertTrue(r.data["news"]["poll"]["show"])
        self.assertEqual(r.data["news"]["poll"]["options"][1]["pct"], 100)
        self.assertEqual(self.client.post(url, {"action": "vote", "options": [o[0]]}, format="json").status_code, 409)  # une seule fois
        News.objects.filter(pk=n["srv"]).update(poll_closes_at=timezone.now() - timedelta(minutes=1))
        self.as_(self.etu2)
        self.assertEqual(self.client.post(url, {"action": "vote", "options": [o[0]]}, format="json").status_code, 409)  # clos
        self.assertTrue(self.client.get("/api/news/sync/").data["news"][0]["poll"]["show"])  # résultats visibles à la clôture
        self.as_(self.coord)
        self.assertEqual(self.client.post("/api/news/", {"id": n["id"], "title": "Quel atelier en janvier ?", "category": "sondage", "options": '["A", "B"]'}, format="multipart").status_code, 400)
        self.assertEqual(PollVote.objects.count(), 1)

    def test_partages_comptes_et_apercus_publics(self):
        n = self.publish(cover=SimpleUploadedFile("c.jpg", JPEG))
        self.as_(self.etu)
        for net in ("whatsapp", "whatsapp", "facebook"):
            r = self.client.post("/api/partages/", {"kind": "actualite", "target": n["id"], "network": net}, format="json")
        self.assertEqual(r.data, {"total": 3})
        self.assertEqual(self.client.post("/api/partages/", {"kind": "actualite", "target": n["id"], "network": "tiktok"}, format="json").status_code, 400)
        self.as_(self.coord)
        s = self.client.get("/api/news/sync/").data["news"][0]["social"]["shares"]
        self.assertEqual((s["total"], s["by_network"]["whatsapp"], s["by_network"]["facebook"]), (3, 2, 1))
        self.client.force_authenticate(None)
        page = self.client.get(f"/api/partage/n/{n['srv']}/")
        self.assertEqual(page.status_code, 200)
        html = page.content.decode()
        self.assertIn('property="og:title" content="Cohorte 1 ouverte"', html)
        self.assertIn("/api/partage/n/", html)
        self.assertEqual(self.client.get(f"/api/partage/n/{n['srv']}/image/").status_code, 200)
        News.objects.filter(pk=n["srv"]).update(status="brouillon")
        self.assertEqual(self.client.get(f"/api/partage/n/{n['srv']}/").status_code, 404)  # brouillon jamais public
        self.assertEqual(Share.objects.count(), 3)

    def test_partage_activite(self):
        self.as_(self.coord)
        a = self.client.post("/api/paiements/admin/", {"title": "Journée carrière", "price": "0"}, format="json").data
        self.as_(self.etu)
        self.client.post("/api/partages/", {"kind": "activite", "target": a["code"], "network": "x"}, format="json")
        self.assertEqual(self.client.get(f"/api/paiements/a/{a['code']}/").data["shares"], 1)
        self.client.force_authenticate(None)
        page = self.client.get(f"/api/partage/a/{a['code']}/").content.decode()
        self.assertIn("Journée carrière", page)
        self.assertIn("Réserver ma place", page)
