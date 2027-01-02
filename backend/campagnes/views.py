from datetime import date, timedelta

from django.db.models import Count, F
from django.utils import timezone
from django.utils.dateparse import parse_date, parse_datetime
from rest_framework import status
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, audit
from accounts.permissions import IsActive, IsSuperAdmin
from universites import espace
from .models import AUDIENCES, Campaign, CampaignSignup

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
            "audience": c.audience, "audience_label": AUDIENCES[c.audience],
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
    if not c:  # le public d'une campagne est fixé à sa création
        aud = str(data.get("audience") or "etudiant")
        if aud not in AUDIENCES:
            raise ValueError("Public de campagne inconnu.")
        out["audience"] = aud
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
        out = {"name": c.name, "description": c.description, "code": c.code, "open": st == "open", "audience": c.audience,
               "state": st, "message": CLOSED_MSG.get(st, ""), "ends_at": c.ends_at}
        if c.auditoire_id:  # campagne de chef : informations communes préremplies (aucune donnée personnelle, sauf le nom du CP affiché)
            from auditoires.models import PROMOTIONS, VACATIONS
            a = c.auditoire
            out["auditoire"] = {"name": a.name, "university": a.university, "filiere": a.filiere, "promotion": a.promotion,
                                "promotion_label": PROMOTIONS.get(a.promotion, a.promotion), "vacation": a.vacation,
                                "vacation_label": VACATIONS.get(a.vacation, ""), "groupe": a.groupe,
                                "chef": a.chef.get_full_name() if a.chef else ""}
        return Response(out)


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
        if u.role != c.audience:
            return refus(f"Cette campagne s'adresse aux comptes « {AUDIENCES[c.audience]} ».", status.HTTP_403_FORBIDDEN)
        done = CampaignSignup.objects.filter(campaign=c, user=u).first()
        if done:
            return Response({"joined": True, "already": True, "new_account": done.new_account, **auditoire_request(c, u)})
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
        # Exception à la validation par la Coordination : inscrit par une campagne, l'étudiant obtient son matricule aussitôt.
        from accounts.inscriptions import validate as validate_inscription
        validate_inscription(u, source="campagne")
        changed = [f for f, v in (("universite", uni), ("filiere", fil)) if v and not getattr(u, f)]
        for f in changed:
            setattr(u, f, uni[:160] if f == "universite" else fil[:120])
        if changed:
            u.save(update_fields=changed)
        audit(request, "campaign_join", c.code, f"{'nouveau compte' if new else 'compte existant'} · {uni}")
        return Response({"joined": True, "already": False, "new_account": new, **auditoire_request(c, u)}, status=status.HTTP_201_CREATED)


def auditoire_request(c, u):
    """Campagne d'un chef : le profil prend l'écriture de l'auditoire et la demande part au CP, qui valide."""
    if not c.auditoire_id or u.role != Role.ETUDIANT:
        return {}
    from auditoires import services as AS
    from auditoires.models import JoinRequest
    a = c.auditoire
    if AS.membership_of(u, a.year):
        m = AS.membership_of(u, a.year)
        return {"auditoire": {"status": "member" if m.auditoire_id == a.pk else "other", "name": m.auditoire.name}}
    if JoinRequest.objects.filter(auditoire=a, student=u, status="pending").exists():
        return {"auditoire": {"status": "pending", "name": a.name, "chef": a.chef.get_full_name() if a.chef else ""}}
    if not a.chef:
        return {"auditoire": {"status": "error", "name": a.name, "message": "Cet auditoire n'a plus de chef de promotion."}}
    fixes = AS.corrections(u, a)
    try:
        AS.request_access(u, a.chef.matricule, correct=True, source="campagne")
    except AS.Refus as e:
        return {"auditoire": {"status": "error", "name": a.name, "message": str(e)}}
    return {"auditoire": {"status": "pending", "name": a.name, "chef": a.chef.get_full_name(), "corrections": fixes}}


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


def find_member(d, audience="etudiant"):
    """Compte du public de la campagne correspondant aux réponses : e-mail, puis téléphone,
    puis nom complet + (date de naissance ou université / organisation)."""
    students = User.objects.filter(role=audience)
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
    org = fold(d.get("organisation"))
    for u in students.only("id", "first_name", "last_name", "universite", "organisation"):
        k = name_key(u.first_name, u.last_name)
        if k not in (full, short):
            continue
        same_birth = birth and CampaignSignup.objects.filter(user=u, birth_date=birth).exists()
        same_uni = (uni and fold(u.universite) == uni) or (org and fold(u.organisation or (u.team_of.organisation if u.team_of_id else "")) == org)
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
        c = Campaign.objects.filter(code=str(code).upper()).first()
        if not c:
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        u, by = find_member(request.data, c.audience)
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
        u = User.objects.filter(pk=data.get("u")).first()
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


