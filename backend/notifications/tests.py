import tempfile
from unittest import mock

from django.test import override_settings

from accounts.models import Role, Statut, User
from accounts.tests import NO_THROTTLE, PW, Base, make
from .models import Device, Notification

# Fichier de clé factice : push.configured() exige que le fichier existe (son contenu n'est jamais lu, l'envoi est simulé).
_KEY = tempfile.NamedTemporaryFile(suffix=".json", delete=False); _KEY.close()
FCM = dict(FIREBASE_PROJECT_ID="step-up-test", FIREBASE_CREDENTIALS=_KEY.name, NOTIFICATIONS_SYNC=True)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class NotificationTests(Base):
    def setUp(self):
        super().setUp()
        self.etu = make("etu@example.com")
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.ent = make("rh@entreprise.example", role=Role.ENTREPRISE)

    def auth(self, email):
        r = self.client.post("/api/auth/login/", {"email": email, "password": PW}, format="json")
        return {"HTTP_AUTHORIZATION": "Bearer " + r.data["access"]}

    def send(self, h, **data):
        return self.client.post("/api/notifications/send/", {"kind": "message", "title": "Nouveau message", **data}, format="json", **h)

    def test_send_to_known_active_users_only(self):
        make("suspendu@example.com", statut=Statut.SUSPENDU)
        r = self.send(self.auth("etu@example.com"), to=["coord@example.com", "inconnu@example.com", "suspendu@example.com"], body="Bonjour", link="#/messages")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(r.data["delivered"], 1)
        n = Notification.objects.get()
        self.assertEqual((n.user, n.actor, n.kind, n.link), (self.coord, self.etu, "message", "#/messages"))

    def test_list_unread_and_mark_read(self):
        h = self.auth("etu@example.com")
        self.send(self.auth("coord@example.com"), to=["etu@example.com"], title="A")
        self.send(self.auth("coord@example.com"), to=["etu@example.com"], title="B")
        r = self.client.get("/api/notifications/", **h)
        self.assertEqual((r.data["unread"], [x["title"] for x in r.data["results"]]), (2, ["B", "A"]))
        self.client.post("/api/notifications/read/", {"ids": [r.data["results"][0]["id"]]}, format="json", **h)
        self.assertEqual(self.client.get("/api/notifications/", **h).data["unread"], 1)
        self.client.post("/api/notifications/read/", {"all": True}, format="json", **h)
        self.assertEqual(self.client.get("/api/notifications/", **h).data["unread"], 0)

    def test_users_only_see_their_own(self):
        self.send(self.auth("coord@example.com"), to=["etu@example.com"], title="Privé")
        self.assertEqual(self.client.get("/api/notifications/", **self.auth("rh@entreprise.example")).data["results"], [])
        other = Notification.objects.get().id
        self.client.post("/api/notifications/read/", {"ids": [other]}, format="json", **self.auth("rh@entreprise.example"))
        self.assertIsNone(Notification.objects.get().read_at)

    def test_broadcast_reserved_to_coordination(self):
        self.assertEqual(self.send(self.auth("etu@example.com"), audience="all").status_code, 403)
        r = self.send(self.auth("coord@example.com"), audience="all", kind="actualite", title="Actualité publiée")
        self.assertEqual(r.data["delivered"], 2)  # tous sauf l'auteur
        self.assertFalse(Notification.objects.filter(user=self.coord).exists())
        r = self.send(self.auth("coord@example.com"), audience=Role.ETUDIANT, kind="offre")
        self.assertEqual(r.data["delivered"], 1)

    def test_company_can_announce_offers_to_students_only(self):
        h = self.auth("rh@entreprise.example")
        self.assertEqual(self.send(h, audience=Role.ETUDIANT, kind="offre", title="Nouvelle offre").data["delivered"], 1)
        self.assertEqual(self.send(h, audience=Role.ETUDIANT, kind="actualite").status_code, 403)
        self.assertEqual(self.send(h, audience="all", kind="offre").status_code, 403)

    def test_rejects_external_links_and_oversized_text(self):
        h = self.auth("etu@example.com")
        self.assertEqual(self.send(h, to=["coord@example.com"], link="https://phishing.example").status_code, 400)
        self.assertEqual(self.send(h, to=["coord@example.com"], link="javascript:alert(1)").status_code, 400)
        self.assertEqual(self.send(h, to=["coord@example.com"], title="x" * 141).status_code, 400)
        self.assertEqual(self.send(h, to=["coord@example.com"], kind="inconnu").status_code, 400)
        self.assertEqual(self.send(h).status_code, 400)  # aucun destinataire

    def test_anonymous_and_incomplete_profiles_are_refused(self):
        self.assertEqual(self.client.post("/api/notifications/send/", {"to": ["etu@example.com"], "title": "x"}, format="json").status_code, 401)
        g = User.objects.create_user(email="g@gmail.com", password=PW, profile_completed=False)
        self.assertEqual(self.client.get("/api/notifications/", **self.auth(g.email)).status_code, 403)

    def test_device_registration_moves_token_to_current_account(self):
        self.client.post("/api/notifications/devices/", {"token": "jeton-1", "platform": "web"}, format="json", **self.auth("etu@example.com"))
        self.client.post("/api/notifications/devices/", {"token": "jeton-1", "platform": "android"}, format="json", **self.auth("coord@example.com"))
        d = Device.objects.get()
        self.assertEqual((d.user, d.platform), (self.coord, "android"))
        self.client.delete("/api/notifications/devices/", {"token": "jeton-1"}, format="json", **self.auth("coord@example.com"))
        self.assertFalse(Device.objects.exists())

    @override_settings(**FCM)
    @mock.patch("notifications.push.send", side_effect=lambda token, *a: "gone" if token == "expire" else "ok")
    def test_push_reaches_devices_and_drops_dead_tokens(self, send):
        Device.objects.create(user=self.coord, token="vivant")
        Device.objects.create(user=self.coord, token="expire")
        self.send(self.auth("etu@example.com"), to=["coord@example.com"], title="Nouvelle candidature", link="#/coord/candidatures")
        self.assertEqual(send.call_count, 2)
        self.assertEqual(sorted(c.args[0] for c in send.call_args_list), ["expire", "vivant"])
        self.assertEqual(send.call_args_list[0].args[1:4], ("Nouvelle candidature", "", "#/coord/candidatures"))
        self.assertEqual(Notification.objects.get().pushed, 1)
        self.assertFalse(Device.objects.get(token="expire").active)

    @override_settings(**FCM)
    @mock.patch("notifications.push.send", return_value="ok")
    def test_test_endpoint_pushes_to_own_devices(self, send):
        Device.objects.create(user=self.etu, token="mon-tel")
        r = self.client.post("/api/notifications/test/", **self.auth("etu@example.com"))
        self.assertEqual((r.data["pushed"], r.data["devices"], r.data["push"]), (1, 1, True))

    @override_settings(FIREBASE_CREDENTIALS="")  # indépendant de la clé éventuellement présente dans backend/.env
    def test_without_firebase_config_notifications_stay_in_app(self):
        Device.objects.create(user=self.coord, token="t")
        r = self.send(self.auth("etu@example.com"), to=["coord@example.com"])
        self.assertEqual((r.data["delivered"], r.data["push"]), (1, False))
        self.assertEqual(Notification.objects.get().pushed, 0)


