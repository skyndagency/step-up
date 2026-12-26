"""Tests du module Points : les règles du module d'origine (export/module-points/serveur/essai/tests.js), plus les liens avec STEP-Up."""
from datetime import timedelta

from django.db import connection, transaction
from django.db.utils import DatabaseError
from django.test import override_settings
from django.utils import timezone

from accounts import inscriptions
from accounts.models import Inscription, Role, Statut, User, UserSession
from accounts.tests import NO_THROTTLE, Base, make
from notifications.models import Notification
from paiements import services as paiements
from paiements.models import Activity, Payment, Ticket
from . import services as S
from .models import Attente, Budget, Journal, LigneFigee, Mouvement, PointFocal, Profil

RATES = {**NO_THROTTLE, "DEFAULT_THROTTLE_RATES": {k: None for k in ("login", "register", "scan", "payment")}}


@override_settings(REST_FRAMEWORK=RATES)
class PointsBase(Base):
    UNI = "Université de Kinshasa"

    def setUp(self):
        super().setUp()
        self.sup, self.adm = make("sup@x.cd", Role.SUPERADMIN), make("coord@x.cd", Role.COORDINATION)
        self.a, self.b, self.c = make("a@x.cd"), make("b@x.cd"), make("c@x.cd")
        User.objects.filter(pk__in=[self.a.pk, self.b.pk, self.c.pk]).update(universite=self.UNI)
        for u in (self.a, self.b, self.c):
            u.refresh_from_db()
        PointFocal.objects.create(compte=self.adm, universite=self.UNI)

    def appel(self, u, methode, chemin, body=None):
        self.client.force_authenticate(u)
        chemin, _, q = chemin.partition("?")
        r = getattr(self.client, methode.lower())(f"/api/points{chemin}/" + (f"?{q}" if q else ""), body if body is not None else {}, format="json") \
            if methode != "GET" else self.client.get(f"/api/points{chemin}/" + (f"?{q}" if q else ""))
        return r

    def ok(self, u, methode, chemin, body=None):
        r = self.appel(u, methode, chemin, body)
        self.assertIn(r.status_code, (200, 201, 202), (methode, chemin, r.data))
        return r.data

    def refus(self, code, u, methode, chemin, body=None, texte=""):
        r = self.appel(u, methode, chemin, body)
        self.assertEqual(r.status_code, code, (methode, chemin, r.data))
        self.assertIn(texte, str(r.data.get("detail", "")))
        return r.data

    def solde(self, u):
        return S.compte(u)["solde"]

    def budget(self, universite=UNI, total=1000, **kw):
        """Forfait attribué par STEP-Up, ouvert avec son barème de base."""
        b = self.ok(self.sup, "POST", "/gestion/budgets", {"nom": "Projet principal", "total_points": total, "universite": universite, **kw})
        self.assertEqual(self.ok(self.sup, "POST", f"/gestion/budgets/{b['id']}/envoyer")["statut"], "OUVERT")
        self.bud = Budget.objects.get(pk=b["id"])
        return self.bud

    def conseil(self, type, x):
        """La coordination propose, STEP-Up donne le second accord : c'est en ligne."""
        c = f"/gestion/conseil/{type}/{x['id']}"
        self.ok(self.adm, "POST", c, {"action": "proposer"})
        self.assertEqual(self.ok(self.sup, "POST", c, {"action": "accorder"})["conseil"], "APPROUVE")
        return x

    def seance(self, **kw):
        return self.conseil("seance", self.ok(self.adm, "POST", "/gestion/seances", {"titre": "Échange", "budget": 100000, **kw}))

    def donner(self, u, n):
        """Bonus avec double validation au-delà du seuil."""
        r = self.ok(self.adm, "POST", "/gestion/points/ajustements", {"matricule": u.matricule, "points": n, "motif": "Bonus de test"})
        if r.get("attente"):
            self.ok(self.sup, "POST", f"/gestion/points/ajustements/{r['id']}/decision", {"valider": True})

    def evenement(self, **kw):
        return self.conseil("evenement", self.ok(self.adm, "POST", "/gestion/evenements", {"titre": "Réunion test", "points": 3, **kw}))

    def entrer(self, ev, u, tarif="POINTS"):
        return self.appel(self.adm, "POST", "/controle/pointer", {"evenement": ev["id"], "membre": u.pk, "tarif": tarif})


