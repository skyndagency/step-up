"""Règles métier des valves d'auditoire (voir models.py et docs/auditoires.md)."""
from datetime import timedelta

from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts.models import Role, Statut, User, UserSession
from notifications.views import notify_users
from accounts.verrou import chacun_son_tour, verrouiller
from universites import espace
from .models import PROMOTIONS, STAFF_MAX, STAFF_ROLES, VACATIONS, AcademicYear, Auditoire, ChefCandidature, Communique, JoinRequest, Membership, StaffMessage, fold, promotion_key

LINK = "#/e-valve?t=auditoire"
STAFF = (Role.COORDINATION, Role.SUPERADMIN)


class Refus(Exception):
    """Refus métier : message destiné à l'utilisateur."""
    conflit = False  # vrai : à confirmer (remplacement d'un chef)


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
    return not student.universite or espace.meme(student.universite, aud.university)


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
        if k in attrs and fold(attrs[k]) != fold(getattr(u, k)) and not (k == "universite" and espace.meme(attrs[k], u.universite)):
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
    chacun_son_tour("auditoire", student.pk)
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
    verrouiller(JoinRequest.objects.filter(pk=req_id), "motif")  # deux décisions simultanées : la seconde est refusée
    r = JoinRequest.objects.select_related("student", "auditoire").filter(pk=req_id, auditoire=m.auditoire, status=JoinRequest.Status.PENDING).first()
    if not r:
        raise Refus("Demande introuvable ou déjà traitée.")
    motif = str(motif or "").strip()[:300]
    if not accept and not motif:
        raise Refus("Indiquez un motif de refus pour l’étudiant.")
    if accept:
        chacun_son_tour("auditoire", r.student_id)  # deux CP ne prennent pas le même étudiant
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
    verrouiller(Auditoire.objects.filter(pk=aud.pk), "groupe")
    chacun_son_tour("auditoire", student.pk)
    old = Membership.objects.filter(auditoire=aud, role="chef").exclude(student=student)
    for m in old:
        m.role = "membre"; m.save(update_fields=["role"])
    other = membership_of(student, aud.year)
    if other and other.auditoire_id != aud.pk:
        raise Refus("Cet étudiant fait déjà partie d’un autre auditoire cette année.")
    m, _ = Membership.objects.get_or_create(auditoire=aud, student=student)
    m.role, m.staff_role = "chef", ""; m.save(update_fields=["role", "staff_role"])
    from accounts.inscriptions import confirm_cp
    confirm_cp(student, by)  # chef désigné par la Coordination : son inscription est confirmée
    aud.chef = student; aud.save(update_fields=["chef"])
    # Les demandes en attente sont reprises par le nouveau chef.
    notify_users([student], "valve", f"Vous êtes chef de promotion · {aud.name}",
                 "Validez les demandes de vos camarades et publiez les communiqués de votre promotion.", LINK, actor=by)
    return m


def auditoire_de(st, year):
    """Auditoire de la promotion de l'étudiant, créé s'il n'existe pas encore."""
    return Auditoire.objects.get_or_create(year=year, key=student_key(st), defaults={
        "university": st.universite, "filiere": st.filiere, "promotion": st.promotion, "groupe": st.groupe, "vacation": st.vacation})[0]


@transaction.atomic
def traiter_candidature(pk, by, approve, note="", replace=False, concerne=None):
    """Valide ou refuse une candidature de chef. concerne(student) : limite aux étudiants de sa propre université."""
    verrouiller(ChefCandidature.objects.filter(pk=pk), "note")  # deux décisions simultanées : la seconde est refusée
    year = AcademicYear.current()
    c = ChefCandidature.objects.filter(pk=pk, year=year, status="pending").select_related("student", "year").first()
    if not c or (concerne and not concerne(c.student)):
        raise Refus("Candidature introuvable ou déjà traitée.")
    note, st = str(note or "").strip()[:300], c.student
    if approve:
        if student_key(st) != c.key:
            raise Refus("La promotion de cet étudiant a changé depuis sa candidature.")
        aud = auditoire_de(st, year)
        if aud.chef and not replace:
            e = Refus(f"Cette promotion a déjà un chef : {aud.chef.get_full_name()}. Confirmez le remplacement.")
            e.conflit = True
            raise e
        set_chef(aud, st, by)
        c.status = "approved"
    else:
        if not note:
            raise Refus("Indiquez le motif du refus.")
        c.status = "rejected"
        notify_users([st], "valve", "Candidature de chef de promotion refusée", f"Motif : {note}", LINK, actor=by)
    c.note, c.decided_by, c.decided_at = note, by, timezone.now()
    c.save()
    return c


