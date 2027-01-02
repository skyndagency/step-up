"""API des budgets de points.
STEP-Up fixe seul le budget de la plateforme. Chaque université propose le sien, le super administrateur le valide ;
sinon il lui attribue un forfait. Budget → lignes (plafonds) → barème (règles).
Un point n'a pas de valeur en argent. Tout approvisionnement verse aussitôt les points en attente."""
from django.db import transaction
from django.db.models import Count, F, Max, Q, Sum
from django.utils import timezone
from rest_framework.response import Response

from accounts import team
from accounts.models import Role
from accounts.verrou import chacun_son_tour
from universites import espace
from . import conseil as K
from . import services as S
from .models import ACTIONS, DEPENSES, Attente, BaremeRegle, Budget, BudgetLigne, Conversion, Journal, Mouvement, Recharge
from .outils import Champs, Gestion, nombre, trouver
from .services import Refus
from .views import CREE

GAIN = ~Q(type__in=DEPENSES)
CHAMPS = ("id", "universite", "nom", "description", "debut", "fin", "total_points", "source", "alerte_pct", "statut", "cree_le", "ouvert_le", "clos_le")


def journal(request, budget, action, detail=""):
    Journal.objects.create(par=request.user, budget=budget, action=action, detail=str(detail)[:1000])


def sans(v):
    return "sans plafond" if v is None else v


def pour_cent(n, total):
    return S.arrondi(100 * n / total) if total else None


def fixe_les_budgets(u):
    return u.role == Role.SUPERADMIN and team.can(u, "admin.points.budget")


def peut_modifier(u, b):
    """STEP-Up à tout moment ; une université, seulement tant que son budget n'est pas envoyé."""
    return b.statut != "CLOS" and (fixe_les_budgets(u) or (b.statut == "BROUILLON" and bool(b.universite) and K.cote(u) == "COORD"
                                                          and K.meme(S.portee(u), b.universite) and team.can(u, "coord.points.manage")))


def attentes(universite):
    return Attente.objects.filter(espace.filtre("universite", universite), verse_le=None)


def budget_dict(b, u):
    a = Mouvement.objects.filter(budget=b).filter(GAIN).aggregate(d=Sum("points"), m=Count("membre", distinct=True))
    d = a["d"] or 0
    return {**{k: getattr(b, k) for k in CHAMPS}, "distribue": d, "membres": a["m"], "attente": attentes(b.universite).count(),
            "reste": None if b.total_points is None else max(0, b.total_points - d), "pourcentage": pour_cent(d, b.total_points),
            "peut_modifier": peut_modifier(u, b), "peut_demander": b.statut == "OUVERT" and bool(b.universite) and K.cote(u) == "COORD" and K.meme(S.portee(u), b.universite)}


class GestionBudget(Gestion):
    """Après chaque changement réussi, les points en attente que le budget couvre désormais sont versés."""

    def finalize_response(self, request, response, *args, **kwargs):
        if request.method != "GET" and response.status_code < 300:
            S.verser_attentes()
        return super().finalize_response(request, response, *args, **kwargs)


def reparti(b, sauf=None):
    return b.lignes.exclude(pk=sauf).aggregate(s=Sum("plafond"))["s"] or 0


def champs_budget(data, b=None):
    c = Champs(data, **({k: getattr(b, k) for k in CHAMPS} if b else {}))
    f = {"nom": c.texte("nom", 120, 3, "Nom du budget obligatoire"), "description": c.texte("description", 1000), "source": c.texte("source", 160),
         "total_points": c.entier("total_points", 0, 1_000_000_000, "Total de points invalide"),
         "alerte_pct": c.entier("alerte_pct", 1, 100, "Entre 1 et 100 %", defaut=80)}
    f["debut"], f["fin"] = c.periode("debut", "fin")
    return c, f


