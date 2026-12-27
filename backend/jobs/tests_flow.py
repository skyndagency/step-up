"""Phase 3a : offres, candidatures et messagerie partagées entre les comptes (API /api/jobs/… et /api/messages/sync/)."""
from datetime import timedelta

from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from accounts.tests_team import member
from messaging.models import Message
from notifications.models import Notification
from .models import Application, Offer

LETTER = "Madame, Monsieur, " + "je suis motivé par ce poste et mon parcours y correspond parfaitement. " * 3
LIMIT = (timezone.localdate() + timedelta(days=20)).isoformat()
OFFER = {"titre": "Analyste financier junior", "contrat": "CDI", "desc": "Analyse des comptes, reporting mensuel et préparation des budgets de l'entreprise.",
         "profil": "Bac+5 finance", "niveau_min": "bac5", "filieres": ["Sciences économiques"], "pays": "CD", "ville": "Kinshasa", "limite": LIMIT}


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class SharedFlowTests(Base):
    def setUp(self):
        super().setUp()
        self.etu = make("etu@example.com")
        self.etu.first_name = "Grâce"
        self.etu.save()
        self.etu2 = make("etu2@example.com")
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.ent = make("ent@example.com", role=Role.ENTREPRISE)
        self.ent.organisation = "Horizon Finance"
        self.ent.save()
        self.ent2 = make("ent2@example.com", role=Role.ENTREPRISE)
        # Emplois et stages professionnels : réservés aux candidats de la Cohorte (dossier déposé).
        from cohorte.models import Dossier
        for u in (self.etu, self.etu2):
            Dossier.objects.create(user=u, status="deposee", ref=f"C1-027-{u.pk:04d}", form={})

    def test_sans_candidature_cohorte_seul_le_stage_academique(self):
        from cohorte.models import Dossier
        Dossier.objects.filter(user=self.etu).delete()
        o = self.publish()
        self.as_(self.etu)
        r = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER}, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertIn("candidature à la Cohorte", r.data["detail"])

    def as_(self, u):
        self.client.force_authenticate(u)

    def publish(self, **kw):
        self.as_(self.ent)
        r = self.client.post("/api/jobs/offres/", {**OFFER, **kw, "publish": True}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        return r.data["offer"]

    def sync(self, u):
        self.as_(u)
        return self.client.get("/api/jobs/sync/").data

    def test_offre_publiee_visible_par_tous_et_annoncee(self):
        self.as_(self.ent)
        bad = self.client.post("/api/jobs/offres/", {"titre": "X", "publish": True}, format="json")
        self.assertEqual(bad.status_code, 400)
        self.assertIn("Pour publier", bad.data["detail"])
        draft = self.client.post("/api/jobs/offres/", {"titre": "Brouillon"}, format="json").data["offer"]
        o = self.publish()
        self.assertTrue(o["ref"].startswith("EMP-2027-"))
        titles = [x["titre"] for x in self.sync(self.etu)["offers"]]
        self.assertEqual(titles, ["Analyste financier junior"])  # le brouillon reste privé
        self.assertIn("Brouillon", [x["titre"] for x in self.sync(self.ent)["offers"]])
        self.assertNotIn("Brouillon", [x["titre"] for x in self.sync(self.ent2)["offers"]])
        self.assertTrue(Notification.objects.filter(user=self.etu, title__startswith="Nouvelle offre").exists())
        self.as_(self.ent2)
        self.assertEqual(self.client.post(f"/api/jobs/offres/{o['srv']}/", {"statut": "cloturee"}, format="json").status_code, 400)
        self.as_(self.ent)
        self.assertEqual(self.client.delete(f"/api/jobs/offres/{draft['srv']}/").status_code, 204)

    def test_parcours_complet_etudiant_coordination_entreprise(self):
        o = self.publish()
        self.as_(self.etu)
        r = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        app = r.data["app"]
        self.assertEqual(self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER}, format="json").status_code, 400)
        self.assertTrue(Message.objects.filter(recipients=self.coord, subject__startswith="Nouvelle candidature").exists())
        # L'entreprise ne voit rien avant la transmission
        self.assertEqual(self.sync(self.ent)["applications"], [])
        # Coordination : complément, puis l'étudiant complète, puis transmission
        self.as_(self.coord)
        url = f"/api/jobs/candidatures/{app['srv']}/"
        self.assertEqual(self.client.post(url, {"action": "review", "decision": "complement"}, format="json").status_code, 400)  # motif requis
        self.client.post(url, {"action": "review", "decision": "complement", "motif": "Joignez votre CV à jour."}, format="json")
        self.assertEqual(self.sync(self.etu)["count"], 1)
        self.as_(self.etu)
        self.client.post(url, {"action": "resubmit", "letter": LETTER + " CV ajouté."}, format="json")
        self.as_(self.coord)
        rv = self.client.post(url, {"action": "review", "decision": "validee", "checklist": {"profil": True, "cv": True}, "note": "Bon profil (interne)", "message": "Profil solide."}, format="json")
        self.assertEqual(rv.data["app"]["coord"]["status"], "validee")
        # L'entreprise reçoit le dossier, sans la note interne de la Coordination
        ent_view = self.sync(self.ent)["applications"]
        self.assertEqual(len(ent_view), 1)
        self.assertEqual(ent_view[0]["coord"]["note"], "")
        self.assertEqual(ent_view[0]["_student"]["email"], "etu@example.com")
        self.assertTrue(Message.objects.filter(recipients=self.ent, subject__startswith="Nouvelle candidature vérifiée").exists())
        self.assertEqual(self.sync(self.ent2)["applications"], [])
        # Entretien sans rendez-vous refusé, puis convocation
        self.as_(self.ent)
        self.assertEqual(self.client.post(url, {"action": "ent", "status": "entretien"}, format="json").status_code, 400)
        self.client.post(url, {"action": "ent", "note": "À rappeler"}, format="json")
        e = self.client.post(url, {"action": "ent", "status": "retenue", "interview": {"kind": "convocation", "summary": "12/01 · 09:00", "recap": "Lundi 12 janvier, 09:00 – 10:00\nGombe, Kinshasa"}}, format="json")
        self.assertEqual(e.data["app"]["ent"]["status"], "retenue")
        m = Message.objects.filter(recipients=self.etu, subject__startswith="Convocation").first()
        self.assertIn("Lundi 12 janvier", m.body)
        self.assertIsNone(m.sender)  # message automatique de STEP-Up
        self.assertTrue(Message.objects.filter(recipients=self.coord, subject__startswith="Candidat retenu").exists())
        st = self.sync(self.etu)["applications"][0]
        self.assertEqual(st["ent"]["note"], "")  # note interne de l'entreprise jamais montrée à l'étudiant
        self.assertGreaterEqual(len(st["history"]), 5)

    def test_une_seule_decision_et_note_gardee(self):
        o = self.publish()
        self.as_(self.etu)
        app = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER}, format="json").data["app"]
        url = f"/api/jobs/candidatures/{app['srv']}/"
        self.as_(self.coord)
        self.client.post(url, {"action": "note", "note": "Vu avec la banque", "checklist": {"cv": True}}, format="json")
        self.client.post(url, {"action": "note", "note": "Vu avec la banque"}, format="json")  # grille absente : gardée
        r = self.client.post(url, {"action": "review", "decision": "refusee", "motif": "Profil trop éloigné."}, format="json")
        self.assertEqual((r.data["app"]["coord"]["note"], r.data["app"]["coord"]["checklist"]["cv"]), ("Vu avec la banque", True))
        n = Message.objects.filter(recipients=self.etu).count()
        for d in ("refusee", "validee", "complement"):
            r = self.client.post(url, {"action": "review", "decision": d, "motif": "Encore."}, format="json")
            self.assertEqual((r.status_code, r.data["detail"]), (400, "Cette candidature a déjà été traitée."))
            self.assertEqual(self.client.post(f"/api/applications/{app['srv']}/review/", {"decision": d, "motif": "Encore."}, format="json").status_code, 409)
        self.assertEqual(Message.objects.filter(recipients=self.etu).count(), n)  # l'étudiant n'est prévenu qu'une fois

    def test_retrait_et_stage_academique(self):
        o = self.publish(contrat="STAGE_ACA")
        from stages import flow as SF
        from stages.models import StageCode
        code = SF.new_code("UNIKIN")
        StageCode.objects.create(code=code, student=self.etu, university="Université de Kinshasa", companies=[self.ent.id], letter={})
        self.as_(self.etu)
        self.assertEqual(self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER}, format="json").status_code, 400)  # code requis
        r = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER, "code": code}, format="json")
        self.assertEqual(r.data["app"]["stage_code_text"], code)
        w = self.client.post(f"/api/jobs/candidatures/{r.data['app']['srv']}/", {"action": "withdraw"}, format="json")
        self.assertTrue(w.data["app"]["withdrawn"])
        again = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER, "code": code}, format="json")
        self.assertEqual(again.status_code, 201)  # nouvelle candidature après un retrait
        self.assertEqual(Application.objects.count(), 1)
        self.assertEqual(StageCode.objects.get().current_uses, 1)

    def test_membre_d_equipe_entreprise_limite_a_ses_taches(self):
        self.publish()
        m = member(self.ent, "rec@ent.example", ["ent.offres.view", "ent.offres.edit"])
        self.as_(m)
        r = self.client.post("/api/jobs/offres/", {**OFFER, "titre": "Autre", "publish": True}, format="json")
        self.assertEqual(r.status_code, 403)  # publier : tâche non attribuée
        self.assertEqual(self.client.post("/api/jobs/offres/", {"titre": "Autre"}, format="json").status_code, 200)
        self.assertEqual(Offer.objects.filter(entreprise=self.ent).count(), 2)

    def test_recherche_par_nom_et_matricule_reserve_a_la_coordination(self):
        from messaging.models import Message
        m = Message.objects.create(sender=self.etu, subject="Question", body="Bonjour")
        coord = make("coord-msg@example.com", role=Role.COORDINATION)
        m.recipients.set([coord, self.etu2])
        self.as_(coord)
        p = {x["email"]: x for x in self.client.get("/api/messages/sync/").data["messages"][0]["people"]}
        self.assertEqual(p[self.etu.email]["matricule"], self.etu.matricule)
        self.assertIn(self.etu2.email, p)
        self.as_(self.etu2)  # un étudiant ne voit ni le matricule d'un autre, ni le nom des autres destinataires
        p = {x["email"]: x for x in self.client.get("/api/messages/sync/").data["messages"][0]["people"]}
        self.assertEqual(p[self.etu.email]["matricule"], "")
        self.assertNotIn(coord.email, p)

    def test_messagerie_partagee_corbeille_et_suppression(self):
        self.as_(self.etu)
        r = self.client.post("/api/messages/", {"to": ["etu2@example.com"], "subject": "Bonjour", "body": "Salut !"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(Notification.objects.filter(user=self.etu2, kind="message").exists())
        self.as_(self.etu2)
        box = self.client.get("/api/messages/sync/").data["messages"]
        self.assertEqual((box[0]["from"], box[0]["read"]), ("etu@example.com", []))
        mid = box[0]["srv"]
        self.client.post(f"/api/messages/{mid}/etat/", {"read": True, "trash": True}, format="json")
        box = self.client.get("/api/messages/sync/").data["messages"]
        self.assertEqual((box[0]["read"], box[0]["trash"]), (["etu2@example.com"], ["etu2@example.com"]))
        self.client.post(f"/api/messages/{mid}/etat/", {"delete": True}, format="json")
        self.assertEqual(self.client.get("/api/messages/sync/").data["messages"], [])
        self.as_(self.etu)  # toujours dans les envoyés de l'expéditeur
        self.assertEqual(len(self.client.get("/api/messages/sync/").data["messages"]), 1)
        self.as_(self.etu2)
        self.assertEqual(self.client.post(f"/api/messages/{mid}/etat/", {"read": True}, format="json").status_code, 404)  # supprimé de sa boîte
        self.as_(self.coord)
        self.assertEqual(self.client.post(f"/api/messages/{mid}/etat/", {"delete": True}, format="json").status_code, 404)  # pas sa boîte