# ── Campagnes « Entreprises » et « Administrations » ─────────────────────────────────────────────
# La personne identifie son organisation. Nouvelle organisation : compte principal, actif tout de suite.
# Organisation déjà inscrite : la personne rejoint son équipe (maître de stage, contact de stage…),
# en attente de validation par l'administration ; le responsable de l'organisation est prévenu.
from django.contrib.auth import password_validation
from django.core.exceptions import ValidationError as DjangoValidationError

from accounts.models import Statut
from notifications.views import notify_users

MEMBER_TASKS = {
    "entreprise": ["ent.offres.view", "ent.cand.view", "ent.aca.dispo", "ent.aca.decide", "ent.stag.view", "ent.stag.cotation",
                   "ent.stag.send", "ent.stag.rectif", "ent.etab.threads", "ent.agenda.view"],
    "universite": ["uni.etu.view", "uni.dem.view", "uni.dem.approve", "uni.dem.reject", "uni.codes.generate", "uni.codes.letters",
                   "uni.cot.view", "uni.cot.validate", "uni.suivi.view", "uni.suivi.threads"],
}


def org_owner(audience, name):
    key = fold(name)
    if not key:
        return None
    for u in User.objects.filter(role=audience, team_of__isnull=True).exclude(organisation="").only("id", "organisation"):
        if fold(u.organisation) == key:
            return User.objects.get(pk=u.pk)
    return None


class OrgSearchView(APIView):
    """Suggestions d'organisations déjà inscrites (noms seulement), pour « Identifiez votre entreprise »."""
    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def get(self, request, code):
        c = Campaign.objects.filter(code=str(code).upper()).first()
        if not c or c.audience == "etudiant":
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        q = fold(request.query_params.get("q"))
        if len(q) < 2:
            return Response({"results": []})
        names = sorted({u.organisation for u in User.objects.filter(role=c.audience, team_of__isnull=True, statut=Statut.ACTIF).exclude(organisation="")
                        if q in fold(u.organisation)})[:10]
        return Response({"results": names})


class OrgSignupView(APIView):
    """Création du compte d'une personne d'entreprise ou d'administration arrivée par une campagne."""
    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request, code):
        c = Campaign.objects.filter(code=str(code).upper()).first()
        if not c or c.audience == "etudiant":
            return refus("Lien de campagne inconnu.", status.HTTP_404_NOT_FOUND)
        st = c.state()
        if st != "open":
            return refus(CLOSED_MSG[st], status.HTTP_409_CONFLICT)
        d = request.data
        org = str(d.get("organisation") or "").strip()[:160]
        first, last = str(d.get("prenom") or "").strip()[:150], str(d.get("nom") or "").strip()[:150]
        email = str(d.get("email") or "").strip().lower()
        fonction = str(d.get("fonction") or "").strip()[:120]
        password = str(d.get("password") or "")
        if not org or not first or not last or "@" not in email:
            return refus("Complétez l'organisation, le nom et l'e-mail.")
        if User.objects.filter(email__iexact=email).exists():
            return refus("Cette adresse e-mail appartient déjà à un compte STEP-Up.", status.HTTP_409_CONFLICT)
        owner = org_owner(c.audience, org)
        probe = User(email=email, first_name=first, last_name=last)
        try:
            password_validation.validate_password(password, probe)
        except DjangoValidationError as e:
            return refus(" ".join(e.messages))
        common = dict(email=email, password=password, role=c.audience, first_name=first, last_name=last, fonction=fonction,
                      telephone=str(d.get("tel") or "").strip()[:32], ville=str(d.get("ville") or "").strip()[:80], pays=str(d.get("pays") or "CD")[:2])
        if owner:
            u = User.objects.create_user(statut=Statut.EN_ATTENTE, team_of=owner, tasks=MEMBER_TASKS[c.audience], **common)
            CampaignSignup.objects.create(campaign=c, user=u, new_account=True, university=owner.organisation)
            audit(request, "campaign_join", c.code, f"membre d'équipe en attente · {owner.organisation}", actor=u)
            admins = list(User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF))
            notify_users([owner] + admins, "compte", f"{first} {last} demande à rejoindre {owner.organisation}",
                         f"{fonction or 'Membre'} · inscrit par la campagne « {c.name} ». À valider dans Utilisateurs.", "#/admin/utilisateurs")
            return Response({"created": True, "pending": True, "organisation": owner.organisation}, status=status.HTTP_201_CREATED)
        # Le nom d'une université ouvre son espace privé : ce compte attend l'accord du super administrateur.
        attente = c.audience == "universite"
        u = User.objects.create_user(statut=Statut.EN_ATTENTE if attente else Statut.ACTIF, organisation=org, adresse=str(d.get("adresse") or "").strip()[:200],
                                     universite=org[:160] if c.audience == "universite" else "", **common)
        audit(request, "campaign_org_created", c.code, f"{AUDIENCES[c.audience]} · {org}", actor=u)
        if attente:
            notify_users(list(User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF)), "compte", f"{org} demande un compte",
                         f"{first} {last} · inscrit par la campagne « {c.name} ». À valider dans Utilisateurs.", "#/admin/utilisateurs")
        return Response({"created": True, "pending": attente, "nouveau": True, "organisation": org}, status=status.HTTP_201_CREATED)


