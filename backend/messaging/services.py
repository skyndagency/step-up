"""Messagerie côté serveur : messages automatiques de STEP-Up et vue « boîte » au format de l'interface."""
from django.db.models import Q

from accounts.models import Role

from .models import Message

SYS = "notifications@stepup.example"  # expéditeur affiché des messages automatiques (frontend/public/js/store.js)


def kind_of(subject):
    s = subject.lower()
    if "candidature" in s or "complément" in s or "retenu" in s:
        return "candidature"
    if "convocation" in s or "entretien" in s or "rendez-vous" in s:
        return "agenda"
    if "offre" in s:
        return "offre"
    return "message"


def system_message(users, subject, body, link="#/messages"):
    """Message automatique (aucun expéditeur) + notification de la cloche et push."""
    users = [u for u in users if u is not None]
    if not users:
        return None
    from notifications.views import notify_users
    m = Message.objects.create(sender=None, subject=subject[:200], body=body[:20000])
    m.recipients.set(users)
    excerpt = " ".join(body.split())[:160]
    notify_users(users, kind_of(subject), subject, excerpt, link)
    return m


def people_of(m, me):
    """Personnes d'un message, pour la recherche par nom. Le nom des autres destinataires n'est donné qu'à l'expéditeur,
    à la Coordination et à l'administrateur ; le matricule, qu'à la Coordination et à l'administrateur."""
    staff = me.role in (Role.COORDINATION, Role.SUPERADMIN)
    out = {}
    for u in ([m.sender] if m.sender_id else []) + list(m.recipients.all()):
        if not (staff or u.pk == me.pk or me.pk == m.sender_id or u.pk == m.sender_id):
            continue
        out[u.pk] = {"email": u.email, "name": u.get_full_name() or u.organisation or u.email, "org": u.organisation,
                     "matricule": (u.matricule or "") if staff or u.pk == me.pk else ""}
    return list(out.values())


def box_view(m, me):
    """Format de db.messages (store.js) : read / trash ne contiennent que l'adresse du compte connecté."""
    readers = {u.pk for u in m.read_by.all()}
    trashed = {u.pk for u in m.trashed_by.all()}
    return {"id": f"sm-{m.id}", "srv": m.id, "from": m.sender.email if m.sender_id else SYS,
            "from_name": (m.sender.get_full_name() or str(m.sender)) if m.sender_id else "STEP-Up",
            "to": [u.email for u in m.recipients.all()], "people": people_of(m, me), "subject": m.subject, "body": m.body, "date": m.created_at,
            "read": [me.email] if me.pk in readers else [], "trash": [me.email] if me.pk in trashed else [], "gone": [],
            "via": "stepup", "status": "envoyé"}


def mailbox(me, limit=400):
    qs = (Message.objects.filter(Q(recipients=me) | Q(sender=me)).exclude(deleted_by=me).distinct()
          .select_related("sender").prefetch_related("recipients", "read_by", "trashed_by").order_by("-created_at"))
    return [box_view(m, me) for m in qs[:limit]]
