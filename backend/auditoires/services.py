"""Règles métier des valves d'auditoire (voir models.py et docs/auditoires.md)."""
from datetime import timedelta

from django.db import transaction
from django.utils import timezone

from accounts.models import Role, Statut, User
from notifications.views import notify_users
from .models import PROMOTIONS, AcademicYear, Auditoire, Communique, JoinRequest, Membership, promotion_key

LINK = "#/e-valve?t=auditoire"
STAFF = (Role.COORDINATION, Role.SUPERADMIN)


class Refus(Exception):
    """Refus métier : message destiné à l'utilisateur."""


def describe(university, filiere, promotion, groupe=""):
    g = f" · {groupe}" if groupe else ""
    return f"{PROMOTIONS.get(promotion, promotion or '—')} {filiere or '—'}{g} — {university or '—'}"


def profile_missing(u):
    return [label for label, v in (("établissement", u.universite), ("filière", u.filiere), ("promotion", u.promotion)) if not v]


def student_key(u):
    return promotion_key(u.universite, u.filiere, u.promotion, u.groupe)


def membership_of(u, year=None):
    year = year or AcademicYear.current()
    return Membership.objects.select_related("auditoire", "auditoire__chef").filter(student=u, auditoire__year=year).first()


def managers(aud):
    """Chef et adjoint(s) : ils valident les demandes et publient."""
    return User.objects.filter(auditoire_memberships__auditoire=aud, auditoire_memberships__role__in=("chef", "adjoint"), statut=Statut.ACTIF)


def require_confirmed(u, year):
    if u.role != Role.ETUDIANT:
        raise Refus("Réservé aux étudiants.")
    miss = profile_missing(u)
    if miss:
        raise Refus("Complétez votre profil d’auditoire : " + ", ".join(miss) + ".")
    if u.promotion_year != year.label:
        raise Refus(f"Confirmez d’abord votre promotion pour l’année {year.label}.")


def request_access(student, matricule):
    """Demande d'accès avec le matricule du chef : corroboration automatique de la promotion."""
    year = AcademicYear.current()
    require_confirmed(student, year)
    if membership_of(student, year):
        raise Refus("Vous faites déjà partie d’un auditoire cette année.")
    chef = User.objects.filter(matricule__iexact=str(matricule or "").strip(), role=Role.ETUDIANT).first()
    if not chef:
        raise Refus("Aucun étudiant ne porte ce matricule. Vérifiez-le auprès de votre chef de promotion.")
    if chef.pk == student.pk:
        raise Refus("Indiquez le matricule de votre chef de promotion, pas le vôtre.")
    m = Membership.objects.select_related("auditoire").filter(student=chef, auditoire__year=year, role__in=("chef", "adjoint")).first()
    if not m:
        raise Refus(f"{chef.get_full_name() or 'Cet étudiant'} n’est pas chef de promotion pour l’année {year.label}.")
    aud = m.auditoire
    if student_key(student) != aud.key:
        raise Refus("Vous ne pouvez demander à rejoindre que l’auditoire de votre promotion. "
                    f"Ce chef de promotion est en {describe(aud.university, aud.filiere, aud.promotion, aud.groupe)} ; "
                    f"votre profil indique {describe(student.universite, student.filiere, student.promotion, student.groupe)}. "
                    "Si votre profil est faux, corrigez-le dans « Mon auditoire ».")
    prev = JoinRequest.objects.filter(auditoire=aud, student=student)
    if prev.filter(status=JoinRequest.Status.PENDING).exists():
        raise Refus("Votre demande est déjà en attente de validation.")
    if prev.filter(status=JoinRequest.Status.DECLINED).count() >= 2:
        raise Refus("Votre demande a déjà été refusée deux fois. Adressez-vous à la Coordination STEP-Up.")
    r = JoinRequest.objects.create(auditoire=aud, student=student)
    notify_users(managers(aud), "valve", f"Demande d’accès · {aud.name}",
                 f"{student.get_full_name()} ({student.matricule}) demande à rejoindre votre auditoire.", LINK, actor=student)
    return r, aud