def ouvert_a_la_modification(pk, u):
    chacun_son_tour("budget", pk)  # deux lignes ajoutées ensemble ne dépassent pas le total
    b = visible(pk, u)
    if b.statut == "CLOS":
        raise Refus("Budget clos : il ne se modifie plus")
    if not peut_modifier(u, b):
        raise Refus("Seul le super administrateur de STEP-Up modifie ce budget. Votre université peut demander des points supplémentaires.", 403)
    return b


def visible(pk, u):
    b = K.visibles(u, Budget.objects.filter(pk=pk)).first()
    if not b:
        raise Refus("Budget introuvable", 404)
    return b


DEFAUT = (("MISSION", None), ("PRESENCE", None), ("SONDAGE", None), ("PALIER", None), ("INFORMATION", 5), ("AJUSTEMENT", None))


def bareme_de_base(b, par):
    """Un budget fonctionne dès sa création : une ligne et les règles habituelles ; à affiner si besoin."""
    l = BudgetLigne.objects.create(budget=b, nom="Toutes les actions", plafond=b.total_points, ordre=1)
    for action, points in DEFAUT + (() if b.universite else (("RECOMMANDATION", 1),)):
        BaremeRegle.objects.create(budget=b, ligne=l, action=action, points=points, cree_par=par)


def ouvrir(b, par):
    b.statut, b.ouvert_par, b.ouvert_le = "OUVERT", par, timezone.now()
    b.save()


class BudgetsView(GestionBudget):
    def get(self, request):
        L = sorted(K.visibles(request.user, Budget.objects).order_by("universite", F("debut").desc(nulls_last=True), "-id"), key=lambda b: b.statut == "CLOS")
        return Response({"budgets": [budget_dict(b, request.user) for b in L], "peut_fixer": fixe_les_budgets(request.user), "universite": S.portee(request.user),
                         "attentes": [{"universite": x["universite"], "n": x["n"], "points": x["p"]} for x in K.visibles(request.user, Attente.objects.filter(verse_le=None))
                                      .values("universite").annotate(n=Count("id"), p=Sum("points"))]})

    @transaction.atomic
    def post(self, request):
        u = request.user
        c, f = champs_budget(request.data)
        f["universite"] = K.universite_choisie(c, u)
        c.fin()
        if K.cote(u) == "COORD" and not f["universite"]:
            raise Refus("Votre compte n’est pas encore rattaché à une université : demandez-le au super administrateur", 403)
        if K.cote(u) == "STEPUP" and not fixe_les_budgets(u):
            raise Refus("Vous n’avez pas la tâche « budgets de points »", 403)
        b = Budget.objects.create(cree_par=u, **f)
        bareme_de_base(b, u)
        journal(request, b, "BUDGET_CREE", f"{sans(b.total_points)} points")
        return Response(budget_dict(b, u), status=CREE)


class ActionsView(Gestion):
    def get(self, request):
        return Response({"actions": [{"code": k, **a} for k, a in ACTIONS.items()]})


def ligne_dict(l):
    d = S.distribue(l.budget, l)
    return {"id": l.id, "nom": l.nom, "plafond": l.plafond, "distribue": d, "nb_regles": l.regles.filter(statut="ACTIVE").count(),
            "reste": None if l.plafond is None else max(0, l.plafond - d), "pourcentage": pour_cent(d, l.plafond)}


def regle_dict(r):
    a = r.mouvements.aggregate(p=Sum("points"), m=Count("membre", distinct=True))
    return {**{k: getattr(r, k) for k in ("id", "action", "points", "plafond_jour", "plafond_mois", "plafond_total", "debut", "fin", "statut", "ligne_id")},
            **ACTIONS[r.action], "ligne_nom": r.ligne.nom, "verses": a["p"] or 0, "membres": a["m"]}


