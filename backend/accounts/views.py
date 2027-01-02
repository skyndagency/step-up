import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import make_password
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework import generics, mixins, permissions, serializers as drf_serializers, status, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken
from rest_framework_simplejwt.tokens import RefreshToken, Token

from .models import AuditLog, AuthEvent, Inscription, Role, Statut, User, UserSession, audit, client_info
from .permissions import IsActive, IsSuperAdmin
from .serializers import (AdminUserSerializer, ChangePasswordSerializer, CompleteProfileSerializer, LoginSerializer,
                          RegisterSerializer, UserSerializer)

# Haché factice : on vérifie toujours un mot de passe, même pour un e-mail inconnu,
# afin que le temps de réponse ne révèle pas l'existence du compte.
_DUMMY_HASH = make_password("stepup-dummy-password-0")
GENERIC_ERROR = "E-mail ou mot de passe incorrect."


def verify_google_token(credential):
    """Vérifie la signature, l'audience et l'émetteur du jeton d'identité Google ; renvoie ses revendications."""
    from google.auth.transport import requests as g_requests
    from google.oauth2 import id_token
    return id_token.verify_oauth2_token(credential, g_requests.Request(), settings.GOOGLE_CLIENT_ID)


def _lifetime(remember):
    """« Rester connecté » : session longue (REMEMBER_LIFETIME, 30 jours) ; sinon durée normale (1 jour)."""
    return settings.REMEMBER_LIFETIME if remember else settings.SIMPLE_JWT["REFRESH_TOKEN_LIFETIME"]


def _set_refresh_cookie(resp, token, remember=False):
    c = settings.REFRESH_COOKIE
    resp.set_cookie(c["key"], token, max_age=int(_lifetime(remember).total_seconds()),
                    path=c["path"], httponly=c["httponly"], secure=c["secure"], samesite=c["samesite"])


def _open_session(request, user):
    info = client_info(request)
    return UserSession.objects.create(user=user, ip=info["ip"], user_agent=info["user_agent"],
                                      browser=info["browser"], os=info["os"], device=info["device"])


def _tokens_response(user, http_status=status.HTTP_200_OK, session=None, remember=False, appli=False, jti=None):
    """Jeton d'accès dans le corps (gardé en mémoire côté client), jeton de rafraîchissement en cookie HttpOnly.
    [appli] : le jeton d'accès dit de quel renouvellement il vient (rt). [jti] : redonne ce jeton déjà émis, sans en créer un autre."""
    if jti:
        refresh = Token.for_user.__func__(RefreshToken, user)
        refresh["jti"] = jti
    else:
        refresh = RefreshToken.for_user(user)
    refresh["role"] = user.role
    if remember:
        refresh["rem"] = 1
        refresh.set_exp(lifetime=settings.REMEMBER_LIFETIME)
    if session is not None:
        refresh["sid"] = str(session.sid)
    access = refresh.access_token
    access["role"] = user.role
    if appli:
        access["rt"] = refresh["jti"]
        if not jti:
            UserSession.objects.filter(pk=session.pk).update(jti_courant=refresh["jti"])
    resp = Response({"access": str(access), "user": UserSerializer(user).data}, status=http_status)
    _set_refresh_cookie(resp, str(refresh), remember)
    return resp


class RegisterView(generics.CreateAPIView):
    serializer_class = RegisterSerializer
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "register"

    def create(self, request, *args, **kwargs):
        ser = self.get_serializer(data=request.data)
        if not ser.is_valid():
            field, msgs = next(iter(ser.errors.items()))
            msg = msgs[0] if isinstance(msgs, list) and msgs else msgs
            AuthEvent.record(request, AuthEvent.Kind.SIGNUP_FAILED, request.data.get("email", ""), f"{field} : {msg}")
            raise drf_serializers.ValidationError(ser.errors)
        user = ser.save()
        audit(request, "Inscription", user, user.get_role_display(), actor=user)
        if user.inscription == Inscription.ATTENTE:
            from .inscriptions import notify_staff
            notify_staff(user)
        if user.statut != Statut.ACTIF:
            from notifications.views import notify_admins_of_pending_company
            notify_admins_of_pending_company(user)
            return Response({"pending": True, "user": UserSerializer(user).data}, status=status.HTTP_201_CREATED)
        return _tokens_response(user, status.HTTP_201_CREATED, _open_session(request, user), remember=bool(request.data.get("remember")))