# ── Demandes d'activation (étudiant → Coordination) ─────────────────────────────────────────────
from accounts.permissions import IsCoordination
from .models import ActivationRequest


MOTIFS = {
    "universite": "Notre université n'est pas encore sur votre plateforme.",
    "stage": "Notre université n'a pas encore de représentant des stages (Département des stages) sur votre plateforme.",
    "auditoire": "Notre CP (chef de promotion) n'est pas encore enregistré sur votre plateforme.",
}


def activation_message(u, kind, detail=""):
    """« Je vous informe que je suis X, étudiant(e)… » : rédigé par le serveur, à partir du profil."""
    from auditoires.models import PROMOTIONS, VACATIONS
    who = u.get_full_name() or u.email
    promo = " ".join(x for x in (PROMOTIONS.get(u.promotion, ""), u.filiere, VACATIONS.get(u.vacation, "").lower()) if x)
    where = f" en {promo}" if promo else ""
    uni = f" à {u.universite}" if u.universite else ""
    text = (f"Bonjour, je vous informe que je suis {who}, étudiant(e){where}{uni}, actuellement inscrit(e) sur la plateforme STEP-Up"
            f"{f' (matricule {u.matricule})' if u.matricule else ''}. {MOTIFS[kind]} Merci de vous enquérir de la situation.")
    return text + (f"\nPrécision : {detail}" if detail else "")


def activation_target(u, kind):
    """(clé, libellé, établissement) de la demande, d'après le profil serveur de l'étudiant."""
    if kind in ("stage", "universite"):
        uni = (u.universite or "").strip()
        return (fold(uni), uni, uni) if uni else (None, "", "")
    from auditoires.models import PROMOTIONS, promotion_key
    if not (u.universite and u.filiere and u.promotion):
        return None, "", ""
    from auditoires.models import VACATIONS
    vac = f" · {VACATIONS[u.vacation]}" if u.vacation in VACATIONS else ""
    label = f"{PROMOTIONS.get(u.promotion, u.promotion)} {u.filiere}{vac}{(' · ' + u.groupe) if u.groupe else ''} · {u.universite}"
    return promotion_key(u.universite, u.filiere, u.promotion, u.groupe, u.vacation), label, u.universite


def act_view(a):
    return {"id": a.id, "kind": a.kind, "kind_label": ActivationRequest.KINDS[a.kind], "label": a.label, "status": a.status,
            "note": a.note, "message": a.message, "detail": a.detail, "created_at": a.created_at, "done_at": a.done_at}


