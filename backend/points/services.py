"""Moteur des points : barème, grand livre, soldes par projet, récompenses, invitations.
Tout gain et toute dépense passent par `ecrire`. À appeler depuis les autres modules : `crediter`, `payer`,
`apres_cp` (inscription confirmée par le CP), `tick` (chaque heure) et `presence_billet` (billet d'activité scanné)."""
import logging
import re
from datetime import timedelta

from django.db import IntegrityError, transaction
from django.db.models import CharField, Count, Exists, F, OuterRef, Q, Sum, Value
from django.db.models.functions import Cast, Concat
from django.utils import timezone
from django.utils.crypto import get_random_string
from rest_framework.exceptions import APIException

from accounts import team
from accounts.models import Inscription, Role, Statut, User, UserSession
from universites import espace
from .models import (ACTION_DU_TYPE, ACTIONS, DEPENSES, FIABILITES, IMPORTANCES, NIVEAUX, VENU, Attente, BaremeRegle, Budget, Candidature,
                     Conversion, Evenement, Information, MissionParticipant, Mouvement, Parametre, PointFocal, Pointage, Profil, RegleRecompense)

log = logging.getLogger(__name__)
MAX_INT = 2_000_000_000
PARAMS = {"points_info_base": 5, "points_info_penalite": 5, "seuil_double_validation": 50}
PALIERS = "5,10,25,50,100"


class Refus(APIException):
    """Refus d'une opération : message pour l'écran, code HTTP, erreurs par champ."""

    def __init__(self, message, code=409, champs=None):
        super().__init__(message)
        self.status_code = code
        self.message = message
        self.detail = {"detail": message, **({"champs": champs} if champs else {})}


# ─────────────── Personnes ───────────────

VALIDE = Q(role=Role.ETUDIANT, statut=Statut.ACTIF, inscription=Inscription.VALIDEE)


def membres():
    return User.objects.filter(role=Role.ETUDIANT)


def est_valide(u):
    return u.role == Role.ETUDIANT and u.statut == Statut.ACTIF and u.inscription == Inscription.VALIDEE


def statut_membre(u):
    return "VALIDE" if est_valide(u) else "SUSPENDU" if u.statut == Statut.SUSPENDU else "EN_ATTENTE"


def matricule(u):
    return u.matricule or u.su_id or u.email


def nom(u):
    return (u.get_full_name() or u.email) if u else None


def par_code(raw):
    """Étudiant d'après sa carte (QR code, lien, « matricule · C1 ») ou son matricule tapé."""
    code = "".join(str(raw or "").split("·")[0].split()).upper().rstrip("/").rsplit("/", 1)[-1].rsplit("=", 1)[-1][:60]
    if not code:
        return None
    return membres().filter(Q(matricule__iexact=code) | Q(su_id__iexact=code)).first()


def de_universite(universite, prefixe=""):
    """Filtre des étudiants d'une université (vide : tous)."""
    return espace.filtre(prefixe + "universite", universite) if universite else Q()


def concerne(objet, u):
    return not objet.universite or espace.meme(objet.universite, u.universite)


def portee(u):
    """Université dont le compte est le point focal ; vide : super administrateur, ou coordination générale."""
    f = PointFocal.objects.filter(compte=u.team_of_id or u.pk).values_list("universite", flat=True).first()
    return f or ""


def responsables(universite=None, cote=None, tache="coord.points.manage"):
    """Comptes à prévenir : super administrateurs (STEPUP) et coordinations (COORD) concernés par une université."""
    roles = [r for r, c in ((Role.SUPERADMIN, "STEPUP"), (Role.COORDINATION, "COORD")) if cote in (None, c)]
    qs = User.objects.filter(role__in=roles, statut=Statut.ACTIF).select_related("team_of")
    return [u for u in qs if team.can(u, tache) and (u.role == Role.SUPERADMIN or not universite or espace.meme(portee(u), universite))]


