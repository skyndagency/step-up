"""Écran « Sécurité & sessions » : journal des refus, sessions en ligne, actions d'administration."""
from django.test import override_settings

from .models import AuthEvent, Role, Statut, User, UserSession
from .tests import NO_THROTTLE, PW, Base, make

UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36"


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class SecurityTests(Base):
    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.etu = make("etu@example.com")

    def login(self, email, pw=PW, ua=UA):
        return self.client.post("/api/auth/login/", {"email": email, "password": pw}, format="json", HTTP_USER_AGENT=ua)

    def admin_h(self):
        return {"HTTP_AUTHORIZATION": "Bearer " + self.login("admin@example.com", ua="Mozilla/5.0 (Windows NT 10.0) Firefox/133.0").data["access"]}

    def test_failed_logins_are_logged_without_password(self):
        self.login("etu@example.com", "MauvaisMdp99")
        self.login("inconnu@example.com", "SecretTape42")
        ev = list(AuthEvent.objects.filter(kind="login_failed").values("email", "reason", "browser", "os", "device"))
        self.assertEqual({e["reason"] for e in ev}, {"Mot de passe incorrect", "Compte inconnu"})
        self.assertEqual(ev[0]["browser"], "Chrome")
        self.assertEqual(ev[0]["os"], "Android")
        self.assertEqual(ev[0]["device"], "Mobile")
        for e in AuthEvent.objects.all():  # le mot de passe tapé n'apparaît nulle part
            self.assertNotIn("Mauvais", str(e.__dict__))
            self.assertNotIn("SecretTape", str(e.__dict__))

    def test_failed_signup_is_logged(self):
        self.client.post("/api/auth/register/", {"email": "nouveau@example.com", "first_name": "A", "last_name": "B", "role": "etudiant",
                                                 "password": "court", "password_confirm": "court"}, format="json")
        e = AuthEvent.objects.get(kind="signup_failed")
        self.assertEqual(e.email, "nouveau@example.com")
        self.assertIn("password", e.reason)

    def test_session_tracked_and_visible_to_admin_only(self):
        tok = self.login("etu@example.com").data["access"]
        s = UserSession.objects.get(user=self.etu)
        self.assertTrue(s.online)
        self.assertEqual(s.device, "Mobile")
        self.assertEqual(self.client.get("/api/auth/admin/security/", HTTP_AUTHORIZATION="Bearer " + tok).status_code, 403)
        r = self.client.get("/api/auth/admin/security/?hours=24", **self.admin_h())
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.data["summary"]["online"], 2)
        self.assertIn("etu@example.com", [x["email"] for x in r.data["sessions"]])

    def test_revoke_session_kills_access_and_refresh(self):
        tok = self.login("etu@example.com").data["access"]
        etu_cookie = self.client.cookies["su_refresh"].value
        sid = UserSession.objects.get(user=self.etu).sid
        h = self.admin_h()
        self.assertEqual(self.client.post(f"/api/auth/admin/sessions/{sid}/revoke/", **h).status_code, 200)
        self.assertEqual(self.client.get("/api/auth/me/", HTTP_AUTHORIZATION="Bearer " + tok).status_code, 401)
        self.client.cookies["su_refresh"] = etu_cookie
        self.assertEqual(self.client.post("/api/auth/refresh/").status_code, 401)

    def test_admin_cannot_revoke_own_session(self):
        h = self.admin_h()
        sid = UserSession.objects.filter(user=self.admin).latest("started_at").sid
        self.assertEqual(self.client.post(f"/api/auth/admin/sessions/{sid}/revoke/", **h).status_code, 400)

    def test_unlock_reactivate_and_permanent_delete(self):
        for _ in range(5):
            self.login("etu@example.com", "Mauvais123")
        self.etu.refresh_from_db()
        self.assertTrue(self.etu.is_locked)
        h = self.admin_h()
        self.assertEqual(self.client.post(f"/api/auth/admin/users/{self.etu.pk}/unlock/", **h).status_code, 200)
        self.assertEqual(self.login("etu@example.com").status_code, 200)
        # suspension : les sessions ouvertes sont fermées ; puis réactivation
        self.client.patch(f"/api/auth/admin/users/{self.etu.pk}/", {"statut": "suspendu"}, format="json", **h)
        self.assertFalse(UserSession.objects.filter(user=self.etu, ended_at__isnull=True).exists())
        self.client.patch(f"/api/auth/admin/users/{self.etu.pk}/", {"statut": "actif"}, format="json", **h)
        self.etu.refresh_from_db()
        self.assertEqual(self.etu.statut, Statut.ACTIF)
        # suppression définitive
        self.assertEqual(self.client.delete(f"/api/auth/admin/users/{self.etu.pk}/", **h).status_code, 204)
        self.assertFalse(User.objects.filter(email="etu@example.com").exists())
        self.assertNotIn(self.etu.pk, [x["id"] for x in self.client.get("/api/auth/admin/users/", **h).data["results"]])  # ligne vidée : jamais listée

    def test_delete_guards(self):
        h = self.admin_h()
        self.assertEqual(self.client.delete(f"/api/auth/admin/users/{self.admin.pk}/", **h).status_code, 400)  # soi-même
        tok = self.login("etu@example.com").data["access"]
        r = self.client.delete(f"/api/auth/admin/users/{self.admin.pk}/", HTTP_AUTHORIZATION="Bearer " + tok)
        self.assertEqual(r.status_code, 403)  # un étudiant ne supprime rien
