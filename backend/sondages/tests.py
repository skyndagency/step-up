"""Module Sondages : portée, anonymat, réponse unique, points et conseil, résultats, droits."""
from datetime import timedelta

from django.test import override_settings
from django.utils import timezone

from accounts.models import AuditLog, Inscription, Role, User
from accounts.tests import NO_THROTTLE, Base, make
from auditoires.models import AcademicYear, Auditoire, Membership
from notifications.models import Notification
from points import services as P
from points.models import Attente, Mouvement, PointFocal
from .models import Choix, Participation, Question, Sondage, TexteAutre

UNI = "Université de Kinshasa"
QUESTIONS = [{"texte": "Êtes-vous satisfait des cours ?", "choix": ["Oui", "Non"]},
             {"texte": "Que faut-il améliorer ?", "multiple": True, "autre": True, "choix": ["Horaires", "Salles", "Bibliothèque"]}]


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class SondagesTests(Base):
    def setUp(self):
        super().setUp()
        self.sup, self.coord = make("sup@x.cd", Role.SUPERADMIN), make("coord@x.cd", Role.COORDINATION)
        self.a, self.b, self.ext = make("a@x.cd"), make("b@x.cd"), make("ext@x.cd")
        User.objects.filter(pk__in=[self.a.pk, self.b.pk]).update(universite=UNI)
        User.objects.filter(pk=self.ext.pk).update(universite="UPN")
        for u in (self.a, self.b, self.ext):
            u.refresh_from_db()

    def appel(self, u, methode, chemin, body=None, code=200):
        self.client.force_authenticate(u)
        with self.captureOnCommitCallbacks(execute=True):
            r = getattr(self.client, methode)(f"/api/{chemin}", body if body is not None else {}, format="json") if methode != "get" else self.client.get(f"/api/{chemin}")
        self.assertEqual(r.status_code, code, (methode, chemin, r.data))
        return r.data

    def creer(self, u=None, code=201, **kw):
        return self.appel(u or self.coord, "post", "sondages/admin/", {"titre": "Vie étudiante", "questions": QUESTIONS, **kw}, code)

    def publier(self, **kw):
        d = self.creer(**kw)
        self.appel(self.coord, "post", f"sondages/admin/{d['id']}/publier/")
        return Sondage.objects.get(pk=d["id"])

    def corps(self, s, c1=(0,), c2=(0, 1), autre=""):
        q1, q2 = s.questions.all()
        return {"reponses": [{"question": q1.pk, "choix": [q1.choix.all()[i].pk for i in c1]}, {"question": q2.pk, "choix": [q2.choix.all()[i].pk for i in c2], "autre": autre}]}

    def repondre(self, u, s, code=201, **kw):
        return self.appel(u, "post", f"sondages/{s.pk}/repondre/", self.corps(s, **kw), code)

    def test_cycle_complet(self):
        d = self.creer()
        self.assertEqual(self.appel(self.a, "get", "sondages/")["sondages"], [])  # un brouillon ne se voit pas
        self.appel(self.a, "get", f"sondages/{d['id']}/", code=404)
        self.appel(self.coord, "post", f"sondages/admin/{d['id']}/publier/")
        s = Sondage.objects.get(pk=d["id"])
        self.assertTrue(Notification.objects.filter(user=self.a, link=f"#/sondages?id={s.pk}").exists())
        self.assertFalse(self.appel(self.a, "get", f"sondages/{s.pk}/")["resultats_visibles"])
        self.repondre(self.a, s, autre="La cantine")
        self.repondre(self.b, s, c1=(1,), c2=(1,))
        self.assertIn("déjà répondu", self.repondre(self.a, s, code=409)["detail"])
        x = self.appel(self.a, "get", f"sondages/{s.pk}/")
        self.assertTrue(x["repondu"])
        self.assertNotIn("participants", x)
        self.assertNotIn("voix", x["questions"][0]["choix"][0])  # pas de résultats avant la clôture
        self.appel(self.coord, "post", f"sondages/admin/{s.pk}/clore/")
        self.repondre(self.ext, s, code=409)
        x = self.appel(self.a, "get", f"sondages/{s.pk}/")
        self.assertEqual([c["voix"] for q in x["questions"] for c in q["choix"]], [1, 1, 1, 2, 0])
        self.assertEqual([c["part"] for c in x["questions"][1]["choix"]], [50, 100, 0])  # part des participants
        self.assertNotIn("textes", x["questions"][1])  # textes libres : Coordination seulement
        g = self.appel(self.coord, "get", f"sondages/admin/{s.pk}/")
        self.assertEqual((g["participants"], g["questions"][1]["textes"]), (2, ["La cantine"]))

    def test_anonymat(self):
        """Aucune table de réponses ne pointe vers un compte ou une participation, ni ne porte de date."""
        s = self.publier()
        self.repondre(self.a, s, autre="Mon avis")
        for m in (Question, Choix, TexteAutre):
            for f in m._meta.get_fields():
                if f.concrete:
                    self.assertNotIn(f.related_model, (User, Participation), f)
                    self.assertNotIn(f.get_internal_type(), ("DateField", "DateTimeField"), f)
        self.assertNotIn("Mon avis", " ".join(f"{x.action} {x.target} {x.detail}" for x in AuditLog.objects.all()))
        self.assertFalse(AuditLog.objects.filter(actor=self.a).exists())
        g = self.appel(self.coord, "get", f"sondages/admin/{s.pk}/")
        self.assertNotIn(self.a.email, str(g))

    def test_resultats_en_direct_apres_reponse(self):
        s = self.publier(resultats_direct=True)
        self.assertFalse(self.appel(self.a, "get", f"sondages/{s.pk}/")["resultats_visibles"])
        self.repondre(self.a, s)
        self.assertTrue(self.appel(self.a, "get", f"sondages/{s.pk}/")["resultats_visibles"])

    def test_reponses_invalides(self):
        s = self.publier()
        self.repondre(self.a, s, c1=(), code=422)
        self.repondre(self.a, s, c1=(0, 1), code=422)
        bon = self.corps(s)
        for faux in (None, "x", [], [None], [{"question": bon["reponses"][0]["question"], "choix": "x"}],
                     [bon["reponses"][0], {**bon["reponses"][1], "choix": [10 ** 9]}], [{**bon["reponses"][0], "choix": bon["reponses"][1]["choix"]}, bon["reponses"][1]]):
            self.appel(self.a, "post", f"sondages/{s.pk}/repondre/", {"reponses": faux}, 422)
        self.assertEqual((Participation.objects.count(), sum(c.voix for c in Choix.objects.all())), (0, 0))
        self.repondre(self.a, s, c2=(), autre="Le wifi")

    def test_formulaire(self):
        n = timezone.now()
        iso = lambda h: (n + timedelta(hours=h)).isoformat()
        for kw, champ in (({"titre": "x"}, "titre"), ({"questions": []}, "questions"), ({"questions": "x"}, "questions"), ({"questions": [None]}, "q0"),
                          ({"questions": [{"texte": "Oui ou non ?", "choix": ["Oui"]}]}, "q0"), ({"questions": [{"texte": "Oui ou non ?", "choix": ["Oui", "oui"]}]}, "q0"),
                          ({"points": 1001}, "points"), ({"points": -1}, "points"), ({"points": "²"}, "points"), ({"debut": iso(5), "fin": iso(4)}, "fin"), ({"fin": iso(-1)}, "fin"),
                          ({"debut": "2026-13-45T10:00"}, "debut"), ({"scope": "universite"}, "scope_value"), ({"scope": "auditoire", "scope_value": "999"}, "scope_value")):
            self.assertIn(champ, self.creer(code=422, **kw)["champs"], kw)
        self.assertEqual(Sondage.objects.count(), 0)

    def test_portee(self):
        aud = Auditoire.objects.create(year=AcademicYear.current(), university=UNI, filiere="Droit", promotion="l1")
        Membership.objects.create(auditoire=aud, student=self.b)
        uni, prom = self.publier(scope="universite", scope_value=UNI.replace("Kinshasa", "KINSHASA")), self.publier(titre="Promotion", scope="auditoire", scope_value=str(aud.pk))
        vus = {u.email: {x["id"] for x in self.appel(u, "get", "sondages/")["sondages"]} for u in (self.a, self.b, self.ext)}
        self.assertEqual(vus, {"a@x.cd": {uni.pk}, "b@x.cd": {uni.pk, prom.pk}, "ext@x.cd": set()})
        self.repondre(self.ext, uni, code=404)
        self.repondre(self.a, prom, code=404)
        self.assertFalse(Notification.objects.filter(user=self.ext).exists())

    def test_dates(self):
        n = timezone.now()
        s = self.publier(debut=(n + timedelta(hours=1)).isoformat(), fin=(n + timedelta(hours=2)).isoformat())
        self.assertIn("pas encore", self.repondre(self.a, s, code=409)["detail"])
        Sondage.objects.filter(pk=s.pk).update(debut=n - timedelta(hours=2), fin=n - timedelta(minutes=1))
        self.repondre(self.a, s, code=409)
        self.assertTrue(self.appel(self.a, "get", f"sondages/{s.pk}/")["resultats_visibles"])  # la date de fin clôt toute seule

    def test_publie_ne_change_plus(self):
        s = self.publier()
        A = f"sondages/admin/{s.pk}/"
        self.appel(self.coord, "put", A, {"titre": "Autre titre", "questions": QUESTIONS}, 409)
        self.appel(self.coord, "delete", A, code=409)
        self.appel(self.coord, "post", A + "publier/", code=409)
        self.appel(self.coord, "post", A + "annuler/")
        self.appel(self.coord, "post", A + "clore/", code=409)
        self.appel(self.a, "get", f"sondages/{s.pk}/", code=404)
        b = self.creer()
        self.assertEqual(self.appel(self.coord, "put", f"sondages/admin/{b['id']}/", {"titre": "Corrigé", "questions": QUESTIONS[:1]})["questions_count"], 1)
        self.appel(self.coord, "delete", f"sondages/admin/{b['id']}/", code=204)

    def budget(self, universite=""):
        b = self.appel(self.sup, "post", "points/gestion/budgets/", {"nom": "Budget", "total_points": 100, "universite": universite}, 201)
        self.appel(self.sup, "post", f"points/gestion/budgets/{b['id']}/envoyer/")

    def test_points_apres_deux_signatures(self):
        self.budget()
        d = self.creer(points=5)
        A, C = f"sondages/admin/{d['id']}/", f"points/gestion/conseil/sondage/{d['id']}/"
        r = self.appel(self.coord, "post", A + "publier/")
        self.assertEqual((r["statut"], r["conseil"]["conseil"]), ("BROUILLON", "PROPOSE"))
        self.assertEqual(self.appel(self.a, "get", "sondages/")["sondages"], [])
        self.appel(self.coord, "post", C, {"action": "accorder"}, 409)  # un seul côté ne suffit pas
        self.assertIn("5 points", self.appel(self.sup, "get", "points/gestion/conseil/")[0]["detail"])
        self.appel(self.sup, "post", C, {"action": "accorder"})
        s = Sondage.objects.get(pk=d["id"])
        self.assertEqual(s.statut, "PUBLIE")
        self.assertEqual(self.repondre(self.a, s), {"points": 5, "points_en_attente": 0})
        self.repondre(self.a, s, code=409)
        self.assertEqual(P.compte(self.a)["solde"], 5)
        self.assertEqual(Mouvement.objects.filter(membre=self.a, type="SONDAGE").count(), 1)
        self.appel(self.coord, "post", A + "clore/")
        for action in ("proposer", "accorder"):
            self.appel(self.sup, "post", C, {"action": action}, 409)  # le conseil ne rouvre pas un sondage clos

    def test_modifier_efface_les_signatures(self):
        d = self.creer(points=5)
        self.appel(self.coord, "post", f"sondages/admin/{d['id']}/publier/")
        self.appel(self.coord, "put", f"sondages/admin/{d['id']}/", {"titre": "Changé", "points": 900, "questions": QUESTIONS})
        self.appel(self.sup, "post", f"points/gestion/conseil/sondage/{d['id']}/", {"action": "accorder"}, 409)
        self.assertEqual(Sondage.objects.get(pk=d["id"]).statut, "BROUILLON")

    def test_sans_budget_les_points_attendent(self):
        d = self.creer(points=5)
        self.assertFalse(d["budget_pret"])
        self.appel(self.coord, "post", f"sondages/admin/{d['id']}/publier/")
        self.appel(self.sup, "post", f"points/gestion/conseil/sondage/{d['id']}/", {"action": "accorder"})
        self.assertEqual(self.repondre(self.a, Sondage.objects.get(pk=d["id"])), {"points": 0, "points_en_attente": 5})
        self.assertEqual(Attente.objects.get(membre=self.a).type, "SONDAGE")
        self.budget()
        P.verser_attentes()
        self.assertEqual(P.compte(self.a)["solde"], 5)

    def test_budget_d_une_universite(self):
        self.creer(code=403, points=5, scope="universite", scope_value=UNI)  # coordination générale : pas son budget
        PointFocal.objects.create(compte=self.coord, universite=UNI)
        self.creer(points=5, scope="universite", scope_value=UNI)
        self.creer(code=403, points=5)  # le budget de tout STEP-Up n'est pas à elle
        self.creer(scope="tous")  # sans points : libre

    def test_droits(self):
        self.creer(u=self.a, code=403)
        self.appel(self.coord, "get", "sondages/", code=403)
        s = self.publier()
        User.objects.filter(pk=self.a.pk).update(inscription=Inscription.ATTENTE)
        self.appel(User.objects.get(pk=self.a.pk), "get", "sondages/", code=403)
        m = make("membre@x.cd", Role.COORDINATION)
        User.objects.filter(pk=m.pk).update(team_of=self.coord, tasks=["coord.sond.view"])
        m = User.objects.get(pk=m.pk)
        self.appel(m, "get", "sondages/admin/")
        self.appel(m, "post", f"sondages/admin/{s.pk}/clore/", code=403)
