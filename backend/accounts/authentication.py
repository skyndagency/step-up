from rest_framework import exceptions
from rest_framework_simplejwt.authentication import JWTAuthentication

from datetime import timedelta

from django.utils import timezone

from .models import Statut, UserSession


class ActiveJWTAuthentication(JWTAuthentication):
    """JWT + vérification à chaque requête que le compte est toujours actif.

    Un compte suspendu après l'émission du jeton perd l'accès immédiatement,
    sans attendre l'expiration du jeton d'accès.
    """

    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        if user.statut != Statut.ACTIF:
            raise exceptions.AuthenticationFailed("Compte inactif ou suspendu.", code="user_inactive")
        sid = validated_token.get("sid")
        if sid:
            sess = UserSession.objects.filter(sid=sid, user=user).first()
            if sess is None or sess.ended_at is not None:
                raise exceptions.AuthenticationFailed("Session terminée ou révoquée.", code="session_revoked")
            if sess.jti_precedent and validated_token.get("rt") == sess.jti_courant:
                # L'application se sert de son nouveau jeton : elle l'a donc bien reçu, l'ancien ne vaut plus rien.
                UserSession.objects.filter(pk=sess.pk, jti_courant=sess.jti_courant).update(jti_precedent="")
            if timezone.now() - sess.last_seen > timedelta(seconds=60):
                UserSession.objects.filter(pk=sess.pk).update(last_seen=timezone.now())  # « en ligne » sans écrire à chaque requête
        return user