class BudgetView(GestionBudget):
    """Suivi commun : STEP-Up et la coordination voient les mêmes chiffres."""

    def get(self, request, pk):
        u = request.user
        b = visible(pk, u)
        att = attentes(b.universite).aggregate(n=Count("id"), p=Sum("points"))
        paye = Conversion.objects.filter(espace.filtre("seance__universite", b.universite), statut="PAYEE").aggregate(p=Sum("points"), a=Sum("montant"), m=Count("membre", distinct=True))
        return Response({
            "budget": {**budget_dict(b, u), "reparti": reparti(b), "paye": {"points": paye["p"] or 0, "montant": paye["a"] or 0, "membres": paye["m"]},
                       "demande_par_nom": S.nom(b.demande_par), "ouvert_par_nom": S.nom(b.ouvert_par)},
            "lignes": [ligne_dict(l) for l in b.lignes.select_related("budget")],
            "regles": [regle_dict(r) for r in b.regles.select_related("ligne").order_by("ligne__ordre", "id")],
            "recharges": [{"id": x.id, "points": x.points, "motif": x.motif, "statut": x.statut, "par_nom": S.nom(x.demande_par), "le": x.demande_le} for x in b.recharges.select_related("demande_par").order_by("-id")[:50]],
            "attente": {"n": att["n"], "p": att["p"] or 0}, "peut_modifier": peut_modifier(u, b), "peut_valider": b.statut == "A_CONFIRMER" and fixe_les_budgets(u),
            "a_envoyer": b.statut == "BROUILLON" and peut_modifier(u, b)})

    @transaction.atomic
    def put(self, request, pk):
        b = ouvert_a_la_modification(pk, request.user)
        c, f = champs_budget(request.data, b)
        if f["total_points"] is not None:
            d, r, l = S.distribue(b), reparti(b), b.lignes.first()
            if b.lignes.count() == 1 and l.plafond is not None and f["total_points"] >= S.distribue(b, l):
                BudgetLigne.objects.filter(pk=l.pk).update(plafond=f["total_points"])  # une seule ligne : elle suit le total
                r = f["total_points"]
            if f["total_points"] < d:
                c.erreur("total_points", f"Déjà {d} points distribués : le total ne peut pas être plus petit")
            elif f["total_points"] < r:
                c.erreur("total_points", f"Les lignes se partagent déjà {r} points : réduisez-les d’abord")
        c.fin()
        avant = b.total_points
        Budget.objects.filter(pk=pk).update(**f)
        b.refresh_from_db()
        if avant != b.total_points:
            journal(request, b, "BUDGET_TOTAL", f"{sans(avant)} → {sans(b.total_points)} points")
        else:
            journal(request, b, "BUDGET_MODIFIE")
        return Response(budget_dict(b, request.user))