def prevenir(users, titre, texte="", lien="#/points", par=None):
    """Notification après la validation de l'opération ; une panne de notification n'annule jamais des points."""
    users = list(users)
    if lien.startswith("#/points"):  # module Points fermé par leur université : rien à ouvrir
        from universites.modules import hors
        exclus = set(User.objects.filter(hors("points"), pk__in=[u.pk for u in users]).values_list("pk", flat=True))
        users = [u for u in users if u.pk not in exclus]

    def envoyer():
        try:
            from notifications.views import notify_users
            notify_users(users, "systeme", titre, texte, lien, actor=par)
        except Exception:
            log.exception("Points : notification non envoyée")
    if users:
        transaction.on_commit(envoyer)


def prevenir_tous(titre, texte, onglet, par=None, universite=""):
    prevenir(User.objects.filter(VALIDE).filter(de_universite(universite)).only("id"), titre, texte, f"#/points?tab={onglet}", par)


def profil(u):
    return Profil.objects.get_or_create(user=u)[0]


def verrouiller(u):
    """À appeler en premier dans une transaction : deux opérations simultanées sur le même compte passent l'une après l'autre
    (écriture d'abord : verrou de ligne sous PostgreSQL, verrou d'écriture sous SQLite)."""
    if not Profil.objects.filter(user=u).update(verrou=F("verrou") + 1):
        profil(u)
        Profil.objects.filter(user=u).update(verrou=F("verrou") + 1)


# ─────────────── Barème ───────────────

def param(cle):
    v = Parametre.objects.filter(pk=cle).values_list("valeur", flat=True).first()
    return int(v) if v and v.isdigit() else PARAMS[cle]


def paliers():
    v = Parametre.objects.filter(pk="paliers").values_list("valeur", flat=True).first() or PALIERS
    return lire_paliers(v)


def lire_paliers(texte):
    return sorted({int(x) for x in re.split(r"[,; ]+", str(texte or "")) if x.isdigit() and len(x) < 6 and 0 < int(x) <= 10000})


def en_cours(prefixe="", jour=None):
    j = jour or timezone.localdate()
    return ((Q(**{prefixe + "debut__isnull": True}) | Q(**{prefixe + "debut__lte": j}))
            & (Q(**{prefixe + "fin__isnull": True}) | Q(**{prefixe + "fin__gte": j})))


def regles_de(action, universite=""):
    """Règles applicables aujourd'hui dans les budgets ouverts de cette université (vide : STEP-Up) ; le budget qui finit le plus tôt d'abord."""
    qs = BaremeRegle.objects.filter(en_cours(), en_cours("budget__"), espace.filtre("budget__universite", universite), action=action, statut="ACTIVE", budget__statut="OUVERT")
    return list(qs.select_related("budget", "ligne").order_by(F("budget__fin").asc(nulls_last=True), "id"))


def points_de(action, defaut=0, universite=""):
    """Points fixes d'une action au barème."""
    return next((r.points for r in regles_de(action, universite) if r.points), defaut)


def _somme(qs, champ="points", **filtre):
    return qs.aggregate(s=Sum(champ, filter=Q(**filtre) if filtre else None))["s"] or 0


def distribue(budget, ligne=None):
    qs = Mouvement.objects.filter(budget=budget).exclude(type__in=DEPENSES)
    return _somme(qs.filter(ligne=ligne) if ligne else qs)


def reste(r):
    """Points encore disponibles pour une règle (ligne et budget) ; None : sans plafond."""
    vals = [max(0, x - d) for x, d in ((r.ligne.plafond, distribue(r.budget, r.ligne)), (r.budget.total_points, distribue(r.budget))) if x is not None]
    return min(vals) if vals else None


