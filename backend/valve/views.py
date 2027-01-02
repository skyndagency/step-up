"""API de l'e-Valve : /api/valve/… (docs/cv-valve.md)."""
import re
from datetime import timedelta

from django.db import transaction
from django.http import FileResponse
from django.utils import timezone
from rest_framework import status
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Inscription, Role, Statut, User, audit
from accounts.permissions import IsActive
from notifications.views import notify_users
from stages.flow import same_uni, uni_of
from universites import espace
from .models import CATEGORIES, Notice, NoticeSeen

MAX = 10 * 1024 * 1024


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def is_coord(u):
    return u.role in (Role.COORDINATION, Role.SUPERADMIN)


def can_see(n, u):
    if n.category == "public":
        return True
    return u.role in (Role.ETUDIANT, Role.UNIVERSITE) and espace.entre(u) and same_uni(uni_of(u), n.university)


def can_publish(u, cat):
    if cat == "public":
        return is_coord(u) and team.can(u, "coord.valve.publish")
    if cat == "student":
        return u.role == Role.UNIVERSITE and bool(uni_of(u)) and team.can(u, "uni.valve.publish")
    return False


def can_manage(n, u):
    if n.category == "public":
        return is_coord(u) and team.can(u, "coord.valve.manage")
    return u.role == Role.UNIVERSITE and same_uni(uni_of(u), n.university) and team.can(u, "uni.valve.manage")


def view(n, u, seen):
    manage = can_manage(n, u)
    return {"id": f"sv-{n.id}", "srv": n.id, "category": n.category, "category_label": CATEGORIES[n.category], "university_id": n.university or None,
            "title": n.title, "description": n.description, "pinned": n.pinned, "published_at": n.published_at,
            "file": {"name": n.name, "kind": n.kind, "mime": n.mime, "size": n.size},
            "publisher": "Coordination STEP-Up" if n.category == "public" else n.university, "publisher_sigle": "STEP-Up" if n.category == "public" else "",
            "can_manage": manage, "downloads": n.downloads if manage else None, "seen": seen,
            "is_new": not seen and n.published_at > timezone.now() - timedelta(days=10)}


def visible(u):
    ici = espace.groupe(uni_of(u)) if u.role in (Role.ETUDIANT, Role.UNIVERSITE) and espace.entre(u) else lambda nom: False
    return [n for n in Notice.objects.all() if n.category == "public" or ici(n.university)]


def file_kind(f):
    """(kind, mime) d'après l'extension, le type annoncé et la signature binaire, ou un message de refus."""
    ext = (re.search(r"\.([a-z0-9]+)$", (f.name or "").lower()) or [None, ""])[1]
    kind = "jpeg" if ext in ("jpg", "jpeg") else "pdf" if ext == "pdf" else None
    if not kind:
        return None, "Format refusé : seuls les fichiers .jpeg, .jpg et .pdf sont acceptés."
    if not f.size:
        return None, "Le fichier est vide."
    if f.size > MAX:
        return None, "Fichier trop volumineux : 10 Mo maximum."
    head = f.read(5)
    f.seek(0)
    if kind == "pdf" and head != b"%PDF-":
        return None, "Ce fichier n’est pas un PDF valide."
    if kind == "jpeg" and head[:3] != b"\xff\xd8\xff":
        return None, "Ce fichier n’est pas une image JPEG valide."
    return (kind, "application/pdf" if kind == "pdf" else "image/jpeg"), ""


class SyncView(APIView):
    permission_classes = [IsActive]

    def get(self, request):
        u = request.user
        L = visible(u)
        seen = set(NoticeSeen.objects.filter(user=u, notice__in=L).values_list("notice_id", flat=True))
        return Response({"notices": [view(n, u, n.id in seen) for n in L], "can_publish": {c: can_publish(u, c) for c in CATEGORIES}})


