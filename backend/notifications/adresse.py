"""Relier son adresse e-mail à son compte STEP-Up.

GET    /api/notifications/email/        état
POST   /api/notifications/email/        {adresse} → code à 6 chiffres envoyé (ou relié tout de suite : adresse Google déjà prouvée)
POST   /api/notifications/email/code/   {code} → adresse reliée
PATCH  /api/notifications/email/        {resume}
DELETE /api/notifications/email/        adresse retirée
GET, POST /api/notifications/email/stop/<jeton>/   arrêt depuis l'e-mail, sans se connecter
"""
import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.db.models import F
from django.http import HttpResponse
from django.utils import timezone
from rest_framework import permissions, serializers, status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import audit
from accounts.permissions import IsActive

from . import mails
from .models import AdresseMail

DUREE = timedelta(minutes=15)
ESSAIS = 5
CODES_PAR_JOUR = 5


def refus(texte, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": texte}, status=code)


def etat(user):
    a = AdresseMail.objects.filter(user=user).first()
    ok = bool(a and a.verifiee_at)
    return {"disponible": settings.EMAIL_ACTIF, "adresse": a.email if ok else "", "resume": a.resume if a else True,
            "en_attente": a.nouvelle if a and a.nouvelle and a.code_at and a.code_at > timezone.now() - DUREE else "", "proposee": user.email}


def relier(request, a, email):
    a.email, a.verifiee_at, a.nouvelle, a.code, a.jeton = email, timezone.now(), "", "", secrets.token_urlsafe(32)
    a.save()
    audit(request, "Adresse e-mail reliée", str(request.user))
    return Response(etat(request.user))


class AdresseView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "auditoire"

    def get(self, request):
        return Response(etat(request.user))

    def post(self, request):
        if not settings.EMAIL_ACTIF:
            return refus("Les e-mails ne sont pas encore activés.", status.HTTP_409_CONFLICT)
        champ = serializers.EmailField(max_length=254, error_messages={"invalid": "Saisissez une adresse e-mail valide.", "required": "Saisissez une adresse e-mail.", "blank": "Saisissez une adresse e-mail.", "null": "Saisissez une adresse e-mail."})
        try:
            email = champ.run_validation(request.data.get("adresse") if isinstance(request.data, dict) else None).lower()
        except serializers.ValidationError as e:
            return refus(e.detail[0])
        a, _ = AdresseMail.objects.get_or_create(user=request.user, defaults={"jeton": secrets.token_urlsafe(32)})
        if a.verifiee_at and a.email == email:
            return Response(etat(request.user))
        if email == request.user.email.lower() and not request.user.has_usable_password():
            return relier(request, a, email)  # compte ouvert avec Google : Google a déjà prouvé cette adresse
        jour = timezone.localdate()
        if a.codes_jour != jour:
            AdresseMail.objects.filter(pk=a.pk).update(codes_jour=jour, codes=0)
        if not AdresseMail.objects.filter(pk=a.pk, codes__lt=CODES_PAR_JOUR).update(codes=F("codes") + 1):
            return refus("Trop de codes demandés aujourd’hui. Réessayez demain.", status.HTTP_429_TOO_MANY_REQUESTS)
        if not mails.reserver():
            return refus("Trop d’e-mails envoyés aujourd’hui. Réessayez demain.", status.HTTP_429_TOO_MANY_REQUESTS)
        code = f"{secrets.randbelow(10 ** 6):06d}"
        AdresseMail.objects.filter(pk=a.pk).update(nouvelle=email, code=make_password(code), code_at=timezone.now(), essais=0)
        try:
            mails.ecrire(email, "Votre code STEP-Up", f"Votre code : {code}", ["Saisissez ce code dans votre profil STEP-Up pour relier cette adresse. Il est valable 15 minutes.", "Si vous n’avez rien demandé, ignorez cet e-mail."])
        except Exception as e:
            mails.log.error("Code d'adresse non envoyé : %s", type(e).__name__)
            mails.rendre()
            AdresseMail.objects.filter(pk=a.pk).update(nouvelle="", code="")
            return refus("L’e-mail n’a pas pu partir. Vérifiez l’adresse, puis réessayez.", status.HTTP_502_BAD_GATEWAY)
        return Response(etat(request.user), status=status.HTTP_202_ACCEPTED)

    def patch(self, request):
        if not isinstance(request.data, dict) or not isinstance(request.data.get("resume"), bool):
            return refus("Choix illisible.")
        AdresseMail.objects.filter(user=request.user).update(resume=request.data["resume"])
        return Response(etat(request.user))

    def delete(self, request):
        # La ligne reste, vidée : le nombre de codes demandés dans la journée ne repart pas à zéro.
        if AdresseMail.objects.filter(user=request.user).update(email="", nouvelle="", code="", verifiee_at=None):
            audit(request, "Adresse e-mail retirée", str(request.user))
        return Response(etat(request.user))


class CodeView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "auditoire"

    def post(self, request):
        code = "".join(c for c in str(request.data.get("code", "") if isinstance(request.data, dict) else "")[:20] if c.isdigit())
        a = AdresseMail.objects.filter(user=request.user).first()
        if not a or not a.code or not a.nouvelle or a.code_at < timezone.now() - DUREE:
            return refus("Ce code a expiré. Demandez-en un nouveau.")
        if not AdresseMail.objects.filter(pk=a.pk, code=a.code, essais__lt=ESSAIS).update(essais=F("essais") + 1):
            return refus("Trop d’essais. Demandez un nouveau code.")
        if not check_password(code, a.code):
            return refus("Ce code n’est pas le bon.")
        return relier(request, a, a.nouvelle)


class StopView(APIView):
    """Le lien ouvre une page avec un bouton : les robots qui visitent les liens d'un e-mail ne désabonnent personne."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def page(self, titre, corps):
        return HttpResponse(f'<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>STEP-Up</title>'
                            f'<body style="margin:0;background:#061b31;color:#fff;font:17px/1.5 system-ui,sans-serif"><main style="max-width:440px;margin:15vh auto;padding:0 20px"><p style="color:#b3b4ff">STEP-Up</p><h1 style="font-weight:300;font-size:28px;line-height:1.2">{titre}</h1>{corps}</main></body></html>')

    def get(self, request, jeton):
        return self.page("Ne plus recevoir les e-mails de STEP-Up ?", '<p>Vos notifications restent dans STEP-Up.</p><form method="post"><button style="min-height:48px;padding:0 24px;border:0;border-radius:24px;background:#533afd;color:#fff;font:inherit;cursor:pointer">Arrêter les e-mails</button></form>')

    def post(self, request, jeton):
        AdresseMail.objects.filter(jeton=jeton, verifiee_at__isnull=False).update(email="", verifiee_at=None)
        return self.page("C’est arrêté.", "<p>Vous ne recevrez plus d’e-mails. Pour les reprendre, reliez votre adresse dans votre profil.</p>")
