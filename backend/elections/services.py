"""Règles du module Élections : portée, enrôlement, jeton de vote, bulletin anonyme, urne chaînée, résultats."""
import hashlib
import hmac
import json
import re
import secrets
from urllib.parse import parse_qs, urlparse

from django.db import transaction
from django.db.models import Max
from django.utils import timezone

from accounts.models import Role
from accounts.verrou import chacun_son_tour
from notifications.views import notify_users
from universites import espace
from .models import Ballot, Candidate, EnrolCode, Voter, code

LINK = "#/elections"


class Refus(Exception):
    pass


# ── Portée et accès ──

def in_scope(user, e):
    if e.scope == "tous":
        return True
    if e.scope == "universite":
        return espace.meme(user.universite, e.scope_value)
    if e.scope == "auditoire":
        from auditoires import services as AS
        m = AS.membership_of(user)
        return bool(m and str(m.auditoire_id) == str(e.scope_value))
    return False


def is_staff(user):
    return user.role in (Role.COORDINATION, Role.SUPERADMIN)


def can_open(user, e):
    """Coordination, observateurs, et comptes de la portée qui ont saisi le code d'accès."""
    if is_staff(user) or e.observers.filter(pk=user.pk).exists():
        return True
    return in_scope(user, e) and e.accesses.filter(user=user).exists()


def scope_label(e):
    if e.scope == "universite":
        return e.scope_value
    if e.scope == "auditoire":
        from auditoires.models import Auditoire
        a = Auditoire.objects.filter(pk=e.scope_value).first() if str(e.scope_value).isdigit() else None
        return a.name if a else "Auditoire"
    return "Tous les étudiants STEP-Up"


def scope_users(e):
    from accounts.models import Statut, User
    from universites.modules import hors
    qs = User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF).exclude(hors("elections"))
    if e.scope == "universite":
        return qs.filter(espace.filtre("universite", e.scope_value))
    if e.scope == "auditoire":
        return qs.filter(auditoire_memberships__auditoire_id=e.scope_value)
    return qs


# ── Jeton de vote ──

def token_digest(token):
    return hashlib.sha256(("stepup-vote|" + token.strip().upper()).encode()).hexdigest()


def new_token():
    return f"VOTE-{code(4)}-{code(4)}"


def set_token(voter):
    t = new_token()
    voter.token_hash, voter.token_reveal = token_digest(t), t
    return t


@transaction.atomic
def enrol(e, user, via, enrol_code=None):
    chacun_son_tour("electeur", e.pk, user.pk)
    if user.role != Role.ETUDIANT:
        raise Refus("L'enrôlement est réservé aux étudiants.")
    if not in_scope(user, e):
        raise Refus("Cette élection ne concerne pas votre établissement ou votre promotion.")
    if e.phase() == "resultats":
        raise Refus("Le vote est clos : l'enrôlement n'est plus possible.")
    if user.inscription != "validee":
        raise Refus("Votre inscription doit d'abord être validée par la Coordination.")
    v = Voter.objects.filter(election=e, user=user).first()
    if v:
        return v, False
    if enrol_code is not None:
        c = EnrolCode.objects.select_for_update().filter(election=e, code=enrol_code.strip().upper()).first()
        if not c:
            raise Refus("Code d'enrôlement inconnu pour cette élection.")
        if c.used_by_id:
            raise Refus("Ce code d'enrôlement a déjà été utilisé.")
        c.used_by, c.used_at = user, timezone.now()
        c.save(update_fields=["used_by", "used_at"])
    v = Voter(election=e, user=user, via=via)
    set_token(v)
    v.save()
    notify_users([user], "systeme", f"Élection « {e.title} » : vous êtes enrôlé",
                 "Votre jeton de vote personnel vous attend dans le module Élections. Notez-le : il sert une seule fois.", LINK)
    return v, True


def on_payment(payment):
    """Paiement confirmé de l'activité d'enrôlement (paiements.services.confirm) : enrôlement automatique."""
    e = getattr(payment.activity, "election", None)
    if e is None:
        return
    try:
        enrol(e, payment.user, "paiement")
    except Refus:
        pass


# ── YouTube ──

YT_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")


def youtube_id(raw):
    """Identifiant de vidéo depuis un lien YouTube (watch, youtu.be, embed, shorts, live) ou l'identifiant seul."""
    s = str(raw or "").strip()
    if not s:
        return ""
    if YT_ID.match(s):
        return s
    try:
        u = urlparse(s if "://" in s else "https://" + s)
    except ValueError:
        return None
    host = (u.hostname or "").lower().removeprefix("www.").removeprefix("m.")
    if host == "youtu.be":
        cand = u.path.strip("/").split("/")[0]
    elif host in ("youtube.com", "youtube-nocookie.com", "music.youtube.com"):
        if u.path == "/watch":
            cand = (parse_qs(u.query).get("v") or [""])[0]
        else:
            parts = u.path.strip("/").split("/")
            cand = parts[1] if len(parts) > 1 and parts[0] in ("embed", "shorts", "live", "v") else ""
    else:
        return None
    return cand if YT_ID.match(cand or "") else None


