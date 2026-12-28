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
        self.assertEqual(r.data["google_client_id"], "test-client.apps.googleusercontent.com")
        self.assertEqual(set(r.data), {"google_client_id", "firebase", "android"})  # aucune autre donnée exposée

    @override_settings(GOOGLE_ANDROID=False, FIREBASE_ANDROID={"apiKey": "k", "appId": "", "messagingSenderId": "1", "projectId": "p"})
    def test_android_services_stay_off_until_configured(self):
        self.assertEqual(self.client.get("/api/auth/config/").data["android"], {"google": False, "firebase": None})
        complet = {"apiKey": "k", "appId": "1:1:android:a", "messagingSenderId": "1", "projectId": "p"}
        with override_settings(GOOGLE_ANDROID=True, FIREBASE_ANDROID=complet):
            self.assertEqual(self.client.get("/api/auth/config/").data["android"], {"google": True, "firebase": complet})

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
        # L'inscription doit d'abord être complétée (voir GoogleProfileCompletionTests).
        self.assertEqual(self.client.post("/api/auth/password/", {"new_password": "Kinshasa2027", "new_password_confirm": "Kinshasa2027"},
                                          format="json", **h).status_code, 403)
        self.assertEqual(self.client.post("/api/auth/complete-profile/", STUDENT_PROFILE, format="json", **h).status_code, 200)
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


STUDENT_PROFILE = {"first_name": "Amani", "last_name": "Lukusa", "telephone": "+243812345678", "pays": "CD", "ville": "Kinshasa",
                   "universite": "Université de Kinshasa", "niveau": "L3", "filiere": "Sciences économiques", "accept_terms": True}


@override_settings(REST_FRAMEWORK=NO_THROTTLE, GOOGLE_CLIENT_ID="test-client.apps.googleusercontent.com")
class GoogleProfileCompletionTests(Base):
    """Après « Continuer avec Google », le compte doit fournir les données de l'inscription classique, sans mot de passe."""

    @mock.patch("accounts.views.verify_google_token", return_value=CLAIMS)
    def signup(self, _=None, role=None):
        r = self.client.post("/api/auth/google/", {"credential": "jeton", **({"role": role} if role else {})}, format="json")
        return r, {"HTTP_AUTHORIZATION": "Bearer " + r.data["access"]} if "access" in r.data else {}

    def complete(self, h, **data):
        return self.client.post("/api/auth/complete-profile/", data, format="json", **h)

    def test_new_google_account_starts_incomplete(self):
        r, _ = self.signup()
        self.assertFalse(r.data["user"]["profile_completed"])
        self.assertFalse(User.objects.get(email=CLAIMS["email"]).profile_completed)

    def test_incomplete_account_is_locked_out_except_me_and_completion(self):
        _, h = self.signup()
        self.assertEqual(self.client.get("/api/auth/me/", **h).status_code, 200)
        blocked = self.client.get("/api/messages/", **h)
        self.assertEqual(blocked.status_code, 403)
        self.assertIn("Complétez votre inscription", blocked.data["detail"])

    def test_student_must_give_same_required_fields_as_manual_signup(self):
        _, h = self.signup()
        r = self.complete(h, first_name="Amani", last_name="Lukusa", pays="CD", ville="Kinshasa", accept_terms=True)
        self.assertEqual(r.status_code, 400)
        self.assertEqual(set(r.data), {"universite", "niveau", "filiere"})
        self.assertEqual(self.complete(h, **{**STUDENT_PROFILE, "accept_terms": False}).status_code, 400)
        self.assertEqual(self.complete(h, **{**STUDENT_PROFILE, "pays": ""}).status_code, 400)

    def test_student_completion_unlocks_access_without_password(self):
        _, h = self.signup()
        r = self.complete(h, **STUDENT_PROFILE)
        self.assertEqual(r.status_code, 200, r.data)
        self.assertTrue(r.data["user"]["profile_completed"])
        u = User.objects.get(email=CLAIMS["email"])
        self.assertEqual((u.pays, u.ville, u.universite, u.niveau, u.filiere), ("CD", "Kinshasa", "Université de Kinshasa", "L3", "Sciences économiques"))
        self.assertFalse(u.has_usable_password())  # toujours un compte Google, sans mot de passe
        self.assertEqual(self.client.get("/api/messages/", **h).status_code, 200)
        self.assertEqual(self.complete(h, **STUDENT_PROFILE).status_code, 400)  # une seule fois

    def test_profile_flag_cannot_be_forced_through_me(self):
        _, h = self.signup()
        self.client.patch("/api/auth/me/", {"profile_completed": True}, format="json", **h)
        self.assertFalse(User.objects.get(email=CLAIMS["email"]).profile_completed)

    def test_company_needs_name_and_head_office(self):
        u = User.objects.create_user(email="rh@entreprise.example", password=None, role=Role.ENTREPRISE, statut=Statut.ACTIF,
                                     profile_completed=False)
        u.set_unusable_password(); u.save()
        with mock.patch("accounts.views.verify_google_token", return_value={**CLAIMS, "email": u.email}):
            access = self.client.post("/api/auth/google/", {"credential": "jeton"}, format="json").data["access"]
        h = {"HTTP_AUTHORIZATION": "Bearer " + access}
        base = {"first_name": "Rita", "last_name": "Mbo", "pays": "CD", "ville": "Kinshasa", "accept_terms": True}
        self.assertEqual(set(self.complete(h, **base).data), {"organisation", "adresse"})
        ok = self.complete(h, **base, organisation="Nzela Logistique", adresse="Boulevard du 30 Juin, Gombe")
        self.assertEqual(ok.status_code, 200, ok.data)

    def test_manual_accounts_are_complete(self):
        self.assertTrue(make("classique@example.com").profile_completed)