class LoginView(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    def post(self, request):
        ser = LoginSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        email = ser.validated_data["email"].strip().lower()
        password = ser.validated_data["password"]
        user = User.objects.filter(email__iexact=email).first()
        if user is None:
            User(password=_DUMMY_HASH).check_password(password)  # même coût qu'un compte réel
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte inconnu")
            return Response({"detail": GENERIC_ERROR}, status=status.HTTP_401_UNAUTHORIZED)
        if user.is_locked:
            wait = int((user.locked_until - timezone.now()).total_seconds()) + 1
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte verrouillé", user)
            return Response({"detail": f"Trop de tentatives. Réessayez dans {wait} s."},
                            status=status.HTTP_429_TOO_MANY_REQUESTS)
        if not user.check_password(password):
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Mot de passe incorrect", user)
            user.failed_logins += 1
            if user.failed_logins >= settings.LOGIN_MAX_FAILURES:
                user.locked_until = timezone.now() + timedelta(minutes=settings.LOGIN_LOCK_MINUTES)
                user.failed_logins = 0
                audit(request, "Compte verrouillé (échecs de connexion)", user)
            user.save(update_fields=["failed_logins", "locked_until"])
            return Response({"detail": GENERIC_ERROR}, status=status.HTTP_401_UNAUTHORIZED)
        if user.statut == Statut.SUSPENDU:
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte suspendu", user)
            return Response({"detail": "Ce compte est suspendu. Contactez la Coordination STEP-Up."},
                            status=status.HTTP_403_FORBIDDEN)
        if user.statut == Statut.EN_ATTENTE:
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte en attente de validation", user)
            return Response({"detail": "Votre compte est en attente de validation par le Super administrateur STEP-Up."},
                            status=status.HTTP_403_FORBIDDEN)
        if user.team_of_id and user.team_of.statut != Statut.ACTIF:
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Organisation inactive", user)
            return Response({"detail": "L'organisation de ce compte n'est pas active sur STEP-Up."}, status=status.HTTP_403_FORBIDDEN)
        user.failed_logins = 0
        user.locked_until = None
        user.last_login = timezone.now()
        user.save(update_fields=["failed_logins", "locked_until", "last_login"])
        audit(request, "Connexion", user, actor=user)
        return _tokens_response(user, session=_open_session(request, user), remember=bool(request.data.get("remember")))


class ConfigView(APIView):
    """Configuration publique du front (aucune donnée sensible)."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request):
        fb = settings.FIREBASE_WEB
        firebase = fb if all(fb.get(k) for k in ("apiKey", "appId", "messagingSenderId", "projectId", "vapidKey")) else None
        android = settings.FIREBASE_ANDROID
        return Response({"google_client_id": settings.GOOGLE_CLIENT_ID or None, "firebase": firebase,
                         "android": {"google": bool(settings.GOOGLE_CLIENT_ID and settings.GOOGLE_ANDROID),
                                     "firebase": android if all(android.values()) else None}})


class GoogleLoginView(APIView):
    """Connexion / inscription avec Google. Le jeton est vérifié côté serveur, jamais côté navigateur."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    def post(self, request):
        if not settings.GOOGLE_CLIENT_ID:
            return Response({"detail": "Connexion Google non configurée sur ce serveur."}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        credential = str(request.data.get("credential", ""))[:4096]
        try:
            claims = verify_google_token(credential)
        except Exception:
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, "", "Google : jeton invalide")
            return Response({"detail": "Connexion Google refusée."}, status=status.HTTP_401_UNAUTHORIZED)
        email = str(claims.get("email", "")).lower()
        if not email or not claims.get("email_verified"):
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Google : e-mail non vérifié")
            return Response({"detail": "Adresse Google non vérifiée."}, status=status.HTTP_401_UNAUTHORIZED)
        user = User.objects.filter(email__iexact=email).first()
        created = False
        if user is None:
            role = request.data.get("role") if request.data.get("role") in (Role.ETUDIANT, Role.ENTREPRISE) else Role.ETUDIANT
            # Le profil (pays, université, filière…) reste à compléter, comme dans le formulaire d'inscription.
            user = User.objects.create_user(email=email, password=None, role=role, profile_completed=False,
                                            first_name=str(claims.get("given_name", ""))[:150], last_name=str(claims.get("family_name", ""))[:150],
                                            statut=Statut.EN_ATTENTE if role == Role.ENTREPRISE else Statut.ACTIF,
                                            inscription=Inscription.ATTENTE if role == Role.ETUDIANT else Inscription.VALIDEE)
            user.set_unusable_password()  # compte Google : pas de mot de passe local tant que l'utilisateur n'en définit pas
            user.save(update_fields=["password"])
            created = True
            audit(request, "Inscription (Google)", user, user.get_role_display(), actor=user)
        if user.statut == Statut.SUSPENDU:
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte suspendu (Google)", user)
            return Response({"detail": "Ce compte est suspendu. Contactez la Coordination STEP-Up."}, status=status.HTTP_403_FORBIDDEN)
        if user.statut == Statut.EN_ATTENTE:
            if created:
                from notifications.views import notify_admins_of_pending_company
                notify_admins_of_pending_company(user)
                return Response({"pending": True, "user": UserSerializer(user).data}, status=status.HTTP_201_CREATED)
            AuthEvent.record(request, AuthEvent.Kind.LOGIN_FAILED, email, "Compte en attente de validation (Google)", user)
            return Response({"detail": "Votre compte est en attente de validation par le Super administrateur STEP-Up."}, status=status.HTTP_403_FORBIDDEN)
        user.last_login = timezone.now()
        user.save(update_fields=["last_login"])
        audit(request, "Connexion (Google)", user, actor=user)
        return _tokens_response(user, status.HTTP_201_CREATED if created else status.HTTP_200_OK, _open_session(request, user))


class _JetonRemplace(RefreshToken):
    """Signature, type et expiration vérifiés, mais pas la liste noire : à celui qui l'emploie de la contrôler."""

    def check_blacklist(self):
        pass


def _renouveler_appli(user, session, old, remember):
    """Application mobile : si la réponse d'un renouvellement s'est perdue, l'ancien jeton redonne le même nouveau jeton,
    jusqu'à ce que celui-ci serve une première fois. Au-delà, un ancien jeton est refusé comme partout."""
    with transaction.atomic():
        # Écriture d'abord : deux demandes simultanées passent l'une après l'autre.
        if not UserSession.objects.filter(pk=session.pk, ended_at__isnull=True).update(last_seen=timezone.now()):
            raise TokenError("session revoked")
        session.refresh_from_db()
        if BlacklistedToken.objects.filter(token__jti=old["jti"]).exists():
            if not session.jti_courant or session.jti_precedent != old["jti"] or BlacklistedToken.objects.filter(token__jti=session.jti_courant).exists():
                raise TokenError("replayed")
            return _tokens_response(user, session=session, remember=remember, appli=True, jti=session.jti_courant)
        old.blacklist()
        UserSession.objects.filter(pk=session.pk).update(jti_precedent=old["jti"])
        return _tokens_response(user, session=session, remember=remember, appli=True)


class RefreshView(APIView):
    """Nouveau jeton d'accès à partir du cookie HttpOnly (rotation + liste noire de l'ancien).
    Avec l'en-tête X-Stepup-Appli (application mobile), une réponse perdue n'oblige pas à se reconnecter."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def post(self, request):
        raw = request.COOKIES.get(settings.REFRESH_COOKIE["key"])
        if not raw:
            return Response({"detail": "Session expirée."}, status=status.HTTP_401_UNAUTHORIZED)
        try:
            appli = request.headers.get("X-Stepup-Appli") == "1"
            old = _JetonRemplace(raw) if appli else RefreshToken(raw)
            user = User.objects.get(pk=old["user_id"])
            if user.statut != Statut.ACTIF:
                raise TokenError("inactive")
            session = None
            if old.get("sid"):
                session = UserSession.objects.filter(sid=old["sid"], user=user, ended_at__isnull=True).first()
                if session is None:
                    raise TokenError("session revoked")
                UserSession.objects.filter(pk=session.pk).update(last_seen=timezone.now())
            remember = bool(old.get("rem"))
            if appli:
                if session is None:
                    raise TokenError("no session")
                return _renouveler_appli(user, session, old, remember)
            old.blacklist()
            if session is not None and session.jti_courant:
                UserSession.objects.filter(pk=session.pk).update(jti_precedent="", jti_courant="")
        except (TokenError, User.DoesNotExist, KeyError):
            resp = Response({"detail": "Session expirée."}, status=status.HTTP_401_UNAUTHORIZED)
            resp.delete_cookie(settings.REFRESH_COOKIE["key"], path=settings.REFRESH_COOKIE["path"])
            return resp
        return _tokens_response(user, session=session, remember=remember)


class LogoutView(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def post(self, request):
        raw = request.COOKIES.get(settings.REFRESH_COOKIE["key"])
        if raw:
            try:
                tok = _JetonRemplace(raw)
                sessions = UserSession.objects.filter(sid=tok["sid"]) if tok.get("sid") else UserSession.objects.none()
                if BlacklistedToken.objects.filter(token__jti=tok["jti"]).exists():
                    # Jeton déjà remplacé : il ne ferme la session que si l'application n'a jamais reçu le suivant.
                    sessions = sessions.filter(jti_precedent=tok["jti"])
                for s in sessions:
                    s.end("Déconnexion")
                tok.blacklist()
            except TokenError:
                pass
        resp = Response(status=status.HTTP_204_NO_CONTENT)
        resp.delete_cookie(settings.REFRESH_COOKIE["key"], path=settings.REFRESH_COOKIE["path"])
        return resp


class MeView(generics.RetrieveUpdateAPIView):
    serializer_class = UserSerializer
    permission_classes = [IsActive]
    allow_incomplete_profile = True
    http_method_names = ["get", "patch", "head", "options"]

    def get_object(self):
        return self.request.user


class CompleteProfileView(APIView):
    """Fin d'inscription après « Continuer avec Google » : données obligatoires du formulaire, sans mot de passe."""
    permission_classes = [IsActive]
    allow_incomplete_profile = True

    def post(self, request):
        user = request.user
        if user.profile_completed:
            return Response({"detail": "Votre inscription est déjà complète."}, status=status.HTTP_400_BAD_REQUEST)
        ser = CompleteProfileSerializer(user, data=request.data)
        ser.is_valid(raise_exception=True)
        ser.save(profile_completed=True)
        audit(request, "Inscription complétée (Google)", user, user.get_role_display(), actor=user)
        if user.inscription == Inscription.ATTENTE:
            from .inscriptions import notify_staff
            notify_staff(user)
        return Response({"user": UserSerializer(user).data})


class ChangePasswordView(APIView):
    permission_classes = [IsActive]

    def post(self, request):
        ser = ChangePasswordSerializer(data=request.data, context={"request": request})
        ser.is_valid(raise_exception=True)
        first = not request.user.has_usable_password()
        request.user.set_password(ser.validated_data["new_password"])
        request.user.save(update_fields=["password"])
        audit(request, "Mot de passe défini (compte Google)" if first else "Mot de passe modifié", request.user)
        return Response({"detail": "Mot de passe défini." if first else "Mot de passe modifié."})


class AdminUserViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, mixins.UpdateModelMixin,
                       viewsets.GenericViewSet):
    serializer_class = AdminUserSerializer
    permission_classes = [IsSuperAdmin]
    http_method_names = ["get", "patch", "post", "delete", "head", "options"]

    def team_task(self, request):
        """Tâche exigée d'un membre de l'équipe du super administrateur (accounts/team.py)."""
        if self.action in ("list", "retrieve"):
            return "admin.users.view"
        if self.action in ("update", "partial_update"):
            return "admin.users.status" if set(request.data) <= {"statut"} else ["admin.users.edit"] + (["admin.users.status"] if "statut" in request.data else [])
        return {"destroy": "admin.users.delete", "unlock": "admin.sec.unlock", "create": "admin.users.edit"}.get(self.action)

    def get_queryset(self):
        qs = User.objects.exclude(statut=Statut.SUPPRIME)
        p = self.request.query_params
        if p.get("role"):
            qs = qs.filter(role=p["role"])
        if p.get("statut"):
            qs = qs.filter(statut=p["statut"])
        if p.get("q"):
            q = p["q"]
            qs = qs.filter(Q(email__icontains=q) | Q(first_name__icontains=q) | Q(last_name__icontains=q)
                           | Q(organisation__icontains=q) | Q(su_id__icontains=q))
        return qs

    def perform_update(self, serializer):
        before = {k: getattr(serializer.instance, k) for k in ("role", "statut", "universite")}
        user = serializer.save()
        changes = [f"{k}: {before[k]} -> {getattr(user, k)}" for k in before if before[k] != getattr(user, k)]
        audit(self.request, "Compte modifié", user, ", ".join(changes))
        if user.statut != Statut.ACTIF:
            for s in user.sessions.filter(ended_at__isnull=True):
                s.end("Compte " + user.get_statut_display().lower())

    def create(self, request, *args, **kwargs):
        """Création directe d'un compte par le super administrateur (entreprise, département de stage, coordination…).
        Compte actif tout de suite ; mot de passe provisoire affiché une seule fois, à changer dans « Profil »."""
        d = request.data
        email = str(d.get("email") or "").strip().lower()
        role = str(d.get("role") or "")
        if role not in Role.values:
            return Response({"detail": "Rôle inconnu."}, status=status.HTTP_400_BAD_REQUEST)
        try:
            drf_serializers.EmailField().run_validation(email)
        except drf_serializers.ValidationError:
            return Response({"detail": "Adresse e-mail invalide."}, status=status.HTTP_400_BAD_REQUEST)
        if User.objects.filter(email__iexact=email).exists():
            return Response({"detail": "Un compte existe déjà avec cette adresse e-mail."}, status=status.HTTP_409_CONFLICT)
        first, last = str(d.get("first_name") or "").strip()[:150], str(d.get("last_name") or "").strip()[:150]
        org = str(d.get("organisation") or "").strip()[:160]
        if not first or not last:
            return Response({"detail": "Indiquez le prénom et le nom du responsable du compte."}, status=status.HTTP_400_BAD_REQUEST)
        if role in (Role.ENTREPRISE, Role.UNIVERSITE) and not org:
            return Response({"detail": "Indiquez le nom de l'entreprise ou de l'établissement."}, status=status.HTTP_400_BAD_REQUEST)
        temp = "Su-" + "".join(secrets.choice("abcdefghjkmnpqrstuvwxyz") for _ in range(5)) + "".join(secrets.choice("23456789") for _ in range(4))
        user = User.objects.create_user(email=email, password=temp, role=role, statut=Statut.ACTIF, first_name=first, last_name=last,
                                        organisation=org, telephone=str(d.get("telephone") or "").strip()[:32],
                                        universite=(org if role == Role.UNIVERSITE else str(d.get("universite") or "").strip())[:160],
                                        adresse=str(d.get("adresse") or "").strip()[:200], ville=str(d.get("ville") or "").strip()[:80],
                                        pays=str(d.get("pays") or "CD").strip()[:2] or "CD")
        audit(request, "Compte créé par le super administrateur", user, f"rôle : {user.get_role_display()}")
        return Response({**AdminUserSerializer(user).data, "temporary_password": temp}, status=status.HTTP_201_CREATED)

    def destroy(self, request, *args, **kwargs):
        """Suppression définitive (super administrateur) : ni soi-même, ni le dernier super administrateur."""
        user = self.get_object()
        if user.pk == request.user.pk:
            return Response({"detail": "Vous ne pouvez pas supprimer votre propre compte."}, status=status.HTTP_400_BAD_REQUEST)
        if user.role == Role.SUPERADMIN and not User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF).exclude(pk=user.pk).exists():
            return Response({"detail": "Impossible : c'est le dernier super administrateur actif."}, status=status.HTTP_400_BAD_REQUEST)
        label = f"{user} <{user.email}>"
        if user.role == Role.ETUDIANT:
            # Même règle que la suppression par l'étudiant : paiements, votes et stages cotés restent justes.
            from .suppression import Impossible, supprimer
            label = "Compte supprimé"
            try:
                supprimer(user)
            except Impossible as e:
                return Response({"detail": str(e)}, status=status.HTTP_409_CONFLICT)
        else:
            user.delete()
        audit(request, "Compte supprimé définitivement", label)
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(detail=True, methods=["post"])
    def unlock(self, request, pk=None):
        user = self.get_object()
        user.failed_logins, user.locked_until = 0, None
        user.save(update_fields=["failed_logins", "locked_until"])
        audit(request, "Compte déverrouillé", user)
        return Response(AdminUserSerializer(user).data)


