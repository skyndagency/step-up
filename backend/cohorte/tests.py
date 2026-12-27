"""Phase 3d : Cohorte 1 partagée (API /api/cohorte/…) et agenda partagé (rendez-vous)."""
import shutil
import tempfile
from datetime import timedelta

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from messaging.models import Message
from .models import Dossier

TMP = tempfile.mkdtemp()
PDF = b"%PDF-1.4\n" + b"x" * 100
MOTIV = "Je souhaite rejoindre le programme pour acquérir une première expérience professionnelle solide. " * 4


def full_form(u):
    from .flow import blank_form
    f = blank_form(u)
    f["A"].update({"sexe": "F", "naissance_date": "2002-03-14", "naissance_ville": "Kinshasa", "adresse": {"commune": "Lemba", "quartier": "", "avenue": "Av. de l’Université", "numero": "12"},
                   "tel": "+243820111222"})
    f["B"].update({"statut": "jeune_diplome", "university_id": "un1", "filiere": "Économie", "niveau": "bac5", "promotion": "dip", "resultat": "72 %", "dispo_heures": "20"})
    f["C"]["volet1"] = "2B"
    f["D"].update({"bureautique": "avance", "digital": "intermediaire", "francais": "courant", "anglais": "intermediaire"})
    f["F"].update({"motivation": MOTIV, "honneur": True, "signature": f"{u.first_name} {u.last_name}"})
    return f


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class CohorteTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(TMP, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.etu = make("etu@example.com")
        self.etu.first_name, self.etu.last_name = "Grâce", "Mbuyi"
        self.etu.save()
        self.coord = make("coord@example.com", role=Role.COORDINATION)

    def as_(self, u):
        self.client.force_authenticate(u)

    def post(self, path, data, code=200, fmt="json"):
        r = self.client.post(path, data, format=fmt)
        self.assertEqual(r.status_code, code, getattr(r, "data", None))
        return r.data

    def test_parcours_complet(self):
        self.as_(self.etu)
        d = self.client.get("/api/cohorte/sync/").data["mine"]
        self.assertEqual(d["status"], "brouillon")
        bad = self.post("/api/cohorte/deposer/", {}, 400)
        self.assertIn("issues", bad)
        self.post("/api/cohorte/piece/", {"kind": "cv", "file": SimpleUploadedFile("cv.jpg", b"\xff\xd8\xff" + b"0" * 50)}, 400, "multipart")  # CV : PDF seulement
        p1 = self.post("/api/cohorte/piece/", {"kind": "identite", "file": SimpleUploadedFile("id.pdf", PDF)}, fmt="multipart")["piece"]
        p2 = self.post("/api/cohorte/piece/", {"kind": "statut_acad", "file": SimpleUploadedFile("att.pdf", PDF)}, fmt="multipart")["piece"]
        self.post("/api/cohorte/brouillon/", {"form": full_form(self.etu), "pieces": {"identite": p1, "statut_acad": p2, "cv": {"online": True}, "releve": {"srv": 999}}})
        self.assertEqual(sorted(Dossier.objects.get().pieces), ["cv", "identite", "statut_acad"])  # pièce d'un autre dossier ignorée
        r = self.post("/api/cohorte/deposer/", {"university_name": "Université de Kinshasa"})
        self.assertEqual(r["dossier"]["ref"], "C1-027-0001")
        self.post("/api/cohorte/brouillon/", {"form": full_form(self.etu), "pieces": {}}, 400)  # plus modifiable
        self.as_(self.coord)
        L = self.client.get("/api/cohorte/sync/").data
        self.assertEqual((len(L["list"]), L["counts"]), (1, 1))
        sid = L["list"][0]["srv"]
        f = self.client.get(f"/api/cohorte/piece/{p1['srv']}/")
        self.assertEqual(f.status_code, 200)
        f.close()
        self.post(f"/api/cohorte/{sid}/", {"action": "advance", "to": "preselection"})
        self.assertIn("critères éliminatoires", self.post(f"/api/cohorte/{sid}/", {"action": "advance", "to": "entretien"}, 400)["detail"])
        self.post(f"/api/cohorte/{sid}/", {"action": "checks", "kind": "elim", "values": {"statut": True, "integrite": True, "disponibilite": True}})
        self.post(f"/api/cohorte/{sid}/", {"action": "advance", "to": "entretien"})
        self.post(f"/api/cohorte/{sid}/", {"action": "eval", "scores": {"c1": 30}}, 400)
        sc = self.post(f"/api/cohorte/{sid}/", {"action": "eval", "scores": {"c1": 16, "c2": 21, "c3": 15, "c4": 15, "c5": 11}, "comment": "Solide."})["score"]
        self.assertEqual(sc["total"], 78)
        self.post(f"/api/cohorte/{sid}/", {"action": "advance", "to": "deliberation"})
        r = self.post(f"/api/cohorte/{sid}/", {"action": "advance", "to": "admis"})
        self.etu.refresh_from_db()
        self.assertEqual(r["suId"], f"{self.etu.matricule} · C1-A")  # le matricule reste l'identifiant unique, avec la mention « admis »
        self.assertEqual(self.etu.universite, "Université de Kinshasa")
        self.assertTrue(Message.objects.filter(recipients=self.etu, subject="Cohorte 1 · Admis en Cohorte 1").exists())
        self.as_(self.etu)
        mine = self.client.get("/api/cohorte/sync/").data["mine"]
        self.assertEqual((mine["status"], mine["evals"], mine["score"]["total"]), ("admis", {}, None))  # notes du jury jamais montrées
        self.assertEqual(self.client.get(f"/api/cohorte/{sid}/").status_code, 405)

    def test_parcours_coherent(self):
        from .flow import form_issues
        f = full_form(self.etu)
        f["B"].update({"statut": "finaliste", "promotion": "l1", "niveau": "bac"})
        self.assertIn("B · promotion : choisissez une promotion de fin de cycle", form_issues(f, {}))
        f["B"].update({"statut": "en_cours", "promotion": "l2", "niveau": "bac5"})
        self.assertIn("B · niveau d’étude supérieur à la promotion", form_issues(f, {}))
        f["B"].update({"statut": "jeune_diplome", "promotion": "", "niveau": "bac5"})
        self.assertFalse([i for i in form_issues(f, {}) if i.startswith("B ·")])
        self.as_(self.etu)
        self.post("/api/cohorte/brouillon/", {"form": f, "pieces": {}})
        self.assertEqual((Dossier.objects.get().form["B"]["promotion"], Dossier.objects.get().form["B"]["annee_acad"]), ("dip", ""))

    def test_etudiant_ne_peut_pas_juger(self):
        self.as_(self.etu)
        self.assertEqual(self.client.post("/api/cohorte/1/", {"action": "advance", "to": "admis"}, format="json").status_code, 400)


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class DecisionsSimultaneesTests(Base):
    """Chacun part d'un dossier lu avant l'enregistrement de l'autre : rien ne doit se perdre."""

    def setUp(self):
        super().setUp()
        from .models import Cohort
        c = Cohort.objects.order_by("number").first() or Cohort.objects.create(number=1, year="2026-2027", state="candidatures")
        self.d = Dossier.objects.create(user=make("etu@example.com"), cohort=c, ref="C1-027-0001", status="entretien", submitted_at=timezone.now())
        self.a, self.b = make("a@example.com", role=Role.COORDINATION), make("b@example.com", role=Role.COORDINATION)
        self.lu1, self.lu2 = Dossier.objects.get(pk=self.d.pk), Dossier.objects.get(pk=self.d.pk)

    def test_deux_grilles(self):
        from . import flow as F
        note = {c: 10 for c, _, _ in F.CRITERIA}
        F.save_eval(self.a, self.lu1, note)
        self.assertEqual(F.save_eval(self.b, self.lu2, note)["jurors"], 2)
        self.d.refresh_from_db()
        self.assertEqual(set(self.d.evals), {str(self.a.pk), str(self.b.pk)})

    def test_deux_cases(self):
        from . import flow as F
        k1, k2 = list(F.ELIM)[:2]
        F.set_checks(self.a, self.lu1, "elim", {k1: True})
        F.set_checks(self.b, self.lu2, "elim", {k2: True})
        self.d.refresh_from_db()
        self.assertEqual(self.d.elim, {k1: True, k2: True})

    def test_plus_de_note_apres_la_decision(self):
        from . import flow as F
        Dossier.objects.filter(pk=self.d.pk).update(status="admis")
        with self.assertRaises(F.Refus):
            F.save_eval(self.a, self.lu1, {})
        with self.assertRaises(F.Refus):
            F.set_checks(self.a, self.lu1, "elim", {})

    def test_cohorte_par_defaut(self):
        from .models import Cohort
        Cohort.objects.all().update(state="selection")
        n = self.d.cohort.number
        Cohort.objects.create(number=n + 1, year="2027-2028", state="preparation")
        self.client.force_authenticate(self.a)
        r = self.client.get("/api/cohorte/sync/").data
        self.assertEqual((r["selected"], len(r["list"])), (n, 1))
        self.assertEqual(self.client.get(f"/api/cohorte/sync/?cohorte={n + 1}").data["selected"], n + 1)
        Cohort.objects.filter(number=n + 1).update(state="candidatures")
        self.assertEqual(self.client.get("/api/cohorte/sync/").data["selected"], n + 1)


class AgendaTests(Base):
    def test_rendez_vous_partage_conflits_et_annulation(self):
        from jobs.models import Appointment, Application, Offer
        etu, ent, ent2 = make("etu@example.com"), make("ent@example.com", role=Role.ENTREPRISE), make("ent2@example.com", role=Role.ENTREPRISE)
        o = Offer.objects.create(entreprise=ent, titre="Analyste", contrat="CDI", statut="publiee")
        o2 = Offer.objects.create(entreprise=ent2, titre="Comptable", contrat="CDI", statut="publiee")
        a = Application.objects.create(offer=o, student=etu, letter="x", coord_status="validee", ent_status="nouvelle", ref="CAN-027-0001")
        a2 = Application.objects.create(offer=o2, student=etu, letter="x", coord_status="validee", ent_status="nouvelle", ref="CAN-027-0002")
        day = (timezone.localdate() + timedelta(days=3)).isoformat()
        P = {"date": day, "start": "10:00", "end": "11:00", "mode": "site", "adresse": "12, avenue de la Justice, Gombe", "contact": "M. Ilunga",
             "note": "Merci de venir 15 minutes en avance avec une pièce d'identité."}
        self.client.force_authenticate(ent)
        r = self.client.post(f"/api/jobs/candidatures/{a.id}/", {"action": "ent", "status": "entretien", "appointment": {**P, "end": "10:05"}}, format="json")
        self.assertIn("15 minutes", r.data["detail"])
        r = self.client.post(f"/api/jobs/candidatures/{a.id}/", {"action": "ent", "status": "entretien", "appointment": P}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.assertTrue(r.data["app"]["ent"]["appointment_id"].startswith("sr-"))
        self.assertIn("Contact sur place : M. Ilunga", r.data["app"]["ent"]["interview"]["recap"])
        # l'autre entreprise ne peut pas convoquer le candidat sur le même créneau
        self.client.force_authenticate(ent2)
        r = self.client.post(f"/api/jobs/candidatures/{a2.id}/", {"action": "ent", "status": "entretien", "appointment": {**P, "start": "10:30", "end": "11:30"}}, format="json")
        self.assertIn("le candidat a déjà", r.data["detail"])
        sync = self.client.get("/api/jobs/sync/").data
        self.assertEqual(sync["appointments"], [])  # rendez-vous d'une autre entreprise : invisible
        self.assertEqual(len(sync["busy"]), 1)  # … mais le créneau du candidat est occupé
        self.client.force_authenticate(etu)
        self.assertEqual(len(self.client.get("/api/jobs/sync/").data["appointments"]), 1)
        rid = Appointment.objects.get().id
        self.client.force_authenticate(ent2)
        self.assertEqual(self.client.post(f"/api/jobs/rendez-vous/{rid}/annuler/", {"motif": "x"}, format="json").status_code, 400)
        self.client.force_authenticate(ent)
        self.assertEqual(self.client.post(f"/api/jobs/rendez-vous/{rid}/annuler/", {"motif": "Indisponibilité du jury."}, format="json").status_code, 200)
        self.assertEqual(Appointment.objects.get().status, "annule")
        self.assertTrue(Message.objects.filter(recipients=etu, subject="Rendez-vous annulé").exists())


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class MatriculeCarteTests(Base):
    def test_format_et_lettre_de_controle(self):
        from accounts.models import matricule_valid, new_matricule
        m = new_matricule()
        self.assertRegex(m, r"^ETU-\d{2}-\d{7}-[A-Z]$")
        self.assertTrue(matricule_valid(m))
        digits = m[7:14]
        typo = m[:7] + digits[1] + digits[0] + digits[2:] + m[14:]  # deux chiffres inversés
        if typo != m:
            self.assertFalse(matricule_valid(typo))
        self.assertFalse(matricule_valid(m[:-1] + ("A" if m[-1] != "A" else "B")))

    def test_carte_generee_au_depot_puis_payee(self):
        from accounts.inscriptions import confirm_cp, validate
        from paiements.models import Payment, Ticket
        from accounts.models import User
        etu = User.objects.create_user(email="etu@example.com", password="Motdepasse-Essai-2026", role="etudiant", first_name="Grâce", last_name="Mbuyi",
                                       postnom="Kanku", inscription="attente")
        self.assertIsNone(etu.matricule)  # demande de matricule envoyée à la Coordination
        self.client.force_authenticate(etu)
        self.assertEqual(self.client.get("/api/cohorte/carte/").data["step"], "matricule")
        validate(etu)
        etu.refresh_from_db()
        self.assertTrue(etu.matricule)
        self.assertEqual(self.client.get("/api/auth/me/").data["matricule_label"], etu.matricule)
        self.assertEqual(self.client.get("/api/cohorte/carte/").data["step"], "cohorte")
        p1 = self.client.post("/api/cohorte/piece/", {"kind": "identite", "file": SimpleUploadedFile("id.pdf", PDF)}, format="multipart").data["piece"]
        p2 = self.client.post("/api/cohorte/piece/", {"kind": "statut_acad", "file": SimpleUploadedFile("a.pdf", PDF)}, format="multipart").data["piece"]
        self.client.post("/api/cohorte/brouillon/", {"form": full_form(etu), "pieces": {"identite": p1, "statut_acad": p2, "cv": {"online": True}}}, format="json")
        self.assertEqual(self.client.post("/api/cohorte/deposer/", {"university_name": "UNIKIN"}, format="json").status_code, 200)
        c = self.client.get("/api/cohorte/carte/").data
        self.assertEqual((c["step"], c["card"]["paid"], c["card"]["matricule_label"]), ("paiement", False, f"{etu.matricule} · C1"))
        self.assertEqual(c["card"]["price"], "5000")
        r = self.client.post(f"/api/paiements/a/{c['card']['pay_code']}/pay/", {"method": "virement"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        pay = Payment.objects.get(pk=r.data["id"]) if "id" in r.data else Payment.objects.filter(user=etu).latest("created_at")
        from paiements import services as PS
        PS.confirm(pay.pk)
        self.assertTrue(Ticket.objects.filter(user=etu, activity__kind="carte", valid=True).exists())
        self.assertEqual(self.client.get("/api/cohorte/carte/").data["step"], "payee")
        self.assertFalse(c["card"]["cp_validated"])
        confirm_cp(etu)
        self.assertTrue(self.client.get("/api/cohorte/carte/").data["card"]["cp_validated"])
        # sans carte générée, on ne peut pas la payer
        other = make("autre@example.com")
        self.client.force_authenticate(other)
        self.assertEqual(self.client.post(f"/api/paiements/a/{c['card']['pay_code']}/pay/", {"method": "virement"}, format="json").status_code, 409)


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=TMP)
class PassageCohorteTests(Base):
    def deposit(self, u):
        self.client.force_authenticate(u)
        p1 = self.client.post("/api/cohorte/piece/", {"kind": "identite", "file": SimpleUploadedFile("id.pdf", PDF)}, format="multipart").data["piece"]
        p2 = self.client.post("/api/cohorte/piece/", {"kind": "statut_acad", "file": SimpleUploadedFile("a.pdf", PDF)}, format="multipart").data["piece"]
        self.client.post("/api/cohorte/brouillon/", {"form": full_form(u), "pieces": {"identite": p1, "statut_acad": p2, "cv": {"online": True}}}, format="json")
        r = self.client.post("/api/cohorte/deposer/", {}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        return r.data["dossier"]

    def test_cohorte_1_puis_cohorte_2(self):
        from cohorte.models import Cohort
        from .flow import auto_close_applications
        coord = make("coord@example.com", role=Role.COORDINATION)
        a, b = make("a@example.com"), make("b@example.com")
        for u in (a, b):
            u.first_name, u.last_name = "Grâce", "Mbuyi"
            u.save()
        da, db_ = self.deposit(a), self.deposit(b)
        self.assertEqual((da["ref"], db_["ref"], da["cohort"]["code"]), ("C1-027-0001", "C1-027-0002", "C1"))
        c1 = Cohort.objects.get(number=1)
        # a : admis ; b : non retenu
        for d, to in ((da, "admis"), (db_, "non_retenu")):
            from .models import Dossier
            Dossier.objects.filter(pk=d["srv"]).update(status=to)
        # Coordination : Cohorte 2 créée un an plus tard, ouverture refusée tant que C1 accepte les dépôts
        self.client.force_authenticate(coord)
        c2 = self.client.post("/api/cohorte/cohortes/", {}, format="json").data["cohort"]
        self.assertEqual((c2["number"], c2["year"], c2["apply_open"].isoformat() if hasattr(c2["apply_open"], "isoformat") else c2["apply_open"]), (2, "2027-2028", "2027-10-01"))
        self.assertIn("accepte déjà", self.client.patch(f"/api/cohorte/cohortes/{c2['id']}/", {"state": "candidatures"}, format="json").data["detail"])
        c1.apply_close = timezone.localdate() - timedelta(days=1)
        c1.save()
        self.assertEqual(auto_close_applications(), 1)  # clôture automatique des candidatures de la C1
        self.assertEqual(self.client.patch(f"/api/cohorte/cohortes/{c2['id']}/", {"state": "candidatures"}, format="json").status_code, 200)
        # b repostule : formulaire repris, nouvelle référence C2
        self.client.force_authenticate(b)
        mine = self.client.get("/api/cohorte/sync/").data["mine"]
        self.assertEqual((mine["status"], mine["cohort"]["code"], mine["form"]["B"]["filiere"]), ("brouillon", "C2", "Économie"))
        self.assertFalse(mine["form"]["F"]["honneur"])  # nouvelle déclaration sur l'honneur
        d2 = self.deposit(b)
        self.assertEqual(d2["ref"], "C2-028-0001")
        self.assertEqual(self.client.get("/api/auth/me/").data["matricule_label"].split(" · ")[1], "C2")
        # a (admis en C1) ne repostule pas et garde sa mention
        self.client.force_authenticate(a)
        self.assertEqual(self.client.get("/api/cohorte/sync/").data["mine"]["cohort"]["code"], "C1")
        self.assertIn("déjà admis", self.client.post("/api/cohorte/deposer/", {}, format="json").data["detail"])
        self.assertTrue(self.client.get("/api/auth/me/").data["matricule_label"].endswith("C1-A"))
        # Coordination : dossiers par cohorte
        self.client.force_authenticate(coord)
        s1 = self.client.get("/api/cohorte/sync/?cohorte=1").data
        s2 = self.client.get("/api/cohorte/sync/").data
        self.assertEqual((len(s1["list"]), s2["selected"], len(s2["list"]), len(s2["cohorts"])), (2, 2, 1, 2))