def channel_url(raw):
    s = str(raw or "").strip()
    if not s:
        return ""
    u = urlparse(s if "://" in s else "https://" + s)
    host = (u.hostname or "").lower().removeprefix("www.").removeprefix("m.")
    if host != "youtube.com" or not u.path.strip("/"):
        return None
    return "https://www.youtube.com/" + u.path.strip("/")


# ── Vote ──

def ballot_hash(election_id, seq, prev, receipt, choices):
    payload = f"{election_id}|{seq}|{prev}|{receipt}|{json.dumps(choices, sort_keys=True, separators=(',', ':'))}"
    return hashlib.sha256(payload.encode()).hexdigest()


def genesis(e):
    return hashlib.sha256(f"stepup-election|{e.id}|{e.access_code}".encode()).hexdigest()


def clean_choices(e, raw):
    """{poste: [candidats]} contrôlé : candidats validés du poste, sans doublon, au plus « seats ». Poste absent : blanc."""
    raw = raw if isinstance(raw, dict) else {}
    out = {}
    for p in e.posts.all():
        ids = raw.get(str(p.id), raw.get(p.id, [])) or []
        if not isinstance(ids, list):
            ids = [ids]
        try:
            ids = sorted({int(i) for i in ids})
        except (TypeError, ValueError):
            raise Refus("Bulletin illisible.")
        if len(ids) > p.seats:
            raise Refus(f"« {p.title} » : {p.seats} choix au plus.")
        ok = set(p.candidates.filter(status="approved", pk__in=ids).values_list("pk", flat=True))
        if ok != set(ids):
            raise Refus(f"« {p.title} » : candidat inconnu.")
        if not ids and not p.allow_blank:
            raise Refus(f"« {p.title} » : le vote blanc n'est pas permis, choisissez au moins un candidat.")
        out[str(p.id)] = ids
    return out


@transaction.atomic
def cast(e, user, token, raw_choices):
    chacun_son_tour("urne", e.pk)  # un bulletin à la fois : numéro suivant et chaîne d'empreintes
    if e.phase() != "vote":
        raise Refus("Le vote n'est pas ouvert." if e.phase() != "resultats" else "Le vote est clos.")
    v = Voter.objects.select_for_update().filter(election=e, user=user).first()
    if not v:
        raise Refus("Vous n'êtes pas enrôlé pour cette élection.")
    if v.has_voted:
        raise Refus("Vous avez déjà voté : le vote est unique.")
    if not hmac.compare_digest(v.token_hash, token_digest(str(token or ""))):
        raise Refus("Jeton de vote incorrect.")
    choices = clean_choices(e, raw_choices)
    v.has_voted, v.voted_on, v.token_reveal = True, timezone.localdate(), ""
    v.save(update_fields=["has_voted", "voted_on", "token_reveal"])
    # Urne : verrou par élection (numéro suivant), bulletin sans aucun lien avec le compte.
    last = Ballot.objects.select_for_update().filter(election=e).order_by("-seq").first()
    seq, prev = (last.seq + 1, last.hash) if last else (1, genesis(e))
    receipt = f"R-{code(4)}-{code(4)}-{code(2)}"
    b = Ballot.objects.create(election=e, seq=seq, receipt=receipt, choices=choices, prev_hash=prev,
                              hash=ballot_hash(e.id, seq, prev, receipt, choices))
    return b


def verify_chain(e):
    prev = genesis(e)
    for b in e.ballots.all():
        if b.prev_hash != prev or b.hash != ballot_hash(e.id, b.seq, b.prev_hash, b.receipt, b.choices):
            return False, b.seq
        prev = b.hash
    return True, None