class SecurityView(APIView):
    """Vue « Sécurité & sessions » : tentatives refusées, personnes en ligne, comptes à traiter."""
    permission_classes = [IsSuperAdmin]
    team_tasks = {"get": "admin.sec.view"}

    def get(self, request):
        try:
            hours = max(1, min(int(request.query_params.get("hours", 24)), 24 * 90))
        except ValueError:
            hours = 24
        now = timezone.now()
        since, prev = now - timedelta(hours=hours), now - timedelta(hours=2 * hours)
        ev = AuthEvent.objects.all()

        def count(kind, a, b):
            return ev.filter(kind=kind, at__gt=a, at__lte=b).count()

        sessions = list(UserSession.objects.select_related("user").filter(Q(ended_at__isnull=True) | Q(ended_at__gt=since))[:300])
        online = {s.user_id for s in sessions if s.online}
        flagged = User.objects.filter(Q(statut__in=[Statut.SUSPENDU, Statut.EN_ATTENTE]) | Q(locked_until__gt=now))
        return Response({
            "hours": hours,
            "summary": {"online": len(online),
                        "login_failed": count("login_failed", since, now), "login_failed_prev": count("login_failed", prev, since),
                        "signup_failed": count("signup_failed", since, now), "signup_failed_prev": count("signup_failed", prev, since),
                        "locked": User.objects.filter(locked_until__gt=now).count(),
                        "suspended": User.objects.filter(statut=Statut.SUSPENDU).count(),
                        "pending": User.objects.filter(statut=Statut.EN_ATTENTE).count()},
            "events": [{"id": e.pk, "at": e.at, "kind": e.kind, "email": e.email, "reason": e.reason, "ip": e.ip,
                        "browser": e.browser, "os": e.os, "device": e.device, "user_id": e.user_id}
                       for e in ev.filter(at__gt=since)[:300]],
            "sessions": [{"sid": str(s.sid), "user_id": s.user_id, "user": str(s.user), "email": s.user.email, "role": s.user.role,
                          "started_at": s.started_at, "last_seen": s.last_seen, "ended_at": s.ended_at, "end_reason": s.end_reason,
                          "online": s.online, "duration_minutes": s.duration_minutes, "ip": s.ip,
                          "browser": s.browser, "os": s.os, "device": s.device} for s in sessions],
            "accounts": [{"id": u.pk, "email": u.email, "name": str(u), "role": u.role, "statut": u.statut,
                          "locked_until": u.locked_until} for u in flagged[:200]],
        })


class SessionRevokeView(APIView):
    permission_classes = [IsSuperAdmin]
    team_tasks = {"post": "admin.sec.revoke"}

    def post(self, request, sid):
        sess = UserSession.objects.filter(sid=sid).select_related("user").first()
        if sess is None:
            return Response({"detail": "Session introuvable."}, status=status.HTTP_404_NOT_FOUND)
        if str(request.auth.get("sid")) == str(sess.sid):
            return Response({"detail": "Impossible de révoquer votre propre session."}, status=status.HTTP_400_BAD_REQUEST)
        sess.end(f"Révoquée par {request.user}")
        audit(request, "Session révoquée", sess.user, f"{sess.browser} · {sess.os}")
        return Response({"detail": "Session révoquée."})


class AuditLogView(APIView):
    permission_classes = [IsSuperAdmin]
    team_tasks = {"get": "admin.journal.view"}

    def get(self, request):
        rows = AuditLog.objects.select_related("actor")[:200]
        return Response([{"at": a.at, "actor": str(a.actor) if a.actor else "Système", "action": a.action,
                          "target": a.target, "detail": a.detail} for a in rows])
