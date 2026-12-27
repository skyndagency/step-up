from datetime import timedelta

from django.contrib.auth import get_user_model
from django.db.models import Count
from django.db.models.functions import TruncDate
from django.utils import timezone
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import AuditLog, Role
from accounts.permissions import IsActive
from jobs.models import Application, Offer
from messaging.models import Message

User = get_user_model()


def _series(qs, field, days):
    """Série quotidienne complète (jours sans valeur = 0) sur `days` jours."""
    start = timezone.localdate() - timedelta(days=days - 1)
    rows = qs.filter(**{f"{field}__date__gte": start}).annotate(d=TruncDate(field)).values("d").annotate(n=Count("id"))
    by_day = {r["d"]: r["n"] for r in rows}
    return [{"date": (start + timedelta(days=i)).isoformat(), "value": by_day.get(start + timedelta(days=i), 0)}
            for i in range(days)]


def _count_by(qs, field):
    return {k: n for k, n in qs.values_list(field).annotate(n=Count("id")).order_by()}


class DashboardView(APIView):
    """KPI du tableau de bord, limités au périmètre du rôle connecté."""
    permission_classes = [IsActive]

    def get(self, request):
        u = request.user
        try:
            days = max(7, min(int(request.query_params.get("days", 30)), 365))
        except ValueError:
            days = 30
        unread = Message.objects.filter(recipients=u).exclude(read_by=u).count()
        data = {"role": u.role, "days": days, "generated_at": timezone.now(), "unread_messages": unread}

        if u.role == Role.SUPERADMIN:
            users = User.objects.exclude(statut="supprime")
            data["users"] = {"total": users.count(), "by_role": _count_by(users, "role"),
                             "by_statut": _count_by(users, "statut")}
            data["signups"] = _series(users, "date_joined", days)
            data["recent_audit"] = list(AuditLog.objects.values("at", "action", "target")[:8])
        if u.role in (Role.SUPERADMIN, Role.COORDINATION):
            apps = Application.objects.all()
            data["applications"] = {"total": apps.count(), "by_coord": _count_by(apps, "coord_status"),
                                    "by_ent": _count_by(apps.exclude(ent_status=""), "ent_status")}
            data["applications_series"] = _series(apps, "created_at", days)
            data["offers_open"] = Offer.objects.filter(statut=Offer.Statut.PUBLIEE).count()
        elif u.role == Role.ENTREPRISE:
            apps = Application.objects.filter(offer__entreprise=u, coord_status=Application.Coord.VALIDEE)
            data["offers"] = _count_by(Offer.objects.filter(entreprise=u), "statut")
            data["applications"] = {"total": apps.count(), "by_ent": _count_by(apps, "ent_status")}
            data["applications_series"] = _series(apps, "created_at", days)
        elif u.role == Role.ETUDIANT:
            apps = Application.objects.filter(student=u)
            data["applications"] = {"total": apps.count(), "by_coord": _count_by(apps, "coord_status")}
        return Response(data)
