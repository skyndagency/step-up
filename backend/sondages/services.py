"""Règles des sondages : portée, lecture du formulaire, mise en ligne, réponse anonyme, résultats."""
from django.db import IntegrityError, transaction
from django.db.models import F, Q
from django.utils import timezone
from django.utils.dateparse import parse_datetime

from accounts.models import Inscription, Role, Statut, User
from accounts.verrou import verrouiller
from points import services as P
from points.services import Refus
from universites import espace
from .models import MAX_CHOIX, MAX_POINTS, MAX_QUESTIONS, SCOPES, Choix, Participation, Question, Sondage, TexteAutre


# ── Portée ──

def auditoire_de(s):
    from auditoires.models import Auditoire
    return Auditoire.objects.filter(pk=s.scope_value).first() if s.scope == "auditoire" and s.scope_value.isdigit() else None


def scope_label(s):
    if s.scope == "universite":
        return s.scope_value
    if s.scope == "auditoire":
        a = auditoire_de(s)
        return a.name if a else "Auditoire"
    return SCOPES["tous"]


def pour_etudiant(u):
    """Filtre des sondages qui concernent cet étudiant."""
    from auditoires import services as AS
    q, m = Q(scope="tous"), AS.membership_of(u)
    if (u.universite or "").strip():
        q |= Q(scope="universite") & espace.filtre("scope_value", u.universite)
    if m:
        q |= Q(scope="auditoire", scope_value=str(m.auditoire_id))
    return q


def concernes(s):
    """Étudiants à prévenir : actifs, inscription validée, dans la portée."""
    from universites.modules import hors
    qs = User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF, inscription=Inscription.VALIDEE).exclude(hors("sondages"))
    if s.scope == "universite":
        return qs.filter(espace.filtre("universite", s.scope_value))
    if s.scope == "auditoire":
        return qs.filter(auditoire_memberships__auditoire_id=s.scope_value)
    return qs


# ── Formulaire ──

def _texte(v, maxi):
    return " ".join(str(v if v is not None else "").split())[:maxi]


def _date(d, k, champs):
    if not d.get(k):
        return None
    try:
        v = parse_datetime(str(d[k]))
    except ValueError:
        v = None
    if v is None:
        champs[k] = "Date invalide"
        return None
    return v if timezone.is_aware(v) else timezone.make_aware(v)


def lire(d):
    """Champs et questions du formulaire ; refuse avec toutes les erreurs, champ par champ."""
    d, champs = d if isinstance(d, dict) else {}, {}
    f = {"titre": _texte(d.get("titre"), 150), "description": str(d.get("description") or "").strip()[:2000],
         "scope": d.get("scope") if d.get("scope") in SCOPES else "tous", "scope_value": _texte(d.get("scope_value"), 160),
         "debut": _date(d, "debut", champs), "fin": _date(d, "fin", champs), "resultats_direct": d.get("resultats_direct") is True, "universite": ""}
    if len(f["titre"]) < 3:
        champs["titre"] = "Titre trop court"
    if f["scope"] == "tous":
        f["scope_value"] = ""
    elif f["scope"] == "universite":
        f["universite"] = f["scope_value"]
        if not f["scope_value"]:
            champs["scope_value"] = "Choisissez l’établissement"
    else:
        a = auditoire_de(Sondage(scope="auditoire", scope_value=f["scope_value"]))
        if a:
            f["universite"] = a.university
        else:
            champs["scope_value"] = "Choisissez l’auditoire"
    if f["debut"] and f["fin"] and f["fin"] <= f["debut"]:
        champs["fin"] = "La fin doit suivre le début"
    elif f["fin"] and f["fin"] <= timezone.now():
        champs["fin"] = "La fin doit être dans le futur"
    brut = str(d.get("points") if d.get("points") not in (None, "") else 0).strip()
    f["points"] = int(brut) if brut.isdecimal() and len(brut) <= 6 else -1
    if not 0 <= f["points"] <= MAX_POINTS:
        champs["points"] = "Entre 0 et 1 000 points"
    questions = []
    brutes = d.get("questions") if isinstance(d.get("questions"), list) else []
    if not 1 <= len(brutes) <= MAX_QUESTIONS:
        champs["questions"] = f"Entre 1 et {MAX_QUESTIONS} questions"
    for i, q in enumerate(brutes[:MAX_QUESTIONS]):
        q = q if isinstance(q, dict) else {}
        choix = [_texte(c.get("texte") if isinstance(c, dict) else c, 200) for c in (q.get("choix") if isinstance(q.get("choix"), list) else [])]
        choix = [c for c in choix if c]
        x = {"texte": _texte(q.get("texte"), 400), "multiple": q.get("multiple") is True, "autre": q.get("autre") is True, "choix": choix}
        questions.append(x)
        if len(x["texte"]) < 3:
            champs[f"q{i}"] = f"Question {i + 1} : texte trop court"
        elif len(choix) < (1 if x["autre"] else 2):
            champs[f"q{i}"] = f"Question {i + 1} : au moins deux réponses possibles"
        elif len(choix) > MAX_CHOIX:
            champs[f"q{i}"] = f"Question {i + 1} : {MAX_CHOIX} réponses au plus"
        elif len({c.casefold() for c in choix}) < len(choix):
            champs[f"q{i}"] = f"Question {i + 1} : deux réponses sont identiques"
    if champs:
        raise Refus(next(iter(champs.values())), 422, champs)
    return f, questions


