"""Notifications par e-mail : adresse confirmée par code, envoi immédiat, résumé du soir, quota, arrêt."""
import re
from datetime import timedelta
from unittest import mock

from django.core import mail
from django.core.management import call_command
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, PW, Base, make

from . import mails
from .models import AdresseMail, EnvoisDuJour, Notification
from .views import notify_users

URL = "/api/notifications/email/"


@override_settings(REST_FRAMEWORK=NO_THROTTLE, EMAIL_ACTIF=True, NOTIFICATIONS_SYNC=True, EMAIL_MAX_JOUR=270, SITE_URL="https://essai.test", FIREBASE_PROJECT_ID="")
class MailTests(Base):
    def setUp(self):
        super().setUp()
        self.u = make("etu@example.com")
        self.client.force_authenticate(self.u)

    def relie(self, u=None, **kw):
        u = u or self.u
        return AdresseMail.objects.create(user=u, email=f"boite-{u.pk}@example.com", jeton=f"j{u.pk}", verifiee_at=timezone.now() - timedelta(hours=1), **kw)

    def demander(self, adresse="moi@gmail.example"):
        r = self.client.post(URL, {"adresse": adresse}, format="json")
        return r, (re.search(r"\b\d{6}\b", mail.outbox[-1].body) or [None])[0] if mail.outbox else None

    def test_relier_par_code(self):
        r, code = self.demander()
        self.assertEqual((r.status_code, r.data["en_attente"], r.data["adresse"]), (202, "moi@gmail.example", ""))
        self.assertEqual(mail.outbox[0].to, ["moi@gmail.example"])
        self.assertNotIn(code, AdresseMail.objects.get().code)
        self.assertNotIn("/stop/", mail.outbox[0].body + mail.outbox[0].alternatives[0][0] + str(mail.outbox[0].extra_headers))
        notify_users([self.u], "message", "Avant le code")
        self.assertEqual(len(mail.outbox), 1)
        r = self.client.post(URL + "code/", {"code": code[:3] + " " + code[3:]}, format="json")
        self.assertEqual((r.status_code, r.data["adresse"], r.data["en_attente"]), (200, "moi@gmail.example", ""))
        self.assertEqual(self.client.post(URL + "code/", {"code": code}, format="json").status_code, 400)

    def test_code_faux_expire_et_essais(self):
        _, code = self.demander()
        faux = "000000" if code != "000000" else "111111"
        for _ in range(5):
            self.assertEqual(self.client.post(URL + "code/", {"code": faux}, format="json").status_code, 400)
        self.assertEqual(self.client.post(URL + "code/", {"code": code}, format="json").status_code, 400)
        _, code = self.demander()
        AdresseMail.objects.update(code_at=timezone.now() - timedelta(minutes=16))
        self.assertEqual(self.client.post(URL + "code/", {"code": code}, format="json").status_code, 400)
        self.assertEqual(self.client.get(URL).data["en_attente"], "")

    def test_codes_par_jour_meme_apres_retrait(self):
        for _ in range(5):
            self.assertEqual(self.demander()[0].status_code, 202)
        self.client.delete(URL)
        self.assertEqual(self.demander()[0].status_code, 429)
        self.assertEqual(len(mail.outbox), 5)

    def test_adresse_invalide_et_envoi_inactif(self):
        for corps in ({"adresse": "x"}, {}, [1]):
            self.assertEqual(self.client.post(URL, corps, format="json").status_code, 400, corps)
        with override_settings(EMAIL_ACTIF=False):
            self.assertEqual(self.demander()[0].status_code, 409)
            self.assertFalse(self.client.get(URL).data["disponible"])
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(URL).status_code, 401)

    def test_compte_google_relie_sans_code(self):
        self.u.set_unusable_password(); self.u.save()
        r, _ = self.demander("ETU@example.com")
        self.assertEqual((r.status_code, r.data["adresse"], len(mail.outbox)), (200, "etu@example.com", 0))
        self.assertEqual(self.demander("autre@example.com")[0].status_code, 202)

    def test_changer_garde_l_ancienne_jusqu_au_code(self):
        a = self.relie()
        _, code = self.demander()
        notify_users([self.u], "message", "Bonjour")
        self.assertEqual(mail.outbox[-1].to, [a.email])
        self.client.post(URL + "code/", {"code": code}, format="json")
        notify_users([self.u], "message", "Bonjour")
        self.assertEqual(mail.outbox[-1].to, ["moi@gmail.example"])

    def test_message_immediat(self):
        a = self.relie()
        make("sans@example.com")
        exp = make("exp@example.com", role=Role.COORDINATION)
        self.client.force_authenticate(exp)
        r = self.client.post("/api/notifications/send/", {"kind": "message", "title": "Nouveau\nmessage", "body": "<b>Demain</b>", "to": ["etu@example.com", "sans@example.com"], "link": "#/messages"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(len(mail.outbox), 1)
        m = mail.outbox[0]
        self.assertIn("&lt;b&gt;Demain", m.alternatives[0][0])
        self.assertIn("https://essai.test/app.html#/messages", m.body)
        self.assertIn(a.jeton, m.extra_headers["List-Unsubscribe"])
        self.assertIsNotNone(Notification.objects.get(user=self.u).mail_at)

    def test_les_codes_ne_partent_pas(self):
        self.relie()
        notify_users([self.u], "message", "Votre code d’autorisation de stage", "Code UNI-1234")
        notify_users([self.u], "systeme", "Élection", "Texte réservé")
        for m in mail.outbox:
            self.assertNotIn("UNI-1234", m.body + m.alternatives[0][0]); self.assertNotIn("réservé", m.body)
        self.assertEqual(len(mail.outbox), 2)

    def test_diffusion_attend_le_resume(self):
        self.relie()
        notify_users([self.u], "actualite", "Une actualité")
        notify_users([self.u] + [make(f"e{i}@example.com") for i in range(20)], "valve", "Communiqué")
        self.assertEqual(len(mail.outbox), 0)
        notify_users([self.u], "message", "Déjà parti")
        notify_users([self.u], "offre", "Lue")
        Notification.objects.filter(title="Lue").update(read_at=timezone.now())
        self.assertEqual(mails.resumes(force=True), 1)
        corps = mail.outbox[-1].body
        self.assertIn("Une actualité", corps); self.assertIn("Communiqué", corps)
        self.assertNotIn("Déjà parti", corps); self.assertNotIn("Lue\n", corps)
        self.assertEqual(mails.resumes(force=True), 0)

    def test_resume_refuse_heure_et_commande(self):
        self.relie(resume=False)
        notify_users([self.u], "offre", "Offre")
        self.assertEqual(mails.resumes(force=True), 0)
        self.assertEqual(self.client.patch(URL, {"resume": True}, format="json").data["resume"], True)
        self.assertEqual(self.client.patch(URL, {"resume": "x"}, format="json").status_code, 400)
        jour = timezone.localtime().replace(hour=10)
        with mock.patch("notifications.mails.timezone.localtime", return_value=jour):
            self.assertEqual(mails.resumes(), 0)
        with mock.patch("notifications.mails.timezone.localtime", return_value=jour.replace(hour=18)):
            call_command("rappels_activites", stdout=mock.Mock())
        self.assertEqual(len(mail.outbox), 1)

    def test_quota(self):
        self.relie()
        with override_settings(EMAIL_MAX_JOUR=1):
            notify_users([self.u], "message", "Un")
            notify_users([self.u], "message", "Deux")
            self.assertEqual((len(mail.outbox), EnvoisDuJour.objects.get().nombre), (1, 1))
            self.assertEqual(self.demander()[0].status_code, 429)
        self.assertIsNone(Notification.objects.get(title="Deux").mail_at)  # repris dans le résumé du soir

    def test_panne_du_fournisseur(self):
        self.relie()
        with mock.patch("django.core.mail.backends.locmem.EmailBackend.send_messages", side_effect=OSError), self.assertLogs("notifications.mails", "ERROR") as l:
            self.assertEqual(notify_users([self.u], "message", "Un"), 1)
            self.assertEqual(self.demander()[0].status_code, 502)
        self.assertNotIn("example", " ".join(l.output))
        self.assertEqual(EnvoisDuJour.objects.get().nombre, 0)
        self.assertEqual(self.client.get(URL).data["en_attente"], "")

    def test_arret_depuis_l_email(self):
        a = self.relie()
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(f"{URL}stop/{a.jeton}/").status_code, 200)
        self.assertTrue(mails.reliees().exists())  # ouvrir le lien ne suffit pas
        self.assertEqual(self.client.post(f"{URL}stop/{a.jeton}/", {"List-Unsubscribe": "One-Click"}).status_code, 200)
        self.assertFalse(mails.reliees().exists())
        self.assertEqual(self.client.post(f"{URL}stop/inconnu/").status_code, 200)
