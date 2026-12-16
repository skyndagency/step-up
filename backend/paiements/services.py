"""Règles métier des paiements : confirmation (seulement côté serveur), billet Keyer, scan à l'entrée."""
from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts import team
from accounts.models import Role
from notifications.views import notify_users
from .models import Payment, Ticket


def card_code(user):
    """Carte membre : l'identifiant STEP-Up (Cohorte) ou, à défaut, le matricule STEP-Up de l'étudiant
    sert de code Keyer pour toutes les activités payées."""
    return (user.su_id or user.matricule or "").strip().upper()


def taken(activity):
    """Places prises : paiements confirmés + paiements en attente depuis moins de 30 minutes."""
    since = timezone.now() - timezone.timedelta(minutes=30)
    return activity.tickets.filter(valid=True).count() + activity.payments.filter(status="pending", created_at__gte=since).count()


def remaining(activity):
    return None if activity.capacity is None else max(0, activity.capacity - taken(activity))


@transaction.atomic
def confirm(payment_id, provider_ref="", by=None):
    """Confirme un paiement (prestataire ou Coordination pour un virement). Idempotent."""
    p = Payment.objects.select_for_update().select_related("activity", "user").get(pk=payment_id)
    if p.status == "confirmed":
        return p, False
    if p.status not in ("pending", "failed"):
        raise ValueError("Ce paiement ne peut plus être confirmé.")
    p.status, p.confirmed_at, p.confirmed_by = "confirmed", timezone.now(), by
    if provider_ref:
        p.provider_ref = provider_ref[:80]
    p.save()
    t = Ticket.objects.filter(activity=p.activity, user=p.user, valid=True).first()
    if not t:
        t = Ticket.objects.create(activity=p.activity, user=p.user, payment=p)
    # Tâches suspendues pour défaut de paiement : rétablies.
    unlock = set(p.activity.unlock_tasks or [])
    if unlock and unlock & set(p.user.disabled_tasks or []):
        p.user.disabled_tasks = [x for x in p.user.disabled_tasks if x not in unlock]
        p.user.save(update_fields=["disabled_tasks"])
    via = "Votre carte membre et votre code Keyer sont valables" if card_code(p.user) else "Votre code Keyer est prêt"
    notify_users([p.user], "paiement", f"Paiement confirmé : {p.activity.title}",
                 f"{via} pour l'entrée. Référence {p.reference}.", "#/paiements", actor=by)
    return p, True


def fail(payment, note=""):
    if payment.status == "pending":
        payment.status, payment.note = "failed", note[:300]
        payment.save(update_fields=["status", "note"])
        notify_users([payment.user], "paiement", f"Paiement non abouti : {payment.activity.title}",
                     note or "L'opérateur a refusé le paiement. Vous pouvez réessayer.", "#/paiements")


def can_scan(user, activity):
    if user.role in (Role.COORDINATION, Role.SUPERADMIN) and team.can(user, "coord.pay.scan"):
        return True
    return activity.scanners.filter(pk=user.pk).exists()


@transaction.atomic
def scan(activity, raw, by):
    """Résultat : ok (entrée acceptée), already (déjà entré), refused (non payé, inconnu, annulé)."""
    code = "".join(str(raw or "").split()).upper()
    # Un QR code peut contenir un lien : on garde le dernier segment.
    code = code.rstrip("/").rsplit("/", 1)[-1].rsplit("=", 1)[-1]
    if not code:
        return {"result": "refused", "reason": "Code vide."}
    qs = Ticket.objects.select_for_update().select_related("user", "activity")
    t = qs.filter(code=code).first()
    if t is None:
        t = qs.filter(activity=activity, valid=True).filter(Q(user__su_id__iexact=code) | Q(user__matricule__iexact=code)).first()
    if t is None:
        return {"result": "refused", "reason": "Code inconnu ou aucun paiement confirmé pour ce code."}
    who = {"name": t.user.get_full_name() or t.user.email, "university": t.user.universite or "", "promotion": t.user.promotion or "", "ticket": t.code}
    if t.activity_id != activity.pk:
        return {"result": "refused", "reason": f"Ce code est pour une autre activité : « {t.activity.title} ».", **who}
    if not t.valid:
        return {"result": "refused", "reason": "Participation annulée par la Coordination.", **who}
    if t.scanned_at:
        return {"result": "already", "reason": "Déjà entré.", "at": t.scanned_at, **who}
    t.scanned_at, t.scanned_by = timezone.now(), by
    t.save(update_fields=["scanned_at", "scanned_by"])
    return {"result": "ok", "reason": "Paiement vérifié : entrée acceptée.", "at": t.scanned_at, **who}
