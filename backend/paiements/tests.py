from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from notifications.models import Notification
from .models import Activity, Payment, Ticket


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class PaymentTests(Base):
    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.etu = make("etu@example.com")
        self.etu2 = make("etu2@example.com")
        self.ent = make("rh@ent.example", role=Role.ENTREPRISE)

    def as_(self, u):
        self.client.force_authenticate(u)

    def pay_card(self, u):
        """Carte de membre générée et réglée (paiement confirmé de l'activité « Carte de membre »)."""
        from cohorte.flow import card_activity
        from cohorte.models import MemberCard
        MemberCard.objects.get_or_create(user=u)
        a = card_activity()
        p = Payment.objects.create(activity=a, user=u, amount=a.price, currency=a.currency, method="virement", status="confirmed")
        Ticket.objects.create(activity=a, user=u, payment=p)

    def activity(self, **kw):
        self.as_(self.coord)
        r = self.client.post("/api/paiements/admin/", {"title": "Atelier CV", "price": "5000", "currency": "CDF", **kw}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        return r.data

    def pay(self, u, code, **kw):
        self.as_(u)
        return self.client.post(f"/api/paiements/a/{code}/pay/", {"method": "mobile_money", "operator": "mpesa", "phone": "+243 820 000 111", **kw}, format="json")

    def test_seule_la_coordination_cree_une_activite(self):
        self.as_(self.etu)
        self.assertEqual(self.client.post("/api/paiements/admin/", {"title": "X", "price": "1"}, format="json").status_code, 403)
        self.as_(self.ent)
        self.assertEqual(self.client.get("/api/paiements/admin/").status_code, 403)
        a = self.activity()
        self.assertTrue(a["code"].startswith("PAY-"))
        self.as_(self.coord)
        self.assertEqual(self.client.post("/api/paiements/admin/", {"title": "X", "price": "-1"}, format="json").status_code, 400)
        self.assertEqual(self.client.post("/api/paiements/admin/", {"title": "X", "price": "5", "currency": "EUR"}, format="json").status_code, 400)

    def test_parcours_complet_code_paiement_confirmation_billet(self):
        a = self.activity(capacity=10)
        self.as_(self.etu)
        r = self.client.get(f"/api/paiements/a/{a['code'].lower()}/")
        self.assertEqual((r.status_code, r.data["price"], r.data["remaining"], r.data["test_mode"]), (200, "5000.00", 10, True))
        r = self.pay(self.etu, a["code"])
        self.assertEqual((r.status_code, r.data["status"]), (201, "pending"), r.data)
        ref = r.data["reference"]
        self.assertEqual(self.client.get(f"/api/paiements/p/{ref}/").data["ticket"], None)
        # Un autre compte ne peut ni voir ni confirmer ce paiement.
        self.as_(self.etu2)
        self.assertEqual(self.client.get(f"/api/paiements/p/{ref}/").status_code, 404)
        self.assertEqual(self.client.post(f"/api/paiements/p/{ref}/test/", {}, format="json").status_code, 404)
        self.as_(self.etu)
        r = self.client.post(f"/api/paiements/p/{ref}/test/", {"outcome": "success"}, format="json")
        self.assertEqual(r.data["status"], "confirmed")
        t = r.data["ticket"]
        self.assertTrue(t["code"].startswith("K-"))
        self.assertEqual(t["card"], self.etu.matricule)  # la carte membre (matricule) sert aussi de code Keyer
        self.assertTrue(Notification.objects.filter(user=self.etu, kind="paiement").exists())
        # Payer deux fois la même activité : refusé.
        self.assertEqual(self.pay(self.etu, a["code"]).status_code, 409)
        mine = self.client.get("/api/paiements/mine/").data
        self.assertEqual((mine["card"], len(mine["tickets"])), ("", 1))  # carte membre pas encore réglée : pas de QR code membre
        self.pay_card(self.etu)
        self.assertEqual(self.client.get("/api/paiements/mine/").data["card"], self.etu.matricule)

    def test_echec_puis_nouvel_essai(self):
        a = self.activity()
        ref = self.pay(self.etu, a["code"]).data["reference"]
        self.assertEqual(self.client.post(f"/api/paiements/p/{ref}/test/", {"outcome": "fail"}, format="json").data["status"], "failed")
        r = self.pay(self.etu, a["code"])
        self.assertEqual(r.status_code, 201)

    def test_saisie_invalide_et_activite_fermee(self):
        a = self.activity()
        self.assertEqual(self.pay(self.etu, a["code"], operator="").status_code, 400)
        self.assertEqual(self.pay(self.etu, a["code"], phone="123").status_code, 400)
        self.assertEqual(self.pay(self.etu, "PAY-XXXXX").status_code, 404)
        self.as_(self.coord)
        self.client.patch(f"/api/paiements/admin/{a['id']}/", {"state": "closed"}, format="json")
        self.assertEqual(self.pay(self.etu, a["code"]).status_code, 409)

    def test_places_limitees(self):
        a = self.activity(capacity=1)
        self.assertEqual(self.pay(self.etu, a["code"]).status_code, 201)
        self.assertEqual(self.pay(self.etu2, a["code"]).status_code, 409)  # la place est retenue 30 minutes
        self.assertEqual(self.pay(self.etu, a["code"]).status_code, 201)   # le même étudiant peut recommencer

    def test_virement_confirme_par_la_coordination(self):
        a = self.activity(currency="USD", price="10")
        r = self.pay(self.etu, a["code"], method="virement")
        self.assertEqual(r.status_code, 201)
        self.assertIn(r.data["reference"], str(r.data["instructions"]["lines"]))
        pid = r.data["id"]
        self.as_(self.etu)
        self.assertEqual(self.client.post(f"/api/paiements/admin/payments/{pid}/confirm/", {}, format="json").status_code, 403)
        self.as_(self.coord)
        r = self.client.post(f"/api/paiements/admin/payments/{pid}/confirm/", {"note": "Relevé du 12/01"}, format="json")
        self.assertEqual((r.status_code, r.data["paid"], r.data["collected"]), (200, 1, "10.00"))
        p = Payment.objects.get(pk=pid)
        self.assertEqual((p.status, p.confirmed_by), ("confirmed", self.coord))
        # Montant figé une fois les paiements commencés.
        self.assertEqual(self.client.patch(f"/api/paiements/admin/{a['id']}/", {"price": "12"}, format="json").status_code, 400)

    def test_paiement_retablit_les_taches_suspendues(self):
        self.etu.disabled_tasks = ["etu.offres.apply", "etu.msg.send"]
        self.etu.save()
        a = self.activity(unlock_tasks=["etu.offres.apply", "admin.users.delete"])
        self.assertEqual(a["unlock_tasks"], ["etu.offres.apply"])  # tâche hors catalogue étudiant ignorée
        ref = self.pay(self.etu, a["code"]).data["reference"]
        self.client.post(f"/api/paiements/p/{ref}/test/", {}, format="json")
        self.etu.refresh_from_db()
        self.assertEqual(self.etu.disabled_tasks, ["etu.msg.send"])

    def test_carte_de_membre_absente_du_scanner(self):
        a = self.activity(title="Carte")
        Activity.objects.filter(pk=a["id"]).update(kind="carte")
        self.as_(self.coord)
        self.assertNotIn(a["id"], [x["id"] for x in self.client.get("/api/paiements/scan/").data["activities"]])
        self.assertEqual(self.client.post("/api/paiements/scan/", {"activity": a["id"], "code": "K-ZZZZ-ZZZZ"}, format="json").status_code, 403)

    def test_scan_a_l_entree(self):
        a = self.activity()
        other = self.activity(title="Autre")
        ref = self.pay(self.etu, a["code"]).data["reference"]
        ticket = self.client.post(f"/api/paiements/p/{ref}/test/", {}, format="json").data["ticket"]["code"]
        # Un compte non désigné ne scanne pas.
        self.as_(self.ent)
        self.assertEqual(self.client.post("/api/paiements/scan/", {"activity": a["id"], "code": ticket}, format="json").status_code, 403)
        self.assertEqual(self.client.get("/api/paiements/scan/").data["activities"], [])
        # La Coordination désigne l'entreprise à l'accueil.
        self.as_(self.coord)
        self.client.post(f"/api/paiements/admin/{a['id']}/scanners/", {"email": "rh@ent.example"}, format="json")
        self.as_(self.ent)
        self.assertEqual([x["id"] for x in self.client.get("/api/paiements/scan/").data["activities"]], [a["id"]])
        scan = lambda code, act=a["id"]: self.client.post("/api/paiements/scan/", {"activity": act, "code": code}, format="json").data
        self.assertEqual(scan("K-ZZZZ-ZZZZ")["result"], "refused")
        r = scan(f"https://stepup.oyobiso.org/k/{ticket.lower()}")
        self.assertEqual((r["result"], r["entered"]), ("ok", 1))
        self.assertEqual(scan(ticket)["result"], "already")
        self.assertIn("Carte de membre non réglée", scan(self.etu.matricule)["reason"])  # carte membre pas encore payée
        self.pay_card(self.etu)
        self.assertEqual(scan(self.etu.matricule)["result"], "already")  # même personne, par sa carte membre
        # Mauvaise activité.
        self.as_(self.coord)
        self.assertIn("autre activité", scan(ticket, other["id"])["reason"])
        self.assertEqual(scan(self.etu2.matricule)["result"], "refused")

    def test_controle_sans_reseau(self):
        from .services import empreinte
        a = self.activity()
        billets = {}
        for u in (self.etu, self.etu2):
            ref = self.pay(u, a["code"]).data["reference"]
            billets[u] = self.client.post(f"/api/paiements/p/{ref}/test/", {}, format="json").data["ticket"]["code"]
        url = f"/api/paiements/scan/{a['id']}/"
        self.assertEqual(self.client.get(url).status_code, 403)  # un étudiant non désigné
        self.assertEqual(self.client.post(url, {"entries": []}, format="json").status_code, 403)
        self.pay_card(self.etu)
        self.as_(self.coord)
        r = self.client.get(url)
        for x in (*billets.values(), self.etu.matricule):
            self.assertNotIn(x, r.content.decode())  # aucun code en clair
        sel, l = r.data["salt"], r.data["tickets"]
        h, h2 = (empreinte(sel, billets[u]) for u in (self.etu, self.etu2))
        un = next(x for x in l if x["k"] == h)
        self.assertEqual((un["r"], empreinte(sel, self.etu.matricule) in un["c"], "e" in un), (True, True, False))
        self.assertFalse(next(x for x in l if x["k"] == h2)["r"])
        t = Ticket.objects.get(code=billets[self.etu])
        Ticket.objects.filter(activity=a["id"]).update(created_at=timezone.now() - timezone.timedelta(days=1))
        at = timezone.now() - timezone.timedelta(minutes=30)
        envoi = lambda *e: [x["result"] for x in self.client.post(url, {"entries": list(e)}, format="json").data["results"]]
        self.assertEqual(envoi({"h": h, "at": at.isoformat()}, {"h": "zz", "at": at.isoformat()}, "abc"), ["ok", "unknown", "unknown"])
        t.refresh_from_db()
        self.assertEqual((t.scanned_at, t.scanned_by), (at, self.coord))
        self.assertEqual(envoi({"h": h, "at": at.isoformat()}), ["ok"])  # même envoi, réponse perdue
        tard = (at + timezone.timedelta(minutes=3)).isoformat()
        self.assertEqual(envoi({"h": h, "at": tard}), ["double"])
        self.assertEqual(envoi({"h": h, "at": tard, "lost": True}), ["ok"])
        self.assertEqual(self.client.post("/api/paiements/scan/", {"activity": a["id"], "code": billets[self.etu]}, format="json").data["result"], "already")
        # Horloge en avance : jamais d'entrée dans le futur. Participation annulée : signalée, pas comptée.
        self.assertEqual(envoi({"h": h2, "at": "2999-01-01T00:00:00Z"}), ["ok"])
        self.assertLessEqual(Ticket.objects.get(code=billets[self.etu2]).scanned_at, timezone.now())
        Ticket.objects.filter(code=billets[self.etu2]).update(valid=False, scanned_at=None)
        self.assertEqual(envoi({"h": h2, "at": tard}), ["cancelled"])
        self.assertTrue(next(x for x in self.client.get(url).data["tickets"] if x["k"] == h2)["x"])
        self.assertEqual(self.client.post(url, {"entries": "x"}, format="json").status_code, 400)
        self.assertEqual(self.client.post(url, {"entries": [{}] * 201}, format="json").status_code, 400)
        self.assertEqual(envoi({"h": h, "at": "2026-99-99T00:00:00Z"}), ["double"])
        # Téléphone en avance de deux heures : l'heure est corrigée, et un second envoi est reconnu.
        Ticket.objects.filter(code=billets[self.etu]).update(scanned_at=None)
        tel = timezone.now() + timezone.timedelta(hours=2)
        corps = lambda: {"entries": [{"h": h, "at": (tel - timezone.timedelta(minutes=10)).isoformat()}], "now": tel.isoformat()}
        for _ in range(2):
            self.assertEqual(self.client.post(url, corps(), format="json").data["results"][0]["result"], "ok")
        t.refresh_from_db()
        self.assertLess(abs((timezone.now() - timezone.timedelta(minutes=10) - t.scanned_at).total_seconds()), 5)

    def test_annulation_invalide_le_billet(self):
        a = self.activity()
        ref = self.pay(self.etu, a["code"]).data["reference"]
        self.client.post(f"/api/paiements/p/{ref}/test/", {}, format="json")
        p = Payment.objects.get(reference=ref)
        self.as_(self.coord)
        r = self.client.post(f"/api/paiements/admin/payments/{p.id}/refund/", {"note": "Reporté à mars"}, format="json")
        self.assertEqual(r.status_code, 200)
        self.assertFalse(Ticket.objects.get(payment=p).valid)
        self.assertEqual(self.client.post("/api/paiements/scan/", {"activity": a["id"], "code": p.ticket.code}, format="json").data["result"], "refused")
        # Après annulation, l'étudiant peut payer à nouveau.
        self.assertEqual(self.pay(self.etu, a["code"]).status_code, 201)

    def test_membre_d_equipe_coordination_limite_a_ses_taches(self):
        m = make("aide@coord.example", role=Role.COORDINATION)
        m.team_of, m.tasks = self.coord, ["coord.pay.view"]
        m.save()
        self.activity()
        self.as_(m)
        self.assertEqual(self.client.get("/api/paiements/admin/").status_code, 200)
        self.assertEqual(self.client.post("/api/paiements/admin/", {"title": "X", "price": "1"}, format="json").status_code, 403)
        self.assertEqual(self.client.get("/api/paiements/scan/").data["activities"], [])
