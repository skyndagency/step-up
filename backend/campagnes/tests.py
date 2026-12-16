from datetime import timedelta

from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, PW, Base, make
from .models import Campaign, CampaignSignup


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class CampaignTests(Base):
    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.etu = make("etu@example.com")

    def auth(self, u):
        r = self.client.post("/api/auth/login/", {"email": u.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])

    def create(self, **kw):
        self.auth(self.admin)
        r = self.client.post("/api/campagnes/admin/", {"name": "Rentrée UNIKIN", **kw}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.client.credentials()
        return r.data

    def test_seul_l_administrateur_gere_les_campagnes(self):
        self.auth(self.coord)
        self.assertEqual(self.client.get("/api/campagnes/admin/").status_code, 403)
        self.assertEqual(self.client.post("/api/campagnes/admin/", {"name": "X"}, format="json").status_code, 403)
        self.client.credentials()
        self.assertEqual(self.client.get("/api/campagnes/admin/").status_code, 401)

    def test_creation_code_et_page_publique_sans_donnees_personnelles(self):
        c = self.create(description="Stand du hall")
        self.assertEqual(len(c["code"]), 8)
        self.assertEqual(c["state"], "open")
        r = self.client.get(f"/api/campagnes/c/{c['code'].lower()}/")  # sans compte, code insensible à la casse
        self.assertEqual(r.status_code, 200)
        self.assertTrue(r.data["open"])
        self.assertEqual(set(r.data), {"name", "description", "code", "open", "state", "message", "ends_at"})
        self.assertEqual(self.client.get("/api/campagnes/c/INCONNU1/").status_code, 404)

    def test_inscription_par_campagne_puis_rattachement(self):
        c = self.create()
        r = self.client.post("/api/auth/register/", {"email": "new@example.com", "first_name": "Grâce", "last_name": "M", "role": "etudiant",
                                                     "password": PW, "password_confirm": PW}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])
        j = self.client.post(f"/api/campagnes/c/{c['code']}/join/", {"university": "Université de Kinshasa", "niveau": "bac3",
                                                                    "filiere": "Droit", "birth_date": "2004-05-17", "new_account": True}, format="json")
        self.assertEqual(j.status_code, 201, j.data)
        self.assertTrue(j.data["new_account"])
        s = CampaignSignup.objects.get()
        self.assertEqual((s.university, s.user.universite, s.user.filiere), ("Université de Kinshasa", "Université de Kinshasa", "Droit"))
        self.assertEqual(str(s.birth_date), "2004-05-17")
        again = self.client.post(f"/api/campagnes/c/{c['code']}/join/", {}, format="json")
        self.assertTrue(again.data["already"])
        self.assertEqual(CampaignSignup.objects.count(), 1)
        self.auth(self.admin)
        d = self.client.get(f"/api/campagnes/admin/{c['id']}/").data
        self.assertEqual((d["signups"], d["new_accounts"], d["by_university"][0]["n"]), (1, 1, 1))

    def test_compte_existant_n_est_pas_compte_comme_nouveau(self):
        c = self.create()
        self.etu.date_joined = timezone.now() - timedelta(days=3)
        self.etu.save()
        self.auth(self.etu)
        j = self.client.post(f"/api/campagnes/c/{c['code']}/join/", {"new_account": True}, format="json")
        self.assertEqual(j.status_code, 201)
        self.assertFalse(j.data["new_account"])

    def test_campagne_fermee_pause_complete(self):
        c = self.create(max_signups=1)
        self.auth(self.etu)
        self.assertEqual(self.client.post(f"/api/campagnes/c/{c['code']}/join/", {}, format="json").status_code, 201)
        other = make("o@example.com")
        self.auth(other)
        r = self.client.post(f"/api/campagnes/c/{c['code']}/join/", {}, format="json")
        self.assertEqual(r.status_code, 409)
        self.auth(self.admin)
        self.client.patch(f"/api/campagnes/admin/{c['id']}/", {"active": False, "max_signups": ""}, format="json")
        self.assertEqual(self.client.get(f"/api/campagnes/c/{c['code']}/").data["state"], "paused")
        past = self.create(ends_at=(timezone.now() - timedelta(hours=1)).isoformat())
        self.assertEqual(past["state"], "ended")

    def test_les_comptes_non_etudiants_ne_rejoignent_pas(self):
        c = self.create()
        self.auth(self.coord)
        self.assertEqual(self.client.post(f"/api/campagnes/c/{c['code']}/join/", {}, format="json").status_code, 403)

    def test_dates_incoherentes_refusees(self):
        self.auth(self.admin)
        now = timezone.now()
        r = self.client.post("/api/campagnes/admin/", {"name": "X", "starts_at": now.isoformat(), "ends_at": (now - timedelta(days=1)).isoformat()}, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertEqual(self.client.post("/api/campagnes/admin/", {"name": " "}, format="json").status_code, 400)

    def test_suppression_garde_les_comptes(self):
        c = self.create()
        self.auth(self.etu)
        self.client.post(f"/api/campagnes/c/{c['code']}/join/", {}, format="json")
        self.auth(self.admin)
        self.assertEqual(self.client.delete(f"/api/campagnes/admin/{c['id']}/").status_code, 204)
        self.assertFalse(Campaign.objects.exists())
        self.etu.refresh_from_db()
        self.assertTrue(self.etu.is_active)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class MemberMatchTests(Base):
    """Membre déjà inscrit qui remplit le formulaire de campagne : reconnu, puis connecté avec SON mot de passe."""

    def setUp(self):
        super().setUp()
        self.c = Campaign.objects.create(name="Rentrée")
        self.m = make("grace@example.com")
        self.m.first_name, self.m.last_name, self.m.telephone, self.m.universite = "Grâce", "Mbuyi", "+243 820 111 222", "Université de Kinshasa"
        self.m.save()

    def match(self, **d):
        return self.client.post(f"/api/campagnes/c/{self.c.code}/match/", d, format="json")

    def test_reconnu_par_email_telephone_ou_nom_et_universite(self):
        r = self.match(email="GRACE@example.com")
        self.assertTrue(r.data["match"])
        self.assertEqual((r.data["by"], r.data["first_name"], r.data["email_hint"]), ("email", "Grâce", "g•••@e•••.com"))
        self.assertNotIn("grace@example.com", str(r.data))  # e-mail jamais révélé
        self.assertEqual(self.match(email="autre@example.com", tel="0820111222").data["by"], "phone")
        self.assertEqual(self.match(prenom="grace", nom="MBUYI", university="universite de kinshasa").data["by"], "name")

    def test_nom_seul_ne_suffit_pas(self):
        self.assertFalse(self.match(prenom="Grâce", nom="Mbuyi", university="ISC Gombe").data["match"])
        self.assertFalse(self.match(prenom="Grâce").data["match"])

    def test_nom_et_date_de_naissance_d_une_campagne_precedente(self):
        CampaignSignup.objects.create(campaign=self.c, user=self.m, birth_date="2002-03-14")
        self.assertEqual(self.match(prenom="Grace", nom="Mbuyi", birth_date="2002-03-14").data["by"], "name")
        self.assertFalse(self.match(prenom="Grace", nom="Mbuyi", birth_date="2001-01-01").data["match"])

    def test_oui_c_est_moi_exige_le_mot_de_passe_du_compte(self):
        ref = self.match(email="grace@example.com").data["ref"]
        url = f"/api/campagnes/c/{self.c.code}/claim/"
        bad = self.client.post(url, {"ref": ref, "password": "Mauvais2026"}, format="json")
        self.assertEqual(bad.status_code, 401)
        self.assertNotIn("email", bad.data)
        ok = self.client.post(url, {"ref": ref, "password": PW}, format="json")
        self.assertEqual((ok.status_code, ok.data["email"]), (200, "grace@example.com"))
        login = self.client.post("/api/auth/login/", {"email": ok.data["email"], "password": PW}, format="json")
        self.assertEqual(login.status_code, 200)

    def test_verrouillage_apres_echecs_et_reference_falsifiee(self):
        ref = self.match(email="grace@example.com").data["ref"]
        url = f"/api/campagnes/c/{self.c.code}/claim/"
        for _ in range(5):
            self.client.post(url, {"ref": ref, "password": "Mauvais2026"}, format="json")
        self.assertEqual(self.client.post(url, {"ref": ref, "password": PW}, format="json").status_code, 429)
        self.assertEqual(self.client.post(url, {"ref": ref + "x", "password": PW}, format="json").status_code, 400)
        other = Campaign.objects.create(name="Autre")
        self.assertEqual(self.client.post(f"/api/campagnes/c/{other.code}/claim/", {"ref": ref, "password": PW}, format="json").status_code, 401)