def reste_membre(r, u):
    """Points encore possibles pour ce membre avec cette règle (plafonds par jour, mois, au total) ; None : sans limite."""
    if not (r.plafond_jour or r.plafond_mois or r.plafond_total):
        return None
    qs = Mouvement.objects.filter(bareme=r, membre=u)
    jour = timezone.localtime().replace(hour=0, minute=0, second=0, microsecond=0)
    lim = []
    if r.plafond_jour:
        lim.append(r.plafond_jour - _somme(qs, cree_le__gte=jour))
    if r.plafond_mois:
        lim.append(r.plafond_mois - _somme(qs, cree_le__gte=jour.replace(day=1)))
    if r.plafond_total:
        lim.append(r.plafond_total - _somme(qs))
    return max(0, min(lim))


# ─────────────── Soldes : un seul total, quelle que soit la mission d'origine ───────────────

def niveau_de(cumul):
    i = max(k for k, (_, mini) in enumerate(NIVEAUX) if cumul >= mini)
    suivant = NIVEAUX[i + 1] if i + 1 < len(NIVEAUX) else None
    return {"niveau": NIVEAUX[i][0], "suivant": {"niveau": suivant[0], "manque": suivant[1] - cumul} if suivant else None}


def compte(u):
    """Solde = livre − réserve. Le cumul (niveau) ne baisse pas quand on utilise ses points."""
    qs = Mouvement.objects.filter(membre=u)
    mois = timezone.localtime().replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    a = qs.aggregate(livre=Sum("points"), cumul=Sum("points", filter=~Q(type__in=DEPENSES)),
                     mois=Sum("points", filter=~Q(type__in=DEPENSES) & Q(points__gt=0, cree_le__gte=mois)))
    reserve = (_somme(Candidature.objects.filter(membre=u, statut="EN_COURS"), "mise")
               + _somme(Conversion.objects.filter(membre=u, statut="EN_ATTENTE")))
    cumul = max(0, a["cumul"] or 0)
    return {"solde": max(0, (a["livre"] or 0) - reserve), "reserve": reserve,
            "attente": _somme(Attente.objects.filter(membre=u, verse_le=None)), "cumul": cumul,
            "mois": a["mois"] or 0, "score": detail_score(u)["score"], **niveau_de(cumul)}


def detail_score(u):
    """Score = gains récents (moitié après 6 mois) × fiabilité des informations × présence aux missions."""
    now = timezone.now()
    recents = sum(p * 0.5 ** ((now - le).total_seconds() / (86400 * 182.5))
                  for p, le in Mouvement.objects.filter(membre=u).exclude(type__in=DEPENSES).values_list("points", "cree_le"))
    i = Information.objects.filter(membre=u, fiabilite__in=["VRAIE", "PARTIELLE", "FAUSSE"]).aggregate(
        n=Count("id"), v=Count("id", filter=Q(fiabilite="VRAIE")), p=Count("id", filter=Q(fiabilite="PARTIELLE")))
    m = MissionParticipant.objects.filter(membre=u).exclude(note="").aggregate(n=Count("id"), v=Count("id", filter=Q(note__in=VENU)))
    fiab = (i["v"] + 0.5 * i["p"]) / i["n"] if i["n"] else 1
    assid = m["v"] / m["n"] if m["n"] else 1
    return {"score": max(0, round(recents * fiab * assid)), "recents": round(recents), "infos_notees": i["n"], "fiabilite": round(100 * fiab),
            "missions_notees": m["n"], "assiduite": round(100 * assid)}


# ─────────────── Grand livre ───────────────

def _ligne(**kw):
    """Écrit une ligne, ou rien si sa clé existe déjà."""
    if kw.get("cle") and Mouvement.objects.filter(cle=kw["cle"]).exists():
        return None
    try:
        with transaction.atomic():
            return Mouvement.objects.create(**kw)
    except IntegrityError:
        if kw.get("cle") and Mouvement.objects.filter(cle=kw["cle"]).exists():
            return None
        raise