class DroitsTests(PointsBase):
    def test_acces(self):
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get("/api/points/espace/points/").status_code, 401)
        self.assertEqual(self.ok(self.a, "GET", "/moi")["membre"]["matricule"], self.a.matricule)
        self.refus(403, self.a, "GET", "/gestion/budgets")
        self.refus(403, self.a, "GET", "/controle/evenements")
        self.refus(403, self.adm, "GET", "/espace/points")
        self.assertFalse(self.ok(self.adm, "GET", "/gestion/budgets")["peut_fixer"])
        x = make("attente@x.cd")
        User.objects.filter(pk=x.pk).update(inscription=Inscription.ATTENTE)
        self.refus(403, User.objects.get(pk=x.pk), "GET", "/espace/points", texte="pas encore validée")

    def test_equipe_limitee_a_ses_taches(self):
        m = make("scan@x.cd", Role.COORDINATION)
        m.team_of, m.tasks = self.adm, ["coord.points.scan"]
        m.save()
        self.ok(m, "GET", "/controle/evenements")
        self.refus(403, m, "GET", "/gestion/missions")
        g = self.ok(m, "GET", "/moi")["gestionnaire"]
        self.assertEqual((g["admin"], g["super"], g["controle"]), (False, False, True))
        m.tasks = ["coord.points.view"]
        m.save()
        self.ok(m, "GET", "/gestion/missions")
        self.refus(403, m, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 5})
        self.refus(403, m, "GET", "/gestion/guichet?matricule=X")

    def test_toutes_les_lectures(self):
        self.budget()
        mi = self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 5})
        op = self.ok(self.adm, "POST", "/gestion/opportunites", {"titre": "Stage"})
        se = self.ok(self.adm, "POST", "/gestion/seances", {"titre": "Échange", "taux": 100, "budget": 1000})
        for u in ("/gestion/missions", f"/gestion/missions/{mi['id']}/participants", "/gestion/evenements", "/gestion/activites", "/gestion/informations",
                  "/gestion/opportunites", f"/gestion/opportunites/{op['id']}/candidats", "/gestion/seances", f"/gestion/seances/{se['id']}/beneficiaires",
                  "/gestion/conversions", "/gestion/conseil", "/gestion/focaux", "/gestion/regles", "/gestion/paliers", "/gestion/points/ajustements", "/gestion/points/parametres",
                  f"/gestion/points/membre?matricule={self.a.matricule}", f"/gestion/guichet?matricule={self.a.matricule}", "/gestion/budgets", "/gestion/budgets/actions",
                  f"/gestion/budgets/{self.bud.pk}", f"/gestion/budgets/{self.bud.pk}/journal", f"/gestion/budgets/{self.bud.pk}/attente"):
            self.ok(self.sup, "GET", u)
        for u in ("points", "missions", "evenements-payants", "opportunites", "paiements-points", "invitations"):
            self.ok(self.a, "GET", "/espace/" + u)
        self.refus(404, self.adm, "PATCH", "/gestion/evenements/99999999999999999999", {"ouvert": True})

    def test_formulaires_invalides(self):
        self.budget()
        for chemin, d in (("/gestion/missions", {"titre": "Mission", "points_base": "abc"}), ("/gestion/missions", {"titre": "M", "points_base": 5}),
                          ("/gestion/missions", {"titre": "Mission", "points_base": 5, "date_debut": "2026-12-31", "date_fin": "2026-12-01"}),
                          ("/gestion/evenements", {"titre": "Réunion", "points": 1e30}), ("/gestion/seances", {"titre": "Échange", "mode_echange": "PAQUET"}),
                          ("/gestion/regles", {"titre": "Règle", "condition": "RIEN", "seuil": 1, "points": 1})):
            r = self.refus(422, self.adm, "POST", chemin, d)
            self.assertTrue(r["champs"], chemin)


class ConseilTests(PointsBase):
    def test_deux_signatures_puis_mise_en_ligne(self):
        m = self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 5})
        c, g = f"/gestion/conseil/mission/{m['id']}", f"/gestion/missions/{m['id']}"
        self.refus(409, self.adm, "PATCH", g, {"statut": "OUVERTE"}, "conseil")
        self.refus(409, self.sup, "PATCH", g, {"statut": "OUVERTE"}, "conseil")
        self.assertEqual(self.ok(self.adm, "POST", c, {"action": "proposer"})["conseil"], "PROPOSE")
        self.refus(409, self.adm, "POST", c, {"action": "accorder"})  # un seul côté ne suffit pas
        self.assertEqual(self.ok(self.a, "GET", "/espace/missions"), [])
        self.assertTrue(self.ok(self.sup, "GET", "/gestion/conseil")[0]["a_signer"])
        self.assertFalse(self.ok(self.adm, "GET", "/gestion/conseil")[0]["a_signer"])
        self.ok(self.sup, "POST", c, {"action": "accorder"})
        self.assertEqual(self.ok(self.a, "GET", "/espace/missions")[0]["statut"], "OUVERTE")
        self.refus(409, self.sup, "PATCH", g, {"points_base": 50}, "ne changent plus")
        self.ok(self.adm, "PATCH", g, {"lieu": "Lemba"})

    def test_step_up_propose_la_coordination_accorde(self):
        e = self.ok(self.sup, "POST", "/gestion/evenements", {"titre": "Réunion", "points": 3, "universite": self.UNI})
        c = f"/gestion/conseil/evenement/{e['id']}"
        self.ok(self.sup, "POST", c, {"action": "proposer"})
        self.refus(409, self.sup, "PATCH", f"/gestion/evenements/{e['id']}", {"ouvert": True}, "conseil")
        self.assertEqual(self.ok(self.adm, "POST", c, {"action": "accorder"})["conseil"], "APPROUVE")
        self.assertTrue(self.ok(self.adm, "GET", "/controle/evenements")[0]["ouvert"])

    def test_refus_et_modification_effacent_les_accords(self):
        m = self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 5})
        c = f"/gestion/conseil/mission/{m['id']}"
        self.ok(self.adm, "POST", c, {"action": "proposer"})
        self.refus(422, self.sup, "POST", c, {"action": "refuser"})
        self.assertEqual(self.ok(self.sup, "POST", c, {"action": "refuser", "motif": "Trop peu de points"})["conseil"], "REFUSE")
        self.ok(self.adm, "POST", c, {"action": "proposer"})
        self.assertEqual(self.ok(self.adm, "PATCH", f"/gestion/missions/{m['id']}", {"points_base": 8})["conseil"], "BROUILLON")
        self.refus(409, self.sup, "POST", c, {"action": "accorder"})

    def test_chaque_universite_chez_elle(self):
        autre, etu = make("coord2@x.cd", Role.COORDINATION), make("d@x.cd")
        User.objects.filter(pk=etu.pk).update(universite="ISC Gombe")
        etu.refresh_from_db()
        m = self.conseil("mission", self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 5}))
        self.assertEqual(self.ok(etu, "GET", "/espace/missions"), [])
        self.refus(404, etu, "POST", f"/espace/missions/{m['id']}/participer")
        x = self.ok(self.sup, "POST", "/gestion/missions", {"titre": "Pour l’ISC", "points_base": 5, "universite": "ISC Gombe"})
        self.refus(409, self.sup, "POST", f"/gestion/conseil/mission/{x['id']}", {"action": "proposer"}, "Désignez")
        self.refus(403, autre, "POST", "/gestion/focaux", {"compte": autre.pk, "universite": "ISC Gombe"})
        self.ok(self.sup, "POST", "/gestion/focaux", {"compte": autre.pk, "universite": "ISC Gombe"})
        self.ok(self.sup, "POST", f"/gestion/conseil/mission/{x['id']}", {"action": "proposer"})
        self.refus(404, self.adm, "POST", f"/gestion/conseil/mission/{x['id']}", {"action": "accorder"})
        self.refus(403, autre, "PATCH", f"/gestion/missions/{m['id']}", {"statut": "FERMEE"})
        self.assertEqual([y["id"] for y in self.ok(autre, "GET", "/gestion/missions")], [x["id"]])
        self.refus(403, autre, "GET", f"/gestion/points/membre?matricule={self.a.matricule}")
        self.budget()
        self.refus(404, autre, "GET", f"/gestion/budgets/{self.bud.pk}")


