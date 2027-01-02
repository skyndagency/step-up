"""Suppression d'un compte étudiant : ce qui est effacé, ce qui reste sans le nom, ce qui reste avec."""
import json
import tempfile
from datetime import date, timedelta
from pathlib import Path
from unittest.mock import patch

from django.apps import apps
from django.core import mail, serializers
from django.core.files.base import ContentFile
from django.db.models import CASCADE
from django.test import override_settings
from django.utils import timezone

from auditoires.models import AcademicYear, Auditoire, Membership
from cohorte.flow import next_su_id
from cohorte.models import Cohort, Dossier, Piece
from cv.models import CV, CVPhoto
from elections.models import Candidate, Election, Post, Voter
from jobs.models import Application, Offer
from messaging.models import Message
from messaging.services import system_message
from notifications.models import Device, Notification
from paiements.models import Activity, Payment, Ticket
from points.models import Attente, Conversion, Mouvement, Profil, Seance
from stages.models import Internship, StageCode, blank_cotation

from .models import AuditLog, PhotoProfil, Role, Statut, User, UserSession
from .suppression import EFFACER, GARDER
from .tests import NO_THROTTLE, PW, Base, make

URL = "/api/auth/account/delete/"


@override_settings(REST_FRAMEWORK=NO_THROTTLE, EMAIL_ACTIF=True)
class SuppressionTests(Base):
    def setUp(self):
        super().setUp()
        p = patch("accounts.mot_de_passe.en_fond", lambda f, *a: f(*a))
        p.start()
        self.addCleanup(p.stop)
        dossier = tempfile.TemporaryDirectory()
        self.addCleanup(dossier.cleanup)
        o = override_settings(MEDIA_ROOT=dossier.name)
        o.enable()
        self.addCleanup(o.disable)
        self.media = Path(dossier.name)
        self.admin, self.ent = make("admin@example.com", Role.SUPERADMIN), make("ent@example.com", Role.ENTREPRISE)
        self.u = make("zoe.unique@example.com")
        User.objects.filter(pk=self.u.pk).update(first_name="Zoéline", last_name="Mbukaniwa", telephone="+243811234567", ville="Matadi", adresse="12 avenue Test", universite="UNIKIN")
        self.u.refresh_from_db()
        self.h = self.entrer("zoe.unique@example.com")

    def entrer(self, email):
        r = self.client.post("/api/auth/login/", {"email": email, "password": PW}, format="json")
        return {"HTTP_AUTHORIZATION": "Bearer " + r.data["access"]}

    def supprimer(self, h=None, **d):
        with self.captureOnCommitCallbacks(execute=True):
            return self.client.post(URL, d or {"password": PW}, format="json", **(h or self.h))

    def stage(self, statut, n):
        code = StageCode.objects.create(code=f"SA-{n}", student=self.u, university="UNIKIN", letter={"nom": "Zoéline Mbukaniwa"})
        j = timezone.localdate()
        return Internship.objects.create(student=self.u, entreprise=self.ent, code=code, intitule=n, debut=j, fin=j, cotation={**blank_cotation(), "status": statut})

    def election(self, ouvert):
        n, j = timezone.now(), timedelta(days=1)
        e = Election.objects.create(title="Vote", cand_start=n - 4 * j, cand_end=n - 3 * j, vote_start=n - 2 * j, vote_end=n + j if ouvert else n - j)
        return e, Candidate.objects.create(post=Post.objects.create(election=e, title="Délégué"), user=self.u, status="approved", slogan="Moi", programme="Zoéline Mbukaniwa")

    def remplir(self):
        u = self.u
        a = Activity.objects.create(title="Atelier", price=5, currency="USD")
        self.pay = Payment.objects.create(activity=a, user=u, amount=5, currency="USD", method="mobile_money", phone="0811234567", status="confirmed")
        Ticket.objects.create(activity=a, user=u, payment=self.pay)
        self.e, self.cand = self.election(False)
        Voter.objects.create(election=self.e, user=u, via="gratuit", token_hash="x", token_reveal="secret", has_voted=True)
        Mouvement.objects.create(membre=u, type="AJUSTEMENT", points=7, motif="Essai")
        CV.objects.create(user=u, slug="zoe", data={"nom": "Zoéline"})
        CVPhoto.objects.create(user=u, file=ContentFile(b"x", "p.jpg"))
        PhotoProfil.objects.create(user=u, fichier=ContentFile(b"x", "p.jpg"))
        d = Dossier.objects.create(user=u, cohort=Cohort.objects.create(number=9, year="2026-2027"), form={"tel": "+243811234567"})
        Piece.objects.create(dossier=d, kind="identite", file=ContentFile(b"x", "id.jpg"), name="id.jpg", mime="image/jpeg", size=1)
        o = Offer.objects.create(entreprise=self.ent, titre="Offre", contrat="CDI", description="x")
        Application.objects.create(offer=o, student=u, letter="Zoéline Mbukaniwa")
        Device.objects.create(user=u, token="t")
        Notification.objects.create(user=self.ent, actor=u, title="Zoéline Mbukaniwa a postulé")
        m = Message.objects.create(sender=u, subject="Bonjour", body="…")
        m.recipients.add(self.ent)
        Message.objects.create(subject="Automatique", body="Bonjour Zoéline").recipients.add(u)
        self.aud = Auditoire.objects.create(year=AcademicYear.objects.create(label="2030-2031"), key="k", university="UNIKIN", filiere="Droit", promotion="L1", chef=u)
        Membership.objects.create(auditoire=self.aud, student=u, role="chef")
        # Le nom chez les autres : message automatique, notification sans auteur, journal, parrain, échange d'argent.
        User.objects.filter(pk=u.pk).update(matricule="ETU-26-7654321-Q", su_id="SU-C1-027-0042")
        u.refresh_from_db()
        system_message([self.ent], "Admission · Zoéline Mbukaniwa", "Zoéline Mbukaniwa (ETU-26-7654321-Q) est admise.")
        AuditLog.objects.create(actor=u, action="Inscription validée", target="Zoéline Mbukaniwa", detail="matricule ETU-26-7654321-Q", ip="10.0.0.1")
        AuditLog.objects.create(action="CV", target="/cv/zoe", detail="SU-C1-027-0042 · zoe.unique@example.com")
        AuditLog.objects.create(action="Autre", target="azoe.unique@example.com")
        Profil.objects.create(user=u, code="ZOE123", mm_numero="0811234567", mm_operateur="M-Pesa")
        Attente.objects.create(membre=self.admin, type="RECOMMANDATION", points=1, motif="Invitation : Zoéline M. est un membre actif")
        s = Seance.objects.create(titre="Échange", taux=800)
        Conversion.objects.create(reference="C1", seance=s, membre=u, points=1, taux=1, montant=1, mode="EN_LIGNE", statut="PAYEE", numero_mm="0811234567")
        self.cote, self.brouillon = self.stage("transmitted_locked", "coté"), self.stage("brouillon", "en cours")

    def test_regle_complete(self):
        self.remplir()
        self.assertEqual(len([f for f in self.media.rglob("*") if f.is_file()]), 3)
        r = self.supprimer()
        self.assertEqual((r.status_code, r.data["deleted"]), (200, True), r.data)
        # Effacé.
        self.assertFalse([f for f in self.media.rglob("*") if f.is_file()])
        for m in (PhotoProfil, CV, CVPhoto, Dossier, Piece, Application, Device, Membership):
            self.assertFalse(m.objects.exists(), m)
        self.assertFalse(Internship.objects.filter(pk=self.brouillon.pk).exists())
        self.assertFalse(UserSession.objects.filter(user=self.u).exists())
        self.assertEqual(Message.objects.get(sender=None).subject, "Admission · Compte supprimé")  # le sien est effacé, celui de l'entreprise reste sans le nom
        # Gardé sans le nom.
        self.u.refresh_from_db()
        self.assertEqual((str(self.u), self.u.role, self.u.statut, self.u.matricule), ("Compte supprimé", "", Statut.SUPPRIME, None))
        self.assertEqual((Payment.objects.get().amount, Payment.objects.get().phone, Ticket.objects.get().user), (5, "", self.u))
        self.assertEqual((Voter.objects.get().has_voted, Voter.objects.get().token_reveal), (True, ""))
        self.assertEqual((Mouvement.objects.get().points, Mouvement.objects.get().membre), (7, self.u))
        self.assertEqual(Message.objects.get(sender=self.u).recipients.get(), self.ent)
        self.assertEqual(Candidate.objects.get().programme, "")
        # Gardé avec le nom, sans lien avec la ligne vidée.
        s = Internship.objects.get()
        self.assertEqual((s.pk, s.student.get_full_name(), s.student.universite, s.code.student), (self.cote.pk, "Zoéline Mbukaniwa", "UNIKIN", s.student))
        self.assertNotEqual(s.student_id, self.u.pk)
        self.assertFalse(s.student.has_usable_password())
        # Plus aucune trace ailleurs dans toute la base.
        exclus = {s.student_id}
        for m in apps.get_models():
            for ligne in m._default_manager.all():
                if (m is User and ligne.pk in exclus) or m is StageCode:
                    continue
                texte = json.dumps(json.loads(serializers.serialize("json", [ligne])), ensure_ascii=False).lower()
                texte = texte.replace("azoe.unique@example.com", "")  # adresse de quelqu'un d'autre
                for mot in ("mbukaniwa", "zoéline", "zoe.unique", "7654321", "027-0042", "/cv/zoe", "811234567", "matadi", "avenue test"):
                    self.assertNotIn(mot, texte, m)
        self.assertTrue(AuditLog.objects.filter(target="azoe.unique@example.com").exists())
        self.assertFalse(AuditLog.objects.filter(actor=self.u).exists())
        self.assertEqual((s.student.date_joined.month, s.student.date_joined.day, s.code.uses), (1, 1, []))
        self.assertEqual(next_su_id(), "SU-C1-027-0043")  # jamais redonné
        self.aud.refresh_from_db()
        self.assertIsNone(self.aud.chef)
        self.assertTrue(Notification.objects.filter(user=self.admin, title="Auditoire sans chef de promotion").exists())
        # Plus d'accès, et l'adresse redevient libre.
        self.assertEqual(self.client.get("/api/auth/me/", **self.h).status_code, 401)
        self.assertEqual(self.client.post("/api/auth/refresh/").status_code, 401)
        self.assertEqual(self.client.post("/api/auth/login/", {"email": "zoe.unique@example.com", "password": PW}, format="json").status_code, 401)
        self.assertEqual(mail.outbox[-1].to, ["zoe.unique@example.com"])
        make("zoe.unique@example.com")

    def test_toutes_les_donnees_liees_a_un_compte_sont_classees(self):
        """Une nouvelle table liée à un compte doit être ajoutée à EFFACER ou GARDER."""
        autres = {  # comptes d'organisation ou d'équipe, jamais un étudiant ; ou nettoyées à part dans supprimer()
            "admin.LogEntry.user", "accounts.User.team_of", "accounts.TeamInvite.owner", "jobs.Offer.entreprise", "jobs.Appointment.entreprise", "points.PointFocal.compte", "universites.Coordination.compte", "universites.InvitationCoordination.par",
            "stages.Availability.entreprise", "stages.StageRequest.company1", "stages.StageRequest.company2", "stages.Internship.entreprise", "stages.Batch.entreprise",
            "stages.Thread.entreprise", "stages.ThreadMessage.sender", "stages.ThreadRead.user"}
        liees = {f"{r.related_model._meta.label}.{r.field.name}" for r in User._meta.get_fields(include_hidden=True)
                 if r.auto_created and not r.concrete and getattr(r, "on_delete", None) is CASCADE and not r.related_model._meta.auto_created}
        self.assertEqual(liees - set(EFFACER) - set(GARDER) - autres, set())
        self.assertFalse(set(EFFACER) & set(GARDER))

    def test_mot_de_passe_exige(self):
        for d in ({"password": "Mauvais2026"}, {"password": ""}, {"password": ["x"]}, {"confirm": "zoe.unique@example.com"}):
            self.assertEqual(self.supprimer(**d).status_code, 400)
        self.assertEqual(self.client.post(URL, {"password": PW}, format="json").status_code, 401)
        self.u.refresh_from_db()
        self.assertEqual(self.u.statut, Statut.ACTIF)

    def test_compte_google_confirme_son_adresse(self):
        self.u.set_unusable_password()
        self.u.save()
        self.assertEqual(self.supprimer(confirm="autre@example.com").status_code, 400)
        self.assertEqual(self.supprimer(confirm=" Zoe.Unique@example.com ").status_code, 200)

    def test_candidat_pendant_le_vote_attend_la_fin(self):
        self.election(True)
        r = self.supprimer()
        self.assertEqual(r.status_code, 409)
        self.u.refresh_from_db()
        self.assertEqual((self.u.statut, self.u.first_name), (Statut.ACTIF, "Zoéline"))
        self.assertEqual(self.client.get("/api/auth/me/", **self.h).status_code, 200)

    def test_echange_de_points_non_paye(self):
        c = Conversion.objects.create(reference="C2", seance=Seance.objects.create(titre="Échange", taux=800), membre=self.u, points=1, taux=1, montant=1, mode="EN_LIGNE")
        self.assertEqual(self.supprimer().status_code, 409)
        Conversion.objects.filter(pk=c.pk).update(statut="ANNULEE")
        self.assertEqual(self.supprimer().status_code, 200)

    def test_une_organisation_fait_une_demande(self):
        h = self.entrer("ent@example.com")
        for _ in range(2):
            r = self.supprimer(h)
            self.assertEqual((r.status_code, r.data["deleted"]), (202, False))
        self.assertEqual(Notification.objects.filter(user=self.admin, title="Demande de suppression de compte").count(), 1)
        self.ent.refresh_from_db()
        self.assertEqual(self.ent.statut, Statut.ACTIF)

    def test_suppression_par_l_administrateur_garde_les_comptes_justes(self):
        self.remplir()
        self.assertEqual(self.client.delete(f"/api/auth/admin/users/{self.u.pk}/", **self.entrer("admin@example.com")).status_code, 204)
        self.assertEqual(Payment.objects.get().amount, 5)
        self.assertFalse(AuditLog.objects.filter(target__icontains="zoe").exclude(target="azoe.unique@example.com").exists())
