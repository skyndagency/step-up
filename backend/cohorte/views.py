"""API des cohortes : /api/cohorte/… (docs/agenda-cohorte.md)."""
from django.http import FileResponse
from rest_framework import status
from rest_framework.exceptions import PermissionDenied
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, audit
from accounts.permissions import Inscrit, IsActive
from django.db import models
from . import flow as F
from .models import Cohort, Dossier, Piece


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
    """Étudiant : son dossier pour la cohorte ouverte (ou le dernier) · Coordination : dossiers d'une cohorte (?cohorte=N)."""

    def get(self, request):
        u = request.user
        c = F.open_cohort()
        out = {"mine": None, "list": [], "counts": 0, "open": F.cohort_view(c) if c else None, "cohorts": [], "selected": None}
        if student(u):
            d = F.mine(u)
            out["mine"] = F.view(d, u) if d else None
        elif F.can_view(u):
            cohorts = list(Cohort.objects.all())
            out["cohorts"] = [{**F.cohort_view(x), "dossiers": x.dossiers.exclude(status="brouillon").count()} for x in cohorts]
            n = request.GET.get("cohorte")
            sel = next((x for x in cohorts if str(x.number) == str(n)), None) or c
            # Aucune cohorte ouverte : la dernière commencée, pas celle que l'on prépare encore (vide).
            sel = sel or next((x for x in reversed(cohorts) if x.state != "preparation"), None) or (cohorts[-1] if cohorts else None)
            out["selected"] = sel.number if sel else None
            if sel:
                out["list"] = [F.view(d, u) for d in Dossier.objects.select_related("user", "cohort").filter(cohort=sel).exclude(status="brouillon").order_by(models.F("submitted_at").desc(nulls_last=True))]
                out["counts"] = F.counts(u, sel)
        return Response(out)


class CohortsView(Base):
    """Coordination : POST crée la cohorte suivante (calendrier repris un an plus tard) · PATCH <id> : dates, seuils, état."""
    DATES = ("apply_open", "apply_close", "selection_end", "launch", "journey_end", "closing")

    def post(self, request):
        def go():
            if not F.is_coord(request.user):
                raise F.Refus("Réservé à la Coordination.")
            team.check(request.user, "coord.coh.decide")
            if Cohort.objects.filter(state="preparation").exists():
                raise F.Refus("Une cohorte est déjà en préparation : terminez sa préparation avant d’en créer une autre.")
            c = Cohort.objects.create(**F.next_cohort_defaults())
            audit(request, "Cohorte créée", c.name, c.year)
            return Response({"cohort": F.cohort_view(c)})
        return self.wrap(go)

    def patch(self, request, pk):
        from datetime import date

        def go():
            if not F.is_coord(request.user):
                raise F.Refus("Réservé à la Coordination.")
            team.check(request.user, "coord.coh.decide")
            c = Cohort.objects.filter(pk=pk).first()
            if not c:
                raise F.Refus("Cohorte introuvable.")
            d = request.data
            for f in self.DATES:
                if f in d:
                    try:
                        setattr(c, f, date.fromisoformat(d[f]) if d[f] else None)
                    except (TypeError, ValueError):
                        raise F.Refus("Date invalide.")
            for f, lo, hi in (("seuil", 0, 100), ("seuil_etranger", 0, 100)):
                if f in d:
                    try:
                        v = int(d[f])
                    except (TypeError, ValueError):
                        raise F.Refus("Seuil invalide.")
                    if not lo <= v <= hi:
                        raise F.Refus("Seuil entre 0 et 100.")
                    setattr(c, f, v)
            if "places" in d:
                c.places = int(d["places"]) if str(d["places"] or "").isdigit() and int(d["places"]) > 0 else None
            if c.apply_open and c.apply_close and c.apply_close < c.apply_open:
                raise F.Refus("La clôture des candidatures doit suivre leur ouverture.")
            c.save()
            if "state" in d and d["state"] != c.state:
                F.set_state(request.user, c, d["state"])
                audit(request, "Cohorte · " + Cohort.STATES[c.state], c.name)
            return Response({"cohort": F.cohort_view(c)})
        return self.wrap(go)


class DraftView(Base):
    permission_classes = [Inscrit]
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
    permission_classes = [Inscrit]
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
    permission_classes = [Inscrit]
    def post(self, request):
        u = request.user
        if not student(u):
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)

        def go():
            team.check(u, "etu.cohorte.apply")
            d = F.submit(u, request.data.get("university_name"))
            audit(request, f"Dossier {d.cohort.name if d.cohort_id else 'Cohorte'} déposé", d.ref, u.email)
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
                audit(request, f"{dd.cohort.name if dd.cohort_id else 'Cohorte'} · " + F.STATUS[dd.status], f"{dd.ref} · {F.name(dd.user)}", su if dd.status == "admis" else (d.get("motif") or ""))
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
