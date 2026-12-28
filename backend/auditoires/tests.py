import shutil
import tempfile
from datetime import timedelta

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role, User
from accounts.tests import NO_THROTTLE, PW, Base, make
from notifications.models import Notification
from .models import AcademicYear, Auditoire, ChefCandidature, Communique, JoinRequest, Membership

MEDIA = tempfile.mkdtemp(prefix="stepup-media-")
PDF = b"%PDF-1.4\n%%EOF\n"
JPEG = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00"


def student(email, uni="Université de Kinshasa", fil="Sciences économiques", promo="l3", groupe="", confirmed=True, vacation="jour"):
    u = make(email)
    u.universite, u.filiere, u.promotion, u.groupe, u.vacation = uni, fil, promo, groupe, vacation
    u.promotion_year = AcademicYear.current().label if confirmed else ""
    u.save()
    return u


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class AuditoireTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.chef = student("chef@example.com")
        self.etu = student("etu@example.com", fil="sciences ÉCONOMIQUES ")  # même promotion, saisie différente
        self.autre = student("autre@example.com", promo="l2")
        self.h = {}

    def auth(self, u):
        if u.email not in self.h:
            r = self.client.post("/api/auth/login/", {"email": u.email, "password": PW}, format="json")
            self.h[u.email] = {"HTTP_AUTHORIZATION": "Bearer " + r.data["access"]}
        return self.h[u.email]

    def post(self, u, url, data=None, **kw):
        return self.client.post("/api/auditoires/" + url, data or {}, format=kw.pop("fmt", "json"), **self.auth(u), **kw)

    def get(self, u, url):
        return self.client.get("/api/auditoires/" + url, **self.auth(u))

    def make_chef(self):
        self.assertEqual(self.post(self.chef, "candidature/", {"motivation": "Je représente la promotion."}).status_code, 201)
        cid = ChefCandidature.objects.get(student=self.chef).id
        r = self.post(self.coord, f"admin/candidatures/{cid}/", {"approve": True})
        self.assertEqual(r.status_code, 200, r.data)
        return Auditoire.objects.get(chef=self.chef)

    # ── Matricule et profil ──
    def test_every_student_gets_a_matricule(self):
        self.assertRegex(self.chef.matricule, r"^ETU-\d{2}-\d{7}-[A-Z]$")
        self.assertNotEqual(self.chef.matricule, self.etu.matricule)
        self.assertIsNone(self.coord.matricule)

    def test_promotion_cannot_be_changed_through_me(self):
        self.client.patch("/api/auth/me/", {"promotion": "m2"}, format="json", **self.auth(self.etu))
        self.etu.refresh_from_db()
        self.assertEqual(self.etu.promotion, "l3")

    def test_unconfirmed_promotion_blocks_requests(self):
        late = student("late@example.com", confirmed=False)
        self.make_chef()
        r = self.post(late, "requests/", {"matricule": self.chef.matricule})
        self.assertEqual(r.status_code, 400)
        self.assertIn("Confirmez", r.data["detail"])
        self.assertEqual(self.post(late, "profile/", {"university": "Université de Kinshasa", "filiere": "Sciences économiques", "promotion": "l3", "vacation": "jour"}).status_code, 200)
        self.assertEqual(self.post(late, "requests/", {"matricule": self.chef.matricule}).status_code, 201)

    # ── Chef désigné par candidature validée ──
    def test_candidature_validated_by_coordination(self):
        aud = self.make_chef()
        self.assertEqual(Membership.objects.get(auditoire=aud, student=self.chef).role, "chef")
        self.assertTrue(Notification.objects.filter(user=self.chef, title__startswith="Vous êtes chef").exists())
        # deuxième candidat de la même promotion : redirigé vers le chef existant
        r = self.post(self.etu, "candidature/")
        self.assertEqual(r.status_code, 400)
        self.assertIn(self.chef.matricule, r.data["detail"])

    def test_students_cannot_validate_candidatures(self):
        self.post(self.chef, "candidature/")
        cid = ChefCandidature.objects.get(student=self.chef).id
        self.assertEqual(self.post(self.etu, f"admin/candidatures/{cid}/", {"approve": True}).status_code, 403)

    # ── Demande d'accès par matricule, corroboration automatique ──
    def test_request_with_chef_matricule_then_chef_accepts(self):
        aud = self.make_chef()
        r = self.post(self.etu, "requests/", {"matricule": self.chef.matricule.lower()})
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(Notification.objects.filter(user=self.chef, title__startswith="Demande d’accès").exists())
        req = JoinRequest.objects.get(student=self.etu)
        self.assertEqual(self.get(self.chef, "manage/").data["requests"][0]["matricule"], self.etu.matricule)
        self.assertEqual(self.post(self.chef, f"requests/{req.id}/decide/", {"accept": True}).status_code, 200)
        self.assertTrue(Membership.objects.filter(auditoire=aud, student=self.etu, role="membre").exists())
        self.assertEqual(self.get(self.etu, "me/").data["membership"]["name"], aud.name)

    def test_other_promotion_is_refused_with_explanation(self):
        self.make_chef()
        r = self.post(self.autre, "requests/", {"matricule": self.chef.matricule})
        self.assertEqual(r.status_code, 400)
        self.assertIn("que l’auditoire de votre promotion", r.data["detail"])
        self.assertIn("L2 / G2", r.data["detail"])
        self.assertIn("L3 / G3", r.data["detail"])
        self.assertFalse(JoinRequest.objects.exists())

    def test_other_group_or_university_is_another_auditoire(self):
        self.make_chef()
        soir = student("soir@example.com", groupe="Vacation soir")
        upc = student("upc@example.com", uni="Université Protestante au Congo")
        for u in (soir, upc):
            self.assertEqual(self.post(u, "requests/", {"matricule": self.chef.matricule}).status_code, 400)

    def test_unknown_matricule_and_non_chef(self):
        self.make_chef()
        self.assertIn("Aucun chef de promotion", self.post(self.etu, "requests/", {"matricule": "ETU-00-00000"}).data["detail"])
        # matricule d'un étudiant qui n'est ni chef ni adjoint
        self.assertIn("n’est pas chef", self.post(self.autre, "requests/", {"matricule": self.etu.matricule}).data["detail"])

    def test_refusal_needs_motif_and_only_one_retry(self):
        self.make_chef()
        for attempt in range(2):
            self.assertEqual(self.post(self.etu, "requests/", {"matricule": self.chef.matricule}).status_code, 201)
            req = JoinRequest.objects.get(student=self.etu, status="pending")
            self.assertEqual(self.post(self.chef, f"requests/{req.id}/decide/", {"accept": False}).status_code, 400)
            self.assertEqual(self.post(self.chef, f"requests/{req.id}/decide/", {"accept": False, "motif": "Pas inscrit chez nous"}).status_code, 200)
        self.assertEqual(self.get(self.etu, "me/").data["last_declined"]["motif"], "Pas inscrit chez nous")
        r = self.post(self.etu, "requests/", {"matricule": self.chef.matricule})
        self.assertEqual(r.status_code, 400)
        self.assertIn("deux fois", r.data["detail"])

    def test_simple_member_cannot_decide(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        x = student("x@example.com")
        self.post(x, "requests/", {"matricule": self.chef.matricule})
        req = JoinRequest.objects.get(student=x)
        self.assertEqual(self.post(self.etu, f"requests/{req.id}/decide/", {"accept": True}).status_code, 400)

    def test_adjoint_can_validate_and_publish(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        self.assertEqual(self.post(self.chef, f"members/{self.etu.id}/adjoint/").status_code, 200)
        x = student("x@example.com")
        self.post(x, "requests/", {"matricule": self.etu.matricule})  # le matricule de l'adjoint marche aussi
        req = JoinRequest.objects.get(student=x)
        self.assertEqual(self.post(self.etu, f"requests/{req.id}/decide/", {"accept": True}).status_code, 200)
        self.assertEqual(self.post(self.etu, "communiques/", {"kind": "postit", "text": "Cours à 8 h"}).status_code, 201)

    # ── Communiqués : PDF, JPEG, post-it ; membres seulement ──
    def test_communiques_files_and_postits_for_members_only(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        r = self.post(self.chef, "communiques/", {"kind": "file", "title": "Horaire", "file": SimpleUploadedFile("horaire.pdf", PDF)}, fmt="multipart")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(self.post(self.chef, "communiques/", {"kind": "file", "title": "Photo", "file": SimpleUploadedFile("affiche.jpg", JPEG)}, fmt="multipart").status_code, 201)
        exp = (timezone.now() + timedelta(days=1)).isoformat()
        self.assertEqual(self.post(self.chef, "communiques/", {"kind": "postit", "text": "Cours annulé demain", "color": "rose", "expires_at": exp}).status_code, 201)
        self.assertTrue(Notification.objects.filter(user=self.etu, title__startswith="Communiqué").exists())
        lst = self.get(self.etu, "communiques/").data["results"]
        self.assertEqual(len(lst), 3)
        f = self.client.get(f"/api/auditoires/communiques/{lst[-1]['id']}/", **self.auth(self.etu))
        self.assertEqual((f.status_code, f["Content-Type"], f["X-Content-Type-Options"]), (200, "application/pdf", "nosniff"))
        self.assertEqual(self.get(self.chef, "communiques/").data["results"][-1]["reads"], 1)  # accusé de lecture
        # hors auditoire : rien
        self.assertEqual(self.get(self.autre, "communiques/").status_code, 403)
        self.assertEqual(self.client.get(f"/api/auditoires/communiques/{lst[-1]['id']}/", **self.auth(self.autre)).status_code, 404)

    def test_member_cannot_publish_and_files_are_checked(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        self.assertEqual(self.post(self.etu, "communiques/", {"kind": "postit", "text": "x"}).status_code, 403)
        bad = SimpleUploadedFile("faux.pdf", b"MZ\x90\x00exe")
        self.assertEqual(self.post(self.chef, "communiques/", {"kind": "file", "title": "x", "file": bad}, fmt="multipart").status_code, 400)
        self.assertEqual(self.post(self.chef, "communiques/", {"kind": "file", "title": "x", "file": SimpleUploadedFile("x.exe", PDF)}, fmt="multipart").status_code, 400)
        self.assertEqual(self.post(self.chef, "communiques/", {"kind": "postit", "text": "x" * 501}).status_code, 400)

    def test_expired_postit_disappears(self):
        aud = self.make_chef()
        Communique.objects.create(auditoire=aud, author=self.chef, kind="postit", text="Ancien", expires_at=timezone.now() - timedelta(hours=1))
        self.assertEqual(self.get(self.chef, "communiques/").data["results"], [])

    # ── Rappels et remplacement ──
    def test_reminders_after_7_and_14_days(self):
        self.make_chef()
        self.post(self.etu, "requests/", {"matricule": self.chef.matricule})
        JoinRequest.objects.update(created_at=timezone.now() - timedelta(days=15))
        self.get(self.chef, "manage/")
        self.assertTrue(Notification.objects.filter(user=self.chef, title__startswith="Rappel").exists())
        self.assertTrue(Notification.objects.filter(user=self.coord, title__contains="14 jours").exists())
        self.assertEqual(len(self.get(self.coord, "admin/").data["late_requests"]), 1)

    def test_coordination_replaces_chef_mid_year(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        self.assertEqual(self.post(self.coord, f"admin/auditoires/{aud.id}/chef/", {"matricule": self.etu.matricule}).status_code, 200)
        aud.refresh_from_db()
        self.assertEqual(aud.chef, self.etu)
        self.assertEqual(Membership.objects.get(auditoire=aud, student=self.chef).role, "membre")
        self.assertEqual(self.post(self.coord, f"admin/auditoires/{aud.id}/chef/", {"matricule": self.autre.matricule}).status_code, 400)

    def test_chef_cannot_leave(self):
        self.make_chef()
        self.assertEqual(self.post(self.chef, "leave/").status_code, 400)

    # ── Clôture de l'année ──
    def test_year_closure_empties_everything_and_requires_reconfirmation(self):
        aud = self.make_chef()
        Membership.objects.create(auditoire=aud, student=self.etu)
        self.post(self.chef, "communiques/", {"kind": "file", "title": "Horaire", "file": SimpleUploadedFile("h.pdf", PDF)}, fmt="multipart")
        path = Communique.objects.get().file.path
        label = AcademicYear.current().label
        self.assertEqual(self.post(self.coord, "admin/closure/", {"confirm": "oui"}).status_code, 400)  # 2e étape obligatoire
        self.assertEqual(self.post(self.etu, "admin/closure/", {"confirm": label}).status_code, 403)
        r = self.post(self.coord, "admin/closure/", {"confirm": label})
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(r.data["summary"], {"auditoires": 1, "membres": 2, "communiques": 1, "demandes": 0})
        self.assertFalse(Auditoire.objects.exists() or Membership.objects.exists() or Communique.objects.exists())
        import os
        self.assertFalse(os.path.exists(path))  # fichier supprimé du disque
        self.assertNotEqual(AcademicYear.current().label, label)
        me = self.get(self.etu, "me/").data
        self.assertFalse(me["profile"]["confirmed"])
        self.assertEqual(me["profile"]["suggestion"], "m1")  # L3 → Master 1 proposé
        self.assertIn("Confirmez", self.post(self.etu, "candidature/").data["detail"])


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class ChefLookupAndCampaignTests(Base):
    """Rejoindre son CP par matricule ou téléphone (aperçu, confirmation, correction du profil), vacation, campagne de 72 h."""
    auth, post, get, make_chef = AuditoireTests.auth, AuditoireTests.post, AuditoireTests.get, AuditoireTests.make_chef

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.chef = student("chef@example.com")
        self.etu = student("etu@example.com")
        self.h = {}

    def test_vacation_separe_les_auditoires(self):
        self.make_chef()
        soir = student("soir@example.com", vacation="soir")
        r = self.post(soir, "requests/", {"matricule": self.chef.matricule})
        self.assertEqual(r.status_code, 400)
        self.assertIn("Vacation soir", r.data["detail"])

    def test_apercu_par_telephone_puis_correction_du_profil(self):
        self.chef.telephone = "+243 820 111 222"
        self.chef.save()
        aud = self.make_chef()
        perdu = student("perdu@example.com", fil="Sc. eco", promo="l2", vacation="soir")
        p = self.post(perdu, "lookup/", {"q": "0820111222"})
        self.assertEqual(p.status_code, 200, p.data)
        self.assertEqual((p.data["chef"], p.data["same_university"]), (self.chef.get_full_name(), True))
        self.assertEqual({c["field"] for c in p.data["corrections"]}, {"Filière", "Promotion", "Vacation"})
        # Sans confirmation : refus (promotions différentes) ; avec confirmation : profil aligné et demande envoyée.
        self.assertEqual(self.post(perdu, "requests/", {"q": "0820111222"}).status_code, 400)
        r = self.post(perdu, "requests/", {"q": "+243820111222", "confirm": True})
        self.assertEqual(r.status_code, 201, r.data)
        perdu.refresh_from_db()
        self.assertEqual((perdu.filiere, perdu.promotion, perdu.vacation), (aud.filiere, aud.promotion, aud.vacation))
        self.assertTrue(Notification.objects.filter(user=perdu, title__startswith="Demande envoyée à votre CP").exists())
        self.assertEqual(JoinRequest.objects.filter(auditoire=aud, student=perdu, status="pending").count(), 1)

    def test_autre_etablissement_refuse(self):
        self.make_chef()
        ailleurs = student("ail@example.com", uni="ISP Gombe")
        self.assertFalse(self.post(ailleurs, "lookup/", {"q": self.chef.matricule}).data["same_university"])
        r = self.post(ailleurs, "requests/", {"q": self.chef.matricule, "confirm": True})
        self.assertIn("autre établissement", r.data["detail"])

    def test_campagne_du_chef_72_heures(self):
        aud = self.make_chef()
        self.assertEqual(self.post(self.etu, "campagne/").status_code, 403)  # pas chef
        r = self.post(self.chef, "campagne/")
        self.assertEqual(r.status_code, 201, r.data)
        c = r.data["campaign"]
        self.assertEqual((c["state"], r.data["hours"]), ("open", 72))
        self.assertEqual(self.post(self.chef, "campagne/").data["campaign"]["code"], c["code"])  # une seule à la fois
        # La page publique préremplit les informations communes.
        self.client.credentials()
        pub = self.client.get(f"/api/campagnes/c/{c['code']}/").data
        self.assertEqual((pub["auditoire"]["filiere"], pub["auditoire"]["vacation"]), (aud.filiere, "jour"))
        # Nouvel étudiant (profil vide) : rattaché à la campagne, profil rempli, demande au CP (qui valide).
        nouveau = make("nouveau@example.com")
        self.client.force_authenticate(nouveau)
        j = self.client.post(f"/api/campagnes/c/{c['code']}/join/", {"new_account": True}, format="json")
        self.client.force_authenticate(None)
        self.assertEqual(j.data["auditoire"]["status"], "pending", j.data)
        nouveau.refresh_from_db()
        self.assertEqual((nouveau.universite, nouveau.filiere, nouveau.vacation), (aud.university, aud.filiere, "jour"))
        self.assertFalse(Membership.objects.filter(student=nouveau).exists())  # pas d'entrée sans validation du CP
        req = JoinRequest.objects.get(student=nouveau)
        self.assertEqual(self.post(self.chef, f"requests/{req.id}/decide/", {"accept": True}).status_code, 200)
        self.assertTrue(Membership.objects.filter(student=nouveau, auditoire=aud).exists())
        # Après 72 heures, la campagne est fermée.
        from campagnes.models import Campaign
        Campaign.objects.filter(code=c["code"]).update(ends_at=timezone.now() - timedelta(minutes=1))
        self.assertEqual(self.get(self.chef, "campagne/").data["campaign"]["state"], "ended")

    def test_le_cp_est_la_reference(self):
        """Nom de l'établissement, filière, promotion, niveau d'étude et brouillon Cohorte suivent l'auditoire du CP."""
        from cohorte import flow as F
        from cohorte.models import Cohort, Dossier
        aud = self.make_chef()
        c = Cohort.objects.first() or Cohort.objects.create()
        form = F.blank_form(self.chef)
        form["B"]["faculte"] = "Faculté des sciences économiques et de gestion"
        Dossier.objects.create(user=self.chef, cohort=c, form=form)
        e = student("perdu2@example.com", uni="universite de KINSHASA", fil="Eco", promo="l1")
        e.niveau = "bac5"
        e.save()
        form = F.blank_form(e)
        form["B"].update({"statut": "finaliste", "faculte": "éco"})
        d = Dossier.objects.create(user=e, cohort=c, form=form)
        champs = [x["field"] for x in self.post(e, "lookup/", {"q": self.chef.matricule}).data["corrections"]]
        self.assertEqual(champs, ["Établissement", "Filière", "Promotion", "Niveau d’étude"])
        self.assertEqual(self.post(e, "requests/", {"q": self.chef.matricule, "confirm": True}).status_code, 201)
        e.refresh_from_db()
        d.refresh_from_db()
        self.assertEqual((e.universite, e.filiere, e.promotion, e.niveau), (aud.university, aud.filiere, "l3", "bac3"))
        self.assertEqual((d.form["B"]["filiere"], d.form["B"]["promotion"], d.form["B"]["niveau"], d.form["B"]["faculte"], d.form["B"]["statut"]),
                         (aud.filiere, "l3", "bac3", "Faculté des sciences économiques et de gestion", "finaliste"))
        # Le profil change pendant l'attente : l'acceptation du CP le remet en conformité.
        e.filiere, e.promotion = "Droit", "l2"
        e.save()
        req = JoinRequest.objects.get(student=e)
        self.assertEqual(self.post(self.chef, f"requests/{req.id}/decide/", {"accept": True}).status_code, 200)
        e.refresh_from_db()
        self.assertEqual((e.filiere, e.promotion), (aud.filiere, "l3"))
        # Membre : ces champs ne changent plus seuls ; les autres, oui.
        moi = lambda **x: self.client.patch("/api/auth/me/", x, format="json", **self.auth(e))  # noqa: E731
        self.assertEqual(moi(filiere="Droit").status_code, 400)
        self.assertEqual(moi(filiere="SCIENCES economiques", ville="Matadi").status_code, 200)
        e.refresh_from_db()
        self.assertEqual((e.filiere, e.ville), (aud.filiere, "Matadi"))

    def test_dossier_depose_reste_intact(self):
        from cohorte import flow as F
        from cohorte.models import Cohort, Dossier
        self.make_chef()
        self.autre = student("autre@example.com", promo="l2")
        form = F.blank_form(self.autre)
        form["B"]["filiere"] = "Droit"
        d = Dossier.objects.create(user=self.autre, cohort=Cohort.objects.first() or Cohort.objects.create(), form=form, status="deposee")
        self.assertEqual(self.post(self.autre, "requests/", {"q": self.chef.matricule, "confirm": True}).status_code, 201)
        d.refresh_from_db()
        self.assertEqual(d.form["B"]["filiere"], "Droit")

    def test_acceptation_refusee_si_l_etablissement_a_change(self):
        self.make_chef()
        self.post(self.etu, "requests/", {"q": self.chef.matricule, "confirm": True})
        User.objects.filter(pk=self.etu.pk).update(universite="ISP Gombe")
        r = self.post(self.chef, f"requests/{JoinRequest.objects.get(student=self.etu).id}/decide/", {"accept": True})
        self.assertIn("autre établissement", r.data["detail"])

    def test_inscription_en_attente_rien_ne_s_ouvre_sauf_la_campagne_du_cp(self):
        self.make_chef()
        code = self.post(self.chef, "campagne/").data["campaign"]["code"]
        e = student("attente@example.com", promo="l1")
        User.objects.filter(pk=e.pk).update(inscription="attente", matricule=None)
        h = self.auth(e)
        go = lambda url, d=None: self.client.post("/api/" + url, d or {}, format="json", **h)  # noqa: E731
        for url in ("jobs/candidatures/", "cohorte/brouillon/", "cohorte/deposer/", "messages/", "paiements/a/PAY-AAAAA/reserve/", "paiements/a/PAY-AAAAA/pay/"):
            r = go(url)
            self.assertEqual(r.status_code, 403, url)
            self.assertIn("sera validée", str(r.data["detail"]), url)
        self.assertEqual(self.post(e, "lookup/", {"q": self.chef.matricule}).status_code, 403)
        self.assertEqual(self.client.get("/api/messages/sync/", **h).status_code, 200)
        r = go(f"campagnes/c/{code}/join/")
        self.assertEqual(r.data["auditoire"]["status"], "pending", r.data)
        self.assertEqual([c["field"] for c in r.data["auditoire"]["corrections"]], ["Promotion"])
        e.refresh_from_db()
        self.assertEqual((e.inscription, e.promotion), ("validee", "l3"))
        self.assertNotEqual(go("messages/").status_code, 403)
