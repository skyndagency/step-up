from django.db.models import Q
from rest_framework import mixins, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response

from accounts.permissions import Inscrit, IsActive

from .models import Message
from .serializers import MessageSerializer


class MessageViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin,
                     viewsets.GenericViewSet):
    """Boîte de l'utilisateur connecté uniquement : l'identité vient du JWT, jamais d'un paramètre."""
    serializer_class = MessageSerializer
    permission_classes = [IsActive]

    def get_permissions(self):
        return [Inscrit()] if self.action == "create" else super().get_permissions()  # lire et ranger ses messages reste ouvert

    def team_task(self, request):
        """Étudiant : envoi retirable par le super administrateur (accounts/team.py). Autres rôles : inchangé."""
        return "etu.msg.send" if self.action == "create" and request.user.role == "etudiant" else None

    def get_queryset(self):
        u = self.request.user
        qs = Message.objects.filter(Q(recipients=u) | Q(sender=u)).exclude(deleted_by=u).distinct()
        box = self.request.query_params.get("box")
        if box == "inbox":
            qs = qs.filter(recipients=u)
        elif box == "sent":
            qs = qs.filter(sender=u)
        return qs.select_related("sender").prefetch_related("recipients")

    def retrieve(self, request, *args, **kwargs):
        msg = self.get_object()  # 404 si le message n'est pas à l'utilisateur
        msg.read_by.add(request.user)
        return Response(self.get_serializer(msg).data)

    @action(detail=False)
    def sync(self, request):
        """Boîte complète au format de l'interface (reçus, envoyés, corbeille ; hors messages supprimés)."""
        from .services import mailbox
        return Response({"messages": mailbox(request.user)})

    @action(detail=True, methods=["post"])
    def etat(self, request, pk=None):
        """{read: bool} · {trash: bool} · {delete: true} — seulement pour sa propre boîte."""
        msg = self.get_object()
        u, d = request.user, request.data
        if "read" in d:
            (msg.read_by.add if d.get("read") else msg.read_by.remove)(u)
        if "trash" in d:
            (msg.trashed_by.add if d.get("trash") else msg.trashed_by.remove)(u)
        if d.get("delete"):
            msg.deleted_by.add(u)
        return Response({"ok": True})

    @action(detail=False)
    def unread(self, request):
        n = Message.objects.filter(recipients=request.user).exclude(read_by=request.user).exclude(trashed_by=request.user).exclude(deleted_by=request.user).count()
        return Response({"unread": n})