# ── Staff du CP ──
def staff_of(aud):
    """Adjoint et responsables : dix personnes au plus, sans compter le CP."""
    return aud.memberships.filter(Q(role="adjoint") | ~Q(staff_role="")).exclude(role="chef")


def in_staff(m):
    return bool(m) and (m.role in ("chef", "adjoint") or bool(m.staff_role))


def _membre(chef, pk):
    """Membre visé par le CP, relu une fois l'auditoire verrouillé : deux désignations simultanées ne dépassent pas la limite."""
    m = membership_of(chef)
    if not m or m.role != "chef":
        raise Refus("Réservé au chef de promotion.")
    verrouiller(Auditoire.objects.filter(pk=m.auditoire_id), "groupe")
    m = membership_of(chef)
    if not m or m.role != "chef":
        raise Refus("Réservé au chef de promotion.")
    target = m.auditoire.memberships.filter(student_id=pk).exclude(role="chef").select_related("student").first()
    if not target:
        raise Refus("Membre introuvable.")
    return m.auditoire, target


def _place(aud, target):
    if not in_staff(target) and staff_of(aud).count() >= STAFF_MAX:
        raise Refus(f"Votre staff compte déjà {STAFF_MAX} personnes, le maximum. Retirez d’abord quelqu’un.")


@transaction.atomic
def toggle_adjoint(chef, pk):
    """Nomme ou retire l'adjoint : un seul par auditoire."""
    aud, t = _membre(chef, pk)
    if t.role == "adjoint":
        t.role = "membre"; t.save(update_fields=["role"])
        notify_users([t.student], "valve", f"Vous n’êtes plus chef adjoint · {aud.name}", "Votre chef de promotion a mis fin à ce rôle.", LINK, actor=chef)
        return aud, t
    autre = aud.memberships.filter(role="adjoint").select_related("student").first()
    if autre:
        raise Refus(f"{autre.student.get_full_name()} est déjà votre adjoint. Retirez-lui d’abord ce rôle.")
    _place(aud, t)
    if not t.staff_role:
        t.staff_lu = None  # il découvre les orientations déjà données
    t.role, t.staff_role = "adjoint", ""
    t.save(update_fields=["role", "staff_role", "staff_lu"])
    notify_users([t.student], "valve", f"Vous êtes chef adjoint · {aud.name}",
                 "Vous pouvez valider les demandes, publier des communiqués et écrire au groupe du staff.", LINK, actor=chef)
    return aud, t


@transaction.atomic
def set_staff(chef, pk, role):
    """Donne une fonction dans le staff, en change, ou la retire (rôle vide)."""
    role = str(role or "")
    if role and role not in STAFF_ROLES:
        raise Refus("Choisissez une fonction du staff.")
    aud, t = _membre(chef, pk)
    if t.role == "adjoint":
        raise Refus("Votre adjoint fait déjà partie du staff. Retirez-lui d’abord ce rôle pour lui donner une autre fonction.")
    if t.staff_role == role:
        return aud, t
    if role:
        _place(aud, t)
        if not t.staff_role:
            t.staff_lu = None
    t.staff_role = role
    t.save(update_fields=["staff_role", "staff_lu"])
    if role:
        notify_users([t.student], "valve", f"Vous êtes dans le staff du CP · {aud.name}",
                     f"Votre fonction : {STAFF_ROLES[role][0]}. Le groupe du staff vous est ouvert dans « Mon auditoire ».", LINK, actor=chef)
    else:
        notify_users([t.student], "valve", f"Vous ne faites plus partie du staff · {aud.name}", "Votre chef de promotion a mis fin à votre fonction.", LINK, actor=chef)
    return aud, t


