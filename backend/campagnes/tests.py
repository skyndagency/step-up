from datetime import timedelta

from django.test import override_settings
from django.utils import timezone

from accounts.models import Role, User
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
        self.assertEqual(set(r.data), {"name", "description", "code", "open", "audience", "state", "message", "ends_at"})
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


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class OrgCampaignTests(Base):
    """Campagnes « Entreprises » et « Administrations » : nouvelle organisation ou rattachement à son équipe."""

    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.c = Campaign.objects.create(name="Salon des entreprises", audience="entreprise")

    def signup(self, **kw):
        d = {"organisation": "Lumen Télécom", "prenom": "Paul", "nom": "Ilunga", "fonction": "Maître de stage", "email": "paul@lumen.example",
             "tel": "+243 810 000 111", "password": "Lumen2027stage", "adresse": "12 av. du Commerce"}
        d.update(kw)
        return self.client.post(f"/api/campagnes/c/{self.c.code}/org-signup/", d, format="json")

    def test_nouvelle_entreprise_compte_principal_actif_puis_rattachement(self):
        r = self.signup()
        self.assertEqual((r.status_code, r.data["pending"]), (201, False))
        u = User.objects.get(email="paul@lumen.example")
        self.assertEqual((u.role, u.statut, u.organisation, u.team_of_id), ("entreprise", "actif", "Lumen Télécom", None))
        login = self.client.post("/api/auth/login/", {"email": u.email, "password": "Lumen2027stage"}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + login.data["access"])
        j = self.client.post(f"/api/campagnes/c/{self.c.code}/join/", {"new_account": True}, format="json")
        self.assertEqual(j.status_code, 201, j.data)

    def test_entreprise_existante_membre_d_equipe_en_attente(self):
        self.signup()
        r = self.signup(prenom="Marie", nom="Kabila", email="marie@lumen.example", organisation="lumen telecom ", fonction="Contact des stages")
        self.assertEqual((r.status_code, r.data["pending"]), (201, True))
        m = User.objects.get(email="marie@lumen.example")
        owner = User.objects.get(email="paul@lumen.example")
        self.assertEqual((m.team_of_id, m.statut, m.role), (owner.id, "en_attente", "entreprise"))
        self.assertIn("ent.aca.decide", m.tasks)
        from notifications.models import Notification
        self.assertTrue(Notification.objects.filter(user=owner, title__contains="Marie").exists())
        self.assertTrue(Notification.objects.filter(user=self.admin).exists())

    def test_suggestions_noms_seulement_et_reserve_aux_campagnes_organisation(self):
        self.signup()
        r = self.client.get(f"/api/campagnes/c/{self.c.code}/orgs/?q=lum")
        self.assertEqual(r.data["results"], ["Lumen Télécom"])
        etu = Campaign.objects.create(name="Étudiants")
        self.assertEqual(self.client.get(f"/api/campagnes/c/{etu.code}/orgs/?q=lum").status_code, 404)
        self.assertEqual(self.client.post(f"/api/campagnes/c/{etu.code}/org-signup/", {}, format="json").status_code, 404)

    def test_departement_de_stage_et_mot_de_passe_faible_refuse(self):
        dep = Campaign.objects.create(name="Universités", audience="universite")
        bad = self.client.post(f"/api/campagnes/c/{dep.code}/org-signup/", {"organisation": "Université de Kinshasa", "prenom": "A", "nom": "B",
                                                                             "email": "stages@unikin.example", "password": "123"}, format="json")
        self.assertEqual(bad.status_code, 400)
        ok = self.client.post(f"/api/campagnes/c/{dep.code}/org-signup/", {"organisation": "Université de Kinshasa", "prenom": "Aline", "nom": "Mwamba",
                                                                            "email": "stages@unikin.example", "password": "Unikin2027stage"}, format="json")
        self.assertEqual(ok.status_code, 201, ok.data)
        u = User.objects.get(email="stages@unikin.example")
        self.assertEqual((u.role, u.universite), ("universite", "Université de Kinshasa"))
        self.assertEqual((u.statut, ok.data["pending"]), ("en_attente", True))  # l'espace privé s'ouvre avec l'accord de STEP-Up
        from notifications.models import Notification
        self.assertTrue(Notification.objects.filter(user=self.admin, title__contains="Université de Kinshasa").exists())

    def test_un_etudiant_ne_rejoint_pas_une_campagne_entreprise(self):
        etu = make("etu@example.com")
        r = self.client.post("/api/auth/login/", {"email": etu.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])
        self.assertEqual(self.client.post(f"/api/campagnes/c/{self.c.code}/join/", {}, format="json").status_code, 403)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class ActivationTests(Base):
    """Étudiant : « Demander l'activation » du Département des stages ou de l'e-Valve ; la Coordination traite."""

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.a = make("a@example.com")
        self.b = make("b@example.com")
        for u in (self.a, self.b):
            u.universite, u.filiere, u.promotion = "Université de Kinshasa", "Droit", "l2"
            u.save()

    def auth(self, u):
        r = self.client.post("/api/auth/login/", {"email": u.email, "password": PW}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])

    def test_demandes_regroupees_puis_traitees_avec_notification(self):
        from notifications.models import Notification
        self.auth(self.a)
        r = self.client.post("/api/campagnes/activation/", {"kind": "stage"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(self.client.post("/api/campagnes/activation/", {"kind": "stage"}, format="json").data["already"])
        self.auth(self.b)
        self.client.post("/api/campagnes/activation/", {"kind": "stage"}, format="json")
        self.assertEqual(Notification.objects.filter(user=self.coord, link="#/coord/activations").count(), 2)  # chaque message arrive
        self.assertIn("je vous informe que je suis", Notification.objects.filter(user=self.coord, link="#/coord/activations").first().body)
        self.auth(self.coord)
        g = self.client.get("/api/campagnes/activation/admin/").data["open"]
        self.assertEqual((len(g), g[0]["count"], g[0]["label"]), (1, 2, "Université de Kinshasa"))
        done = self.client.post("/api/campagnes/activation/admin/", {"kind": "stage", "key": g[0]["key"], "note": "Compte du département créé."}, format="json")
        self.assertEqual(done.data["done"], 2)
        self.assertTrue(Notification.objects.filter(user=self.a, body="Compte du département créé.").exists())
        after = self.client.get("/api/campagnes/activation/admin/").data
        self.assertEqual(after["open"], [])
        self.assertEqual({(s["email"], s["matricule"]) for s in after["history"][0]["students"]},  # recherche par étudiant dans l'historique
                         {(u.email, u.matricule) for u in (self.a, self.b)})

    def test_e_valve_existante_et_profil_incomplet(self):
        from auditoires.models import AcademicYear, Auditoire, promotion_key
        self.auth(self.a)
        r = self.client.post("/api/campagnes/activation/", {"kind": "auditoire"}, format="json")
        self.assertEqual(r.status_code, 201)
        self.assertIn("L2", r.data["label"])
        Auditoire.objects.create(year=AcademicYear.current(), key=promotion_key("Université de Kinshasa", "Droit", "l2", ""),
                                 university="Université de Kinshasa", filiere="Droit", promotion="l2", chef=make("cp@example.com"))
        self.auth(self.b)
        self.assertEqual(self.client.post("/api/campagnes/activation/", {"kind": "auditoire"}, format="json").status_code, 409)
        c = make("c@example.com")
        self.auth(c)
        self.assertEqual(self.client.post("/api/campagnes/activation/", {"kind": "stage"}, format="json").status_code, 400)

    def test_reserve_aux_etudiants_et_a_la_coordination(self):
        self.auth(self.coord)
        self.assertEqual(self.client.post("/api/campagnes/activation/", {"kind": "stage"}, format="json").status_code, 403)
        self.auth(self.a)
        self.assertEqual(self.client.get("/api/campagnes/activation/admin/").status_code, 403)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class ActivationMessageTests(Base):
    auth = ActivationTests.auth

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.a = make("a@example.com")
        self.a.universite, self.a.filiere, self.a.promotion = "Université de Kinshasa", "Droit", "l2"
        self.a.save()

    def test_apercu_du_message_et_trois_motifs(self):
        from notifications.models import Notification
        from .models import ActivationRequest
        admin = make("admin@example.com", role=Role.SUPERADMIN)
        self.auth(self.a)
        p = self.client.post("/api/campagnes/activation/", {"kind": "universite", "preview": True, "detail": "Contact : M. Kabeya"}, format="json").data
        self.assertIn("je suis", p["message"])
        self.assertIn("n'est pas encore sur votre plateforme", p["message"])
        self.assertIn("Contact : M. Kabeya", p["message"])
        self.assertFalse(ActivationRequest.objects.exists())  # l'aperçu n'enregistre rien
        for kind in ("universite", "stage", "auditoire"):
            r = self.client.post("/api/campagnes/activation/", {"kind": kind}, format="json")
            self.assertEqual(r.status_code, 201, r.data)
        self.auth(self.coord)
        g = self.client.get("/api/campagnes/activation/admin/").data["open"]
        self.assertEqual(len(g), 3)
        self.assertTrue(all(x["students"][0]["message"] for x in g))
        self.assertEqual(Notification.objects.filter(user=admin, link="#/coord/activations").count(), 3)
