"""Tests des équipes : invitation, tâches attribuées et contrôle côté serveur."""
import re
from pathlib import Path
from unittest.mock import patch

from django.conf import settings
from django.core import mail
from django.test import override_settings
from rest_framework.test import APITestCase

from jobs.models import Application, Offer

from . import team
from .models import AuditLog, Role, Statut, TeamInvite, User
from .tests import NO_THROTTLE, Base, make

PW = "Motdepasse2026"


def member(owner, email, tasks, fonction="Fonction"):
    return User.objects.create_user(email=email, password=PW, role=owner.role, statut=Statut.ACTIF, first_name="Jean",
                                    last_name="Kasongo", team_of=owner, fonction=fonction, tasks=tasks)


class CatalogTests(Base):
    def test_catalog_matches_frontend(self):
        """Le catalogue serveur et celui de l'interface (team.js) doivent rester identiques."""
        js = (Path(settings.BASE_DIR).parent / "frontend" / "public" / "js" / "team.js").read_text(encoding="utf-8")
        front = set(re.findall(r'\[\s*"((?:ent|uni|coord|admin|etu)\.[a-z.]+)"', js)) | {"team.manage"}
        back = {t for tasks in list(team.CATALOG.values()) + list(team.USER_TASKS.values()) for t in tasks}
        self.assertEqual(front, back)

    def test_owner_has_all_tasks_member_only_his_own(self):
        owner = make("rh@ent.example", Role.ENTREPRISE)
        m = member(owner, "m@ent.example", ["ent.offres.view", "admin.users.delete"])
        self.assertTrue(team.can(owner, "ent.offres.delete"))
        self.assertEqual(team.tasks_of(m), ["ent.offres.view"])  # tâche hors rôle ignorée
        self.assertFalse(team.can(m, "admin.users.delete"))
        self.assertTrue(team.can(m, team.Any("ent.offres.view", "ent.offres.edit")))


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class InvitationTests(Base):
    def setUp(self):
        super().setUp()
        self.owner = make("rh@ent.example", Role.ENTREPRISE)
        self.owner.organisation = "Horizon Finance"
        self.owner.save()

    def invite(self, as_user, **kw):
        self.client.force_authenticate(as_user)
        d = {"email": "new@ent.example", "first_name": "Aline", "last_name": "Mbala", "fonction": "Assistante", "tasks": ["ent.offres.view"]}
        d.update(kw)
        return self.client.post("/api/auth/team/", d, format="json")

    def test_invite_accept_and_act_for_organisation(self):
        r = self.invite(self.owner, tasks=["ent.offres.view", "ent.cand.view"])
        self.assertEqual(r.status_code, 201, r.data)
        token = r.data["token"]
        self.client.force_authenticate(None)
        info = self.client.get(f"/api/auth/invitation/{token}/")
        self.assertEqual(info.status_code, 200)
        self.assertEqual(info.data["organisation"], "Horizon Finance")
        acc = self.client.post(f"/api/auth/invitation/{token}/", {"password": PW, "password_confirm": PW}, format="json")
        self.assertEqual(acc.status_code, 201, acc.data)
        self.assertIn("access", acc.data)
        m = User.objects.get(email="new@ent.example")
        self.assertEqual((m.role, m.team_of, m.tasks), (Role.ENTREPRISE, self.owner, ["ent.offres.view", "ent.cand.view"]))
        self.assertEqual(acc.data["user"]["team_owner_email"], "rh@ent.example")
        self.assertEqual(str(m), "Aline Mbala (Horizon Finance)")
        # Lien à usage unique
        self.assertEqual(self.client.post(f"/api/auth/invitation/{token}/", {"password": PW}, format="json").status_code, 404)

    def test_double_acceptation_un_seul_compte(self):
        """Deux envois en même temps : le second a lu l'invitation avant que le premier ne la prenne."""
        token = self.invite(self.owner).data["token"]
        self.client.force_authenticate(None)
        lue = TeamInvite.objects.select_related("owner").get(token=token)
        url, corps = f"/api/auth/invitation/{token}/", {"password": PW, "password_confirm": PW}
        self.assertEqual(self.client.post(url, corps, format="json").status_code, 201)
        with patch("accounts.team_views.InvitationView._find", return_value=(lue, None)):
            self.assertEqual(self.client.post(url, corps, format="json").status_code, 409)
        self.assertEqual(User.objects.filter(email="new@ent.example").count(), 1)

    def test_compte_deja_existant_laisse_l_invitation_en_attente(self):
        token = self.invite(self.owner).data["token"]
        make("new@ent.example", Role.ETUDIANT)
        self.client.force_authenticate(None)
        r = self.client.post(f"/api/auth/invitation/{token}/", {"password": PW, "password_confirm": PW}, format="json")
        self.assertEqual(r.status_code, 409)
        self.assertEqual(TeamInvite.objects.get(token=token).status, TeamInvite.Status.PENDING)

    def test_member_without_team_task_cannot_invite(self):
        m = member(self.owner, "m@ent.example", ["ent.offres.view"])
        self.assertEqual(self.invite(m).status_code, 403)

    def test_cannot_grant_task_one_does_not_have(self):
        m = member(self.owner, "m@ent.example", ["ent.offres.view", "team.manage"])
        r = self.invite(m, tasks=["ent.offres.view", "ent.offres.delete"])
        self.assertEqual(r.status_code, 400)
        self.assertIn("tasks", r.data)
        self.assertEqual(self.invite(m, tasks=["ent.offres.view"]).status_code, 201)

    def test_member_cannot_edit_member_with_broader_tasks(self):
        boss = member(self.owner, "boss@ent.example", ["ent.offres.view", "ent.offres.edit", "team.manage"])
        small = member(self.owner, "small@ent.example", ["ent.offres.view", "team.manage"])
        self.client.force_authenticate(small)
        self.assertEqual(self.client.patch(f"/api/auth/team/{boss.pk}/", {"tasks": ["ent.offres.view"]}, format="json").status_code, 403)
        self.client.force_authenticate(self.owner)
        r = self.client.patch(f"/api/auth/team/{small.pk}/", {"statut": "suspendu"}, format="json")
        self.assertEqual(r.status_code, 200)

    def test_tasks_not_editable_through_me_endpoint(self):
        m = member(self.owner, "m@ent.example", ["ent.offres.view"])
        self.client.force_authenticate(m)
        self.client.patch("/api/auth/me/", {"tasks": ["ent.offres.delete"], "team_of": None}, format="json")
        m.refresh_from_db()
        self.assertEqual((m.tasks, m.team_of_id), (["ent.offres.view"], self.owner.pk))

    def test_suspended_organisation_blocks_member(self):
        m = member(self.owner, "m@ent.example", ["ent.offres.view"])
        self.owner.statut = Statut.SUSPENDU
        self.owner.save()
        r = self.client.post("/api/auth/login/", {"email": m.email, "password": PW}, format="json")
        self.assertEqual(r.status_code, 403)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class EnforcementTests(Base):
    def setUp(self):
        super().setUp()
        self.ent = make("rh@ent.example", Role.ENTREPRISE)
        self.coord = make("coord@stepup.example", Role.COORDINATION)
        self.admin = make("admin@stepup.example", Role.SUPERADMIN)
        self.student = make("etu@example.com", Role.ETUDIANT)

    def test_offers_created_for_organisation_and_publish_is_separate(self):
        m = member(self.ent, "m@ent.example", ["ent.offres.view", "ent.offres.edit"])
        self.client.force_authenticate(m)
        data = {"titre": "Comptable", "contrat": "CDI", "description": "Tenue des comptes", "statut": "brouillon"}
        r = self.client.post("/api/offers/", data, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        offer = Offer.objects.get(pk=r.data["id"])
        self.assertEqual(offer.entreprise, self.ent)
        r = self.client.patch(f"/api/offers/{offer.pk}/", {"statut": "publiee"}, format="json")
        self.assertEqual(r.status_code, 403)
        self.assertEqual(self.client.delete(f"/api/offers/{offer.pk}/").status_code, 403)
        mine = self.client.get("/api/offers/?mine=1").data
        self.assertEqual([o["id"] for o in (mine["results"] if isinstance(mine, dict) else mine)], [offer.pk])
        self.client.force_authenticate(self.ent)
        self.assertEqual(self.client.patch(f"/api/offers/{offer.pk}/", {"statut": "publiee"}, format="json").status_code, 200)

    def test_application_decisions_follow_tasks(self):
        offer = Offer.objects.create(entreprise=self.ent, titre="Stage", contrat="CDI", description="x", statut="publiee")
        app = Application.objects.create(offer=offer, student=self.student, letter="Motivé")
        evaluator = member(self.coord, "ev@stepup.example", ["coord.cand.view", "coord.cand.validate"])
        self.client.force_authenticate(evaluator)
        r = self.client.post(f"/api/applications/{app.pk}/review/", {"decision": "refusee", "motif": "Incomplet"}, format="json")
        self.assertEqual(r.status_code, 403)
        r = self.client.post(f"/api/applications/{app.pk}/review/", {"decision": "validee"}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        recruiter = member(self.ent, "rec@ent.example", ["ent.cand.view", "ent.cand.interview"])
        self.client.force_authenticate(recruiter)
        self.assertEqual(self.client.post(f"/api/applications/{app.pk}/status/", {"status": "retenue"}, format="json").status_code, 403)
        self.assertEqual(self.client.post(f"/api/applications/{app.pk}/status/", {"status": "entretien"}, format="json").status_code, 200)
        self.assertTrue(AuditLog.objects.filter(actor=recruiter, action="Statut entreprise").exists())

    def test_admin_member_limited_to_tasks(self):
        auditor = member(self.admin, "audit@stepup.example", ["admin.journal.view", "admin.users.view"])
        self.client.force_authenticate(auditor)
        self.assertEqual(self.client.get("/api/auth/audit/").status_code, 200)
        self.assertEqual(self.client.get("/api/auth/admin/users/").status_code, 200)
        self.assertEqual(self.client.get("/api/auth/admin/security/").status_code, 403)
        r = self.client.patch(f"/api/auth/admin/users/{self.student.pk}/", {"statut": "suspendu"}, format="json")
        self.assertEqual(r.status_code, 403)
        self.assertEqual(self.client.delete(f"/api/auth/admin/users/{self.student.pk}/").status_code, 403)

    def test_invitations_listed_for_manager(self):
        self.client.force_authenticate(self.ent)
        self.client.post("/api/auth/team/", {"email": "x@ent.example", "first_name": "X", "last_name": "Y", "tasks": ["ent.cand.view"]}, format="json")
        r = self.client.get("/api/auth/team/")
        self.assertEqual([i["email"] for i in r.data["invites"]], ["x@ent.example"])
        inv = TeamInvite.objects.get()
        r = self.client.patch(f"/api/auth/team/invites/{inv.pk}/")
        self.assertEqual(r.status_code, 200)
        self.assertNotEqual(r.data["token"], inv.token)
        self.assertEqual(self.client.get(f"/api/auth/invitation/{inv.token}/").status_code, 404)  # l'ancien lien ne sert plus
        self.assertEqual(self.client.get(f"/api/auth/invitation/{r.data['token']}/").status_code, 200)
        self.assertEqual(self.client.delete(f"/api/auth/team/invites/{inv.pk}/").status_code, 204)
        self.assertEqual(self.client.patch(f"/api/auth/team/invites/{inv.pk}/").status_code, 404)

    @override_settings(EMAIL_ACTIF=True, SITE_URL="https://site.example")
    def test_invitation_sent_by_email(self):
        self.client.force_authenticate(self.ent)
        d = {"email": "x@ent.example", "first_name": "X", "last_name": "Y", "tasks": ["ent.cand.view"]}
        with patch("accounts.team_views.en_fond", lambda f, *a: f(*a)):
            r = self.client.post("/api/auth/team/", d, format="json")
            self.assertTrue(r.data["mailed"])
            self.assertEqual(mail.outbox[-1].to, ["x@ent.example"])
            self.assertIn(f"https://site.example/app.html#/invitation?t={r.data['token']}", mail.outbox[-1].body)
            with override_settings(EMAIL_ACTIF=False):
                self.assertFalse(self.client.post("/api/auth/team/", {**d, "email": "z@ent.example"}, format="json").data["mailed"])
