"""Tâches retirées par le super administrateur et création directe de comptes."""
from django.test import override_settings

from .models import Role, Statut, User
from .tests import NO_THROTTLE, PW, Base, make
from . import team


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class DisabledTaskTests(Base):
    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.etu = make("etu@example.com")
        self.other = make("autre@example.com")

    def auth(self, u):
        r = self.client.post("/api/auth/login/", {"email": u.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])

    def test_retrait_bloque_l_action_et_reactivation(self):
        self.auth(self.admin)
        r = self.client.patch(f"/api/auth/admin/users/{self.etu.id}/", {"disabled_tasks": ["etu.msg.send"]}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(r.data["disabled_tasks"], ["etu.msg.send"])
        self.auth(self.etu)
        me = self.client.get("/api/auth/me/").data
        self.assertEqual(me["disabled_tasks"], ["etu.msg.send"])
        sent = self.client.post("/api/messages/", {"to": self.other.email, "subject": "Bonjour", "body": "Test"}, format="json")
        self.assertEqual(sent.status_code, 403)
        self.assertIn("suspendue par l'administration", str(sent.data))
        self.auth(self.admin)
        self.client.patch(f"/api/auth/admin/users/{self.etu.id}/", {"disabled_tasks": []}, format="json")
        self.auth(self.etu)
        self.assertNotEqual(self.client.post("/api/messages/", {"to": self.other.email, "subject": "Bonjour", "body": "Test"}, format="json").status_code, 403)

    def test_tache_hors_role_refusee_et_l_utilisateur_ne_peut_pas_se_les_rendre(self):
        self.auth(self.admin)
        r = self.client.patch(f"/api/auth/admin/users/{self.etu.id}/", {"disabled_tasks": ["ent.offres.edit"]}, format="json")
        self.assertEqual(r.status_code, 400)
        self.etu.disabled_tasks = ["etu.msg.send"]
        self.etu.save()
        self.auth(self.etu)
        self.client.patch("/api/auth/me/", {"disabled_tasks": []}, format="json")
        self.etu.refresh_from_db()
        self.assertEqual(self.etu.disabled_tasks, ["etu.msg.send"])

    def test_changement_de_role_remet_les_taches(self):
        self.etu.disabled_tasks = ["etu.msg.send"]
        self.etu.save()
        self.auth(self.admin)
        r = self.client.patch(f"/api/auth/admin/users/{self.etu.id}/", {"role": "entreprise"}, format="json")
        self.assertEqual((r.data["role"], r.data["disabled_tasks"]), ("entreprise", []))

    def test_catalogue_etudiant_et_compte_principal(self):
        self.assertIn("etu.offres.apply", team.role_tasks("etudiant"))
        self.etu.disabled_tasks = ["etu.offres.apply"]
        self.assertFalse(team.can(self.etu, "etu.offres.apply"))
        self.assertTrue(team.can(self.etu, "etu.msg.send"))
        self.assertTrue(team.can(self.etu, team.Any("etu.offres.apply", "etu.msg.send")))
        self.assertNotIn("etu.offres.apply", team.tasks_of(self.etu))


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class AdminCreateTests(Base):
    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        r = self.client.post("/api/auth/login/", {"email": self.admin.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])

    def test_creation_entreprise_et_departement_de_stage(self):
        r = self.client.post("/api/auth/admin/users/", {"email": "RH@Lumen.example", "first_name": "Service", "last_name": "RH", "role": "entreprise",
                                                         "organisation": "Lumen Télécom", "adresse": "12 av. du Commerce, Gombe"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        temp = r.data["temporary_password"]
        u = User.objects.get(email="rh@lumen.example")
        self.assertEqual((u.role, u.statut, u.organisation), ("entreprise", Statut.ACTIF, "Lumen Télécom"))
        self.client.credentials()
        self.assertEqual(self.client.post("/api/auth/login/", {"email": "rh@lumen.example", "password": temp}, format="json").status_code, 200)

    def test_departement_de_stage_exige_l_etablissement_et_email_unique(self):
        self.assertEqual(self.client.post("/api/auth/admin/users/", {"email": "stages@unikin.example", "first_name": "A", "last_name": "B", "role": "universite"}, format="json").status_code, 400)
        ok = self.client.post("/api/auth/admin/users/", {"email": "stages@unikin.example", "first_name": "A", "last_name": "B", "role": "universite", "organisation": "Université de Kinshasa"}, format="json")
        self.assertEqual((ok.status_code, ok.data["universite"]), (201, "Université de Kinshasa"))
        again = self.client.post("/api/auth/admin/users/", {"email": "stages@unikin.example", "first_name": "A", "last_name": "B", "role": "universite", "organisation": "X"}, format="json")
        self.assertEqual(again.status_code, 409)

    def test_reserve_au_super_administrateur(self):
        coord = make("coord@example.com", role=Role.COORDINATION)
        r = self.client.post("/api/auth/login/", {"email": coord.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])
        self.assertEqual(self.client.post("/api/auth/admin/users/", {"email": "x@example.com", "role": "entreprise"}, format="json").status_code, 403)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class RememberTests(Base):
    """« Rester connecté » : session de 30 jours, conservée à chaque renouvellement ; sinon 1 jour."""

    def test_duree_du_cookie(self):
        u = make("etu@example.com")
        short = self.client.post("/api/auth/login/", {"email": u.email, "password": PW}, format="json")
        self.assertEqual(short.cookies["su_refresh"]["max-age"], 86400)
        long = self.client.post("/api/auth/login/", {"email": u.email, "password": PW, "remember": True}, format="json")
        self.assertEqual(long.cookies["su_refresh"]["max-age"], 30 * 86400)
        again = self.client.post("/api/auth/refresh/")
        self.assertEqual(again.status_code, 200)
        self.assertEqual(again.cookies["su_refresh"]["max-age"], 30 * 86400)