def _ids(liens):
    """Liens d'une ligne (mission, événement…) ramenés à leurs numéros : {"mission_id": 3}."""
    return {(k if k.endswith("_id") else k + "_id"): getattr(v, "pk", v) for k, v in liens.items() if v is not None}


@transaction.atomic
def ecrire(u, type, points, motif, cle=None, universite="", deja_en_attente=False, avertir=True, **liens):
    """Écrit un gain ou une dépense au grand livre. Renvoie la ligne, un point en attente (Attente), ou None (déjà compté, plafond du membre atteint).
    Gain : pris sur le budget de l'université donnée (vide : STEP-Up). Pas de budget ou budget épuisé : le gain attend.
    Correction négative : reste sur le budget du gain corrigé."""
    if not points:
        return None
    motif, liens = str(motif)[:300], _ids(liens)
    verrouiller(u)
    if cle and (Mouvement.objects.filter(cle=cle).exists() or (not deja_en_attente and Attente.objects.filter(cle=cle).exists())):
        return None
    base = {"membre": u, "type": type, "motif": motif, "cle": cle, **liens}
    if type in DEPENSES:
        l = _ligne(points=points, **base)
    elif points < 0:
        lien = {k: v for k, v in liens.items() if k in ("mission_id", "information_id")}
        g = Mouvement.objects.filter(membre=u, points__gt=0, **lien).order_by("-id").first() if lien else None
        l = _ligne(points=points, budget=g.budget if g else None, ligne=g.ligne if g else None, bareme=g.bareme if g else None, **base)
    else:
        l = None
        for r in regles_de(ACTION_DU_TYPE.get(type, type), universite):
            rm = reste_membre(r, u)
            p = points if rm is None else min(points, rm)
            if p <= 0:
                return None
            Budget.objects.select_for_update().get(pk=r.budget_id)  # deux gains simultanés ne dépassent pas le budget
            libre = reste(r)
            if libre is None or p <= libre:
                l = _ligne(points=p, budget=r.budget, ligne=r.ligne, bareme=r, **base)
                break
        else:
            if deja_en_attente:
                return None
            a = Attente.objects.create(membre=u, universite=universite, type=type, points=points, motif=motif, cle=cle, details=liens)
            if avertir:
                prevenir([u], f"{points} point(s) en attente", f"{motif}. Ils arriveront tout seuls dès que le budget de points sera approvisionné.")
            return a
    if l and avertir:
        prevenir([u], f"{'+' if l.points > 0 else '−'}{abs(l.points)} point(s)", motif)
    return l


def verser_attentes(universite=None):
    """Verse les points en attente, du plus ancien au plus récent, dès que le budget le permet. Appelé après chaque approvisionnement et chaque heure."""
    n, ouvert = 0, {}
    qs = Attente.objects.filter(verse_le=None)
    if universite is not None:
        qs = qs.filter(espace.filtre("universite", universite))
    for pk, uni, type in list(qs.order_by("cree_le", "id").values_list("pk", "universite", "type")):
        k = (uni.casefold(), ACTION_DU_TYPE.get(type, type))
        if k not in ouvert:
            ouvert[k] = bool(regles_de(k[1], uni))
        if not ouvert[k]:
            continue
        with transaction.atomic():
            a = Attente.objects.select_for_update(of=("self",)).select_related("membre").filter(pk=pk, verse_le=None).first()
            if a and ecrire(a.membre, a.type, a.points, a.motif, a.cle, a.universite, deja_en_attente=True, **a.details):
                a.verse_le = timezone.now()
                a.save(update_fields=["verse_le"])
                n += 1
    return n


def retrait_plafonne(u, points):
    """Un retrait (pénalité, sanction) ne fait jamais passer le solde sous zéro."""
    verrouiller(u)
    return -min(abs(points), compte(u)["solde"])


# ─────────────── Récompenses ───────────────

CONDITIONS = {"PRESENCES": "présences", "CAMPAGNES": "campagnes", "MISSIONS": "missions accomplies", "PAYANTS": "événements payants suivis",
              "ACTIVITES": "activités (présences et missions)"}


