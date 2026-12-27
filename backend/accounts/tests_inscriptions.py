"""Validation des inscriptions étudiantes : matricule attribué à la validation, sauf inscription par campagne."""
from django.test import override_settings

from campagnes.models import Campaign
from notifications.models import Notification

from .models import Inscription, Role, Statut, User
from .tests import NO_THROTTLE, PW, Base, make
from .tests_team import member


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class InscriptionTests(Base):
    def setUp(self):
        super().setUp()
        self.coord = make("coord@stepup.example", Role.COORDINATION)
        self.admin = make("admin@stepup.example", Role.SUPERADMIN)

    def register(self, email="etu@example.com"):
        r = self.client.post("/api/auth/register/", {"email": email, "first_name": "Grâce", "last_name": "Mbuyi", "role": "etudiant",
                                                     "password": PW, "password_confirm": PW}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        return r

    def as_(self, user):
        self.client.force_authenticate(user)

    def test_inscription_en_ligne_attend_sans_matricule(self):
        r = self.register()
        self.assertIn("access", r.data)  # l'étudiant peut se connecter pendant l'attente
        u = User.objects.get(email="etu@example.com")
        self.assertEqual((u.inscription, u.matricule), (Inscription.ATTENTE, None))
        self.assertEqual(r.data["user"]["inscription"], "attente")
        # Coordination et administrateur notifiés (une seule notification non lue, mise à jour)
        self.register("etu2@example.com")
        n = Notification.objects.filter(user=self.coord, link="#/coord/inscriptions")
        self.assertEqual(n.count(), 1)
        self.assertIn("2 inscriptions", n.get().title)
        self.assertTrue(Notification.objects.filter(user=self.admin, link="#/coord/inscriptions").exists())

    def test_validation_attribue_le_matricule(self):
        self.register()
        u = User.objects.get(email="etu@example.com")
        self.as_(self.coord)
        lst = self.client.get("/api/auth/inscriptions/")
        self.assertEqual([x["email"] for x in lst.data["results"]], ["etu@example.com"])
        r = self.client.post(f"/api/auth/inscriptions/{u.id}/", {"action": "accepter"}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        u.refresh_from_db()
        self.assertEqual(u.inscription, Inscription.VALIDEE)
        self.assertRegex(u.matricule, r"^ETU-\d{2}-\d{7}-[A-Z]$")
        self.assertEqual((u.inscription_source, u.inscription_by), ("coordination", self.coord))
        note = Notification.objects.get(user=u, title="Votre inscription est validée")
        self.assertIn(u.matricule, note.body)
        self.assertEqual(self.client.post(f"/api/auth/inscriptions/{u.id}/", {"action": "accepter"}, format="json").status_code, 409)

    def test_refus_avec_motif_puis_reexamen(self):
        self.register()
        u = User.objects.get(email="etu@example.com")
        self.as_(self.admin)
        self.assertEqual(self.client.post(f"/api/auth/inscriptions/{u.id}/", {"action": "refuser"}, format="json").status_code, 400)
        r = self.client.post(f"/api/auth/inscriptions/{u.id}/", {"action": "refuser", "note": "Université non reconnue"}, format="json")
        self.assertEqual(r.status_code, 200)
        u.refresh_from_db()
        self.assertEqual((u.inscription, u.matricule), (Inscription.REFUSEE, None))
        self.assertTrue(Notification.objects.filter(user=u, body__contains="Université non reconnue").exists())
        self.as_(u)
        self.assertEqual(self.client.post("/api/auth/inscription/reexamen/").status_code, 200)
        u.refresh_from_db()
        self.assertEqual(u.inscription, Inscription.ATTENTE)

    def test_validation_par_lot_et_membre_d_equipe(self):
        for e in ("a@example.com", "b@example.com"):
            self.register(e)
        ids = list(User.objects.filter(inscription=Inscription.ATTENTE).values_list("id", flat=True))
        sans = member(self.coord, "com@stepup.example", ["coord.news.write"])
        self.as_(sans)
        self.assertEqual(self.client.get("/api/auth/inscriptions/").status_code, 403)
        avec = member(self.coord, "insc@stepup.example", ["coord.insc.view", "coord.insc.validate"])
        self.as_(avec)
        r = self.client.post("/api/auth/inscriptions/lot/", {"ids": ids}, format="json")
        self.assertEqual(r.data["done"], 2)
        self.assertFalse(User.objects.filter(role=Role.ETUDIANT, matricule__isnull=True).exists())

    def test_deux_decisions_simultanees_un_seul_matricule(self):
        from .inscriptions import refuse, validate
        self.register()
        lus = [User.objects.get(email="etu@example.com") for _ in range(3)]  # lus avant toute décision
        self.assertTrue(validate(lus[0], by=self.coord))
        self.assertFalse(validate(lus[1], by=self.admin))
        self.assertFalse(refuse(lus[2], self.admin, "Profil incomplet"))
        u = User.objects.get(email="etu@example.com")
        self.assertEqual((u.inscription, u.matricule, u.inscription_by), (Inscription.VALIDEE, lus[0].matricule, self.coord))
        self.assertEqual(lus[1].matricule, u.matricule)
        self.assertEqual(Notification.objects.filter(user=u, title="Votre inscription est validée").count(), 1)

    def test_etudiant_ne_valide_pas(self):
        self.register()
        u = User.objects.get(email="etu@example.com")
        self.as_(u)
        self.assertEqual(self.client.post(f"/api/auth/inscriptions/{u.id}/", {"action": "accepter"}, format="json").status_code, 403)

    def test_campagne_matricule_immediat(self):
        c = Campaign.objects.create(name="Rentrée", created_by=self.coord)
        r = self.register()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])
        j = self.client.post(f"/api/campagnes/c/{c.code}/join/", {"new_account": True}, format="json")
        self.assertEqual(j.status_code, 201, j.data)
        u = User.objects.get(email="etu@example.com")
        self.assertEqual((u.inscription, u.inscription_source), (Inscription.VALIDEE, "campagne"))
        self.assertTrue(u.matricule)

    def test_auditoire_attend_la_validation(self):
        r = self.register()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + r.data["access"])
        x = self.client.post("/api/auditoires/lookup/", {"q": "ETU-26-12345"}, format="json")
        self.assertEqual(x.status_code, 403)
        self.assertIn("validation de la Coordination", x.data["detail"])

    def test_comptes_existants_et_crees_par_l_admin_restent_valides(self):
        old = make("ancien@example.com")
        self.assertEqual(old.inscription, Inscription.VALIDEE)
        self.assertTrue(old.matricule)
        self.as_(self.admin)
        r = self.client.post("/api/auth/admin/users/", {"email": "direct@example.com", "role": "etudiant", "first_name": "A", "last_name": "B"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(User.objects.get(email="direct@example.com").matricule)