def results(e):
    ballots = list(e.ballots.all())
    out = []
    for p in e.posts.prefetch_related("candidates__user"):
        cands = [c for c in p.candidates.all() if c.status == "approved"]
        counts = {c.id: 0 for c in cands}
        blank = 0
        for b in ballots:
            ids = b.choices.get(str(p.id), [])
            if not ids:
                blank += 1
            for i in ids:
                if i in counts:
                    counts[i] += 1
        ranked = sorted(cands, key=lambda c: -counts[c.id])
        top, tie = ranked[:p.seats], False
        if len(ranked) > p.seats and counts[top[-1].id] == counts[ranked[p.seats].id] and counts[top[-1].id] > 0:
            tie, cut = True, counts[top[-1].id]  # égalité au dernier siège : signalée, jamais tranchée par le système
            elected = {c.id for c in top if counts[c.id] > cut}
        else:
            elected = {c.id for c in top if counts[c.id] > 0}
        out.append({"post": p.id, "title": p.title, "seats": p.seats, "blank": blank,
                    "tie": tie,
                    "candidates": [{"id": c.id, "name": c.user.get_full_name(), "votes": counts[c.id],
                                    "share": round(100 * counts[c.id] / len(ballots), 1) if ballots else 0,
                                    "elected": c.id in elected} for c in ranked]})
    return out


def next_seq_info(e):
    return e.ballots.aggregate(n=Max("seq"))["n"] or 0


def make_codes(e, n):
    made = []
    for _ in range(max(1, min(int(n), 500))):
        while True:
            c = f"ENR-{code(4)}-{code(4)}"
            if not EnrolCode.objects.filter(code=c).exists():
                break
        made.append(EnrolCode(election=e, code=c))
    EnrolCode.objects.bulk_create(made)
    return [m.code for m in made]


def candidate_user_ok(user, e):
    return user.role == Role.ETUDIANT and in_scope(user, e) and Voter.objects.filter(election=e, user=user).exists()


CORRECTION_HOURS = 48


def correct_until(c):
    """Candidature refusée : corrigible jusqu'à la clôture du dépôt, et au moins 48 h après le refus, sans dépasser l'ouverture du vote."""
    if c.status != "rejected":
        return None
    e = c.post.election
    end = max(e.cand_end, c.rejected_at + timezone.timedelta(hours=CORRECTION_HOURS)) if c.rejected_at else e.cand_end
    return min(end, e.vote_start)


def can_edit(c, now=None):
    now = now or timezone.now()
    if c.post.election.phase(now) == "candidatures":
        return c.status != "approved"
    return c.status == "rejected" and c.post.election.phase(now) == "campagne" and now < correct_until(c)


def can_withdraw(c):
    return c.status in ("pending", "approved") and c.post.election.phase() in ("candidatures", "campagne")


def my_candidature(user, e):
    """Une seule candidature par personne et par élection. Anciennes données : la validée d'abord, puis la plus récente."""
    rows = list(Candidate.objects.filter(post__election=e, user=user).select_related("user", "post__election"))
    rank = {"approved": 3, "pending": 2, "rejected": 1}
    return max(rows, key=lambda c: (rank.get(c.status, 0), c.id), default=None)


def randomized(qs):
    """Ordre des candidats tiré au hasard à chaque affichage : aucun avantage de position."""
    items = list(qs)
    secrets.SystemRandom().shuffle(items)
    return items


def tick(now=None):
    """Tâche planifiée (chaque heure, avec les rappels d'activités) : annonce chaque phase aux comptes de la portée,
    puis, pendant le vote, rappel toutes les 24 h aux enrôlés qui n'ont pas encore voté."""
    from .models import PHASES, Election
    now = now or timezone.now()
    sent = 0
    for e in Election.objects.all():
        ph = e.phase(now)
        if ph != "preparation" and ph not in (e.announced or []):
            msg = {"candidatures": ("Dépôt des candidatures ouvert", "Déposez votre candidature (photo, programme, vidéo) dans le module Élections."),
                   "campagne": ("La campagne électorale commence", "Découvrez les candidats et leurs discours en vidéo."),
                   "vote": ("Le vote est ouvert", "Votez avec votre jeton personnel : une seule fois, et c'est secret."),
                   "resultats": ("Résultats publiés", "Consultez les résultats et vérifiez votre reçu dans l'urne publique.")}[ph]
            sent += notify_users(list(scope_users(e)), "systeme", f"{e.title} · {msg[0]}", msg[1], LINK)
            e.announced = list(e.announced or []) + [ph]
            e.save(update_fields=["announced"])
        if ph == "vote" and (not e.last_vote_reminder or now - e.last_vote_reminder >= timezone.timedelta(hours=24)):
            if e.last_vote_reminder or "vote" in (e.announced or []):
                left = e.vote_end - now
                hours = int(left.total_seconds() // 3600)
                users = [v.user for v in e.voters.filter(has_voted=False).select_related("user")]
                if users and e.last_vote_reminder:
                    sent += notify_users(users, "systeme", f"Rappel : votez pour « {e.title} »",
                                         f"Le vote ferme dans {hours} h. Votre voix compte : votez avec votre jeton.", LINK)
                e.last_vote_reminder = now
                e.save(update_fields=["last_vote_reminder"])
    return sent


__all__ = ["Refus", "Candidate"]
