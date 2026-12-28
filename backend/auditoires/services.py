"""Règles métier des valves d'auditoire (voir models.py et docs/auditoires.md)."""
from datetime import timedelta

from django.db import transaction
from django.utils import timezone

from accounts.models import Role, Statut, User
from notifications.views import notify_users
from .models import PROMOTIONS, VACATIONS, AcademicYear, Auditoire, Communique, JoinRequest, Membership, fold, promotion_key

LINK = "#/e-valve?t=auditoire"
STAFF = (Role.COORDINATION, Role.SUPERADMIN)


class Refus(Exception):
    """Refus métier : message destiné à l'utilisateur."""


def describe(university, filiere, promotion, groupe="", vacation=""):
    g = f" · {groupe}" if groupe else ""
    v = f" · {VACATIONS[vacation]}" if vacation in VACATIONS else ""
    return f"{PROMOTIONS.get(promotion, promotion or '—')} {filiere or '—'}{v}{g} — {university or '—'}"


def describe_user(u):
    return describe(u.universite, u.filiere, u.promotion, u.groupe, u.vacation)


def describe_aud(a):
    return describe(a.university, a.filiere, a.promotion, a.groupe, a.vacation)


def profile_missing(u):
    return [label for label, v in (("établissement", u.universite), ("filière", u.filiere), ("promotion", u.promotion),
                                   ("vacation (jour ou soir)", u.vacation)) if not v]


def student_key(u):
    return promotion_key(u.universite, u.filiere, u.promotion, u.groupe, u.vacation)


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


def digits(s):
    return "".join(c for c in str(s or "") if c.isdigit())


def find_chef(query, year=None):
    """Chef (ou adjoint) de l'année désigné par son matricule STEP-Up ou son numéro de téléphone.
    Le téléphone se compare sur ses 9 derniers chiffres (« 0820 111 222 » = « +243 820 111 222 »)."""
    year = year or AcademicYear.current()
    q = str(query or "").strip()
    if not q:
        raise Refus("Indiquez le matricule STEP-Up ou le numéro de téléphone de votre chef de promotion.")
    chiefs = Membership.objects.select_related("auditoire", "student").filter(auditoire__year=year, role__in=("chef", "adjoint"))
    m = chiefs.filter(student__matricule__iexact=q).first()
    if not m and len(digits(q)) >= 9:
        tail = digits(q)[-9:]
        m = next((x for x in chiefs.exclude(student__telephone="") if digits(x.student.telephone)[-9:] == tail), None)
    if not m:
        if User.objects.filter(matricule__iexact=q, role=Role.ETUDIANT).exists():
            raise Refus(f"Cet étudiant n’est pas chef de promotion pour l’année {year.label}.")
        raise Refus("Aucun chef de promotion ne correspond à ce matricule ou à ce numéro. Vérifiez-le auprès de votre CP.")
    return m


# Champs du profil qu'un chef « corrige » : son écriture devient celle de l'étudiant qui le rejoint.
FIX = (("filiere", "filiere", "Filière"), ("promotion", "promotion", "Promotion"), ("vacation", "vacation", "Vacation"), ("groupe", "groupe", "Groupe"))


# Niveau d'étude qui correspond à chaque promotion (listes de ref-data.js, rangs de cohorte/flow.py).
NIVEAUX = {"g0": ("bac", "Diplôme d’État / Baccalauréat"), "l1": ("bac", "Diplôme d’État / Baccalauréat"), "l2": ("bac2", "Bac+2 · DUT, DEUG, G2"),
           "l3": ("bac3", "Graduat / Licence / Bachelor (Bac+3)"), "m1": ("bac4", "Bac+4 · Maîtrise, Master 1"),
           "m2": ("bac5", "Master / DEA / DESS (Bac+5)"), "doc": ("doc", "Doctorat")}


def corrections(student, aud):
    """Différences entre le profil de l'étudiant et l'auditoire du chef (même établissement exigé)."""
    out = []
    if student.universite and same_university(student, aud) and student.universite.strip() != aud.university.strip():
        out.append({"field": "Établissement", "mine": student.universite, "his": aud.university})
    for uf, af, label in FIX:
        mine, his = getattr(student, uf) or "", getattr(aud, af) or ""
        differs = (mine != his) if uf in ("promotion", "vacation") else (fold(mine) != fold(his))
        if differs:
            show = (lambda v: PROMOTIONS.get(v, v)) if uf == "promotion" else (lambda v: VACATIONS.get(v, v))
            out.append({"field": label, "mine": show(mine) or "—", "his": show(his) or "—"})
    code, label = NIVEAUX.get(aud.promotion, ("", ""))
    if code and student.niveau and student.niveau != code:
        libelles = dict(NIVEAUX.values()) | {"pro": "Formation professionnelle", "ing": "Ingénieur"}
        out.append({"field": "Niveau d’étude", "mine": libelles.get(student.niveau, student.niveau), "his": label})
    return out


def same_university(student, aud):
    return not student.universite or fold(student.universite) == fold(aud.university)