def ecrire_questions(s, questions):
    s.questions.all().delete()
    for i, q in enumerate(questions):
        x = Question.objects.create(sondage=s, ordre=i, texte=q["texte"], multiple=q["multiple"], autre=q["autre"])
        Choix.objects.bulk_create([Choix(question=x, ordre=j, texte=t) for j, t in enumerate(q["choix"])])


# ── Cycle ──

def mettre_en_ligne(s, par):
    """Appelé directement (0 point) ou par le conseil, à la seconde signature. Ne sauve pas : l'appelant s'en charge."""
    now = timezone.now()
    if s.fin and s.fin <= now:
        raise Refus("La date de fin est déjà passée : modifiez-la avant de publier")
    s.statut, s.publie_le = "PUBLIE", now
    quand = f"Il ouvre le {timezone.localtime(s.debut):%d/%m à %Hh%M}." if s.debut and s.debut > now else "Donnez votre avis : vos réponses sont anonymes."
    P.prevenir(concernes(s), f"Sondage : {s.titre}"[:140], quand + (f" {s.points} point(s) à gagner." if s.points else ""), f"#/sondages?id={s.pk}", par)


def clore(s, par):
    s.statut, s.clos_le = "CLOS", timezone.now()
    P.prevenir(concernes(s), f"Résultats : {s.titre}"[:140], "Le sondage est clos : découvrez les résultats.", f"#/sondages?id={s.pk}", par)


def budget_pret(s):
    """Une règle « Sondage » active existe-t-elle au budget qui donne les points ? Sinon, ils attendront."""
    return not s.points or bool(P.regles_de("SONDAGE", s.universite))


# ── Réponse ──

def _lire_reponses(s, brutes):
    """[(question, [choix], texte autre)] ; toutes les questions sont obligatoires."""
    par_question = {str(r.get("question")): r for r in brutes if isinstance(r, dict)} if isinstance(brutes, list) else {}
    out = []
    for q in s.questions.prefetch_related("choix"):
        r = par_question.get(str(q.pk), {})
        demandes = {str(c) for c in r["choix"]} if isinstance(r.get("choix"), list) else set()
        choix = [c.pk for c in q.choix.all() if str(c.pk) in demandes]
        autre = _texte(r.get("autre"), 300) if q.autre else ""
        if len(choix) < len(demandes):
            raise Refus("Une réponse choisie n’existe plus : rechargez la page", 422, {f"q{q.pk}": "Réponse inconnue"})
        if not choix and not autre:
            raise Refus(f"Répondez à la question : « {q.texte} »", 422, {f"q{q.pk}": "Réponse obligatoire"})
        if not q.multiple and len(choix) + bool(autre) > 1:
            raise Refus(f"Une seule réponse pour : « {q.texte} »", 422, {f"q{q.pk}": "Une seule réponse"})
        out.append((q, choix, autre))
    return out


@transaction.atomic
def repondre(u, pk, brutes):
    """Enregistre la participation, puis les réponses sans aucun lien avec elle. Renvoie (points reçus, points en attente)."""
    verrouiller(Sondage.objects.filter(pk=pk), "titre")  # une clôture simultanée passe avant ou après, jamais au milieu
    s = Sondage.objects.filter(pour_etudiant(u), pk=pk, statut__in=("PUBLIE", "CLOS")).first()
    if not s:
        raise Refus("Sondage introuvable", 404)
    if s.etat() != "ouvert":
        raise Refus("Ce sondage est clos" if s.etat() == "clos" else "Ce sondage n’est pas encore ouvert")
    if s.participations.filter(user=u).exists():
        raise Refus("Vous avez déjà répondu à ce sondage")
    reponses = _lire_reponses(s, brutes)
    try:
        with transaction.atomic():
            Participation.objects.create(sondage=s, user=u)
    except IntegrityError:
        raise Refus("Vous avez déjà répondu à ce sondage")
    for q, choix, autre in reponses:
        Choix.objects.filter(pk__in=choix).update(voix=F("voix") + 1)
        if autre:
            Question.objects.filter(pk=q.pk).update(voix_autre=F("voix_autre") + 1)
            TexteAutre.objects.create(question=q, texte=autre)
    if not s.points:
        return 0, 0
    l = P.ecrire(u, "SONDAGE", s.points, f"Participation au sondage « {s.titre} »", f"SONDAGE:{s.pk}:{u.pk}", s.universite)
    if isinstance(l, P.Mouvement):
        return l.points, 0
    return 0, l.points if l else 0


# ── Résultats ──

def questions_out(s, resultats=False, textes=False):
    """Pour cent : part des participants. Avec plusieurs réponses possibles, le total peut donc dépasser 100."""
    n = s.participations.count() if resultats else 0

    def part(v):
        return {"voix": v, "part": round(100 * v / n) if n else 0} if resultats else {}
    out = []
    for q in s.questions.prefetch_related("choix"):
        x = {"id": q.pk, "texte": q.texte, "multiple": q.multiple, "autre": q.autre,
             "choix": [{"id": c.pk, "texte": c.texte, **part(c.voix)} for c in q.choix.all()]}
        if resultats and q.autre:
            x["autre_resultat"] = part(q.voix_autre)
            if textes:
                x["textes"] = list(q.textes.values_list("texte", flat=True)[:300])
        out.append(x)
    return out
