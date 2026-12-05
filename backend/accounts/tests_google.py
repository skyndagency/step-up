"""Connexion Google : le jeton est vérifié côté serveur (vérification simulée dans les tests)."""
from unittest import mock

from django.test import override_settings

from .models import Role, Statut, User
from .tests import NO_THROTTLE, PW, Base, make

CLAIMS = {"email": "nouveau.google@gmail.com", "email_verified": True, "given_name": "Amani", "family_name": "Lukusa"}


@override_settings(REST_FRAMEWORK=NO_THROTTLE, GOOGLE_CLIENT_ID="test-client.apps.googleusercontent.com")
class GoogleTests(Base):
    def post(self, **kw):
        return self.client.post("/api/auth/google/", {"credential": "jeton", **kw}, format="json")

    def test_config_exposes_client_id_only(self):
        r = self.client.get("/api/auth/config/")
        self.assertEqual(r.data, {"google_client_id": "test-client.apps.googleusercontent.com"})

    @mock.patch("accounts.views.verify_google_token", return_value=CLAIMS)
    def test_new_student_created_without_local_password(self, _):
        r = self.post()
        self.assertEqual(r.status_code, 201)
        self.assertIn("access", r.data)
        u = User.objects.get(email="nouveau.google@gmail.com")
        self.assertEqual((u.role, u.statut, u.first_name), (Role.ETUDIANT, Statut.ACTIF, "Amani"))
        self.assertFalse(u.has_usable_password())

    @mock.patch("accounts.views.verify_google_token", return_value=CLAIMS)
    def test_company_via_google_waits_for_approval(self, _):
        r = self.post(role="entreprise")
        self.assertEqual(r.status_code, 201)
        self.assertTrue(r.data["pending"])
        self.assertNotIn("access", r.data)

    @mock.patch("accounts.views.verify_google_token", return_value={**CLAIMS, "email": "etu@example.com"})
    def test_existing_account_signs_in(self, _):
        make("etu@example.com")
        self.assertEqual(self.post().status_code, 200)

    @mock.patch("accounts.views.verify_google_token", return_value={**CLAIMS, "email": "etu@example.com"})
    def test_role_cannot_be_escalated(self, _):
        self.post(role="superadmin")
        self.assertEqual(User.objects.get(email="etu@example.com").role, Role.ETUDIANT)

    @mock.patch("accounts.views.verify_google_token", side_effect=ValueError("signature invalide"))
    def test_forged_token_rejected(self, _):
        self.assertEqual(self.post().status_code, 401)

    @mock.patch("accounts.views.verify_google_token", return_value={**CLAIMS, "email_verified": False})
    def test_unverified_email_rejected(self, _):
        self.assertEqual(self.post().status_code, 401)

    @override_settings(GOOGLE_CLIENT_ID="")
    def test_disabled_without_client_id(self):
        self.assertEqual(self.post().status_code, 503)

    @mock.patch("accounts.views.verify_google_token", return_value=CLAIMS)
    def test_google_account_sets_first_password_without_old_one(self, _):
        r = self.post()
        self.assertFalse(r.data["user"]["has_password"])
        h = {"HTTP_AUTHORIZATION": "Bearer " + r.data["access"]}
        ok = self.client.post("/api/auth/password/", {"new_password": "Kinshasa2027", "new_password_confirm": "Kinshasa2027"},
                              format="json", **h)
        self.assertEqual(ok.status_code, 200, ok.data)
        u = User.objects.get(email=CLAIMS["email"])
        self.assertTrue(u.check_password("Kinshasa2027"))
        # Le mot de passe existe désormais : le changer exige à nouveau l'ancien.
        again = self.client.post("/api/auth/password/", {"new_password": "Autre20266", "new_password_confirm": "Autre20266"},
                                 format="json", **h)
        self.assertEqual(again.status_code, 400)
        # Et la connexion par e-mail fonctionne.
        login = self.client.post("/api/auth/login/", {"email": CLAIMS["email"], "password": "Kinshasa2027"}, format="json")
        self.assertEqual(login.status_code, 200)

    def test_password_account_still_needs_old_password(self):
        make("pw@example.com")
        access = self.client.post("/api/auth/login/", {"email": "pw@example.com", "password": PW}, format="json").data["access"]
        r = self.client.post("/api/auth/password/", {"new_password": "Nouveau2026", "new_password_confirm": "Nouveau2026"},
                             format="json", HTTP_AUTHORIZATION="Bearer " + access)
        self.assertEqual(r.status_code, 400)
        self.assertIn("old_password", r.data)
