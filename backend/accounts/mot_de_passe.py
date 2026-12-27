"""Mot de passe oublié : un lien envoyé par e-mail permet d'en choisir un nouveau.

POST /api/auth/password/forgot/   email → toujours la même réponse, que le compte existe ou non
POST /api/auth/password/reset/    uid, token → le lien est-il valable ? ; avec password, password_confirm → mot de passe remplacé

Le lien dure 1 heure (PASSWORD_RESET_TIMEOUT) et ne sert qu'une fois : il est signé avec le mot de passe actuel et la dernière
connexion, donc il tombe dès que l'un des deux change. Il n'est écrit nulle part, ni en base ni dans les journaux.
"""
import logging
from datetime import timedelta
from threading import Thread

from django.conf import settings
from django.contrib.auth.hashers import make_password
from django.contrib.auth.tokens import default_token_generator
from django.core.mail import EmailMultiAlternatives
from django.db import connection, transaction
from django.utils import timezone
from django.utils.encoding import force_bytes
from django.utils.html import escape
from django.utils.http import urlsafe_base64_decode, urlsafe_base64_encode
from rest_framework import permissions, serializers, status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from .models import AuditLog, Statut, User, UserSession, audit
from .serializers import _check_password

log = logging.getLogger(__name__)
ENVOYE = "Lien de réinitialisation envoyé"
ECHEC = "Envoi du lien de réinitialisation échoué"
MAX_PAR_HEURE = 3  # par compte : personne ne doit pouvoir remplir la boîte d'un autre
MAX_TOTAL_PAR_HEURE = 100  # tous comptes confondus : le quota du fournisseur d'e-mails ne doit pas s'épuiser
INVALIDE = "Ce lien n’est plus valable : il a expiré ou a déjà servi. Demandez-en un nouveau."


def en_fond(f, *args):
    """Après la réponse : sa durée ne dépend ni de l'existence du compte, ni du serveur d'e-mails."""
    def suite():
        try:
            f(*args)
        except Exception as e:
            log.error("E-mail de mot de passe non envoyé : %s", f"{type(e).__name__} {getattr(e, 'smtp_code', '')}")  # sans adresse ni lien
        finally:
            connection.close()
    Thread(target=suite).start()


def _ecrire(user, sujet, lignes, lien=None):
    texte = "\n\n".join([*lignes[:1], *([lien] if lien else []), *lignes[1:], "STEP-Up"])
    bouton = f'<p style="margin:24px 0"><a href="{escape(lien)}" style="background:#4f46e5;color:#fff;padding:12px 20px;border-radius:6px;text-decoration:none">{escape(sujet)}</a></p>' if lien else ""
    corps = [f"<p>{escape(x)}</p>" for x in lignes]
    html = f'<div style="font-family:Arial,sans-serif;font-size:16px;line-height:1.5;color:#1e293b;max-width:520px">{corps[0]}{bouton}{"".join(corps[1:])}<p>STEP-Up</p></div>'
    m = EmailMultiAlternatives(f"STEP-Up : {sujet[0].lower()}{sujet[1:]}", texte, None, [user.email])
    m.attach_alternative(html, "text/html")
    m.send()


def envoyer_lien(request, email):
    user = User.objects.filter(email__iexact=email).exclude(statut=Statut.SUSPENDU).first()
    if user is None:
        return
    recents = AuditLog.objects.filter(action=ENVOYE, at__gte=timezone.now() - timedelta(hours=1))
    if recents.filter(detail=user.email).count() >= MAX_PAR_HEURE:
        return
    if recents.count() >= MAX_TOTAL_PAR_HEURE:
        log.error("Limite horaire d'e-mails de mot de passe atteinte")
        return
    trace = AuditLog.objects.create(action=ENVOYE, target=str(user)[:200], detail=user.email, ip=request.META.get("REMOTE_ADDR"))
    lien = f"{settings.SITE_URL}/app.html#/nouveau-mot-de-passe?u={urlsafe_base64_encode(force_bytes(user.pk))}&t={default_token_generator.make_token(user)}"
    try:
        _ecrire(user, "Choisir un nouveau mot de passe", [
            "Bonjour, vous avez demandé un nouveau mot de passe pour votre compte STEP-Up. Ouvrez ce lien pour le choisir :",
            "Il est valable 1 heure et ne sert qu’une fois. Ne le transmettez à personne.",
            "Si vous n’avez rien demandé, ignorez ce message : votre mot de passe ne change pas."], lien)
    except Exception:
        AuditLog.objects.filter(pk=trace.pk).update(action=ECHEC)  # visible au journal, et ne compte pas dans la limite
        raise


