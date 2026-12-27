"""Mot de passe oublié : lien par e-mail, valable 1 heure, une seule fois."""
import re
from datetime import datetime, timedelta
from unittest.mock import patch

from django.contrib.auth.tokens import PasswordResetTokenGenerator
from django.core import mail
from django.test import override_settings

from .models import AuditLog, Statut, User, UserSession
from .tests import NO_THROTTLE, PW, Base, make

NEUF = "Nouveau2026mdp"


@override_settings(REST_FRAMEWORK=NO_THROTTLE, EMAIL_ACTIF=True, SITE_URL="https://site.example")
class MotDePasseOublieTests(Base):
    def setUp(self):
        super().setUp()
        p = patch("accounts.mot_de_passe.en_fond", lambda f, *a: f(*a))
        p.start()
        self.addCleanup(p.stop)
        self.u = make("oubli@example.com")

    def demander(self, email="oubli@example.com", **h):
        return self.client.post("/api/auth/password/forgot/", {"email": email}, format="json", **h)

    def lien(self):
        self.demander()
        u, t = re.search(r"https://site\.example/app\.html#/nouveau-mot-de-passe\?u=([\w-]+)&t=([\w-]+)", mail.outbox[-1].body).groups()
        return {"uid": u, "token": t}

    def changer(self, lien, pw=NEUF, pw2=None):
        return self.client.post("/api/auth/password/reset/", {**lien, "password": pw, "password_confirm": pw2 or pw}, format="json")

    def entrer(self, pw):
        return self.client.post("/api/auth/login/", {"email": "oubli@example.com", "password": pw}, format="json")

    def test_parcours_complet(self):
        acces = self.entrer(PW).data["access"]
        cookie = self.client.cookies["su_refresh"].value
        l = self.lien()
        self.assertEqual(mail.outbox[-1].to, ["oubli@example.com"])
        self.assertEqual(self.client.post("/api/auth/password/reset/", l, format="json").data, {"email": "oubli@example.com"})
        User.objects.filter(pk=self.u.pk).update(failed_logins=4)
        self.assertEqual(self.changer(l).status_code, 200)
        self.assertIn("a été changé", mail.outbox[-1].subject)
        # Tous les appareils sont déconnectés.
        self.assertEqual(self.client.get("/api/auth/me/", HTTP_AUTHORIZATION="Bearer " + acces).status_code, 401)
        self.client.cookies["su_refresh"] = cookie
        self.assertEqual(self.client.post("/api/auth/refresh/").status_code, 401)
        self.assertFalse(UserSession.objects.filter(user=self.u, ended_at__isnull=True).exists())
        self.assertEqual(self.entrer(PW).status_code, 401)
        self.assertEqual(self.entrer(NEUF).status_code, 200)
        # Une seule fois.
        self.assertEqual(self.changer(l, "Encore2026mdp").status_code, 400)
        self.assertEqual(self.entrer(NEUF).status_code, 200)

    def test_meme_reponse_si_le_compte_n_existe_pas(self):
        connu, inconnu = self.demander(), self.demander("personne@example.com")
        self.assertEqual((connu.status_code, connu.data), (inconnu.status_code, inconnu.data))
        self.assertEqual(len(mail.outbox), 1)
        self.assertEqual(self.demander("pas une adresse").status_code, 400)
        self.assertEqual(self.demander(["a@b.cd"]).status_code, 400)

    def test_trois_liens_par_heure(self):
        for _ in range(5):
            self.assertEqual(self.demander().status_code, 200)
        self.assertEqual(len(mail.outbox), 3)

    def test_lien_expire_ou_modifie(self):
        l = self.lien()
        autre = make("autre@example.com")
        from django.utils.http import urlsafe_base64_encode
        for faux in ({**l, "token": l["token"][:-1] + ("a" if l["token"][-1] != "a" else "b")}, {**l, "uid": urlsafe_base64_encode(str(autre.pk).encode())},
                     {**l, "uid": "%%"}, {"uid": "", "token": ""}, {"uid": None, "token": ["x"]}):
            self.assertEqual(self.changer(faux).status_code, 400, faux)
        with patch.object(PasswordResetTokenGenerator, "_now", return_value=datetime.now() + timedelta(minutes=61)):
            self.assertEqual(self.changer(l).status_code, 400)
        self.assertEqual(self.entrer(PW).status_code, 200)

    def test_connexion_depuis_annule_le_lien(self):
        l = self.lien()
        self.entrer(PW)
        self.assertEqual(self.changer(l).status_code, 400)

    def test_regles_du_mot_de_passe(self):
        l = self.lien()
        for pw, pw2, champ in (("court1", None, "password"), ("seulementdeslettres", None, "password"), (NEUF, NEUF + "x", "password_confirm"), (12345678, None, "password")):
            r = self.changer(l, pw, pw2)
            self.assertEqual(r.status_code, 400)
            self.assertIn(champ, r.data)
        self.assertEqual(self.changer(l).status_code, 200)

    def test_compte_suspendu_ou_en_attente(self):
        l = self.lien()
        User.objects.filter(pk=self.u.pk).update(statut=Statut.SUSPENDU)
        self.assertEqual(self.changer(l).status_code, 400)
        self.demander()
        self.assertEqual(len(mail.outbox), 1)
        User.objects.filter(pk=self.u.pk).update(statut=Statut.EN_ATTENTE)
        self.assertEqual(self.changer(l).status_code, 200)
        self.assertEqual(self.entrer(NEUF).status_code, 403)

    def test_l_adresse_du_lien_ne_vient_jamais_de_la_demande(self):
        self.demander(HTTP_ORIGIN="https://pirate.example", HTTP_X_FORWARDED_HOST="pirate.example")
        self.assertNotIn("pirate", mail.outbox[-1].body)
        self.assertFalse(AuditLog.objects.filter(detail__contains="nouveau-mot-de-passe").exists())

    def test_plus_de_notifications_apres(self):
        from notifications.models import Device
        Device.objects.create(user=self.u, token="appareil-intrus")
        self.changer(self.lien())
        self.assertFalse(Device.objects.filter(user=self.u).exists())

    def test_envoi_rate_ne_compte_pas(self):
        with patch("accounts.mot_de_passe.EmailMultiAlternatives.send", side_effect=OSError):
            for _ in range(4):
                with self.assertRaises(OSError):
                    self.demander()
        self.assertEqual(AuditLog.objects.filter(action="Envoi du lien de réinitialisation échoué").count(), 4)
        self.demander()
        self.assertEqual(len(mail.outbox), 1)

    def test_limite_totale(self):
        with patch("accounts.mot_de_passe.MAX_TOTAL_PAR_HEURE", 1):
            self.demander()
            make("autre@example.com")
            with self.assertLogs("accounts.mot_de_passe", "ERROR"):
                self.demander("autre@example.com")
        self.assertEqual(len(mail.outbox), 1)

    def test_entrees_bizarres(self):
        l = self.lien()
        for corps in ("[1]", '"x"', "null"):
            for action in ("forgot", "reset"):
                self.assertEqual(self.client.post(f"/api/auth/password/{action}/", corps, content_type="application/json").status_code, 400, corps)
        for cle, valeur in (("token", l["token"].split("-")[0] + "-\\ud800"), ("password", "Motdepasse2026\\ud800")):
            corps = '{"uid":"%s","token":"%s","password":"x","password_confirm":"x"}' % (l["uid"], valeur if cle == "token" else l["token"])
            corps = corps.replace('"x"', f'"{valeur}"') if cle == "password" else corps
            self.assertEqual(self.client.post("/api/auth/password/reset/", corps, content_type="application/json").status_code, 400, cle)

    @override_settings(EMAIL_ACTIF=False)
    def test_sans_serveur_d_e_mails_on_le_dit(self):
        r = self.demander()
        self.assertEqual(r.status_code, 409)
        self.assertIn("Coordination", r.data["detail"])
