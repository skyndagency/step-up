from django.test import override_settings

from accounts.models import Role, Statut, User
from accounts.tests import NO_THROTTLE, Base, make
from auditoires.models import AcademicYear, Auditoire, Communique, Membership
from messaging.models import Message
from news.models import News, NewsComment
from notifications.models import Notification

from .models import Blocage, Signalement

S, B, L = "/api/moderation/signaler/", "/api/moderation/blocages/", "/api/moderation/signalements/"


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class ModerationTests(Base):
    def setUp(self):
        super().setUp()
        self.a, self.b, self.c = (make(f"{x}@example.com") for x in "abc")
        User.objects.filter(pk__in=[self.a.pk, self.b.pk, self.c.pk]).update(inscription="validee")
        for u in (self.a, self.b, self.c):
            u.refresh_from_db()
        self.coord, self.admin = make("coord@example.com", Role.COORDINATION), make("admin@example.com", Role.SUPERADMIN)
        self.m = Message.objects.create(sender=self.b, subject="Bonjour", body="Envoie-moi de l’argent")
        self.m.recipients.set([self.a, self.c])
        self.n = News.objects.create(title="Une actualité", category="officielle", status="publie")
        self.k = NewsComment.objects.create(news=self.n, author=self.b, body="Propos blessant")

    def en(self, u):
        self.client.force_authenticate(u)
        return self.client

    def signaler(self, u, code=201, **d):
        r = self.en(u).post(S, {"type": "message", "id": self.m.pk, "motif": "arnaque", **d}, format="json")
        self.assertEqual(r.status_code, code, r.data)
        return r

    def ecrire(self, de, *a):
        return self.en(de).post("/api/messages/", {"to": [u.email for u in a], "subject": "x", "body": "y"}, format="json")

    def test_signaler_previent_l_equipe_une_seule_fois(self):
        self.signaler(self.a)
        self.signaler(self.a, 200, motif="harcelement", detail="Encore")
        s = Signalement.objects.get()
        self.assertEqual((s.cible, s.motif, s.detail), (self.b, "harcelement", "Encore"))
        self.assertIn("argent", s.extrait)
        self.assertEqual(Notification.objects.filter(title="Signalement à traiter").count(), 2)

    def test_on_ne_signale_que_ce_qu_on_voit(self):
        autre = Message.objects.create(sender=self.b, subject="Privé", body="…")
        autre.recipients.set([self.c])
        self.signaler(self.a, 404, id=autre.pk)
        self.signaler(self.b, 404)  # l'expéditeur n'est pas destinataire
        self.signaler(self.b, 400, type="commentaire", id=self.k.pk)  # son propre commentaire
        self.signaler(self.a, 400, motif="inconnu")
        self.signaler(self.a, 400, motif="autre")
        self.signaler(self.a, 400, type="personne")
        for i in ("x", None, -1, ["1"]):
            self.signaler(self.a, 404, id=i)
        self.assertFalse(Signalement.objects.exists())

    def test_bloquer_coupe_messages_commentaires_et_notifications(self):
        self.signaler(self.a, bloquer=True)
        self.assertEqual(self.ecrire(self.b, self.a).status_code, 400)
        self.assertEqual(self.ecrire(self.b, self.a, self.c).status_code, 201)
        dernier = Message.objects.order_by("-pk").first()
        self.assertEqual(list(dernier.recipients.all()), [self.c])
        self.assertEqual(self.ecrire(self.a, self.b).status_code, 400)
        url = f"/api/news/{self.n.pk}/comments/"
        self.assertEqual(self.en(self.a).get(url).data["comments"], [])
        self.assertEqual(len(self.en(self.c).get(url).data["comments"]), 1)
        r = self.en(self.b).post("/api/notifications/send/", {"to": [self.a.email], "kind": "message", "title": "Coucou", "link": "#/messages"}, format="json")
        self.assertEqual(r.data.get("delivered"), 0, r.data)
        l = self.en(self.a).get(B).data["blocages"]
        self.assertNotIn("email", l[0])
        self.assertEqual(self.en(self.c).delete(f"{B}{l[0]['id']}/").status_code, 204)  # pas le sien : sans effet
        self.assertTrue(Blocage.objects.exists())
        self.en(self.a).delete(f"{B}{l[0]['id']}/")
        self.assertEqual(self.ecrire(self.b, self.a).status_code, 201)

    def test_l_administration_ne_se_bloque_pas(self):
        m = Message.objects.create(sender=self.coord, subject="Décision", body="…")
        m.recipients.set([self.a])
        self.assertEqual(self.en(self.a).post(B, {"type": "message", "id": m.pk}, format="json").status_code, 403)
        self.assertFalse(self.signaler(self.a, id=m.pk, bloquer=True).data["bloque"])
        self.assertEqual(self.en(self.coord).post(f"{L}{Signalement.objects.get().pk}/", {"action": "classer"}, format="json").status_code, 403)  # la personne visée

    def test_retirer_ferme_tous_les_signalements_du_message(self):
        self.signaler(self.a)
        self.signaler(self.c)
        self.assertEqual(self.en(self.a).get(L).status_code, 403)
        r = self.en(self.coord).get(L).data
        self.assertEqual((r["ouverts"], r["signalements"][0]["recus"], r["signalements"][0]["suspendable"]), (2, 2, False))
        u = f"{L}{r['signalements'][0]['id']}/"
        self.assertEqual(self.client.post(u, {"action": "suspendre"}, format="json").status_code, 403)
        self.assertEqual(self.client.post(u, {"action": "retirer", "note": "Demande d’argent"}, format="json").status_code, 200)
        self.assertEqual(self.client.post(u, {"action": "retirer"}, format="json").status_code, 409)
        self.assertEqual(self.client.get(L).data["ouverts"], 0)
        self.assertEqual(len(self.client.get(L + "?statut=traite").data["signalements"]), 2)
        for x in (self.a, self.c):
            self.assertNotIn(self.m.pk, [y["srv"] for y in self.en(x).get("/api/messages/sync/").data["messages"]])
            self.assertTrue(Notification.objects.filter(user=x, title="Votre signalement a été examiné").exists())
        self.assertTrue(Message.objects.filter(recipients=self.b, subject="Contenu retiré").exists())

    def test_suspendre_reserve_au_super_administrateur(self):
        self.signaler(self.a, type="commentaire", id=self.k.pk)
        self.assertEqual(self.en(self.admin).post(f"{L}{Signalement.objects.get().pk}/", {"action": "suspendre"}, format="json").status_code, 200)
        self.b.refresh_from_db()
        self.k.refresh_from_db()
        self.assertEqual(self.b.statut, Statut.SUSPENDU)
        self.assertIsNotNone(self.k.removed_at)

    def test_communique_seulement_pour_les_membres(self):
        y = AcademicYear.objects.create(label="2026-2027") if not AcademicYear.objects.exists() else AcademicYear.objects.first()
        aud = Auditoire.objects.create(year=y, chef=self.b, university="UNIKIN")
        c = Communique.objects.create(auditoire=aud, author=self.b, kind="postit", text="Texte")
        self.signaler(self.a, 404, type="communique", id=c.pk)
        Membership.objects.create(auditoire=aud, student=self.a)
        self.signaler(self.a, type="communique", id=c.pk)
        self.en(self.coord).post(f"{L}{Signalement.objects.get().pk}/", {"action": "retirer"}, format="json")
        self.assertFalse(Communique.objects.exists())
