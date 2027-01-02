"""Règles métier des paiements : confirmation (seulement côté serveur), billet Keyer, scan à l'entrée."""
import hashlib

from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from django.utils.crypto import salted_hmac
from django.utils.dateparse import parse_datetime

from accounts import team
from accounts.models import Role
from accounts.verrou import verrouiller
from notifications.views import notify_users
from universites import espace
from .models import Activity, Payment, Ticket


def card_code(user):
    """Carte membre : l'identifiant STEP-Up (Cohorte) ou, à défaut, le matricule STEP-Up de l'étudiant
    sert de code Keyer pour toutes les activités payées."""
    return (user.matricule or user.su_id or "").strip().upper()


def taken(activity):
    """Places prises : paiements confirmés + paiements en attente depuis moins de 30 minutes."""
    since = timezone.now() - timezone.timedelta(minutes=30)
    return activity.tickets.filter(valid=True).count() + activity.payments.filter(status="pending", created_at__gte=since).count()


def remaining(activity):
    return None if activity.capacity is None else max(0, activity.capacity - taken(activity))


@transaction.atomic
def confirm(payment_id, provider_ref="", by=None):
    """Confirme un paiement (prestataire ou Coordination pour un virement). Idempotent."""
    verrouiller(Payment.objects.filter(pk=payment_id), "status")  # deux confirmations simultanées : un seul billet
    p = Payment.objects.select_for_update(of=("self",)).select_related("activity", "user").get(pk=payment_id)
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
    from elections.services import on_payment
    on_payment(p)  # enrôlement d'électeur payé en ligne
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
    verrouiller(Activity.objects.filter(pk=activity.pk), "state")  # deux téléphones, un même billet : une seule entrée acceptée
    code = "".join(str(raw or "").split("·")[0].split()).upper()  # « ETU-26-4827391-H · C1 » : la mention est ignorée
    # Un QR code peut contenir un lien : on garde le dernier segment.
    code = code.rstrip("/").rsplit("/", 1)[-1].rsplit("=", 1)[-1]
    if not code:
        return {"result": "refused", "reason": "Code vide."}
    qs = Ticket.objects.select_for_update(of=("self",)).select_related("user", "activity")
    t = qs.filter(code=code).first()
    if t is None:
        t = qs.filter(activity=activity, valid=True).filter(Q(user__su_id__iexact=code) | Q(user__matricule__iexact=code)).first()
        from cohorte.flow import card_paid
        if t is not None and not card_paid(t.user):  # carte membre pas encore réglée : seul le code Keyer de l'activité vaut
            return {"result": "refused", "reason": "Carte de membre non réglée : présentez le code Keyer de cette activité.",
                    "name": t.user.get_full_name() or t.user.email}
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
    from points.services import presence_billet
    presence_billet(activity, t.user, by)  # points de présence des événements liés à cette activité
    return {"result": "ok", "reason": "Paiement vérifié : entrée acceptée.", "at": t.scanned_at, **who}


# ─────────────── Contrôle sans réseau (application mobile) ───────────────
# Le téléphone garde la liste des billets d'une activité, sans aucun code en clair. Ce n'est pas un secret fort (un code court
# se retrouve par essais) : seules les personnes chargées de l'accueil la reçoivent. Rien de ce qu'il envoie ensuite n'est cru sur parole : chaque entrée est revérifiée ici.

def sel_entrees(activity):
    return salted_hmac("stepup.entrees", str(activity.pk)).hexdigest()[:32]


def empreinte(sel, code):
    """Même calcul que mobile/lib/features/scanner/sans_reseau.dart."""
    return hashlib.sha256((sel + code.strip().upper()).encode()).hexdigest()[:32]


def liste_entrees(activity):
    """k : empreinte du code Keyer · c : empreintes de la carte de membre · r : carte réglée · x : participation annulée · e : entrée."""
    sel = sel_entrees(activity)
    regles = set(Ticket.objects.filter(activity__kind="carte", valid=True).values_list("user_id", flat=True))
    out = []
    for t in activity.tickets.select_related("user").order_by("pk"):
        u, b = t.user, {"k": empreinte(sel, t.code), "n": t.user.get_full_name() or t.user.email}
        if t.valid:
            b |= {"u": u.universite or "", "p": u.promotion or "", "c": sorted({empreinte(sel, x) for x in (u.su_id, u.matricule) if x}), "r": u.pk in regles}
        else:
            b["x"] = True
        if t.scanned_at:
            b["e"] = t.scanned_at
        out.append(b)
    return {"activity": activity.pk, "salt": sel, "tickets": out}