def prevenir(user):
    _ecrire(user, "Votre mot de passe a été changé", [
        "Bonjour, le mot de passe de votre compte STEP-Up vient d’être changé et tous les appareils ont été déconnectés.",
        "Si ce n’est pas vous, contactez tout de suite la Coordination STEP-Up."])


class _Public(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "password"

    def initial(self, request, *args, **kwargs):
        super().initial(request, *args, **kwargs)
        if not isinstance(request.data, dict):
            raise serializers.ValidationError({"detail": "Demande illisible."})


class ForgotView(_Public):
    def post(self, request):
        if not settings.EMAIL_ACTIF:
            return Response({"detail": "La réinitialisation par e-mail n’est pas encore disponible. Contactez la Coordination STEP-Up pour retrouver l’accès à votre compte."},
                            status=status.HTTP_409_CONFLICT)
        email = serializers.EmailField(max_length=254, error_messages={"invalid": "Saisissez une adresse e-mail valide."})
        try:
            adresse = email.run_validation(request.data.get("email"))
        except serializers.ValidationError as e:
            return Response({"email": e.detail}, status=status.HTTP_400_BAD_REQUEST)
        en_fond(envoyer_lien, request, adresse)
        return Response({"detail": "Si un compte existe pour cette adresse, un lien vient d’être envoyé."})


class ResetView(_Public):
    throttle_scope = "password_reset"

    def post(self, request):
        d = request.data
        try:
            user = User.objects.filter(pk=int(urlsafe_base64_decode(str(d.get("uid", ""))[:40]))).exclude(statut=Statut.SUSPENDU).first()
            valable = default_token_generator.check_token(user, str(d.get("token", ""))[:100])
        except (ValueError, OverflowError):  # dont les caractères impossibles à encoder
            valable = False
        if not valable:
            return Response({"detail": INVALIDE}, status=status.HTTP_400_BAD_REQUEST)
        if "password" not in d:
            return Response({"email": user.email})
        nouveau = d.get("password")
        if not isinstance(nouveau, str) or not nouveau or len(nouveau) > 128 or any("\ud800" <= c <= "\udfff" for c in nouveau):
            return Response({"password": ["Choisissez un mot de passe conforme."]}, status=status.HTTP_400_BAD_REQUEST)
        if nouveau != d.get("password_confirm"):
            return Response({"password_confirm": ["Les deux mots de passe ne correspondent pas."]}, status=status.HTTP_400_BAD_REQUEST)
        try:
            _check_password(nouveau, user)
        except serializers.ValidationError as e:
            return Response({"password": e.detail}, status=status.HTTP_400_BAD_REQUEST)
        with transaction.atomic():
            # Seulement si le mot de passe est encore celui du lien : deux envois simultanés n'en changent qu'un.
            if not User.objects.filter(pk=user.pk, password=user.password).update(password=make_password(nouveau), failed_logins=0, locked_until=None):
                return Response({"detail": INVALIDE}, status=status.HTTP_400_BAD_REQUEST)
            # Quelqu'un d'autre était peut-être connecté : tous les appareils doivent se reconnecter.
            UserSession.objects.filter(user=user, ended_at__isnull=True).update(ended_at=timezone.now(), end_reason="Mot de passe réinitialisé")
            user.devices.all().delete()  # ni notifications sur un appareil qui n'est plus connecté
            audit(request, "Mot de passe réinitialisé par e-mail", user, actor=user)
        en_fond(prevenir, user)
        return Response({"detail": "Votre mot de passe est changé. Connectez-vous avec le nouveau."})
