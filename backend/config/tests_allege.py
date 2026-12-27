from django.contrib.auth import get_user_model
from rest_framework.test import APITestCase


class ReponseInchangeeTests(APITestCase):
    URL = "/api/messages/sync/"

    def setUp(self):
        self.u = get_user_model().objects.create_user(email="a@exemple.test", password="Essai-2026-xyz", statut="actif")
        self.client.force_authenticate(self.u)

    def test_site_unchanged(self):
        r = self.client.get(self.URL)
        self.assertEqual(r.status_code, 200)
        self.assertNotIn("ETag", r)

    def test_same_content_returns_304_without_body(self):
        r = self.client.get(self.URL, HTTP_X_STEPUP_MEMOIRE="1")
        self.assertEqual(r.status_code, 200)
        for tag in (r["ETag"], "W/" + r["ETag"]):
            r2 = self.client.get(self.URL, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH=tag)
            self.assertEqual((r2.status_code, r2.content), (304, b""))

    def test_new_content_is_sent(self):
        tag = self.client.get(self.URL, HTTP_X_STEPUP_MEMOIRE="1")["ETag"]
        self.client.post("/api/messages/", {"to": [self.u.email], "subject": "S", "body": "B"}, format="json")
        r = self.client.get(self.URL, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH=tag)
        self.assertEqual(r.status_code, 200)
        self.assertNotEqual(r["ETag"], tag)

    def test_image_is_sent_again_only_when_replaced(self):
        import tempfile

        from django.core.files.uploadedfile import SimpleUploadedFile

        from news.models import News
        png = b"\x89PNG\r\n\x1a\n" + b"0" * 100
        with tempfile.TemporaryDirectory() as d, self.settings(MEDIA_ROOT=d):
            n = News.objects.create(title="T", body="B", status="publie", cover=SimpleUploadedFile("c.png", png), cover_type="image/png")
            url = f"/api/news/{n.pk}/cover/"
            r = self.client.get(url, HTTP_X_STEPUP_MEMOIRE="1")
            self.assertEqual((r.status_code, b"".join(r.streaming_content)), (200, png))
            r.close()
            r2 = self.client.get(url, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH=r["ETag"])
            self.assertEqual((r2.status_code, r2.content), (304, b""))
            n.cover.delete(save=False)
            n.cover = SimpleUploadedFile("c.png", png + b"1")
            n.save()
            r3 = self.client.get(url, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH=r["ETag"])
            self.assertEqual(r3.status_code, 200)
            r3.close()

    def test_refusal_is_never_hidden(self):
        self.client.force_authenticate(None)
        r = self.client.get(self.URL, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH='"x"')
        self.assertEqual(r.status_code, 401)
        self.assertNotIn("ETag", r)

    def test_repeated_reads_are_stable(self):
        """Une réponse qui contiendrait l'heure du moment ne serait jamais « inchangée »."""
        for url in ("/api/messages/sync/", "/api/notifications/", "/api/news/sync/", "/api/jobs/sync/", "/api/stages/sync/", "/api/cohorte/sync/", "/api/valve/sync/", "/api/elections/"):
            a = self.client.get(url, HTTP_X_STEPUP_MEMOIRE="1")
            with self.subTest(url):
                self.assertEqual(a.status_code, 200)
                self.assertEqual(self.client.get(url, HTTP_X_STEPUP_MEMOIRE="1", HTTP_IF_NONE_MATCH=a["ETag"]).status_code, 304)