@transaction.atomic
def entrees_differees(activity, lignes, by, horloge=None):
    """Entrées acceptées par un téléphone sans réseau : [{h, at, lost}]. Résultat de chacune : ok, double (le billet avait déjà
    servi ailleurs), cancelled, unknown. Renvoyer la même liste ne change rien. [lost] : un premier envoi est resté sans réponse.
    [horloge] : heure du téléphone à l'envoi, pour corriger une horloge mal réglée.
    Limite : deux téléphones ouverts sur le même compte, à moins de cinq minutes, peuvent passer pour un seul envoi."""
    verrouiller(Activity.objects.filter(pk=activity.pk), "state")
    sel, now, out = sel_entrees(activity), timezone.now(), []
    billets = {empreinte(sel, t.code): t for t in activity.tickets.select_related("user", "scanned_by")}
    def heure(v):
        try:
            d = parse_datetime(str(v or ""))
        except ValueError:
            return None
        return d if d is not None and timezone.is_aware(d) else None

    tel = heure(horloge)
    for l in lignes:
        l = l if isinstance(l, dict) else {}
        h = str(l.get("h") or "")[:64]
        t = billets.get(h)
        if t is None:
            out.append({"h": h, "result": "unknown"})
            continue
        r = {"h": h, "name": t.user.get_full_name() or t.user.email}
        at = heure(l.get("at"))
        # Jamais avant l'achat, jamais dans le futur.
        at = now if at is None else min(max(now - (tel - at) if tel else at, t.created_at), now)
        if not t.valid:
            out.append({**r, "result": "cancelled"})
        elif t.scanned_at is None:
            t.scanned_at, t.scanned_by = at, by
            t.save(update_fields=["scanned_at", "scanned_by"])
            from points.services import presence_billet
            presence_billet(activity, t.user, by)
            out.append({**r, "result": "ok", "at": at})
        elif t.scanned_by_id == by.pk and abs((t.scanned_at - at).total_seconds()) < (300 if l.get("lost") is True else 10):
            out.append({**r, "result": "ok", "at": t.scanned_at})  # c'est cette même entrée, déjà reçue
        else:
            out.append({**r, "result": "double", "at": t.scanned_at, "by": t.scanned_by.get_full_name() if t.scanned_by else ""})
    return out


# ─────────────── Activités gratuites, diffusion et rappels ───────────────

IMAGE_SIGS = {"image/jpeg": b"\xff\xd8\xff", "image/png": b"\x89PNG\r\n\x1a\n", "image/webp": b"RIFF"}
MAX_IMAGE = 6 * 1024 * 1024
LIEUX = ("actualites", "publique", "universite", "auditoire")


def image_type(f):
    """Type réel d'une image envoyée (signature des premiers octets), ou None : JPEG, PNG ou WebP, 6 Mo au plus."""
    if not f or f.size > MAX_IMAGE or f.size == 0:
        return None
    head = f.read(16)
    f.seek(0)
    for ct, sig in IMAGE_SIGS.items():
        if head.startswith(sig) and (ct != "image/webp" or head[8:12] == b"WEBP"):
            return ct
    return None


def clean_diffusion(data):
    """Cases cochées : actualités, valve publique, valves d'universités (noms), valves d'auditoires (id)."""
    from auditoires.models import Auditoire
    d = data if isinstance(data, dict) else {}
    unis = [str(u).strip()[:160] for u in (d.get("universites") or []) if str(u).strip()][:40]
    auds = [int(a) for a in (d.get("auditoires") or []) if str(a).isdigit()][:60]
    auds = list(Auditoire.objects.filter(pk__in=auds).values_list("pk", flat=True))
    return {"actualites": bool(d.get("actualites")), "publique": bool(d.get("publique")), "universites": unis, "auditoires": auds}


def diffused(a):
    d = a.diffusion or {}
    return bool(d.get("actualites") or d.get("publique") or d.get("universites") or d.get("auditoires"))


def audience(a):
    """Étudiants visés par la diffusion de l'activité (actifs)."""
    from accounts.models import Statut, User
    from django.db.models import Q
    d = a.diffusion or {}
    qs = User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF)
    if d.get("actualites") or d.get("publique"):
        return qs
    q = Q(pk__in=[])
    for u in d.get("universites") or []:
        q |= espace.filtre("universite", u)
    if d.get("auditoires"):
        q |= Q(auditoire_memberships__auditoire_id__in=d["auditoires"])
    return qs.filter(q).distinct()