class CycleView(GestionBudget):
    """envoyer (l'université propose ; STEP-Up ouvre directement) · valider, refuser, clore (super administrateur)."""

    @transaction.atomic
    def post(self, request, pk, action):
        b, u = visible(pk, request.user), request.user
        if action != "envoyer" and not fixe_les_budgets(u) and not (action == "refuser" and K.meme(S.portee(u), b.universite)):
            raise Refus("Seul le super administrateur de STEP-Up décide des budgets", 403)
        return Response(getattr(self, action)(request, b))

    def envoyer(self, request, b):
        u = request.user
        if b.statut != "BROUILLON":
            raise Refus("Ce budget est déjà envoyé ou ouvert")
        if not peut_modifier(u, b):
            raise Refus("Ce budget n’est pas celui de votre université", 403)
        if not b.regles.filter(statut="ACTIVE").exists():
            raise Refus("Ajoutez au moins une règle active au barème", 422)
        if fixe_les_budgets(u):  # budget de STEP-Up, ou forfait attribué à une université
            ouvrir(b, u)
            journal(request, b, "BUDGET_OUVERT", f"Forfait attribué à {b.universite}" if b.universite else "Budget de STEP-Up")
            if b.universite:
                S.prevenir(S.responsables(b.universite, "COORD"), f"Budget de points attribué : {b.nom}", f"{sans(b.total_points)} points pour vos étudiants.", "#/coord/points?tab=budgets", u)
            return {"statut": b.statut, "message": "Budget ouvert : les points en attente sont versés."}
        b.statut, b.demande_par = "A_CONFIRMER", u
        b.save()
        journal(request, b, "BUDGET_PROPOSE", f"{sans(b.total_points)} points")
        S.prevenir(S.responsables(b.universite, "STEPUP"), f"Budget à valider : {b.nom}", f"{b.universite} propose {sans(b.total_points)} points.", "#/coord/points?tab=conseil", u)
        return {"statut": b.statut, "message": "Budget envoyé : STEP-Up doit le valider."}

    def valider(self, request, b):
        if b.statut != "A_CONFIRMER":
            raise Refus("Rien à valider")
        ouvrir(b, request.user)
        journal(request, b, "BUDGET_OUVERT", "Proposition de l’université validée par STEP-Up")
        S.prevenir(S.responsables(b.universite, "COORD"), f"Budget validé : {b.nom}", "Vos étudiants peuvent gagner des points.", "#/coord/points?tab=budgets", request.user)
        return {"statut": b.statut, "message": "Budget ouvert : les points en attente sont versés."}

    def refuser(self, request, b):
        if b.statut != "A_CONFIRMER":
            raise Refus("Rien à refuser")
        b.statut = "BROUILLON"
        b.save()
        motif = str(request.data.get("motif") or "").strip()[:300]
        journal(request, b, "BUDGET_A_REVOIR", motif)
        if K.cote(request.user) == "STEPUP":
            S.prevenir(S.responsables(b.universite, "COORD"), f"Budget à revoir : {b.nom}", motif, "#/coord/points?tab=budgets", request.user)
        return {"statut": b.statut}

    def clore(self, request, b):
        if b.statut != "OUVERT":
            raise Refus("Seul un budget ouvert se clôt")
        b.statut, b.clos_par, b.clos_le = "CLOS", request.user, timezone.now()
        b.save()
        journal(request, b, "BUDGET_CLOS", f"{S.distribue(b)} points distribués")
        return {"statut": b.statut}


# ─────────────── Points supplémentaires ───────────────

def ajouter_points(request, b, n, detail):
    """Approvisionne un budget ouvert : le total monte, et sa ligne unique avec lui (sinon, à répartir dans les lignes)."""
    if b.statut != "OUVERT":
        raise Refus("Seul un budget ouvert s’approvisionne")
    if b.total_points is None:
        raise Refus("Ce budget est sans plafond")
    Budget.objects.filter(pk=b.pk).update(total_points=F("total_points") + n)
    if b.lignes.count() == 1:
        b.lignes.filter(plafond__isnull=False).update(plafond=F("plafond") + n)
    journal(request, b, "BUDGET_APPROVISIONNE", f"+{n} points. {detail}")


class RechargesView(GestionBudget):
    """L'université demande des points ; le super administrateur en ajoute directement."""

    @transaction.atomic
    def post(self, request, pk):
        b, u = visible(pk, request.user), request.user
        c = Champs(request.data)
        n, motif = c.entier("points", 1, 1_000_000_000, "Nombre de points invalide", requis=True), c.texte("motif", 300)
        c.fin()
        if fixe_les_budgets(u):
            ajouter_points(request, b, n, motif)
            return Response({"message": f"{n} points ajoutés : les points en attente sont versés."})
        if not (b.universite and K.cote(u) == "COORD" and K.meme(S.portee(u), b.universite)):
            raise Refus("Ce budget n’est pas celui de votre université", 403)
        if b.statut != "OUVERT":
            raise Refus("Seul un budget ouvert s’approvisionne")
        if b.recharges.filter(statut="EN_ATTENTE").exists():
            raise Refus("Une demande attend déjà la réponse de STEP-Up")
        Recharge.objects.create(budget=b, points=n, motif=motif, demande_par=u)
        journal(request, b, "POINTS_DEMANDES", f"+{n} points. {motif}")
        S.prevenir(S.responsables(b.universite, "STEPUP"), f"Points demandés : {b.nom}", f"{b.universite} demande {n} points. {motif}", "#/coord/points?tab=conseil", u)
        return Response({"message": "Demande envoyée à STEP-Up."}, status=CREE)