class ActivationView(APIView):
    """Étudiant : ses demandes (GET) et nouvelle demande (POST {kind: universite | stage | auditoire, detail?, preview?}).
    preview : renvoie seulement le message qui sera envoyé, sans rien enregistrer."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def get(self, request):
        return Response({"requests": [act_view(a) for a in ActivationRequest.objects.filter(student=request.user)[:20]]})

    def post(self, request):
        u, kind = request.user, str(request.data.get("kind") or "")
        if u.role != Role.ETUDIANT:
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        if kind not in ActivationRequest.KINDS:
            return refus("Type de demande inconnu.")
        if kind == "stage" and not u.universite and str(request.data.get("university") or "").strip():
            u.universite = str(request.data.get("university")).strip()[:160]  # université connue de l'application, pas encore du serveur
            u.save(update_fields=["universite"])
        detail = str(request.data.get("detail") or "").strip()[:400]
        key, label, uni = activation_target(u, kind)
        if request.data.get("preview"):
            return Response({"message": activation_message(u, kind, detail), "label": label, "ready": bool(key)})
        if not key:
            return refus("Complétez d'abord votre établissement, votre filière et votre promotion dans votre profil." if kind == "auditoire"
                         else "Renseignez d'abord votre université dans votre profil.")
        if kind == "auditoire":
            from auditoires.models import AcademicYear, Auditoire
            if Auditoire.objects.filter(year=AcademicYear.current(), key=key, chef__isnull=False).exists():
                return refus("Le CP de votre promotion est déjà enregistré : demandez-lui son matricule STEP-Up ou son numéro pour rejoindre l'auditoire.", status.HTTP_409_CONFLICT)
        else:
            if User.objects.filter(role=Role.UNIVERSITE, statut=Statut.ACTIF, team_of__isnull=True).exclude(universite="").filter(espace.filtre("universite", uni)).exists():
                return refus("Le Département des stages de votre établissement est déjà sur STEP-Up : actualisez la page.", status.HTTP_409_CONFLICT)
        mine = ActivationRequest.objects.filter(student=u, kind=kind, key=key, status="open").first()
        if mine:
            return Response({**act_view(mine), "already": True})
        msg = activation_message(u, kind, detail)
        a = ActivationRequest.objects.create(student=u, kind=kind, key=key, label=label[:300], university=uni[:160], message=msg, detail=detail)
        audit(request, "activation_request", ActivationRequest.KINDS[kind], label)
        # Chaque message arrive à la Coordination et à l'administrateur (cloche + push), avec le nombre de demandes du groupe.
        n = ActivationRequest.objects.filter(kind=kind, key=key, status="open").count()
        staff = list(User.objects.filter(role__in=[Role.COORDINATION, Role.SUPERADMIN], statut=Statut.ACTIF, team_of__isnull=True))
        notify_users(staff, "systeme", f"{ActivationRequest.KINDS[kind]} · {label}" + (f" · {n} demandes" if n > 1 else ""),
                     msg, "#/coord/activations", actor=u)
        return Response({**act_view(a), "already": False}, status=status.HTTP_201_CREATED)


class ActivationAdminView(APIView):
    """Coordination : demandes ouvertes regroupées par établissement / promotion (GET) ; « traitée » (POST)."""
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.act.view", "post": "coord.act.resolve"}

    def get(self, request):
        groups = {}
        for a in ActivationRequest.objects.filter(status="open").select_related("student").order_by("created_at"):
            g = groups.setdefault((a.kind, a.key), {"kind": a.kind, "kind_label": ActivationRequest.KINDS[a.kind], "key": a.key, "label": a.label,
                                                    "university": a.university, "since": a.created_at, "students": []})
            g["students"].append({"name": a.student.get_full_name(), "email": a.student.email, "at": a.created_at,
                                  "message": a.message, "detail": a.detail, "telephone": a.student.telephone, "matricule": a.student.matricule})
        out = sorted(groups.values(), key=lambda g: (-len(g["students"]), g["since"]))
        done = ActivationRequest.objects.filter(status="done").values("kind", "key", "label", "note", "done_at", "student__first_name", "student__last_name",
                                                                        "student__email", "student__matricule").order_by(F("done_at").desc(nulls_last=True))[:200]
        seen, history = {}, []
        for d in done:
            who = {"name": f'{d.pop("student__first_name")} {d.pop("student__last_name")}'.strip(), "email": d.pop("student__email"),
                   "matricule": d.pop("student__matricule")}
            g = (d["kind"], d["key"])
            if g not in seen:
                seen[g] = {**d, "kind_label": ActivationRequest.KINDS[d["kind"]], "students": []}
                history.append(seen[g])
            seen[g]["students"].append(who)
        return Response({"open": [{**g, "count": len(g["students"])} for g in out], "history": history[:30]})

    def post(self, request):
        kind, key, note = str(request.data.get("kind") or ""), str(request.data.get("key") or ""), str(request.data.get("note") or "").strip()[:400]
        rows = ActivationRequest.objects.filter(kind=kind, key=key, status="open").select_related("student")
        if not rows.exists():
            return refus("Aucune demande ouverte pour cet établissement ou cette promotion.", status.HTTP_404_NOT_FOUND)
        students, label = [r.student for r in rows], rows[0].label
        rows.update(status="done", note=note, done_at=timezone.now(), done_by=request.user)
        what = {"universite": "Votre université sur STEP-Up", "stage": "Le Département des stages de votre établissement",
                "auditoire": "Le CP de votre promotion"}[kind]
        notify_users(students, "valve" if kind == "auditoire" else "stage", f"{what} : votre demande a été traitée", note or label,
                     "#/e-valve?t=auditoire" if kind == "auditoire" else "#/stage-academique", actor=request.user)
        audit(request, "activation_done", ActivationRequest.KINDS[kind], f"{label} · {len(students)} étudiant(s)")
        return Response({"done": len(students)})
