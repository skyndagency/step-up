"""API de la Cohorte 1 : /api/cohorte/… (docs/agenda-cohorte.md)."""
from django.http import FileResponse
from rest_framework import status
from rest_framework.exceptions import PermissionDenied
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, audit
from accounts.permissions import IsActive
from . import flow as F
from .models import Dossier, Piece


def refus(msg, code=status.HTTP_400_BAD_REQUEST, **extra):
    return Response({"detail": msg, **extra}, status=code)


def student(u):
    return u.role == Role.ETUDIANT and not u.team_of_id


class Base(APIView):
    permission_classes = [IsActive]

    def wrap(self, fn):
        try:
            return fn()
        except F.Refus as e:
            return refus(str(e), issues=e.issues) if e.issues else refus(str(e))
        except PermissionDenied as e:
            return refus(str(e.detail), status.HTTP_403_FORBIDDEN)


class SyncView(Base):
    def get(self, request):
        u = request.user
        out = {"mine": None, "list": [], "counts": 0}
        if student(u):
            out["mine"] = F.view(F.mine(u), u)
        elif F.can_view(u):
            out["list"] = [F.view(d, u) for d in Dossier.objects.select_related("user").exclude(status="brouillon").order_by("-submitted_at")]
            out["counts"] = F.counts(u)
        return Response(out)


class DraftView(Base):
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def post(self, request):
        u = request.user
        if not student(u):
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)

        def go():
            team.check(u, "etu.cohorte.apply")
            d = F.save_draft(u, request.data.get("form"), request.data.get("pieces"))
            return Response({"dossier": F.view(d, u)})
        return self.wrap(go)


class PieceView(Base):
    parser_classes = [MultiPartParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "valve"

    def post(self, request):
        u = request.user
        if not student(u):
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)

        def go():
            team.check(u, "etu.cohorte.apply")
            p = F.put_piece(u, request.data.get("kind"), request.FILES.get("file"))
            return Response({"piece": {"name": p.name, "size": p.size, "type": p.mime, "srv": p.pk}})
        return self.wrap(go)


class PieceFileView(Base):
    """GET : le fichier d'une pièce (le candidat, ou la Coordination pour un dossier déposé)."""

    def get(self, request, pk):
        u, p = request.user, Piece.objects.select_related("dossier").filter(pk=pk).first()
        ok = p and (p.dossier.user_id == u.pk or (F.can_view(u) and p.dossier.status != "brouillon"))
        if not ok:
            return refus("Pièce introuvable.", status.HTTP_404_NOT_FOUND)
        r = FileResponse(p.file.open("rb"), content_type=p.mime)
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, no-store"
        return r


class SubmitView(Base):
    def post(self, request):
        u = request.user
        if not student(u):
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)

        def go():
            team.check(u, "etu.cohorte.apply")
            d = F.submit(u, request.data.get("university_name"))
            audit(request, "Dossier Cohorte 1 déposé", d.ref, u.email)
            return Response({"dossier": F.view(d, u)})
        return self.wrap(go)


class ActionView(Base):
    """POST {action: eval | checks | advance, …} sur un dossier déposé (Coordination)."""
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request, pk):
        u, d = request.user, request.data

        def go():
            dos = F.get_for_coord(u, pk)
            act = d.get("action")
            if act == "eval":
                return Response({"score": F.save_eval(u, dos, d.get("scores"), d.get("comment"))})
            if act == "checks":
                F.set_checks(u, dos, d.get("kind"), d.get("values"))
                return Response({"ok": True})
            if act == "advance":
                dd, su = F.advance(u, dos, d.get("to"), d.get("motif") or "")
                audit(request, "Cohorte 1 · " + F.STATUS[dd.status], f"{dd.ref} · {F.name(dd.user)}", su if dd.status == "admis" else (d.get("motif") or ""))
                return Response({"ok": True, "suId": su})
            raise F.Refus("Action inconnue.")
        return self.wrap(go)


class CardView(Base):
    """GET : ma carte de membre (miniature tant qu'elle n'est pas payée), ou l'étape qui manque."""

    def get(self, request):
        u = request.user
        if not student(u):
            return Response({"card": None, "step": "etudiant", "message": "Réservé aux étudiants."})
        return Response(F.card_view(u))