class DecisionRechargeView(GestionBudget):
    @transaction.atomic
    def post(self, request, pk):
        if not fixe_les_budgets(request.user):
            raise Refus("Seul le super administrateur de STEP-Up décide des budgets", 403)
        x, oui = trouver(Recharge, pk, "Demande introuvable"), request.data.get("accorder") is True
        if not Recharge.objects.filter(pk=pk, statut="EN_ATTENTE").update(statut="ACCORDEE" if oui else "REFUSEE", traite_par=request.user, traite_le=timezone.now()):
            raise Refus("Déjà traitée")
        if oui:
            ajouter_points(request, x.budget, x.points, "Demande de l’université accordée")
        else:
            journal(request, x.budget, "POINTS_REFUSES", f"{x.points} points")
        S.prevenir(S.responsables(x.budget.universite, "COORD"), f"Demande de points {'accordée' if oui else 'refusée'}", f"{x.points} points · {x.budget.nom}", "#/coord/points?tab=budgets", request.user)
        return Response({"ok": True})


# ─────────────── Lignes ───────────────

def champs_ligne(request, b, l=None):
    c = Champs(request.data, **({"nom": l.nom, "plafond": l.plafond} if l else {}))
    nom, plafond = c.texte("nom", 120, 3, "Nom de la ligne obligatoire"), c.entier("plafond", 0, msg="Plafond invalide")
    if plafond is not None:
        if l and plafond < S.distribue(b, l):
            c.erreur("plafond", f"Déjà {S.distribue(b, l)} points distribués sur cette ligne")
        if b.total_points is not None:
            r = reparti(b, l.pk if l else None)
            if r + plafond > b.total_points:
                c.erreur("plafond", f"Il reste {max(0, b.total_points - r)} points à répartir dans ce budget")
    c.fin()
    return nom, plafond


class LignesView(GestionBudget):
    @transaction.atomic
    def post(self, request, pk):
        b = ouvert_a_la_modification(pk, request.user)
        nom, plafond = champs_ligne(request, b)
        l = BudgetLigne.objects.create(budget=b, nom=nom, plafond=plafond, ordre=(b.lignes.aggregate(m=Max("ordre"))["m"] or 0) + 1)
        journal(request, b, "LIGNE_CREEE", f"{nom} : {sans(plafond)}")
        return Response(ligne_dict(l), status=CREE)


class LigneView(GestionBudget):
    @transaction.atomic
    def put(self, request, pk):
        l = trouver(BudgetLigne, pk, "Ligne introuvable")
        b, avant = ouvert_a_la_modification(l.budget_id, request.user), l.plafond
        l.nom, l.plafond = champs_ligne(request, b, l)
        l.save()
        if avant != l.plafond:
            journal(request, b, "LIGNE_PLAFOND", f"{l.nom} : {sans(avant)} → {sans(l.plafond)}")
        return Response(ligne_dict(l))

    @transaction.atomic
    def delete(self, request, pk):
        l = trouver(BudgetLigne, pk, "Ligne introuvable")
        ouvert_a_la_modification(l.budget_id, request.user)
        if l.mouvements.exists() or l.regles.exists():
            raise Refus("Cette ligne a déjà des règles ou des points : réduisez son plafond au lieu de la supprimer")
        journal(request, l.budget, "LIGNE_SUPPRIMEE", l.nom)
        l.delete()
        return Response({"ok": True})


class DeplacerView(GestionBudget):
    """Déplace des points d'une ligne à l'autre (le total du budget ne change pas)."""

    @transaction.atomic
    def post(self, request, pk):
        b = ouvert_a_la_modification(pk, request.user)
        c = Champs(request.data)
        n = c.entier("points", 1, msg="Nombre de points invalide", requis=True)
        c.fin()
        L = {l.pk: l for l in b.lignes.select_for_update()}
        de, vers = L.get(nombre(request.data.get("de"))), L.get(nombre(request.data.get("vers")))
        if not de or not vers:
            raise Refus("Ligne introuvable", 404)
        if de == vers:
            raise Refus("Choisissez deux lignes différentes", 422)
        if de.plafond is None or vers.plafond is None:
            raise Refus("Les deux lignes doivent avoir un plafond", 422)
        libre = max(0, de.plafond - S.distribue(b, de))
        if n > libre:
            raise Refus(f"La ligne « {de.nom} » n’a que {libre} points non distribués", 422)
        BudgetLigne.objects.filter(pk=de.pk).update(plafond=F("plafond") - n)
        BudgetLigne.objects.filter(pk=vers.pk).update(plafond=F("plafond") + n)
        journal(request, b, "LIGNE_DEPLACEMENT", f"{n} points : « {de.nom} » → « {vers.nom} »")
        return Response({"ok": True})


