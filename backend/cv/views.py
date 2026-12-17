"""API du CV en ligne : /api/cv/… (docs/cv-valve.md)."""
from django.http import FileResponse
from django.utils import timezone
from rest_framework import permissions, status
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, Statut, audit
from accounts.permissions import IsActive
from paiements.services import image_type
from . import services as S
from .models import CV, CVPhoto


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def student_only(u):
    return u.role == Role.ETUDIANT and not u.team_of_id


class MeView(APIView):
    """GET : mon CV · PUT {cv, manual} : enregistrement (automatique, ou version si manual)."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def get(self, request):
        if not student_only(request.user):
            return refus("Le CV en ligne est réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        return Response({"cv": S.view(S.get_or_create(request.user), owner=True)})

    def put(self, request):
        u = request.user
        if not student_only(u):
            return refus("Le CV en ligne est réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        team.check(u, "etu.cv.edit")
        cv = S.get_or_create(u)
        try:
            data = S.clean(request.data.get("cv"), u)
        except ValueError as e:
            return refus(str(e))
        cv.data, cv.updated_at = data, timezone.now()
        cv.save()
        S.gc_photos(cv)
        if request.data.get("manual"):
            audit(request, "CV mis à jour", u.get_full_name() or u.email, f"Version {data['version']}")
        return Response({"cv": S.view(cv, owner=True)})


class PhotoUploadView(APIView):
    permission_classes = [IsActive]
    parser_classes = [MultiPartParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def post(self, request):
        u = request.user
        if not student_only(u):
            return refus("Le CV en ligne est réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        team.check(u, "etu.cv.edit")
        f = request.FILES.get("photo")
        ct = image_type(f)
        if not ct:
            return refus("Photo refusée : image JPEG, PNG ou WebP de 6 Mo au plus.")
        if CVPhoto.objects.filter(user=u).count() >= 15:  # photos des 10 versions + la courante
            for p in CVPhoto.objects.filter(user=u).order_by("created_at")[:3]:
                p.delete()
        p = CVPhoto(user=u, content_type=ct)
        p.file.save("photo", f, save=True)
        return Response({"url": S.photo_url(p.pk)})


class PhotoView(APIView):
    """GET ?t=<adresse signée> : la photo passeport (adresse remise uniquement à qui peut voir le CV)."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request):
        pid = S.unsign(request.GET.get("t", ""))
        p = CVPhoto.objects.filter(pk=pid).first() if pid else None
        if not p or not p.file:
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        r = FileResponse(p.file.open("rb"), content_type=p.content_type)
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, max-age=86400"
        return r


class VisibilityView(APIView):
    permission_classes = [IsActive]

    def post(self, request):
        u = request.user
        if not student_only(u):
            return refus("Le CV en ligne est réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        pub = bool(request.data.get("is_public"))
        if pub:
            team.check(u, "etu.cv.share")
        cv = S.get_or_create(u)
        cv.is_public = pub
        cv.save(update_fields=["is_public"])
        audit(request, "CV rendu public" if pub else "CV rendu privé", u.get_full_name() or u.email, "/cv/" + cv.slug)
        return Response({"cv": S.view(cv, owner=True)})


class SlugView(APIView):
    permission_classes = [IsActive]

    def post(self, request):
        u = request.user
        if not student_only(u):
            return refus("Le CV en ligne est réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        s = S.slugify(request.data.get("slug"))
        if len(s) < 3:
            return refus("3 caractères minimum (lettres, chiffres, tirets).")
        if CV.objects.filter(slug=s).exclude(user=u).exists():
            return refus("Cette adresse est déjà prise.")
        cv = S.get_or_create(u)
        cv.slug = s
        cv.save(update_fields=["slug"])
        return Response({"cv": S.view(cv, owner=True)})


class PublicView(APIView):
    """GET /api/cv/public/<slug>/ : CV public (même réponse pour « introuvable » et « privé »)."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv_public"

    def get(self, request, slug):
        cv = CV.objects.select_related("user").filter(slug=slug).first()
        if not cv or not cv.is_public or not cv.updated_at or cv.user.statut != Statut.ACTIF:
            return refus("CV non disponible.", status.HTTP_404_NOT_FOUND)
        return Response({"cv": S.view(cv)})


class ProposalsView(APIView):
    """GET : formations suivies à ajouter au CV (en attente) · POST <id>/ {accept} : Oui ou Non."""
    permission_classes = [IsActive]

    def get(self, request):
        from .models import CVProposal
        if not student_only(request.user):
            return Response({"proposals": []})
        return Response({"proposals": [S.proposal_view(p) for p in CVProposal.objects.filter(user=request.user, status="pending").select_related("activity")]})

    def post(self, request, pk):
        from .models import CVProposal
        p = CVProposal.objects.filter(pk=pk, user=request.user).select_related("activity").first()
        if not p:
            return refus("Proposition introuvable.", status.HTTP_404_NOT_FOUND)
        if p.status != "pending":
            return refus("Vous avez déjà répondu.")
        accept = bool(request.data.get("accept"))
        if accept:
            team.check(request.user, "etu.cv.edit")
        cv = S.decide(request.user, p, accept)
        if accept:
            audit(request, "Formation ajoutée au CV", request.user.email, p.activity.title)
        return Response({"ok": True, "cv": S.view(cv, owner=True) if cv else None})