class PublishView(APIView):
    permission_classes = [IsActive]
    parser_classes = [MultiPartParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "valve"

    def post(self, request):
        u, d = request.user, request.data
        cat = d.get("category")
        if not can_publish(u, cat):
            return refus("La Public Valve est réservée à la Coordination STEP-Up." if cat == "public" else "La Student Valve est réservée aux comptes Université / Institut.",
                         status.HTTP_403_FORBIDDEN)
        title = str(d.get("title") or "").strip()
        if len(title) < 4:
            return refus("Donnez un titre à l’avis.")
        f = request.FILES.get("file")
        if not f:
            return refus("Choisissez un fichier.")
        km, err = file_kind(f)
        if not km:
            return refus(err)
        n = Notice(category=cat, university=uni_of(u) if cat == "student" else "", title=title[:120], description=str(d.get("description") or "").strip()[:400],
                   pinned=str(d.get("pinned") or "") in ("1", "true", "True"), name=re.sub(r'[\\/:*?"<>|]+', "_", f.name)[:160], kind=km[0], mime=km[1], size=f.size, author=u)
        n.file.save("avis", f, save=False)
        with transaction.atomic():  # l'avis et ses notifications partent ensemble, ou pas du tout
            n.save()
            NoticeSeen.objects.create(notice=n, user=u)
            audit(request, f"Avis publié · {CATEGORIES[cat]}", title, n.university or "Tous les utilisateurs")
            if cat == "public":
                to = User.objects.filter(statut=Statut.ACTIF).exclude(pk=u.pk)
            else:
                to = User.objects.filter(espace.filtre("universite", n.university), role=Role.ETUDIANT, statut=Statut.ACTIF, inscription=Inscription.VALIDEE)
            notify_users(list(to), "valve", f"Nouvel avis · {title}", n.description or CATEGORIES[cat], "#/e-valve" + ("?t=public" if cat == "public" else ""), actor=u)
        return Response({"notice": view(n, u, True)}, status=status.HTTP_201_CREATED)


class ItemView(APIView):
    permission_classes = [IsActive]

    def delete(self, request, pk):
        n = Notice.objects.filter(pk=pk).first()
        if not n or not can_manage(n, request.user):
            return refus("Vous ne pouvez pas retirer cet avis.", status.HTTP_403_FORBIDDEN)
        audit(request, f"Avis retiré · {CATEGORIES[n.category]}", n.title)
        n.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

    def post(self, request, pk):  # {action: "pin"}
        n = Notice.objects.filter(pk=pk).first()
        if not n or not can_manage(n, request.user):
            return refus("Vous ne pouvez pas modifier cet avis.", status.HTTP_403_FORBIDDEN)
        v = request.data.get("value")  # état voulu ; sans lui, l'état s'inverse
        n.pinned = v if isinstance(v, bool) else not n.pinned
        n.save(update_fields=["pinned"])
        return Response({"pinned": n.pinned})


class FileView(APIView):
    """GET ?download=1 | ?thumb=1 : l'accès est revérifié à chaque lecture (aperçu ou téléchargement)."""
    permission_classes = [IsActive]

    def get(self, request, pk):
        u, n = request.user, Notice.objects.filter(pk=pk).first()
        if not n or not can_see(n, u):
            audit(request, "Accès refusé à un avis e-Valve", u.email, str(pk))
            return refus("Accès refusé : cet avis est réservé aux étudiants de l’établissement qui l’a publié.", status.HTTP_403_FORBIDDEN)
        if not request.GET.get("thumb"):
            NoticeSeen.objects.get_or_create(notice=n, user=u)
            if request.GET.get("download"):
                Notice.objects.filter(pk=n.pk).update(downloads=n.downloads + 1)
        r = FileResponse(n.file.open("rb"), content_type=n.mime)
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, max-age=600"
        r["Content-Disposition"] = f'inline; filename="{n.name.encode("ascii", "replace").decode()}"'
        return r