# ─────────────── Barème ───────────────

CHAMPS_REGLE = ("ligne_id", "points", "plafond_jour", "plafond_mois", "plafond_total", "debut", "fin", "statut")


def champs_regle(request, b, r=None):
    c = Champs(request.data, **({k: getattr(r, k) for k in CHAMPS_REGLE} if r else {}))
    action = r.action if r else c.choix("action", ACTIONS, "")
    if not action:
        c.erreur("action", "Action inconnue")
    f = {"statut": c.choix("statut", ["ARRETEE"], "ACTIVE")}
    fixe = ACTIONS.get(action, {}).get("fixe")
    f["points"] = c.entier("points", 0, 100000, "Nombre de points invalide", requis=True) if fixe else None
    for k in ("plafond_jour", "plafond_mois", "plafond_total"):
        f[k] = c.entier(k, 1, msg="Plafond invalide")
    f["debut"], f["fin"] = c.periode("debut", "fin")
    f["ligne"] = b.lignes.filter(pk=nombre(c.d.get("ligne_id")) or 0).first()
    if not f["ligne"]:
        c.erreur("ligne_id", "Choisissez une ligne de ce budget")
    c.fin()
    return action, f


class ReglesBaremeView(GestionBudget):
    @transaction.atomic
    def post(self, request, pk):
        b = ouvert_a_la_modification(pk, request.user)
        action, f = champs_regle(request, b)
        r = BaremeRegle.objects.create(budget=b, action=action, cree_par=request.user, **f)
        a = ACTIONS[action]
        journal(request, b, "REGLE_CREEE", f"{a['libelle']} : {r.points if r.points is not None else a['formule']}")
        return Response(regle_dict(r), status=CREE)


class RegleBaremeView(GestionBudget):
    @transaction.atomic
    def put(self, request, pk):
        r = trouver(BaremeRegle, pk, "Règle introuvable")
        b, statut, points = ouvert_a_la_modification(r.budget_id, request.user), r.statut, r.points
        _, f = champs_regle(request, b, r)
        for k, v in f.items():
            setattr(r, k, v)
        r.save()
        tiret = lambda v: "—" if v is None else v  # noqa: E731
        quoi = ("activée" if r.statut == "ACTIVE" else "arrêtée") if statut != r.statut else f"{tiret(points)} → {tiret(r.points)} point(s)"
        journal(request, b, "REGLE_MODIFIEE", f"{ACTIONS[r.action]['libelle']} : {quoi}")
        return Response(regle_dict(r))


# ─────────────── Points en attente, journal ───────────────

class AttenteView(Gestion):
    """Points gagnés que le budget ne couvre pas encore : versés tout seuls à l'approvisionnement."""

    def get(self, request, pk):
        qs = attentes(visible(pk, request.user).universite).select_related("membre").order_by("cree_le")[:1000]
        return Response([{"id": a.id, "matricule": S.matricule(a.membre), "nom": S.nom(a.membre), "motif": a.motif, "points": a.points, "cree_le": a.cree_le} for a in qs])


class JournalView(Gestion):
    def get(self, request, pk):
        visible(pk, request.user)
        return Response([{"id": j.id, "action": j.action, "detail": j.detail, "le": j.le, "par_nom": S.nom(j.par)}
                         for j in Journal.objects.filter(budget=pk).select_related("par")[:300]])