def chef_preview(student, query):
    """Écran « Le CP que vous avez demandé s'appelle… Voulez-vous confirmer ? »."""
    m = find_chef(query)
    aud = m.auditoire
    if m.student_id == student.pk:
        raise Refus("Indiquez le matricule de votre chef de promotion, pas le vôtre.")
    return {"chef": m.student.get_full_name(), "role": m.get_role_display(), "matricule": m.student.matricule, "auditoire": aud.name,
            "university": aud.university, "filiere": aud.filiere, "promotion": PROMOTIONS.get(aud.promotion, aud.promotion),
            "vacation": VACATIONS.get(aud.vacation, ""), "groupe": aud.groupe, "same_university": same_university(student, aud),
            "corrections": corrections(student, aud), "members": aud.memberships.count()}


@transaction.atomic
def align_profile(student, aud, year):
    """Le CP est la référence : le profil de l'étudiant prend l'écriture de l'auditoire (établissement, filière, promotion,
    niveau d'étude, vacation, groupe), ce qui vaut confirmation de l'année. Son brouillon de dossier Cohorte suit."""
    student.universite = aud.university or student.universite
    student.filiere, student.promotion, student.vacation, student.groupe = aud.filiere, aud.promotion, aud.vacation, aud.groupe
    student.niveau = NIVEAUX.get(aud.promotion, (student.niveau, ""))[0]
    student.promotion_year = year.label
    student.save(update_fields=["universite", "filiere", "promotion", "niveau", "vacation", "groupe", "promotion_year"])
    from cohorte.flow import aligner_brouillon
    aligner_brouillon(student, aud.chef)


def verifier_profil_membre(u, attrs):
    """Membre d'un auditoire : établissement, filière et niveau d'étude suivent le CP. Une même valeur écrite autrement est ignorée."""
    if u.role != Role.ETUDIANT or not {"universite", "filiere", "niveau"} & set(attrs):
        return attrs
    m = membership_of(u)
    if not m:
        return attrs
    for k in ("universite", "filiere", "niveau"):
        if k in attrs and fold(attrs[k]) != fold(getattr(u, k)):
            raise Refus(f"Ces informations suivent celles de votre auditoire ({m.auditoire.name}). Pour les changer, quittez d’abord l’auditoire dans « Mon auditoire ».")
        attrs.pop(k, None)
    return attrs


@transaction.atomic
def request_access(student, matricule, correct=False, source=""):
    """Demande d'accès avec le matricule (ou le téléphone) du chef : corroboration automatique de la promotion.
    correct=True : l'étudiant a confirmé le chef ; son profil est aligné sur l'auditoire s'il diffère."""
    year = AcademicYear.current()
    if student.role != Role.ETUDIANT:
        raise Refus("Réservé aux étudiants.")
    if membership_of(student, year):
        raise Refus("Vous faites déjà partie d’un auditoire cette année.")
    m = find_chef(matricule, year)
    chef, aud = m.student, m.auditoire
    if chef.pk == student.pk:
        raise Refus("Indiquez le matricule de votre chef de promotion, pas le vôtre.")
    if correct:  # l'étudiant a confirmé ce CP : l'écriture de l'auditoire devient la sienne
        if not same_university(student, aud):
            raise Refus(f"Ce chef de promotion est d’un autre établissement ({aud.university}). "
                        "Vérifiez le matricule ou le numéro, ou corrigez votre établissement dans « Mon auditoire ».")
        align_profile(student, aud, year)
    require_confirmed(student, year)
    if student_key(student) != aud.key:
        raise Refus("Vous ne pouvez demander à rejoindre que l’auditoire de votre promotion. "
                    f"Ce chef de promotion est en {describe_aud(aud)} ; "
                    f"votre profil indique {describe_user(student)}. "
                    "Si votre profil est faux, corrigez-le dans « Mon auditoire ».")
    prev = JoinRequest.objects.filter(auditoire=aud, student=student)
    if prev.filter(status=JoinRequest.Status.PENDING).exists():
        raise Refus("Votre demande est déjà en attente de validation.")
    if prev.filter(status=JoinRequest.Status.DECLINED).count() >= 2:
        raise Refus("Votre demande a déjà été refusée deux fois. Adressez-vous à la Coordination STEP-Up.")
    r = JoinRequest.objects.create(auditoire=aud, student=student)
    via = " (campagne de l’auditoire)" if source == "campagne" else ""
    notify_users(managers(aud), "valve", f"Demande d’accès · {aud.name}",
                 f"{student.get_full_name()} ({student.matricule}) demande à rejoindre votre auditoire{via}.", LINK, actor=student)
    notify_users([student], "valve", f"Demande envoyée à votre CP · {aud.name}",
                 f"{chef.get_full_name()}, chef de promotion {aud.name} ({aud.university}), va valider votre entrée. "
                 "Vous serez prévenu dès qu’il aura répondu.", LINK, actor=chef)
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
        if not same_university(r.student, r.auditoire):
            raise Refus(f"Cet étudiant est maintenant inscrit dans un autre établissement ({r.student.universite}).")
        align_profile(r.student, r.auditoire, year)  # le CP est la référence, même si le profil a changé depuis la demande
        Membership.objects.create(auditoire=r.auditoire, student=r.student)
        from accounts.inscriptions import confirm_cp
        confirm_cp(r.student, manager)  # seconde validation (double vérification) : faite par le CP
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
    from accounts.inscriptions import confirm_cp
    confirm_cp(student, by)  # chef désigné par la Coordination : son inscription est confirmée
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
