"""API des offres et candidatures partagées (phase 3a), au format de l'interface : /api/jobs/…"""
from rest_framework import status
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import audit
from accounts.permissions import Inscrit, IsActive
from . import flow as F


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def srv_id(raw, prefix):
    s = str(raw or "").removeprefix(prefix)
    return int(s) if s.isdigit() else 0


class Base(APIView):
    permission_classes = [IsActive]

    def run(self, fn, *args, ok=status.HTTP_200_OK, **kw):
        try:
            return fn(*args, **kw), None
        except F.Refus as e:
            return None, refus(str(e))
        except PermissionDenied as e:
            return None, refus(str(e.detail), status.HTTP_403_FORBIDDEN)


class SyncView(Base):
    """GET : offres et candidatures visibles par ce compte, avec le compteur « à traiter »."""

    def get(self, request):
        return Response({**F.snapshot(request.user), "count": F.counts(request.user)})


class OfferSaveView(Base):
    """POST {…offre, publish} : créer ou modifier une offre (entreprise ou membre de son équipe)."""
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request):
        if request.user.role != "entreprise":
            return refus("Action réservée aux entreprises.", status.HTTP_403_FORBIDDEN)
        o, err = self.run(F.save_offer, request.user, request.data, publish=bool(request.data.get("publish")))
        if err:
            return err
        audit(request, "Offre publiée" if o.statut == "publiee" else "Offre enregistrée", o.ref, o.titre)
        return Response({"offer": F.offer_view(o)})


class OfferActionView(Base):
    def post(self, request, pk):
        if request.user.role != "entreprise":
            return refus("Action réservée aux entreprises.", status.HTTP_403_FORBIDDEN)
        o, err = self.run(F.set_offer_status, request.user, pk, str(request.data.get("statut") or ""))
        if err:
            return err
        audit(request, {"publiee": "Offre publiée", "cloturee": "Offre clôturée"}.get(o.statut, "Offre repassée en brouillon"), o.ref, o.titre)
        return Response({"offer": F.offer_view(o)})

    def delete(self, request, pk):
        if request.user.role != "entreprise":
            return refus("Action réservée aux entreprises.", status.HTTP_403_FORBIDDEN)
        _, err = self.run(F.delete_offer, request.user, pk)
        return err or Response(status=status.HTTP_204_NO_CONTENT)


class ApplyView(Base):
    permission_classes = [Inscrit]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request):
        a, err = self.run(F.apply, request.user, request.data)
        if err:
            return err
        audit(request, "Candidature envoyée", a.ref, a.offer.titre)
        return Response({"app": F.app_view(a, request.user)}, status=status.HTTP_201_CREATED)


class AppActionView(Base):
    """POST {action: resubmit | withdraw | review | note | ent, …} sur une candidature."""

    def post(self, request, pk):
        u, d, act = request.user, request.data, request.data.get("action")
        if act == "resubmit":
            a, err = self.run(F.resubmit, u, pk, d.get("letter"))
        elif act == "withdraw":
            a, err = self.run(F.withdraw, u, pk)
        elif act == "review":
            a, err = self.run(F.review, u, pk, d.get("decision"), d.get("checklist"), d.get("note"), d.get("motif", ""), d.get("message", ""))
            if a:
                audit(request, "Candidature " + {"validee": "transmise", "complement": "à compléter"}.get(a.coord_status, "refusée"), a.ref, a.offer.titre)
        elif act == "note":
            a, err = self.run(F.coord_note, u, pk, d.get("note", ""), d.get("checklist"))
        elif act == "ent":
            a, err = self.run(F.ent_update, u, pk, d.get("status"), d.get("note"), d.get("interview"), d.get("message", ""), d.get("appointment"))
            if a and d.get("status"):
                audit(request, "Statut entreprise", a.ref, a.ent_status)
        else:
            return refus("Action inconnue.")
        if err:
            return err
        return Response({"app": F.app_view(a, u)})


class AppointmentCancelView(Base):
    """POST {motif} : annuler un rendez-vous (entreprise qui l'a fixé, ou Coordination)."""

    def post(self, request, pk):
        r, err = self.run(F.cancel_appointment, request.user, pk, request.data.get("motif"))
        if err:
            return err
        audit(request, "Rendez-vous annulé", r.application.ref, r.cancel_motif)
        return Response({"ok": True})