def visible_for(user, lieu):
    """Activités affichées à cet endroit pour ce compte (ouvertes ou à venir)."""
    since = timezone.now() - timezone.timedelta(hours=6)
    qs = Activity.objects.exclude(state="cancelled").filter(Q(starts_at__isnull=True) | Q(starts_at__gte=since))
    out, ici = [], espace.groupe(user.universite)
    for a in qs:
        d = a.diffusion or {}
        if lieu == "actualites" and d.get("actualites"):
            out.append(a)
        elif lieu == "publique" and d.get("publique"):
            out.append(a)
        elif lieu == "universite" and d.get("universites"):
            if user.role in (Role.COORDINATION, Role.SUPERADMIN) or (espace.entre(user) and any(ici(u) for u in d["universites"])):
                out.append(a)
        elif lieu == "auditoire" and d.get("auditoires"):
            from auditoires import services as AS
            m = AS.membership_of(user) if user.role == Role.ETUDIANT else None
            if user.role in (Role.COORDINATION, Role.SUPERADMIN) or (m and m.auditoire_id in d["auditoires"]):
                out.append(a)
    return sorted(out, key=lambda a: (a.starts_at is None, a.starts_at or a.created_at))


@transaction.atomic
def reserve(activity, user):
    """Activité gratuite : la place est réservée en un clic, avec le QR code d'entrée habituel."""
    a = Activity.objects.select_for_update().get(pk=activity.pk)
    t = a.tickets.filter(user=user, valid=True).first()
    if t:
        return t, False
    if a.state != "open":
        raise ValueError(f"Inscriptions fermées pour cette activité ({Activity.STATES[a.state].lower()}).")
    if a.capacity is not None and remaining(a) <= 0:
        raise ValueError("Plus de place disponible : l'activité est complète.")
    p = Payment.objects.create(activity=a, user=user, amount=0, currency=a.currency, method="gratuit", provider="gratuit")
    p.status, p.confirmed_at = "confirmed", timezone.now()
    p.save(update_fields=["status", "confirmed_at"])
    t = Ticket.objects.create(activity=a, user=user, payment=p)
    notify_users([user], "paiement", f"Place réservée : {a.title}",
                 "Votre QR code d'entrée est prêt dans « Paiements ». Il sera scanné à l'entrée.", f"#/payer/{a.code}")
    return t, True


def when_text(a):
    if not a.starts_at:
        return ""
    local = timezone.localtime(a.starts_at)
    return local.strftime("le %d/%m à %Hh%M")


def places_text(a):
    left = remaining(a)
    if left is None:
        return ""
    if left == 0:
        return "C'est complet."
    if left <= max(5, (a.capacity or 0) // 5):
        return f"Dernières places : plus que {left} !"
    return f"Plus que {left} places."


def announce(a, first=False):
    """Annonce (création) ou rappel aux personnes visées qui ne sont pas encore inscrites."""
    if not diffused(a) or a.state != "open" or remaining(a) == 0:
        return 0
    inscrits = set(a.tickets.filter(valid=True).values_list("user_id", flat=True))
    targets = [u for u in audience(a) if u.pk not in inscrits]
    what = "Gratuit" if a.free else f"{a.price:.0f} {a.currency}"
    title = (f"Nouvelle activité : {a.title}" if first else f"Rappel : {a.title}")
    body = " · ".join(x for x in (when_text(a), a.place, what, places_text(a)) if x) + (" Inscrivez-vous !" if not first else "")
    n = notify_users(targets, "paiement", title, body, f"#/payer/{a.code}") if targets else 0
    a.last_reminder_at = timezone.now()
    a.save(update_fields=["last_reminder_at"])
    return n


def remind_all(now=None):
    """Tâche planifiée (chaque heure) : rappels périodiques aux personnes visées, puis veille et 3 h avant aux inscrits."""
    now = now or timezone.now()
    sent = 0
    for a in Activity.objects.filter(state__in=("open", "closed")):
        if a.starts_at and a.starts_at < now:
            continue
        if a.state == "open" and a.reminder_hours and diffused(a):
            if not a.last_reminder_at or now - a.last_reminder_at >= timezone.timedelta(hours=a.reminder_hours):
                sent += announce(a)
        if a.starts_at:
            done, left = list(a.reminders_done or []), a.starts_at - now
            key = ("h3" if left <= timezone.timedelta(hours=3) and "h3" not in done
                   else "veille" if left <= timezone.timedelta(hours=24) and not ({"veille", "h3"} & set(done)) else None)
            if key:
                users = [t.user for t in a.tickets.filter(valid=True).select_related("user")]
                label = "dans 3 heures" if key == "h3" else "demain"
                if users:
                    sent += notify_users(users, "paiement", f"C'est {label} : {a.title}",
                                         " · ".join(x for x in (when_text(a), a.place) if x) + ". Présentez votre QR code à l'entrée.", "#/paiements")
                a.reminders_done = sorted(set(done) | {key} | ({"veille"} if key == "h3" else set()))
                a.save(update_fields=["reminders_done"])
    return sent
