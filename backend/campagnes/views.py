from datetime import date, timedelta

from django.db.models import Count
from django.utils import timezone
from django.utils.dateparse import parse_date, parse_datetime
from rest_framework import status
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, audit
from accounts.permissions import IsActive, IsSuperAdmin
from .models import Campaign, CampaignSignup

STATES = {"open": "Ouverte", "paused": "En pause", "upcoming": "Pas encore ouverte", "ended": "Terminée", "full": "Complète"}
CLOSED_MSG = {"paused": "Cette campagne est en pause.", "upcoming": "Cette campagne n'est pas encore ouverte.",
              "ended": "Cette campagne est terminée.", "full": "Cette campagne a atteint son nombre maximal d'inscriptions."}


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def when(v):
    if v in (None, ""):
        return None
    d = parse_datetime(str(v))
    if d is None:
        raise ValueError("Date invalide.")
    return d if d.tzinfo else timezone.make_aware(d)


def admin_view(c):
    n = getattr(c, "n", None)
    return {"id": c.id, "name": c.name, "description": c.description, "code": c.code, "active": c.active,
            "starts_at": c.starts_at, "ends_at": c.ends_at, "max_signups": c.max_signups, "created_at": c.created_at,
            "state": c.state(), "state_label": STATES[c.state()], "signups": n if n is not None else c.signups.count(),
            "new_accounts": c.signups.filter(new_account=True).count()}


def read(data, c=None):
    name = str(data.get("name", c.name if c else "")).strip()
    if not name:
        raise ValueError("Donnez un nom à la campagne.")
    out = {"name": name[:120], "description": str(data.get("description", c.description if c else "") or "").strip()[:400]}
    for k in ("starts_at", "ends_at"):
        if k in data or not c:
            out[k] = when(data.get(k))
    s, e = out.get("starts_at", c.starts_at if c else None), out.get("ends_at", c.ends_at if c else None)
    if s and e and e <= s:
        raise ValueError("La fin doit être après le début.")
    if "max_signups" in data or not c:
        m = data.get("max_signups")
        out["max_signups"] = int(m) if m not in (None, "", 0, "0") else None
        if out["max_signups"] is not None and out["max_signups"] < 1:
            raise ValueError("Nombre maximal invalide.")
    if "active" in data:
        out["active"] = bool(data.get("active"))
    return out


class AdminListView(APIView):
    """Administrateur : liste et création des campagnes."""
    permission_classes = [IsSuperAdmin]

    def get(self, request):
        qs = Campaign.objects.annotate(n=Count("signups"))
        return Response({"campaigns": [admin_view(c) for c in qs]})

    def post(self, request):
        try:
            data = read(request.data)
        except (ValueError, TypeError) as e:
            return refus(str(e))
        c = Campaign.objects.create(created_by=request.user, **data)
        audit(request, "campaign_create", c.code, c.name)
        return Response(admin_view(c), status=status.HTTP_201_CREATED)


class AdminDetailView(APIView):
    """Administrateur : détail (inscrits), modification, pause/reprise, suppression."""
    permission_classes = [IsSuperAdmin]

    def get(self, request, pk):
        c = Campaign.objects.filter(pk=pk).first()
        if not c:
            return refus("Campagne introuvable.", status.HTTP_404_NOT_FOUND)
        rows = c.signups.select_related("user")
        by_uni = rows.values("university").annotate(n=Count("id")).order_by("-n")
        return Response({**admin_view(c),
                         "by_university": [{"university": r["university"] or "Non renseignée", "n": r["n"]} for r in by_uni],
                         "people": [{"name": s.user.get_full_name(), "email": s.user.email, "university": s.university, "niveau": s.niveau,
                                     "filiere": s.filiere, "birth_date": s.birth_date, "new_account": s.new_account, "at": s.created_at} for s in rows[:500]]})

    def patch(self, request, pk):
        c = Campaign.objects.filter(pk=pk).first()
        if not c:
            return refus("Campagne introuvable.", status.HTTP_404_NOT_FOUND)
        try:
            data = read(request.data, c)
        except (ValueError, TypeError) as e:
            return refus(str(e))
        for k, v in data.items():
            setattr(c, k, v)
        c.save()
        audit(request, "campaign_update", c.code, f"{c.name} · {STATES[c.state()]}")
        return Response(admin_view(c))

    def delete(self, request, pk):
        c = Campaign.objects.filter(pk=pk).first()
        if not c:
            return refus("Campagne introuvable.", status.HTTP_404_NOT_FOUND)
        audit(request, "campaign_delete", c.code, f"{c.name} · {c.signups.count()} inscrit(s)")
        c.delete()  # les comptes créés restent ; seul le rattachement à la campagne disparaît
        return Response(status=status.HTTP_204_NO_CONTENT)