def compteurs(condition, ids=None):
    """{membre: nombre} pour une condition (tous les membres validés, ou ceux de ids)."""
    if condition == "ACTIVITES":
        out = dict(compteurs("PRESENCES", ids))
        for k, n in compteurs("MISSIONS", ids).items():
            out[k] = out.get(k, 0) + n
        return out
    if condition == "MISSIONS":
        qs = MissionParticipant.objects.filter(note__in=VENU)
    else:
        qs = Pointage.objects.filter(evenement__type="PAYANT" if condition == "PAYANTS" else "PRESENCE")
        if condition == "CAMPAGNES":
            qs = qs.filter(evenement__categorie="CAMPAGNE")
    if ids is not None:
        qs = qs.filter(membre__in=ids)
    return dict(qs.order_by().values_list("membre").annotate(Count("id")))


def a_recompenser(r, ids=None):
    n = compteurs(r.condition, ids)
    deja = Mouvement.objects.filter(recompense=r, membre=OuterRef("pk"))
    return User.objects.filter(VALIDE).filter(de_universite(r.universite), pk__in=[k for k, v in n.items() if v >= r.seuil]).exclude(Exists(deja)).order_by("id")


def appliquer_regles(ids=None, regle=None):
    """Verse les récompenses actives, une seule fois par membre et par règle, dans la limite du budget."""
    total = 0
    qs = RegleRecompense.objects.filter(statut="ACTIVE")
    for r in qs.filter(pk=regle.pk) if regle else qs:
        for u in a_recompenser(r, ids):
            total += bool(ecrire(u, "RECOMPENSE", r.points, f"Récompense : {r.seuil} {CONDITIONS[r.condition]} (« {r.titre} »)",
                                 f"REGLE:{r.pk}:{u.pk}", r.universite, recompense=r))
    return total


def apres_activite(u):
    """Après une présence ou une mission : récompenses du membre, et félicitations s'il franchit un palier.
    L'activité est déjà enregistrée : une règle en échec ne la remet pas en cause."""
    try:
        appliquer_regles([u.pk])
        n = compteurs("ACTIVITES", [u.pk]).get(u.pk, 0)
        if n in paliers():
            prevenir([u], "Félicitations !", f"Vous avez participé à {n} activités STEP-Up.")
    except Exception:
        log.exception("Points : récompenses non appliquées")


# ─────────────── Inviter un camarade ───────────────
# Rouge : inscrit, pas encore confirmé par son CP. Vert : confirmé, mais pas encore un mois d'activité (point bloqué).
# Versé : un mois après la confirmation, dès que le camarade est actif ; le point rejoint alors le total du parrain.

MOIS = timedelta(days=30)
SEMAINES_ACTIVES = 3  # sur les 4 dernières


