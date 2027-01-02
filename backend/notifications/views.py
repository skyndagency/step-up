import threading

from django.conf import settings
from django.db import connection, transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, Statut, User
from accounts.permissions import IsActive
from . import mails, push
from .models import Device, Notification
from .serializers import DeviceSerializer, NotificationSerializer, ReadSerializer, SendSerializer

BROADCASTERS = (Role.COORDINATION, Role.SUPERADMIN)


def deliver(ids):
    """Envoie en push et par e-mail les notifications créées (hors de la requête : la réponse n'attend ni Firebase ni l'e-mail)."""
    def run():
        for n in Notification.objects.filter(id__in=ids).select_related("user"):
            n.pushed = push.push_to_user(n.user, n) if push.configured() else 0
            if n.pushed:
                n.save(update_fields=["pushed"])
        mails.poster(ids)

    def fil():
        try:
            run()
        finally:
            connection.close()  # celle de ce fil : PostgreSQL n'en accepte qu'un nombre limité
    if not push.configured() and not mails.concerne(ids):
        return
    if getattr(settings, "NOTIFICATIONS_SYNC", False):
        run()
    else:
        # Après l'enregistrement : lancé avant la fin d'une transaction, le fil ne verrait pas encore les notifications.
        transaction.on_commit(lambda: threading.Thread(target=fil, daemon=True).start())


def notify_users(users, kind, title, body="", link="#/", actor=None):
    """Notifie des comptes depuis le serveur (événements qui ne passent pas par le navigateur d'un utilisateur connecté)."""
    created = Notification.objects.bulk_create([Notification(user=u, actor=actor, kind=kind, title=title[:140], body=body[:500], link=link) for u in users])
    deliver([n.id for n in created])
    return len(created)


def notify_admins_of_pending_company(user):
    admins = User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF)
    return notify_users(admins, "compte", "Inscription d’entreprise à valider", f"{user.organisation or user.email} · {user.email}",
                        "#/admin/utilisateurs", actor=user)


class NotificationListView(APIView):
    """Centre de notifications (cloche) : les 50 dernières et le nombre de non lues."""
    permission_classes = [IsActive]

    def get(self, request):
        qs = request.user.notifications.all()
        return Response({"unread": qs.filter(read_at__isnull=True).count(),
                         "results": NotificationSerializer(qs[:50], many=True).data,
                         "push": push.configured()})


class MarkReadView(APIView):
    permission_classes = [IsActive]

    def post(self, request):
        ser = ReadSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        qs = request.user.notifications.filter(read_at__isnull=True)
        if not ser.validated_data["all"]:
            qs = qs.filter(id__in=ser.validated_data["ids"])
        n = qs.update(read_at=timezone.now())
        return Response({"updated": n})


class DeviceView(APIView):
    """Abonnement d'un appareil au push (jeton FCM) ; désabonnement à la déconnexion."""
    permission_classes = [IsActive]

    def post(self, request):
        ser = DeviceSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        token = ser.validated_data["token"]
        Device.objects.update_or_create(token=token, defaults={
            "user": request.user, "platform": ser.validated_data.get("platform", "web"), "active": True,
            "user_agent": request.META.get("HTTP_USER_AGENT", "")[:300]})
        return Response({"ok": True, "devices": request.user.devices.filter(active=True).count()}, status=status.HTTP_201_CREATED)

    def delete(self, request):
        Device.objects.filter(user=request.user, token=str(request.data.get("token", ""))[:512]).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class SendView(APIView):
    """Diffuse une notification (déclenchée par une action dans l'application) aux comptes concernés."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "notify"

    def post(self, request):
        ser = SendSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        d, me = ser.validated_data, request.user
        recipients = User.objects.filter(statut=Statut.ACTIF)
        if d["audience"]:
            # Coordination / Super administrateur : toute audience. Entreprise : ses offres aux étudiants uniquement.
            company_offer = me.role == Role.ENTREPRISE and d["audience"] == Role.ETUDIANT and d["kind"] == "offre"
            if me.role not in BROADCASTERS and not company_offer:
                return Response({"detail": "Diffusion à tous réservée à la Coordination STEP-Up."}, status=status.HTTP_403_FORBIDDEN)
            recipients = recipients if d["audience"] == "all" else recipients.filter(role=d["audience"])
            recipients = recipients.exclude(pk=me.pk)
        else:
            recipients = recipients.filter(email__in=[e.lower() for e in d["to"]])
        if me.role not in BROADCASTERS:
            from moderation.services import ont_bloque
            recipients = recipients.exclude(pk__in=ont_bloque(me))
        users = list(recipients.only("id"))
        created = Notification.objects.bulk_create([
            Notification(user=u, actor=me, kind=d["kind"], title=d["title"].strip(), body=d["body"].strip(), link=d["link"]) for u in users])
        deliver([n.id for n in created])
        return Response({"delivered": len(created), "push": push.configured()}, status=status.HTTP_201_CREATED)


class TestView(APIView):
    """Notification de test vers ses propres appareils (bouton « Tester » et vérification de la configuration)."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "notify"

    def post(self, request):
        n = Notification.objects.create(user=request.user, kind="systeme", title="Notifications STEP-Up activées",
                                        body="Vous recevrez ici chaque action qui vous concerne.", link="#/")
        n.pushed = push.push_to_user(request.user, n)
        n.save(update_fields=["pushed"])
        return Response({"pushed": n.pushed, "devices": request.user.devices.filter(active=True).count(), "push": push.configured()})