class BudgetTests(PointsBase):
    def test_universite_propose_step_up_valide(self):
        b = self.ok(self.adm, "POST", "/gestion/budgets", {"nom": "Projet", "total_points": 100, "universite": "Autre université"})
        self.assertEqual(b["universite"], self.UNI)
        B = f"/gestion/budgets/{b['id']}"
        self.assertEqual(self.ok(self.adm, "POST", B + "/envoyer")["statut"], "A_CONFIRMER")
        self.refus(403, self.adm, "POST", B + "/valider")
        self.refus(403, self.adm, "PUT", B, {"total_points": 5000})
        self.assertTrue(any(x["type"] == "budget" and x["a_signer"] for x in self.ok(self.sup, "GET", "/gestion/conseil")))
        self.assertEqual(self.ok(self.sup, "POST", B + "/valider")["statut"], "OUVERT")
        self.refus(403, self.adm, "PUT", B, {"total_points": 5000})
        self.assertTrue(self.ok(self.adm, "GET", B)["lignes"])

    def test_budget_de_step_up_reserve(self):
        libre = make("libre@x.cd", Role.COORDINATION)
        self.refus(403, libre, "POST", "/gestion/budgets", {"nom": "Pirate"}, "rattaché")
        b = self.budget(universite="")
        self.refus(403, self.adm, "PUT", f"/gestion/budgets/{b.pk}", {"total_points": 5})
        self.refus(403, self.adm, "POST", f"/gestion/budgets/{b.pk}/clore")

    def test_sans_budget_les_points_attendent(self):
        e = self.evenement()
        r = self.entrer(e, self.a)
        self.assertEqual((r.status_code, r.data["en_attente"], self.solde(self.a)), (201, True, 0))
        self.assertEqual(self.ok(self.a, "GET", "/espace/points")["attente"], 3)
        self.budget(universite="ISC Gombe")
        self.assertEqual(self.solde(self.a), 0)  # le budget d'une autre université ne paie pas
        self.budget()
        self.assertEqual((self.solde(self.a), S.compte(self.a)["attente"]), (3, 0))
        S.verser_attentes()
        self.assertEqual(self.solde(self.a), 3)

    def test_demande_de_points_accordee_verse_l_attente(self):
        self.budget(total=4)
        e = self.evenement()
        for u in (self.a, self.b):
            self.entrer(e, u)
        self.assertEqual((self.solde(self.a), self.solde(self.b)), (3, 0))
        R = f"/gestion/budgets/{self.bud.pk}/recharges"
        self.ok(self.adm, "POST", R, {"points": 10, "motif": "Beaucoup de présents"})
        self.refus(409, self.adm, "POST", R, {"points": 10})
        x = self.ok(self.sup, "GET", f"/gestion/budgets/{self.bud.pk}")["recharges"][0]
        self.refus(403, self.adm, "POST", f"/gestion/budgets/recharges/{x['id']}/decision", {"accorder": True})
        self.ok(self.sup, "POST", f"/gestion/budgets/recharges/{x['id']}/decision", {"accorder": True})
        self.assertEqual(self.solde(self.b), 3)
        self.bud.refresh_from_db()
        self.assertEqual(self.bud.total_points, 14)

    def test_note_corrigee_pendant_l_attente(self):
        m = self.conseil("mission", self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission", "points_base": 10}))
        self.ok(self.a, "POST", f"/espace/missions/{m['id']}/participer")
        self.ok(self.adm, "POST", f"/gestion/missions/{m['id']}/decision", {"statut": "RETENU", "membres": [self.a.pk]})
        for note in ("CONFORME", "PARTIEL"):
            self.ok(self.adm, "POST", f"/gestion/missions/{m['id']}/notes", {"notes": [{"membre": self.a.pk, "note": note}]})
        self.assertEqual(Attente.objects.get().points, 5)
        self.budget()
        self.assertEqual(self.solde(self.a), 5)

    def test_lignes(self):
        b = self.ok(self.sup, "POST", "/gestion/budgets", {"nom": "Projet", "total_points": 100})
        l = self.ok(self.sup, "GET", f"/gestion/budgets/{b['id']}")["lignes"][0]
        self.ok(self.sup, "PUT", f"/gestion/budgets/lignes/{l['id']}", {"plafond": 80})
        self.refus(422, self.sup, "POST", f"/gestion/budgets/{b['id']}/lignes", {"nom": "Trop", "plafond": 50}, "Il reste 20")
        n = self.ok(self.sup, "POST", f"/gestion/budgets/{b['id']}/lignes", {"nom": "Ligne", "plafond": 20})
        self.refus(422, self.sup, "POST", f"/gestion/budgets/{b['id']}/regles", {"action": "RIEN", "points": 1, "ligne_id": l["id"]})
        self.refus(422, self.sup, "PUT", f"/gestion/budgets/{b['id']}", {"total_points": 50}, "réduisez-les")
        self.ok(self.sup, "POST", f"/gestion/budgets/{b['id']}/deplacer", {"de": l["id"], "vers": n["id"], "points": 10})
        self.refus(409, self.sup, "DELETE", f"/gestion/budgets/lignes/{l['id']}")

    def test_budget_qui_finit_le_plus_tot(self):
        premier = self.budget()
        self.budget(nom="Projet court", fin=(timezone.localdate() + timedelta(days=5)).isoformat())
        self.donner(self.a, 5)
        self.assertEqual(Mouvement.objects.get().budget, self.bud)
        Budget.objects.filter(pk=self.bud.pk).update(fin=timezone.localdate() - timedelta(days=1))
        self.donner(self.a, 5)
        self.assertEqual(Mouvement.objects.latest("id").budget, premier)

    def test_plafonds_par_membre(self):
        self.budget()
        regle = self.bud.regles.get(action="PRESENCE")
        self.ok(self.sup, "PUT", f"/gestion/budgets/regles/{regle.pk}", {"plafond_jour": 4})
        self.assertEqual(self.entrer(self.evenement(), self.a).data["points"], 3)
        self.assertEqual(self.entrer(self.evenement(titre="Seconde"), self.a).data["points"], 1)
        self.assertEqual(self.entrer(self.evenement(titre="Troisième"), self.a).data["points"], 0)
        self.assertEqual(self.solde(self.a), 4)

    def test_aucune_valeur_en_argent(self):
        self.budget()
        self.donner(self.a, 5)
        for u, chemin in ((self.a, "/espace/points"), (self.sup, f"/gestion/budgets/{self.bud.pk}"), (self.sup, "/gestion/budgets")):
            self.assertNotIn("valeur", str(self.ok(u, "GET", chemin)))

    def test_grand_livre_et_journal_figes(self):
        self.budget()
        self.donner(self.a, 10)
        m = Mouvement.objects.get()
        m.points = 999
        for f in (m.save, m.delete, lambda: Mouvement.objects.update(points=999), Journal.objects.first().save):
            self.assertRaises(LigneFigee, f)
        for sql in ("UPDATE points_mouvement SET points = 999", "UPDATE points_journal SET detail = 'x'"):
            with self.assertRaisesMessage(DatabaseError, "ne se modifie pas"), transaction.atomic(), connection.cursor() as c:
                c.execute(sql)

    def test_suppression_des_comptes(self):
        """Un administrateur supprimé : les lignes restent, sans auteur. Un étudiant supprimé : ses lignes partent avec lui."""
        self.budget()
        self.donner(self.a, 10)
        self.adm.delete()
        self.assertIsNone(Mouvement.objects.get().par)
        self.a.delete()
        self.assertFalse(Mouvement.objects.exists())


class GagnerTests(PointsBase):
    def setUp(self):
        super().setUp()
        self.budget()

    def test_presence_une_seule_fois(self):
        ev = self.evenement()
        self.assertEqual(self.entrer(ev, self.a).data["points"], 3)
        self.assertEqual(self.entrer(ev, self.a).status_code, 409)
        self.assertEqual(self.solde(self.a), 3)

    def test_mission(self):
        mi = self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission test", "points_base": 20, "places": 1})
        p = f"/espace/missions/{mi['id']}/participer"
        self.refus(409, self.a, "POST", p)
        self.conseil("mission", mi)
        for u in (self.a, self.b, self.c):
            self.ok(u, "POST", p)
        self.ok(self.c, "DELETE", p)
        D, N = f"/gestion/missions/{mi['id']}/decision", f"/gestion/missions/{mi['id']}/notes"
        self.refus(409, self.adm, "POST", D, {"statut": "RETENU", "membres": [self.a.pk, self.b.pk]}, "Trop de participants")
        self.ok(self.adm, "POST", D, {"statut": "RETENU", "membres": [self.a.pk]})
        self.refus(409, self.a, "DELETE", p)
        self.ok(self.adm, "POST", N, {"notes": [{"membre": self.a.pk, "note": "EXCELLENT"}]})
        self.assertEqual(self.solde(self.a), 25)
        self.ok(self.adm, "POST", N, {"notes": [{"membre": self.a.pk, "note": "PARTIEL"}]})
        self.assertEqual(self.solde(self.a), 10)
        self.assertEqual(len(self.ok(self.adm, "POST", N, {"notes": [{"membre": self.b.pk, "note": "CONFORME"}]})["refus"]), 1)
        self.refus(409, self.adm, "PATCH", f"/gestion/missions/{mi['id']}", {"points_base": 30})
        self.assertEqual(self.ok(self.a, "GET", "/espace/missions")[0]["mes_points"], 10)

    def test_informations(self):
        self.donner(self.a, 9)
        inf = lambda **x: self.ok(self.adm, "POST", "/gestion/informations", {"matricule": self.a.matricule.lower(), "reference": "INF-1", **x})["points_total"]
        self.assertEqual(inf(fiabilite="VRAIE", importance=4), 20)
        self.assertEqual(inf(fiabilite="PARTIELLE", importance=1), 3)  # 2,5 arrondi à 3
        self.assertEqual(self.solde(self.a), 12)
        self.assertEqual(inf(fiabilite="FAUSSE"), -5)
        self.assertEqual(self.solde(self.a), 4)
        self.refus(409, self.adm, "POST", "/gestion/informations", {"matricule": self.b.matricule, "reference": "INF-1", "fiabilite": "VRAIE"})
        self.ok(self.adm, "POST", "/gestion/informations", {"matricule": self.c.matricule, "reference": "INF-2", "fiabilite": "FAUSSE"})
        self.assertEqual(S.compte(self.c)["cumul"], 0)

    def test_ajustements(self):
        A = "/gestion/points/ajustements"
        self.refus(422, self.adm, "POST", A, {"matricule": self.a.matricule, "points": 5, "motif": ""})
        self.ok(self.adm, "POST", A, {"matricule": self.b.matricule, "points": -10, "motif": "Sanction test"})
        self.assertEqual(self.solde(self.b), 0)
        j = self.ok(self.adm, "POST", A, {"matricule": self.b.matricule, "points": 200, "motif": "Gros bonus"})
        self.assertTrue(j["attente"])
        self.assertEqual(self.solde(self.b), 0)
        self.refus(403, self.adm, "POST", f"{A}/{j['id']}/decision", {"valider": True})
        self.ok(self.sup, "POST", f"{A}/{j['id']}/decision", {"valider": True})
        self.refus(409, self.sup, "POST", f"{A}/{j['id']}/decision", {"valider": True})
        x = S.compte(self.b)
        self.assertEqual((x["solde"], x["niveau"], x["suivant"]["manque"]), (200, "Engagé", 300))

    def test_recompense_une_seule_fois(self):
        self.entrer(self.evenement(), self.a)
        r = self.ok(self.adm, "POST", "/gestion/regles", {"titre": "Première présence", "condition": "PRESENCES", "seuil": 1, "points": 7})
        R = f"/gestion/regles/{r['id']}"
        self.assertEqual(self.ok(self.adm, "GET", R + "/apercu"), {"membres": 1, "points": 7})
        self.refus(409, self.adm, "POST", R + "/activer", texte="conseil")
        self.conseil("recompense", r)
        self.assertEqual(self.solde(self.a), 10)
        self.ok(self.adm, "POST", R + "/arreter")
        self.assertEqual(self.ok(self.adm, "POST", R + "/activer")["verses"], 0)
        self.assertEqual(self.solde(self.a), 10)
        self.entrer(self.evenement(titre="Autre"), self.b)  # versée toute seule ensuite
        self.assertEqual(self.solde(self.b), 10)

    def test_score(self):
        self.donner(self.a, 40)
        self.assertEqual(S.detail_score(self.a)["score"], 40)
        for i, f in enumerate(("VRAIE", "FAUSSE")):
            S.evaluer_information(self.a, f"R{i}", f, universite=self.UNI)
        d = S.detail_score(self.a)
        self.assertEqual((d["fiabilite"], d["recents"], d["score"]), (50, 40, 20))

    def test_notification(self):
        with self.captureOnCommitCallbacks(execute=True):
            self.donner(self.a, 10)
        self.assertEqual(Notification.objects.get(user=self.a).title, "+10 point(s)")


class StepUpTests(PointsBase):
    """Liens avec le reste de STEP-Up : parrainage, validation d'inscription, billets d'activité."""

    def setUp(self):
        super().setUp()
        self.budget()

    def nouveau(self, email="filleul@x.cd"):
        u = make(email)
        User.objects.filter(pk=u.pk).update(inscription=Inscription.ATTENTE, matricule=None)
        return User.objects.get(pk=u.pk)

    def inviter(self):
        code = self.ok(self.a, "GET", "/espace/invitations")["code"]
        f = self.nouveau()
        self.ok(f, "POST", "/espace/parrain", {"code": code.lower()})
        return f

    def etat(self):
        x = self.ok(self.a, "GET", "/espace/invitations")
        return x["camarades"][0]["etat"], x["rouges"], x["verts"], x["verses"], self.solde(self.a)

    def activer(self, u, semaines=4):
        for k in range(semaines):
            x = UserSession.objects.create(user=u, last_seen=timezone.now() - timedelta(days=7 * k + 1))
            UserSession.objects.filter(pk=x.pk).update(started_at=timezone.now() - timedelta(days=7 * k + 2))

    def test_invitation_rouge_vert_puis_versee(self):
        self.budget(universite="")
        f = self.inviter()
        self.assertEqual(self.etat(), ("ROUGE", 1, 0, 0, 0))
        inscriptions.validate(f, self.adm)
        self.assertEqual(self.etat()[0], "ROUGE")  # la Coordination ne suffit pas : c'est le CP qui confirme
        inscriptions.confirm_cp(f, self.adm)
        self.assertEqual(self.etat(), ("VERT", 0, 1, 0, 0))
        User.objects.filter(pk=f.pk).update(cp_validated_at=timezone.now() - timedelta(days=31))
        self.assertEqual(self.etat()[0], "VERT")  # inactif : le point reste bloqué
        self.activer(f, 3)
        self.assertEqual(self.etat()[0], "VERT")  # connecté, mais sans participation
        Profil.objects.create(user=self.nouveau("petit@x.cd"), parrain=f)  # il invite à son tour : actif
        self.assertEqual(self.etat(), ("VERSE", 0, 0, 1, 1))
        S.tick()
        self.assertEqual(self.solde(self.a), 1)

    def test_invitation_attend_le_budget_de_step_up(self):
        f = self.inviter()
        inscriptions.validate(f, self.adm)
        inscriptions.confirm_cp(f, self.adm)
        User.objects.filter(pk=f.pk).update(cp_validated_at=timezone.now() - timedelta(days=31))
        self.activer(f)
        self.entrer(self.evenement(universite=""), self.b)
        Profil.objects.create(user=self.nouveau("petit@x.cd"), parrain=f)
        self.assertEqual(self.etat()[0], "BUDGET")
        self.budget(universite="")
        self.assertEqual(self.etat(), ("VERSE", 0, 0, 1, 1))

    def test_regles_du_rattachement(self):
        P = "/espace/parrain"
        self.refus(422, self.b, "POST", P, {"matricule": self.b.matricule})
        self.refus(422, self.a, "POST", P, {"matricule": self.b.matricule}, "après vous")
        self.refus(404, self.b, "POST", P, {"code": "INCONNU"})
        self.ok(self.b, "POST", P, {"matricule": self.a.matricule.lower()})
        self.refus(409, self.b, "POST", P, {"matricule": self.a.matricule})
        User.objects.filter(pk=self.c.pk).update(date_joined=timezone.now() - timedelta(days=40))
        self.refus(422, User.objects.get(pk=self.c.pk), "POST", P, {"matricule": self.a.matricule}, "nouvelle inscription")

    def test_lien_public(self):
        code = self.ok(self.a, "GET", "/espace/invitations")["code"]
        self.client.force_authenticate(None)
        self.assertEqual(list(self.client.get(f"/api/points/invitation/{code}/").data), ["prenom"])
        self.assertEqual(self.client.get("/api/points/invitation/RIEN/").status_code, 404)

    def test_confirmation_jamais_bloquee(self):
        from unittest.mock import patch
        f = self.inviter()
        with patch("points.services.prevenir", side_effect=RuntimeError), self.assertLogs("points.services", "ERROR"):
            self.assertTrue(inscriptions.confirm_cp(f, self.adm))

    def billet(self, act):
        p = Payment.objects.create(activity=act, user=self.a, amount=0, currency="CDF", method="gratuit", status="confirmed")
        return Ticket.objects.create(activity=act, user=self.a, payment=p)

    def test_billet_scanne_donne_la_presence(self):
        act = Activity.objects.create(title="Atelier CV", price=0, created_by=self.adm)
        t = self.billet(act)
        self.evenement(titre="Atelier CV", points=5, activite=act.pk)
        self.assertEqual(paiements.scan(act, t.code, self.adm)["result"], "ok")
        self.assertEqual(self.solde(self.a), 5)
        self.assertEqual(paiements.scan(act, t.code, self.adm)["result"], "already")
        self.assertEqual(self.solde(self.a), 5)

    def test_billet_sans_budget_entre_quand_meme(self):
        act = Activity.objects.create(title="Atelier", price=0, created_by=self.adm)
        t = self.billet(act)
        self.evenement(points=5, activite=act.pk)
        self.ok(self.sup, "POST", f"/gestion/budgets/{self.bud.pk}/clore")
        self.assertEqual(paiements.scan(act, t.code, self.adm)["result"], "ok")
        t.refresh_from_db()
        self.assertTrue(t.scanned_at)
        self.assertEqual(self.solde(self.a), 0)

    def test_code_de_carte(self):
        ev = self.evenement()
        for code, moyen in ((f"{self.a.matricule} · C1", "CARTE"), (self.a.matricule.lower(), "MATRICULE")):
            r = self.ok(self.adm, "POST", "/controle/chercher", {"code": code, "evenement": ev["id"], "moyen": moyen})
            self.assertEqual((r["id"], r["moyen"], r["deja"]), (self.a.pk, moyen, False))

    def test_compte_suspendu_n_entre_pas(self):
        User.objects.filter(pk=self.a.pk).update(statut=Statut.SUSPENDU)
        self.assertEqual(self.entrer(self.evenement(), self.a).status_code, 409)

    def test_payer(self):
        self.donner(self.a, 12)
        self.assertEqual(S.payer(self.a, 10, "BILLET-9", "Billet concert")["solde"], 2)
        self.assertTrue(S.payer(self.a, 10, "BILLET-9", "Billet concert")["deja"])
        self.assertRaises(S.Refus, S.payer, self.b, 10, "BILLET-9", "Billet concert")
        self.assertRaises(S.Refus, S.payer, self.a, 10, "BILLET-10", "Billet")
        self.assertEqual(self.solde(self.a), 2)


class EchangerTests(PointsBase):
    def setUp(self):
        super().setUp()
        self.budget()
        self.donner(self.a, 50)

    def test_tarif_avec_ou_sans_points(self):
        self.refus(422, self.adm, "POST", "/gestion/evenements", {"titre": "Concert", "type": "PAYANT", "points": 10, "prix_argent": 5000, "reste_argent": 5000})
        ev = self.evenement(titre="Concert", type="PAYANT", categorie="SPECTACLE", points=30, prix_argent=50000, reste_argent=20000, places=2)
        t = self.ok(self.c, "GET", "/espace/evenements-payants")["evenements"][0]["tarifs"]
        self.assertEqual([(x["points"], x["argent"], x["possible"]) for x in t], [(30, 20000, False), (0, 50000, True)])
        self.assertEqual(self.entrer(ev, self.c).status_code, 409)
        self.assertEqual(self.entrer(ev, self.c, "ARGENT").data["montant"], 50000)
        r = self.entrer(ev, self.a).data
        self.assertEqual((r["points"], r["montant"]), (-30, 20000))
        self.assertEqual(self.entrer(ev, self.a).status_code, 409)
        x = S.compte(self.a)
        self.assertEqual((x["solde"], x["cumul"], x["niveau"]), (20, 50, "Actif"))
        self.assertIn("complet", self.entrer(ev, self.b, "ARGENT").data["detail"])
        self.assertEqual(next(e for e in self.ok(self.adm, "GET", "/gestion/evenements") if e["id"] == ev["id"])["argent_recu"], 70000)

    def test_payant_sans_tarif_en_argent(self):
        ev = self.evenement(type="PAYANT", points=30)
        self.refus(409, self.adm, "POST", "/controle/pointer", {"evenement": ev["id"], "membre": self.a.pk, "tarif": "ARGENT"}, "sans points")

    def test_la_mission_paye_ses_presents(self):
        """Les points se cumulent ; la mission X peut payer plus tard, seulement ses présents, au plus les points gagnés là, une fois."""
        m = self.conseil("mission", self.ok(self.adm, "POST", "/gestion/missions", {"titre": "Mission X", "points_base": 10}))
        for u in (self.a, self.b, self.c):
            self.ok(u, "POST", f"/espace/missions/{m['id']}/participer")
        self.ok(self.adm, "POST", f"/gestion/missions/{m['id']}/decision", {"statut": "RETENU", "membres": [self.a.pk, self.b.pk, self.c.pk]})
        self.ok(self.adm, "POST", f"/gestion/missions/{m['id']}/notes", {"notes": [{"membre": self.a.pk, "note": "CONFORME"}, {"membre": self.b.pk, "note": "ABSENT"}]})
        self.donner(self.b, 40)
        self.assertEqual(self.solde(self.a), 60)
        self.refus(422, self.adm, "POST", "/gestion/seances", {"titre": "Paie", "taux": 800, "budget": 100000, "beneficiaires": "MISSION"})
        s = self.seance(titre="La mission X paye", taux=800, beneficiaires="MISSION", mission=m["id"])
        E, d = "/espace/paiements-points", {"seance": s["id"], "numero": "0812345678"}
        for u in (self.b, self.c):  # absent, puis retenu mais pas noté
            self.assertEqual(self.ok(u, "GET", E)["seances"], [])
            self.refus(409, u, "POST", E, {**d, "points": 5}, "présents")
        self.refus(409, self.a, "POST", E, {**d, "points": 11}, "insuffisants")
        self.assertEqual(self.ok(self.a, "POST", E, {**d, "points": 10})["montant"], 8000)
        s2 = self.seance(titre="Encore", taux=5000, beneficiaires="MISSION", mission=m["id"])
        self.refus(409, self.a, "POST", E, {**d, "seance": s2["id"], "points": 1}, "insuffisants")

    def test_campagne_une_seule_fois(self):
        s = self.seance(mode_echange="PAQUET", paquet_points=2, paquet_montant=20000)
        E, d = "/espace/paiements-points", {"seance": s["id"], "paquets": 1, "numero": "0812345678"}
        self.refus(409, self.a, "POST", E, {**d, "paquets": 2}, "Maximum")
        v = self.ok(self.a, "POST", E, d)
        self.ok(self.adm, "POST", f"/gestion/conversions/{v['reference']}/decision", {"payer": True, "transaction_ref": "MM12345"})
        self.refus(409, self.a, "POST", E, d, "Maximum")
        self.assertEqual(self.ok(self.a, "GET", E)["seances"][0]["paquets_possibles"], 0)

    def test_campagne_validee_en_conseil(self):
        self.refus(422, self.adm, "POST", "/gestion/seances", {"titre": "Sans enveloppe", "taux": 100})
        s = self.ok(self.adm, "POST", "/gestion/seances", {"titre": "Échange", "taux": 100, "budget": 1000})
        self.assertEqual(self.ok(self.a, "GET", "/espace/paiements-points")["seances"], [])
        self.refus(409, self.adm, "PATCH", f"/gestion/seances/{s['id']}", {"ouverte": True}, "conseil")

    def test_opportunite(self):
        self.donner(self.c, 40)
        o = self.ok(self.adm, "POST", "/gestion/opportunites", {"titre": "Stage", "type": "STAGE", "seuil": 10, "mise": 15})
        G, P = f"/gestion/opportunites/{o['id']}", f"/espace/opportunites/{o['id']}/postuler"
        self.conseil("opportunite", o)
        self.refus(409, self.b, "POST", P, texte="Il vous manque 15")
        for u in (self.a, self.c):
            self.ok(u, "POST", P)
        self.refus(409, self.a, "POST", P)
        self.refus(409, self.adm, "PATCH", G, {"mise": 5})
        self.assertEqual((S.compte(self.a)["solde"], S.compte(self.a)["reserve"]), (35, 15))
        self.ok(self.c, "DELETE", P)
        self.assertEqual(self.solde(self.c), 40)
        self.ok(self.c, "POST", P)
        self.ok(self.adm, "POST", G + "/decision", {"statut": "RETENU", "membres": [self.a.pk]})
        self.ok(self.adm, "PATCH", G, {"statut": "FERMEE"})
        self.ok(self.adm, "PATCH", G, {"statut": "CLOTUREE"})
        self.assertEqual((self.solde(self.a), S.compte(self.a)["reserve"], self.solde(self.c)), (35, 0, 40))

    def test_seance_en_ligne(self):
        s = self.seance(mode_echange="PAQUET", paquet_points=10, paquet_montant=5000, paquets_max=2, budget=12000)
        E, d = "/espace/paiements-points", {"seance": s["id"], "paquets": 1, "numero": "+243 812 345 678", "operateur": "M-Pesa"}
        self.refus(422, self.a, "POST", E, {**d, "numero": ""})
        self.assertEqual(self.ok(self.a, "GET", E)["seances"][0]["paquets_possibles"], 2)
        v = self.ok(self.a, "POST", E, d)
        self.assertEqual((v["montant"], S.compte(self.a)["reserve"], self.solde(self.a)), (5000, 10, 40))
        self.refus(409, self.a, "POST", E, d, "déjà une demande")
        D = f"/gestion/conversions/{v['reference']}/decision"
        self.refus(422, self.adm, "POST", D, {"payer": True})
        self.ok(self.adm, "POST", D, {"payer": True, "transaction_ref": "MM12345"})
        self.refus(409, self.adm, "POST", D, {"payer": True, "transaction_ref": "MM12345"})
        self.assertEqual((self.solde(self.a), S.compte(self.a)["reserve"]), (40, 0))
        self.donner(self.c, 40)
        v = self.ok(self.c, "POST", E, d)
        self.refus(409, self.a, "DELETE", f"{E}/{v['reference']}")
        self.ok(self.adm, "POST", f"/gestion/conversions/{v['reference']}/decision", {"payer": False, "motif": "Numéro faux"})
        self.assertEqual(self.solde(self.c), 40)
        self.ok(self.adm, "POST", "/gestion/guichet", {"membre": self.c.pk, "seance": s["id"], "paquets": 1})
        self.assertEqual(self.solde(self.c), 30)
        self.refus(409, self.a, "POST", E, d, "budget de cette campagne est épuisé")
        paye = self.ok(self.sup, "GET", f"/gestion/budgets/{self.bud.pk}")["budget"]["paye"]
        self.assertEqual(paye, {"points": 20, "montant": 10000, "membres": 2})

    def test_seance_reservee(self):
        s = self.ok(self.adm, "POST", "/gestion/seances", {"titre": "Réservée", "taux": 100, "min_points": 5, "max_points": 20, "beneficiaires": "DESIGNES", "budget": 100000})
        E, d = "/espace/paiements-points", {"seance": s["id"], "points": 10, "numero": "0812345678"}
        r = self.ok(self.adm, "POST", f"/gestion/seances/{s['id']}/beneficiaires", {"matricules": [self.a.matricule, "INCONNU"]})
        self.assertEqual((r["ajoutes"], r["inconnus"]), (1, ["INCONNU"]))
        self.conseil("seance", s)
        self.refus(409, self.adm, "POST", f"/gestion/seances/{s['id']}/beneficiaires", {"matricules": [self.b.matricule]}, "ne change plus")
        self.donner(self.c, 40)
        self.assertEqual(self.ok(self.c, "GET", E)["seances"], [])
        self.refus(409, self.c, "POST", E, d, "réservée")
        self.assertEqual(self.ok(self.a, "GET", E)["seances"][0]["echangeables"], 50)
        self.refus(409, self.a, "POST", E, {**d, "points": 3}, "Minimum")
        self.refus(409, self.a, "POST", E, {**d, "points": 25}, "Maximum")
        self.assertEqual(self.ok(self.a, "POST", E, d)["montant"], 1000)
        self.ok(self.adm, "PATCH", f"/gestion/seances/{s['id']}", {"ouverte": False})
        self.assertEqual(self.ok(self.a, "GET", E)["seances"], [])