def code_invitation(u):
    p = profil(u)
    while not p.code:
        code = get_random_string(8, "ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        if not Profil.objects.filter(code=code).exists():
            p.code = code
            p.save(update_fields=["code"])
    return p.code


def activite(u):
    """Un camarade est actif s'il vient sur STEP-Up au moins 3 semaines sur les 4 dernières,
    et s'il a participé à une activité ou invité quelqu'un à son tour."""
    now = timezone.now()
    s = sum(UserSession.objects.filter(user=u, started_at__lt=now - timedelta(days=7 * k), last_seen__gte=now - timedelta(days=7 * (k + 1))).exists() for k in range(4))
    from paiements.models import Ticket
    participe = (Pointage.objects.filter(membre=u).exists() or MissionParticipant.objects.filter(membre=u, note__in=VENU).exists()
                 or Ticket.objects.filter(user=u, scanned_at__isnull=False).exists() or Profil.objects.filter(parrain=u).exists())
    return {"semaines": s, "participe": participe, "actif": s >= SEMAINES_ACTIVES and participe}


def rattacher(u, parrain):
    """Relie un nouveau compte à la personne qui l'a invité. Une seule fois, pour un compte récent."""
    if not parrain or not est_valide(parrain):
        raise Refus("Cette invitation n’est plus valable", 404, {"matricule": "Matricule inconnu"})
    if parrain.pk == u.pk:
        raise Refus("Vous ne pouvez pas vous inviter vous-même", 422, {"matricule": "C’est votre matricule"})
    if u.date_joined < timezone.now() - MOIS:
        raise Refus("Une invitation compte seulement pour une nouvelle inscription", 422)
    if parrain.date_joined >= u.date_joined:
        raise Refus("Cette personne s’est inscrite après vous : elle n’a pas pu vous inviter", 422, {"matricule": "Inscrite après vous"})
    profil(u)
    if not Profil.objects.filter(user=u, parrain__isnull=True).update(parrain=parrain, parrain_le=timezone.now()):
        raise Refus("Votre invitation est déjà enregistrée")
    prevenir([parrain], "Un camarade s’est inscrit grâce à vous", f"{prenom(u)} : votre point est en attente de la validation par son CP.", "#/points?tab=inviter", u)


def prenom(u):
    return " ".join(x for x in (u.first_name, (u.last_name or "")[:1] + "." if u.last_name else "") if x) or "Camarade"


def murir(parrain=None):
    """Points d'invitation mûrs : un mois après la validation par le CP, si le camarade est actif."""
    qs = Profil.objects.filter(parrain__isnull=False, user__cp_validated_at__lte=timezone.now() - MOIS, user__statut=Statut.ACTIF).annotate(
        cle_reco=Concat(Value("RECO:"), Cast("user_id", CharField()))).select_related("user", "parrain")
    qs = qs.exclude(Exists(Mouvement.objects.filter(cle=OuterRef("cle_reco")))).exclude(Exists(Attente.objects.filter(cle=OuterRef("cle_reco"))))
    n = 0
    for p in qs.filter(parrain=parrain) if parrain else qs:
        if est_valide(p.parrain) and activite(p.user)["actif"]:
            n += bool(ecrire(p.parrain, "RECOMMANDATION", points_de("RECOMMANDATION", 1), "Invitation : votre camarade est un membre actif", f"RECO:{p.user_id}"))
    return n


def invitations(u):
    """Case « camarades invités » : points rouges, verts et versés."""
    murir(u)
    pts, out = points_de("RECOMMANDATION", 1), []
    livre = {m.cle: m.points for m in Mouvement.objects.filter(membre=u, type="RECOMMANDATION")}
    attente = {a.cle: a.points for a in Attente.objects.filter(membre=u, type="RECOMMANDATION", verse_le=None)}
    for p in Profil.objects.filter(parrain=u).select_related("user").order_by(F("parrain_le").desc(nulls_last=True), "-id"):
        f, cle = p.user, f"RECO:{p.user_id}"
        etat = "VERSE" if cle in livre else "BUDGET" if cle in attente else "VERT" if f.cp_validated_at else "ROUGE"
        x = {"id": f.pk, "nom": prenom(f), "etat": etat, "points": livre.get(cle) or attente.get(cle) or pts, "inscrit_le": f.date_joined}
        if etat == "VERT":
            x |= {**activite(f), "utilisable_le": f.cp_validated_at + MOIS}
        out.append(x)
    total = lambda *e: sum(x["points"] for x in out if x["etat"] in e)  # noqa: E731
    return {"code": code_invitation(u), "points_par_invitation": pts, "rouges": total("ROUGE"), "verts": total("VERT", "BUDGET"), "verses": total("VERSE"), "camarades": out}


def apres_cp(u):
    """Inscription confirmée par le CP : le point du parrain passe au vert. N'empêche jamais la confirmation."""
    try:
        with transaction.atomic():
            p = Profil.objects.filter(user=u, parrain__isnull=False).select_related("parrain").first()
            if p:
                prevenir([p.parrain], "Point d’invitation gagné", f"{prenom(u)} est confirmé(e) par son CP. Votre point sera utilisable après un mois d’activité.", "#/points?tab=inviter", u)
                bienvenue = points_de("ADHESION")
                if bienvenue and est_valide(u):
                    ecrire(u, "ADHESION", bienvenue, "Bienvenue : vous êtes venu(e) par une invitation", f"ADHESION:{u.pk}")
    except Exception:
        log.exception("Points : invitation non mise à jour")


def tick():
    """Chaque heure (commande rappels_activites) : invitations mûres et points en attente."""
    try:
        return murir() + verser_attentes()
    except Exception:
        log.exception("Points : passage horaire en échec")
        return 0


# ─────────────── Informations ───────────────

@transaction.atomic
def evaluer_information(u, reference, fiabilite, importance=1, par=None, universite=""):
    """Note (ou renote) une information : seule la différence avec les points déjà donnés est écrite."""
    ref = str(reference or "").strip()
    if not ref or len(ref) > 60:
        raise Refus("Donnez la référence de l’information (60 caractères au plus)", 422)
    if fiabilite not in FIABILITES:
        raise Refus("Fiabilité inconnue", 422)
    if importance not in IMPORTANCES:
        raise Refus("Importance : 1, 2, 4 ou 8", 422)
    verrouiller(u)
    g, _ = Information.objects.get_or_create(reference=ref, defaults={"membre": u})
    if g.membre_id != u.pk:
        raise Refus("Cette référence est déjà celle d’un autre membre")
    deja = _somme(Mouvement.objects.filter(information=g))
    Attente.objects.filter(membre=u, verse_le=None, details__information_id=g.pk).delete()  # remplacé par la nouvelle note
    if fiabilite == "FAUSSE":
        du = -param("points_info_penalite")
    else:
        du = arrondi(points_de("INFORMATION", param("points_info_base"), universite) * FIABILITES[fiabilite] * importance)
    delta = du - deja
    if delta < 0:
        delta = retrait_plafonne(u, delta)
    g.fiabilite, g.importance, g.evalue_par, g.evalue_le = fiabilite, importance, par, timezone.now()
    g.save()
    motif = (f"Information {ref} jugée fausse : pénalité" if fiabilite == "FAUSSE"
             else f"Information {ref} : {fiabilite.lower().replace('_', ' ')}, importance {importance}")
    l = ecrire(u, "INFORMATION", delta, motif, universite=universite, information=g, par=par)
    ecrit = l.points if l else 0
    return {"reference": ref, "fiabilite": fiabilite, "importance": importance, "ecrit": ecrit, "points_total": deja + ecrit}


def arrondi(x):
    """Arrondi habituel (2,5 → 3), pas celui de Python (2,5 → 2)."""
    return int(x + 0.5) if x >= 0 else -int(-x + 0.5)


# ─────────────── Entrées aux événements ───────────────

def tarifs(e, solde):
    """Façons d'entrer à un événement payant : avec des points (et le reste en francs), ou en francs seulement."""
    out = [{"code": "POINTS", "points": e.points, "argent": e.reste_argent, "possible": solde >= e.points, "manque": max(0, e.points - solde)}]
    if e.prix_argent is not None:
        out.append({"code": "ARGENT", "points": 0, "argent": e.prix_argent, "possible": True, "manque": 0})
    return out


def pointer(ev_id, u, par, moyen="MATRICULE", tarif="POINTS"):
    """Enregistre une entrée, une seule fois par personne : points de présence ajoutés, ou tarif de l'événement payant."""
    with transaction.atomic():
        verrouiller(u)
        e = Evenement.objects.select_for_update().filter(pk=ev_id).first()
        if not e:
            raise Refus("Événement introuvable", 404)
        if not e.ouvert:
            raise Refus("Cet événement est fermé")
        if not est_valide(u):
            raise Refus("Compte pas validé (ou suspendu) : entrée non enregistrée")
        if not concerne(e, u):
            raise Refus(f"Événement réservé aux étudiants de : {e.universite}")
        if e.pointages.filter(membre=u).exists():
            raise Refus("Déjà enregistré(e) pour cet événement")
        payant, montant = e.type == "PAYANT", 0
        if payant:
            t = next((x for x in tarifs(e, compte(u)["solde"]) if x["code"] == tarif), None)
            if not t:
                raise Refus("Cet événement n’a pas de tarif sans points")
            if not t["possible"]:
                raise Refus(f"Pas assez de points pour cet événement : il manque {t['manque']} point(s)")
            if e.places and e.pointages.count() >= e.places:
                raise Refus("L’événement est complet")
            pts, montant = -t["points"], t["argent"]
            ecrire(u, "EVENEMENT", pts, f"Entrée : {e.titre}", f"PAYANT:{e.pk}:{u.pk}", evenement=e, par=par)
        else:
            l = ecrire(u, "PRESENCE", e.points, f"Présence : {e.titre}", f"PRESENCE:{e.pk}:{u.pk}", e.universite, evenement=e, par=par)
            pts = l.points if l else 0  # plafond du membre atteint
        Pointage.objects.create(evenement=e, membre=u, points=pts, montant=montant, par=par, moyen=moyen)
    apres_activite(u)
    return {"points": pts, "payant": payant, "montant": montant, "en_attente": not payant and isinstance(l, Attente)}


def presence_billet(activity, u, par):
    """Billet d'activité accepté à l'entrée (paiements) : présence comptée pour les événements liés. Ne bloque jamais l'entrée."""
    try:
        for e in Evenement.objects.filter(activite=activity, type="PRESENCE", ouvert=True):
            try:
                pointer(e.pk, u, par, "BILLET")
            except Refus as x:
                log.info("Points : présence non comptée (%s)", x.message)
    except Exception:
        log.exception("Points : présence du billet non comptée")


# ─────────────── Pour les autres modules de STEP-Up ───────────────

def _cle(cle):
    if not cle or len(str(cle)) > 100:
        raise Refus("Donnez une clé unique (100 caractères au plus)", 422)


def crediter(u, action, cle, motif=""):
    """Donne les points d'une action fixe du barème. cle : unique par fait ; le même fait ne compte jamais deux fois."""
    if not ACTIONS.get(action, {}).get("fixe") or action == "INFORMATION":
        raise Refus("Action inconnue ou réglée ailleurs : " + str(action), 422)
    _cle(cle)
    if not est_valide(u):
        raise Refus("Membre non validé ou suspendu")
    l = ecrire(u, action, points_de(action), motif or ACTIONS[action]["libelle"], f"{action}:{cle}")
    return {"points": l.points if isinstance(l, Mouvement) else 0, **compte(u)}


@transaction.atomic
def payer(u, points, cle, motif):
    """Paie quelque chose avec des points. Refusé si le solde ne suffit pas ; jamais pris deux fois."""
    if not isinstance(points, int) or not 1 <= points <= 1_000_000:
        raise Refus("Nombre de points invalide", 422)
    _cle(cle)
    if not motif:
        raise Refus("Donnez le motif", 422)
    if not est_valide(u):
        raise Refus("Membre non validé ou suspendu")
    verrouiller(u)
    k = f"ACHAT:{cle}"
    deja = Mouvement.objects.filter(cle=k).first()
    if deja:
        if deja.membre_id != u.pk:
            raise Refus("Cette clé a déjà servi pour un autre membre")
        return {"paye": True, "deja": True, **compte(u)}
    solde = compte(u)["solde"]
    if solde < points:
        raise Refus(f"Points insuffisants : il manque {points - solde} point(s)")
    ecrire(u, "ACHAT", -points, motif, k)
    return {"paye": True, "deja": False, **compte(u)}