class FcmPayloadTests(Base):
    @override_settings(**FCM)
    @mock.patch("notifications.push._token", return_value="oauth")
    @mock.patch("notifications.push.requests.post")
    def test_fcm_v1_request(self, post, _):
        from notifications import push
        post.return_value = mock.Mock(ok=True)
        self.assertEqual(push.send("jeton", "Titre", "Corps", "#/messages", "message"), "ok")
        url, kw = post.call_args.args[0], post.call_args.kwargs
        self.assertEqual(url, "https://fcm.googleapis.com/v1/projects/step-up-test/messages:send")
        self.assertEqual(kw["headers"]["Authorization"], "Bearer oauth")
        self.assertEqual(kw["json"]["message"]["data"], {"title": "Titre", "body": "Corps", "link": "#/messages", "kind": "message"})
        # Un navigateur ne reçoit que les données ; l'application Android affiche la notification même fermée.
        self.assertNotIn("notification", kw["json"]["message"])
        self.assertEqual(kw["json"]["message"]["android"]["notification"], {"title": "Titre", "body": "Corps", "channel_id": "nouvelles"})

    @override_settings(**FCM)
    @mock.patch("notifications.push._token", return_value="oauth")
    @mock.patch("notifications.push.requests.post")
    def test_unregistered_token_is_reported_gone(self, post, _):
        from notifications import push
        post.return_value = mock.Mock(ok=False, status_code=404, headers={"content-type": "application/json"},
                                      json=lambda: {"error": {"details": [{"errorCode": "UNREGISTERED"}]}})
        self.assertEqual(push.send("vieux", "t", "b"), "gone")


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class ServerSideEventTests(Base):
    def test_admin_notified_of_company_signup(self):
        admin = make("admin@example.com", role=Role.SUPERADMIN)
        r = self.client.post("/api/auth/register/", {"email": "rh@nouvelle.example", "first_name": "Rita", "last_name": "Mbo", "role": "entreprise",
                                                     "organisation": "Nouvelle SARL", "password": "Kinshasa2027", "password_confirm": "Kinshasa2027"}, format="json")
        self.assertTrue(r.data["pending"])
        n = Notification.objects.get(user=admin)
        self.assertEqual((n.kind, n.link), ("compte", "#/admin/utilisateurs"))
        self.assertIn("Nouvelle SARL", n.body)