class PublicView(APIView):
    """Page ouverte par le QR code : nom de la campagne et état, sans aucune donnée personnelle."""
    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def get(self, request, code):
        c = Campaign.objects.filter(code=str(code).upper()).first()
        if not c:
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        st = c.state()
        return Response({"name": c.name, "description": c.description, "code": c.code, "open": st == "open",
                         "state": st, "message": CLOSED_MSG.get(st, ""), "ends_at": c.ends_at})


class JoinView(APIView):
    """Étudiant connecté (compte créé à l'instant ou existant) : rattachement à la campagne."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request, code):
        u = request.user
        c = Campaign.objects.filter(code=str(code).upper()).first()
        if not c:
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        if u.role != Role.ETUDIANT:
            return refus("Les campagnes d'inscription concernent les comptes étudiants.", status.HTTP_403_FORBIDDEN)
        done = CampaignSignup.objects.filter(campaign=c, user=u).first()
        if done:
            return Response({"joined": True, "already": True, "new_account": done.new_account})
        st = c.state()
        if st != "open":
            return refus(CLOSED_MSG[st], status.HTTP_409_CONFLICT)
        uni = str(request.data.get("university") or u.universite or "").strip()[:200]
        fil = str(request.data.get("filiere") or u.filiere or "").strip()[:160]
        niv = str(request.data.get("niveau") or "").strip()[:40]
        try:
            birth = parse_date(str(request.data.get("birth_date") or "")) if request.data.get("birth_date") else None
        except ValueError:
            birth = None
        if birth and not (date(1900, 1, 1) < birth < timezone.localdate()):
            birth = None
        # « Nouveau compte » : créé dans l'heure, déclaré par le parcours d'inscription de la campagne.
        new = bool(request.data.get("new_account")) and u.date_joined >= timezone.now() - timedelta(hours=1)
        CampaignSignup.objects.create(campaign=c, user=u, new_account=new, university=uni, niveau=niv, filiere=fil, birth_date=birth)
        changed = [f for f, v in (("universite", uni), ("filiere", fil)) if v and not getattr(u, f)]
        for f in changed:
            setattr(u, f, uni[:160] if f == "universite" else fil[:120])
        if changed:
            u.save(update_fields=changed)
        audit(request, "campaign_join", c.code, f"{'nouveau compte' if new else 'compte existant'} · {uni}")
        return Response({"joined": True, "already": False, "new_account": new}, status=status.HTTP_201_CREATED)


# ── Membre déjà inscrit : reconnaissance à la fin du formulaire ──────────────────────────
# Le formulaire va jusqu'au bout ; avant de créer le compte, le serveur croise les réponses avec les membres.
# Trouvé : « Est-ce vous ? » (prénom + e-mail masqué seulement). Oui : le compte s'ouvre avec SON mot de passe
# (celui saisi dans le formulaire, ou celui du compte), avec le même verrouillage qu'à la connexion.
# Jamais d'ouverture de compte sur la seule base du nom ou de la date de naissance.
import re
import unicodedata

from django.conf import settings
from django.contrib.auth.hashers import make_password
from django.core import signing

from accounts.models import AuthEvent, User

MATCH_SALT = "campagnes.match"
MATCH_MAX_AGE = 15 * 60
_DUMMY = make_password("campagne-compte-inconnu")


def fold(s):
    s = unicodedata.normalize("NFD", str(s or "")).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", " ", s).strip()


def name_key(*parts):
    return " ".join(sorted(w for p in parts for w in fold(p).split()))


def phone_key(v):
    d = re.sub(r"\D", "", str(v or ""))
    return d[-9:] if len(d) >= 9 else ""


def mask_email(e):
    user, _, dom = str(e).partition("@")
    host, _, tld = dom.rpartition(".")
    return f"{user[:1]}•••@{host[:1]}•••.{tld}" if host else f"{user[:1]}•••"


def find_member(d):
    """Compte étudiant correspondant aux réponses : e-mail, puis téléphone, puis nom complet + (date de naissance ou université)."""
    students = User.objects.filter(role=Role.ETUDIANT)
    email = str(d.get("email") or "").strip()
    if email:
        u = students.filter(email__iexact=email).first()
        if u:
            return u, "email"
    pk = phone_key(d.get("tel"))
    if pk:
        for u in students.exclude(telephone="").only("id", "telephone"):
            if phone_key(u.telephone) == pk:
                return students.get(pk=u.pk), "phone"
    full = name_key(d.get("prenom"), d.get("nom"), d.get("postnom"))
    short = name_key(d.get("prenom"), d.get("nom"))
    if not short or len(short.split()) < 2:
        return None, ""
    birth = str(d.get("birth_date") or "")[:10]
    uni = fold(d.get("university"))
    for u in students.only("id", "first_name", "last_name", "universite"):
        k = name_key(u.first_name, u.last_name)
        if k not in (full, short):
            continue
        same_birth = birth and CampaignSignup.objects.filter(user=u, birth_date=birth).exists()
        same_uni = uni and fold(u.universite) == uni
        if same_birth or same_uni:
            return students.get(pk=u.pk), "name"
    return None, ""


class MatchView(APIView):
    """Fin du formulaire : la personne est-elle déjà membre ? Ne révèle que le prénom et un e-mail masqué."""
    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign_match"

    def post(self, request, code):
        if not Campaign.objects.filter(code=str(code).upper()).exists():
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        u, by = find_member(request.data)
        if not u:
            return Response({"match": False})
        return Response({"match": True, "by": by, "first_name": u.first_name, "email_hint": mask_email(u.email),
                         "has_password": u.has_usable_password(),
                         "ref": signing.dumps({"u": u.pk, "c": str(code).upper()}, salt=MATCH_SALT)})


class ClaimView(APIView):
    """« Oui, c'est moi » : vérifie le mot de passe du compte reconnu (mêmes règles de verrouillage que la connexion).
    Réponse : l'e-mail du compte, pour la connexion habituelle (/api/auth/login/) qui ouvre la session."""
    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    def post(self, request, code):
        try:
            data = signing.loads(str(request.data.get("ref") or ""), salt=MATCH_SALT, max_age=MATCH_MAX_AGE)
        except signing.BadSignature:
            return refus("Vérification expirée : recommencez la dernière étape.", status.HTTP_400_BAD_REQUEST)
        u = User.objects.filter(pk=data.get("u"), role=Role.ETUDIANT).first()
        password = str(request.data.get("password") or "")
        if not u or data.get("c") != str(code).upper():
            User(password=_DUMMY).check_password(password)
            return refus("Mot de passe incorrect.", status.HTTP_401_UNAUTHORIZED)
        if u.is_locked:
            wait = int((u.locked_until - timezone.now()).total_seconds()) + 1
            return refus(f"Trop de tentatives. Réessayez dans {wait} s.", status.HTTP_429_TOO_MANY_REQUESTS)
        if not u.check_password(password):
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, u.email, "Mot de passe incorrect (campagne)", u)
            u.failed_logins += 1
            if u.failed_logins >= settings.LOGIN_MAX_FAILURES:
                u.locked_until = timezone.now() + timedelta(minutes=settings.LOGIN_LOCK_MINUTES)
                u.failed_logins = 0
                audit(request, "Compte verrouillé (échecs de connexion)", u)
            u.save(update_fields=["failed_logins", "locked_until"])
            return refus("Mot de passe incorrect.", status.HTTP_401_UNAUTHORIZED)
        return Response({"email": u.email})