def staff_messages(m):
    """Messages du groupe visibles par ce membre : ceux des personnes qu'il a bloquées restent cachés."""
    from moderation.services import bloques_par
    return m.auditoire.staff_messages.exclude(author_id__in=bloques_par(m.student))


def staff_unread(m):
    if not in_staff(m):
        return 0
    qs = staff_messages(m).exclude(author_id=m.student_id)
    return (qs.filter(created_at__gt=m.staff_lu) if m.staff_lu else qs).count()


@transaction.atomic
def post_staff(m, text, orientation, cle=""):
    from moderation.services import ont_bloque
    text, cle = str(text or "").strip(), str(cle or "")[:40]
    if not text:
        raise Refus("Écrivez votre message.")
    if len(text) > 1000:
        raise Refus("Le message est limité à 1 000 caractères.")
    if orientation and m.role not in ("chef", "adjoint"):
        raise Refus("Seul le chef de promotion (ou son adjoint) donne une orientation.")
    verrouiller(Auditoire.objects.filter(pk=m.auditoire_id), "groupe")
    if cle:
        deja = StaffMessage.objects.filter(author=m.student, cle=cle).first()
        if deja:
            return deja
    # Une orientation prévient tout le monde ; un message ordinaire, seulement ceux qui avaient tout lu et n'ont pas le groupe sous les yeux.
    ouvert = timezone.now() - timedelta(seconds=45)
    membres = [x for x in m.auditoire.memberships.select_related("student", "auditoire") if in_staff(x) and x.student_id != m.student_id]
    bloque = ont_bloque(m.student)
    prevenir = [x.student for x in membres if x.student_id not in bloque and x.student.statut == Statut.ACTIF and (orientation or not (x.staff_lu and x.staff_lu > ouvert) and not staff_unread(x))]
    msg = StaffMessage.objects.create(auditoire=m.auditoire, author=m.student, text=text, orientation=bool(orientation), cle=cle)
    notify_users(prevenir, "valve", f"{'Orientation du CP' if orientation else 'Groupe du staff'} · {m.auditoire.name}",
                 f"{m.student.get_full_name()} : {text[:200]}", LINK, actor=m.student)
    return msg


EN_LIGNE = timedelta(minutes=5)


def presence(ids):
    """{compte: dernière activité} et l'ensemble des comptes en ligne : une session ouverte, active depuis moins de 5 minutes."""
    vus, ligne, limite = {}, set(), timezone.now() - EN_LIGNE
    for uid, vu, fin in UserSession.objects.filter(user_id__in=ids).order_by("last_seen").values_list("user_id", "last_seen", "ended_at"):
        vus[uid] = vu
        if fin is None and vu >= limite:
            ligne.add(uid)
    return vus, ligne


def portrait(m):
    """Adresse du portrait ; elle change avec la photo, pour ne pas garder l'ancienne en mémoire."""
    return f"/auditoires/members/{m.student_id}/photo/?v={m.photo.name[-12:-4]}" if m.photo else ""


def contact(m, moi=None):
    """Le CP ou son adjoint, tel que les membres le voient."""
    if not m:
        return None
    u, tel = m.student, m.student.telephone if m.tel_visible or m.student_id == moi else ""
    return {"id": u.pk, "name": u.get_full_name(), "matricule": u.matricule, "phone": tel, "photo": portrait(m), "me": u.pk == moi, "online": u.pk in presence([u.pk])[1]}


def duree(v):
    """Durée d'affichage en minutes : rien, ou de 15 minutes à un an."""
    if v in (None, "", 0, "0"):
        return None
    try:
        n = int(v)
    except (TypeError, ValueError):
        raise Refus("Durée d’affichage invalide.")
    if not 15 <= n <= 366 * 24 * 60:
        raise Refus("La durée d’affichage va de 15 minutes à un an.")
    return timezone.now() + timedelta(minutes=n)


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
