from django.db import transaction
from django.utils import timezone
from rest_framework import mixins, permissions, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response

from accounts import team
from accounts.models import Role, audit
from accounts.permissions import Inscrit, IsActive, IsCoordination, IsEntreprise, IsEtudiant
from accounts.verrou import verrouiller

from .models import Application, Offer
from .serializers import ApplicationSerializer, EntStatusSerializer, OfferSerializer, ReviewSerializer


class OfferViewSet(viewsets.ModelViewSet):
    """Lecture publique des offres publiées ; une entreprise ne gère que ses propres offres.
    Un membre de son équipe agit en son nom, selon ses tâches."""
    serializer_class = OfferSerializer
    team_tasks = {"create": "ent.offres.edit", "update": "ent.offres.edit", "partial_update": "ent.offres.edit",
                  "destroy": "ent.offres.delete"}

    def get_permissions(self):
        if self.action in ("list", "retrieve"):
            return [permissions.AllowAny()]
        return [IsEntreprise()]

    def get_queryset(self):
        u = self.request.user
        mine = u.is_authenticated and u.role == Role.ENTREPRISE and self.request.query_params.get("mine")
        if mine and not team.can(u, team.Any("ent.offres.view", "ent.offres.edit", "ent.offres.publish", "ent.offres.delete")):
            return Offer.objects.none()
        if self.action in ("list", "retrieve") and not mine:
            today = timezone.localdate()
            qs = Offer.objects.filter(statut=Offer.Statut.PUBLIEE).exclude(date_limite__lt=today)
            contrat = self.request.query_params.get("contrat")
            return qs.filter(contrat=contrat) if contrat else qs
        return Offer.objects.filter(entreprise=team.org_of(u))

    def _check_publish(self, serializer):
        """Publier, clôturer ou rouvrir une offre est une tâche à part."""
        new = serializer.validated_data.get("statut")
        old = serializer.instance.statut if serializer.instance else Offer.Statut.BROUILLON
        if new is not None and new != old:
            team.check(self.request.user, "ent.offres.publish")

    def perform_create(self, serializer):
        self._check_publish(serializer)
        offer = serializer.save(entreprise=team.org_of(self.request.user))
        audit(self.request, "Offre créée", offer.titre)

    def perform_update(self, serializer):
        self._check_publish(serializer)
        offer = serializer.save()
        audit(self.request, "Offre modifiée", offer.titre)


class ApplicationViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin,
                         viewsets.GenericViewSet):
    serializer_class = ApplicationSerializer
    permission_classes = [IsActive]

    def get_permissions(self):
        return [Inscrit()] if self.action == "create" else super().get_permissions()

    def team_task(self, request):
        """Tâche exigée d'un membre d'équipe, selon l'action et la décision demandée."""
        u = request.user
        if self.action in ("list", "retrieve"):
            return {Role.ENTREPRISE: "ent.cand.view", Role.COORDINATION: "coord.cand.view", Role.SUPERADMIN: "coord.cand.view"}.get(u.role)
        if self.action == "review":
            return {"validee": "coord.cand.validate", "complement": "coord.cand.complement", "refusee": "coord.cand.refuse"}.get(
                request.data.get("decision"), "coord.cand.validate")
        if self.action == "set_status":
            return {"entretien": "ent.cand.interview", "retenue": "ent.cand.hire"}.get(request.data.get("status"), "ent.cand.triage")
        if self.action == "create" and u.role == Role.ETUDIANT:
            return "etu.offres.apply"
        return None

    def get_queryset(self):
        u = self.request.user
        qs = Application.objects.select_related("offer", "student")
        if u.role == Role.ETUDIANT:
            return qs.filter(student=u)
        if u.role in (Role.COORDINATION, Role.SUPERADMIN):
            return qs
        if u.role == Role.ENTREPRISE:
            # L'entreprise ne voit que les dossiers transmis par la Coordination, sur ses offres.
            return qs.filter(offer__entreprise=team.org_of(u), coord_status=Application.Coord.VALIDEE)
        return qs.none()

    def create(self, request, *args, **kwargs):
        if not IsEtudiant().has_permission(request, self):
            raise PermissionDenied("Seuls les comptes étudiants peuvent postuler.")
        return super().create(request, *args, **kwargs)

    def perform_create(self, serializer):
        app = serializer.save(student=self.request.user)
        audit(self.request, "Candidature envoyée", app.offer.titre)

    @action(detail=True, methods=["post"], permission_classes=[IsCoordination])
    @transaction.atomic
    def review(self, request, pk=None):
        if str(pk).isdigit():
            verrouiller(Application.objects.filter(pk=pk), "coord_status")
        app = self.get_object()
        if app.coord_status == Application.Coord.VALIDEE:
            return Response({"detail": "Déjà transmise à l'entreprise."}, status=status.HTTP_409_CONFLICT)
        if app.withdrawn or app.coord_status != Application.Coord.A_EXAMINER:
            return Response({"detail": "Cette candidature a déjà été traitée ou retirée."}, status=status.HTTP_409_CONFLICT)
        ser = ReviewSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        app.coord_status = ser.validated_data["decision"]
        app.coord_motif = ser.validated_data.get("motif", "")
        if app.coord_status == Application.Coord.VALIDEE:
            app.ent_status = Application.Ent.NOUVELLE
        app.save()
        audit(request, "Candidature examinée", app.pk, app.coord_status)
        return Response(ApplicationSerializer(app, context={"request": request}).data)

    @action(detail=True, methods=["post"], url_path="status", permission_classes=[IsEntreprise])
    def set_status(self, request, pk=None):
        app = self.get_object()  # queryset filtré : uniquement ses offres et les dossiers transmis
        ser = EntStatusSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        app.ent_status = ser.validated_data["status"]
        app.save(update_fields=["ent_status", "updated_at"])
        audit(request, "Statut entreprise", app.pk, app.ent_status)
        return Response(ApplicationSerializer(app, context={"request": request}).data)
