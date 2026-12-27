"""Application mobile : la réponse d'un renouvellement de session se perd en route. Le site, lui, ne change pas."""
from django.test import override_settings
from rest_framework_simplejwt.tokens import AccessToken, RefreshToken

from .models import Statut, User, UserSession
from .tests import NO_THROTTLE, PW, Base, make

APPLI = {"HTTP_X_STEPUP_APPLI": "1"}


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class ReponsePerdueTests(Base):
    def setUp(self):
        super().setUp()
        self.u = make("app@example.com")
        self.t0 = self.entrer()

    def entrer(self):
        self.client.post("/api/auth/login/", {"email": "app@example.com", "password": PW, "remember": True}, format="json")
        return self.client.cookies["su_refresh"].value

    def renouveler(self, jeton, **h):
        """(code, jeton de renouvellement, jeton d'accès)"""
        self.client.cookies["su_refresh"] = jeton
        r = self.client.post("/api/auth/refresh/", **h)
        return r.status_code, r.cookies["su_refresh"].value, r.data.get("access")

    def moi(self, acces):
        return self.client.get("/api/auth/me/", HTTP_AUTHORIZATION="Bearer " + acces).status_code

    def test_ancien_jeton_redonne_le_meme_nouveau(self):
        _, t1, _ = self.renouveler(self.t0, **APPLI)  # réponse perdue
        for _ in range(2):
            code, encore, acces = self.renouveler(self.t0, **APPLI)
            self.assertEqual(code, 200)
            self.assertEqual(RefreshToken(encore)["jti"], RefreshToken(t1)["jti"])
        a, b = RefreshToken(encore), RefreshToken(t1)
        for k in ("sid", "role", "rem", "user_id", "token_type"):
            self.assertEqual(a[k], b[k])
        self.assertEqual(self.moi(acces), 200)
        self.assertEqual(self.renouveler(encore, **APPLI)[0], 200)

    def test_refuse_des_que_le_nouveau_jeton_a_servi(self):
        _, _, acces = self.renouveler(self.t0, **APPLI)
        self.assertEqual(self.moi(acces), 200)
        self.assertEqual(self.renouveler(self.t0, **APPLI)[0], 401)

    def test_refuse_apres_deux_renouvellements(self):
        _, t1, _ = self.renouveler(self.t0, **APPLI)
        self.renouveler(t1, **APPLI)
        self.assertEqual(self.renouveler(self.t0, **APPLI)[0], 401)
        self.assertEqual(self.renouveler(t1, **APPLI)[0], 200)

    def test_ancien_jeton_d_acces_ne_confirme_rien(self):
        _, t1, vieux = self.renouveler(self.t0, **APPLI)
        self.moi(vieux)
        self.renouveler(t1, **APPLI)  # réponse perdue ; le jeton d'accès d'avant sert encore
        self.assertEqual(self.moi(vieux), 200)
        self.assertEqual(self.renouveler(t1, **APPLI)[0], 200)

    def test_site_inchange(self):
        code, t1, acces = self.renouveler(self.t0)
        self.assertEqual(code, 200)
        self.assertNotIn("rt", AccessToken(acces))
        self.assertEqual(self.renouveler(self.t0)[0], 401)
        self.assertEqual(self.renouveler(self.t0, **APPLI)[0], 401)  # l'en-tête ne ranime pas un jeton du site
        self.assertEqual(self.renouveler(t1)[0], 200)
        s = UserSession.objects.get(user=self.u)
        self.assertEqual((s.jti_precedent, s.jti_courant), ("", ""))

    def test_sans_en_tete_pas_de_seconde_chance(self):
        self.renouveler(self.t0, **APPLI)
        self.assertEqual(self.renouveler(self.t0)[0], 401)

    def test_nouveau_jeton_consomme_sans_en_tete(self):
        _, t1, _ = self.renouveler(self.t0, **APPLI)
        self.assertEqual(self.renouveler(t1)[0], 200)
        self.assertEqual(self.renouveler(self.t0, **APPLI)[0], 401)

    def test_deconnexion_revocation_et_suspension(self):
        # Déconnexion avec l'ancien jeton, le nouveau n'étant jamais arrivé : la session se ferme vraiment.
        _, t1, acces = self.renouveler(self.t0, **APPLI)
        self.client.cookies["su_refresh"] = self.t0
        self.assertEqual(self.client.post("/api/auth/logout/").status_code, 204)
        self.assertEqual([self.renouveler(self.t0, **APPLI)[0], self.renouveler(t1, **APPLI)[0], self.moi(acces)], [401, 401, 401])
        t0 = self.entrer()
        self.renouveler(t0, **APPLI)
        UserSession.objects.filter(ended_at__isnull=True).first().end("Révoquée")
        self.assertEqual(self.renouveler(t0, **APPLI)[0], 401)
        t0 = self.entrer()
        self.renouveler(t0, **APPLI)
        User.objects.filter(pk=self.u.pk).update(statut=Statut.SUSPENDU)
        self.assertEqual(self.renouveler(t0, **APPLI)[0], 401)

    def test_jeton_perime_ne_ferme_pas_la_session_a_la_deconnexion(self):
        _, t1, acces = self.renouveler(self.t0, **APPLI)
        self.assertEqual(self.moi(acces), 200)
        self.client.cookies["su_refresh"] = self.t0
        self.client.post("/api/auth/logout/")
        self.assertEqual(self.moi(acces), 200)
        self.assertEqual(self.renouveler(t1, **APPLI)[0], 200)