@transaction.atomic
def decide_request(manager, req_id, accept, motif=""):
    year = AcademicYear.current()
    m = membership_of(manager, year)
    if not m or m.role not in ("chef", "adjoint"):
        raise Refus("Seul le chef de promotion (ou son adjoint) valide les demandes.")
    r = JoinRequest.objects.select_related("student", "auditoire").filter(pk=req_id, auditoire=m.auditoire, status=JoinRequest.Status.PENDING).first()
    if not r:
        raise Refus("Demande introuvable ou déjà traitée.")
    motif = str(motif or "").strip()[:300]
    if not accept and not motif:
        raise Refus("Indiquez un motif de refus pour l’étudiant.")
    if accept:
        if membership_of(r.student, year):
            raise Refus("Cet étudiant fait déjà partie d’un autre auditoire cette année.")
        if student_key(r.student) != r.auditoire.key:
            raise Refus("La promotion de cet étudiant ne correspond plus à celle de l’auditoire.")
        Membership.objects.create(auditoire=r.auditoire, student=r.student)
    r.status = JoinRequest.Status.ACCEPTED if accept else JoinRequest.Status.DECLINED
    r.motif, r.decided_at, r.decided_by = motif, timezone.now(), manager
    r.save()
    notify_users([r.student], "valve", f"{'Accès accordé' if accept else 'Demande refusée'} · {r.auditoire.name}",
                 "Vous pouvez consulter les communiqués de votre promotion." if accept else f"Motif : {motif}", LINK, actor=manager)
    return r


@transaction.atomic
def set_chef(aud, student, by):
    """Désigne (ou remplace) le chef d'un auditoire ; l'ancien chef redevient simple membre."""
    old = Membership.objects.filter(auditoire=aud, role="chef").exclude(student=student)
    for m in old:
        m.role = "membre"; m.save(update_fields=["role"])
    other = membership_of(student, aud.year)
    if other and other.auditoire_id != aud.pk:
        raise Refus("Cet étudiant fait déjà partie d’un autre auditoire cette année.")
    m, _ = Membership.objects.get_or_create(auditoire=aud, student=student)
    m.role = "chef"; m.save(update_fields=["role"])
    aud.chef = student; aud.save(update_fields=["chef"])
    # Les demandes en attente sont reprises par le nouveau chef.
    notify_users([student], "valve", f"Vous êtes chef de promotion · {aud.name}",
                 "Validez les demandes de vos camarades et publiez les communiqués de votre promotion.", LINK, actor=by)
    return m


def run_reminders(now=None):
    """Demandes sans réponse : rappel au chef après 7 jours, alerte à la Coordination après 14 jours."""
    now = now or timezone.now()
    pending = JoinRequest.objects.select_related("auditoire", "student").filter(status=JoinRequest.Status.PENDING, auditoire__year__is_open=True)
    for r in pending.filter(created_at__lte=now - timedelta(days=7), reminded_at__isnull=True):
        notify_users(managers(r.auditoire), "valve", f"Rappel · demande en attente depuis 7 jours",
                     f"{r.student.get_full_name()} attend votre réponse pour l’auditoire {r.auditoire.name}.", LINK)
        r.reminded_at = now; r.save(update_fields=["reminded_at"])
    for r in pending.filter(created_at__lte=now - timedelta(days=14), escalated_at__isnull=True):
        notify_users(User.objects.filter(role__in=STAFF, statut=Statut.ACTIF), "valve", "Demande d’auditoire sans réponse depuis 14 jours",
                     f"{r.student.get_full_name()} → {r.auditoire.name} ({r.auditoire.university}). Le chef n’a pas répondu.", "#/coord/auditoires")
        r.escalated_at = now; r.save(update_fields=["escalated_at"])


@transaction.atomic
def close_year(by):
    """Clôture : vide définitivement les valves (fichiers compris), retire les chefs, ouvre l'année suivante.
    Les étudiants devront confirmer leur nouvelle promotion avant toute nouvelle demande."""
    year = AcademicYear.current()
    auds = Auditoire.objects.filter(year=year)
    summary = {"auditoires": auds.count(), "membres": Membership.objects.filter(auditoire__year=year).count(),
               "communiques": Communique.objects.filter(auditoire__year=year).count(),
               "demandes": JoinRequest.objects.filter(auditoire__year=year).count()}
    for c in Communique.objects.filter(auditoire__year=year).exclude(file=""):
        c.file.delete(save=False)
    auds.delete()  # cascade : membres, demandes, communiqués, accusés de lecture
    year.candidatures.all().delete()
    year.is_open, year.closed_at, year.closed_by, year.summary = False, timezone.now(), by, summary
    year.save()
    nxt, _ = AcademicYear.objects.get_or_create(label=year.next_label(), defaults={"is_open": True})
    if not nxt.is_open:
        nxt.is_open = True; nxt.save(update_fields=["is_open"])
    notify_users(User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF), "valve", f"Nouvelle année académique {nxt.label}",
                 "Confirmez votre promotion dans « Mon auditoire » pour rejoindre la valve de votre nouvelle promotion.", LINK, actor=by)
    return year, nxt, summary
