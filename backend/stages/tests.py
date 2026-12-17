"""Phase 3b : stages académiques partagés (API /api/stages/…)."""
from datetime import timedelta

from django.test import override_settings
from django.utils import timezone

from accounts.models import Role
from accounts.tests import NO_THROTTLE, Base, make
from jobs.models import Application
from messaging.models import Message
from . import flow as F
from .models import Internship, StageCode

UNI = "Université de Kinshasa"
D = lambda n: (timezone.localdate() + timedelta(days=n)).isoformat()  # noqa: E731
LETTER = "Madame, Monsieur, " + "je souhaite effectuer mon stage académique dans votre structure. " * 3


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class StagesTests(Base):
    def setUp(self):
        super().setUp()
        self.etu = make("etu@example.com")
        self.etu.universite, self.etu.filiere, self.etu.first_name = UNI, "Économie", "Grâce"
        self.etu.save()
        self.dept = make("dept@example.com", role=Role.UNIVERSITE)
        self.dept.organisation = self.dept.universite = UNI
        self.dept.save()
        self.autre_dept = make("dept2@example.com", role=Role.UNIVERSITE)
        self.autre_dept.organisation = self.autre_dept.universite = "Université de Lubumbashi"
        self.autre_dept.save()
        self.e1, self.e2, self.e3 = (make(f"e{i}@example.com", role=Role.ENTREPRISE) for i in (1, 2, 3))
        for i, e in enumerate((self.e1, self.e2, self.e3), 1):
            e.organisation = f"Entreprise {i}"
            e.save()

    def as_(self, u):
        self.client.force_authenticate(u)

    def post(self, u, action, data, code=200):
        self.as_(u)
        r = self.client.post(f"/api/stages/{action}/", data, format="json")
        self.assertEqual(r.status_code, code, r.data)
        return r.data

    def sync(self, u):
        self.as_(u)
        return self.client.get("/api/stages/sync/").data

    def open_all(self):
        for e in (self.e1, self.e2):
            self.post(e, "disponibilite", {"open": True, "capacity": 3, "fields": ["Économie"]})

    def code(self):
        self.open_all()
        r = self.post(self.etu, "demande", {"company_choice_1_id": f"srv-u{self.e1.id}", "company_choice_2_id": f"srv-u{self.e2.id}", "debut": D(10), "fin": D(70)})
        return self.post(self.dept, "demande-valider", {"id": r["request"]["id"], "letter": {"encadreur": "Pr Mbuyi", "promotion": "L3"}, "sigle": "UNIKIN"})["code"]

    def test_disponibilite_puis_demande_puis_code(self):
        self.assertEqual(self.sync(self.etu)["available"], [])
        self.post(self.e1, "disponibilite", {"capacity": 500}, 400)
        self.open_all()
        self.assertEqual([c["name"] for c in self.sync(self.etu)["available"]], ["Entreprise 1", "Entreprise 2"])
        bad = self.post(self.etu, "demande", {"company_choice_1_id": f"srv-u{self.e1.id}", "company_choice_2_id": f"srv-u{self.e3.id}", "debut": D(10), "fin": D(70)}, 400)
        self.assertIn("n’accepte pas", bad["detail"])
        c = self.code()
        self.assertRegex(c["code"], r"^SA-UNIKIN-27[0-9A-Z]{6}-[0-9A-Z]$")
        self.assertEqual(F.check_char(c["code"].split("-")[2]), c["code"][-1])
        self.assertEqual(self.sync(self.etu)["requests"][0]["status"], "approved")
        self.assertIn("CODE D’AUTORISATION", self.sync(self.etu)["codes"][0]["letter_text"])
        self.assertEqual(len(self.sync(self.e1)["codes"]), 1)
        self.assertEqual(self.sync(self.e3)["codes"], [])
        self.assertEqual(self.sync(self.autre_dept)["codes"], [])  # autre établissement : rien
        self.assertTrue(Message.objects.filter(recipients=self.e2, subject__startswith="Autorisation de stage").exists())
        # une seule demande / un seul code actif à la fois
        again = self.post(self.etu, "demande", {"company_choice_1_id": f"srv-u{self.e1.id}", "company_choice_2_id": f"srv-u{self.e2.id}", "debut": D(10), "fin": D(70)}, 400)
        self.assertIn("déjà un code", again["detail"])

    def test_entreprise_valide_le_code_verrouille(self):
        c = self.code()
        self.post(self.e2, "decliner", {"id": c["id"], "motif": ""}, 400)
        self.post(self.e2, "decliner", {"id": c["id"], "motif": "Plus de place ce trimestre."})
        self.post(self.e3, "accueillir", {"id": c["id"], "debut": D(10), "fin": D(70), "maitre": "M. Ilunga"}, 400)
        r = self.post(self.e1, "accueillir", {"id": c["id"], "debut": D(10), "fin": D(70), "maitre": "M. Ilunga", "intitule": "Audit interne"})
        self.assertEqual(r["internship"]["ref"], "STG-027-0001")
        sc = StageCode.objects.get()
        self.assertEqual(sc.status, "validated_and_locked")
        self.post(self.e2, "accueillir", {"id": c["id"], "debut": D(10), "fin": D(70), "maitre": "X"}, 400)
        self.assertEqual(len(self.sync(self.dept)["ongoing"]), 1)
        th = self.sync(self.dept)["threads"]
        self.assertEqual(sorted(t["type"] for t in th), ["groupe", "individuel"])
        self.post(self.dept, "fil-envoyer", {"id": th[0]["id"], "body": "Bonjour, comment se passe le stage ?"})
        t = [x for x in self.sync(self.e1)["threads"] if x["id"] == th[0]["id"]][0]
        self.assertEqual(t["unread"], 1)
        self.post(self.e1, "fil-lu", {"id": t["id"]})
        self.assertEqual([x for x in self.sync(self.e1)["threads"] if x["id"] == th[0]["id"]][0]["unread"], 0)
        self.post(self.e2, "fil-envoyer", {"id": th[0]["id"], "body": "x"}, 400)  # fil d'une autre entreprise

    def test_candidature_avec_code_transmise_puis_retenue(self):
        c = self.code()
        self.as_(self.e1)
        o = self.client.post("/api/jobs/offres/", {"titre": "Stage audit", "contrat": "STAGE_ACA", "desc": "Stage d'audit interne et de contrôle des comptes de l'entreprise.",
                                                  "profil": "L3", "niveau_min": "bac3", "filieres": ["Économie"], "pays": "CD", "ville": "Kinshasa", "limite": D(20), "publish": True}, format="json").data["offer"]
        self.as_(self.etu)
        bad = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER, "code": c["code"][:-1] + ("A" if c["code"][-1] != "A" else "B")}, format="json")
        self.assertEqual(bad.status_code, 400)
        r = self.client.post("/api/jobs/candidatures/", {"offer": o["id"], "letter": LETTER, "code": c["code"]}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        a = Application.objects.get()
        self.assertEqual((a.coord_status, a.ent_status), ("validee", "nouvelle"))  # le code vaut lettre : Coordination validée d'office
        self.assertEqual(StageCode.objects.get().current_uses, 1)
        self.as_(self.e1)
        r = self.client.post(f"/api/jobs/candidatures/{a.id}/", {"action": "ent", "status": "retenue", "interview": {"recap": "Lundi 9 h, siège", "date": D(12)}}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(StageCode.objects.get().status, "validated_and_locked")
        it = Internship.objects.get()
        self.assertEqual((it.application_id, it.debut.isoformat()), (a.id, D(12)))

    def test_cotation_lot_validation_rectification(self):
        c = self.code()
        it = self.post(self.e1, "accueillir", {"id": c["id"], "debut": D(10), "fin": D(70), "maitre": "M. Ilunga"})["internship"]
        sc = {"savoir_etre": 7, "competences": 6.5, "initiative": 3}
        self.post(self.e1, "cotation", {"id": it["id"], "scores": {**sc, "initiative": 9}, "appreciations": {}}, 400)
        self.post(self.e1, "cotation", {"id": it["id"], "scores": sc, "appreciations": {"points_forts": "Rigueur"}})
        self.assertEqual(self.sync(self.e1)["internships"][0]["cotation"]["total"], 16.5)
        lot = self.post(self.e1, "lot", {"ids": [it["id"]]})
        self.assertEqual(lot["refs"], ["LOT-027-0001"])
        self.post(self.e1, "cotation", {"id": it["id"], "scores": sc, "appreciations": {"points_forts": "x"}}, 400)  # verrouillée
        rec = self.sync(self.dept)
        self.assertEqual((len(rec["received"]), rec["counts"]), (1, 1))
        self.post(self.e1, "rectification", {"id": it["id"], "motif": "saisie", "justification": "court", "proposed": sc}, 400)
        self.post(self.e1, "rectification", {"id": it["id"], "motif": "saisie", "justification": "Erreur de saisie sur l'initiative, la bonne note est 4 sur 4.", "proposed": {**sc, "initiative": 4}})
        rid = self.sync(self.dept)["rectifications"][0]["id"]
        self.post(self.autre_dept, "rectification-decider", {"id": rid, "approve": True}, 400)
        self.post(self.dept, "rectification-decider", {"id": rid, "approve": True, "hours": 48})
        self.assertEqual(Internship.objects.get().cotation["status"], "unlocked")
        r = self.post(self.e1, "cotation", {"id": it["id"], "scores": {**sc, "initiative": 4}, "appreciations": {"points_forts": "Rigueur"}})
        self.assertTrue(r["relocked"])
        cot = Internship.objects.get().cotation
        self.assertEqual((cot["status"], cot["total"]), ("transmitted_locked", 17.5))
        v = self.post(self.dept, "valider", {"ids": [it["id"]]})
        self.assertEqual(v["n"], 1)
        self.assertTrue(Message.objects.filter(recipients=self.etu, subject="Cotation de stage validée").exists())

    def test_rectification_expiree_reverrouillee(self):
        c = self.code()
        it = Internship.objects.get(pk=self.post(self.e1, "accueillir", {"id": c["id"], "debut": D(10), "fin": D(70), "maitre": "M"})["internship"]["srv"])
        it.cotation = {**it.cotation, "status": "unlocked", "unlock_until": (timezone.now() - timedelta(hours=1)).isoformat(), "scores": {}, "total": 12}
        it.save()
        self.sync(self.e1)
        self.assertEqual(Internship.objects.get().cotation["status"], "transmitted_locked")

    def test_revocation(self):
        c = self.code()
        self.post(self.autre_dept, "revoquer", {"id": c["id"], "motif": "x"}, 400)
        self.post(self.dept, "revoquer", {"id": c["id"], "motif": "Erreur d'entreprise"})
        self.assertEqual(self.sync(self.e1)["codes"], [])
        self.assertEqual(self.sync(self.etu)["codes"][0]["status"], "revoked")
