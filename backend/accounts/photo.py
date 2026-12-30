"""Photo de profil de l'étudiant (docs/photo-profil.md).

Dès que son inscription est validée (Coordination ou campagne), le site et l'application la lui demandent : « demander » est
vrai tant qu'il n'en a pas. Elle se voit sur son profil, chez la Coordination, dans la liste du CP, au contrôle des entrées et,
si le CV n'a pas de photo, sur la carte de membre. Fichier privé, lu par une adresse signée qui change avec la photo.

GET  /api/profil/photo/        {photo, demander}
POST /api/profil/photo/        photo (fichier), ou {retirer: true}
GET  /api/profil/photo/voir/?t=<adresse signée>
"""
from django.core import signing
from django.db import transaction
from django.http import FileResponse
from rest_framework import permissions, status
from rest_framework.parsers import JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from .models import Inscription, PhotoProfil, Role
from .permissions import IsActive

SALT = "photo-profil"


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def adresse(u, api=False):
    """Adresse signée de la photo, ou "". api : avec /api, pour une image chargée directement (carte, contrôle des entrées)."""
    p = getattr(u, "photo_profil", None)
    if not p:
        return ""
    return ("/api" if api else "") + "/profil/photo/voir/?t=" + signing.Signer(salt=SALT).sign(f"{p.pk}.{p.fichier.name[-12:-4]}")


def etat(u):
    photo = adresse(u)
    return {"photo": photo, "demander": not photo and u.inscription == Inscription.VALIDEE}


class PhotoProfilView(APIView):
    permission_classes = [IsActive]
    parser_classes = [JSONParser, MultiPartParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def get(self, request):
        u = request.user
        return Response(etat(u) if u.role == Role.ETUDIANT and not u.team_of_id else {"photo": "", "demander": False})

    def post(self, request):
        from paiements.services import image_type
        u = request.user
        if u.role != Role.ETUDIANT or u.team_of_id:
            return refus("La photo de profil est réservée aux étudiants.", status.HTTP_403_FORBIDDEN)
        f, p = request.FILES.get("photo"), PhotoProfil.objects.filter(user=u).first()
        if request.data.get("retirer") and not f:
            if p:
                p.delete()
        else:
            ct = image_type(f)
            if not ct:
                return refus("Photo refusée : image JPEG, PNG ou WebP de 6 Mo au plus.")
            with transaction.atomic():
                p, _ = PhotoProfil.objects.get_or_create(user=u)
                ancien = p.fichier.name
                p.type = ct
                p.fichier.save("photo", f, save=True)
                if ancien:
                    transaction.on_commit(lambda: p.fichier.storage.delete(ancien))
        u.refresh_from_db()
        return Response(etat(u))


class VoirView(APIView):
    """Adresse remise seulement à qui peut voir la photo ; une photo remplacée ou retirée n'est plus lisible."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request):
        try:
            pk, _, marque = signing.Signer(salt=SALT).unsign(request.GET.get("t", "")).partition(".")
        except signing.BadSignature:
            pk = marque = ""
        p = PhotoProfil.objects.filter(pk=pk).first() if pk.isdigit() else None
        if not p or not p.fichier or p.fichier.name[-12:-4] != marque:
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        r = FileResponse(p.fichier.open("rb"), content_type=p.type)
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, max-age=86400"
        return r
