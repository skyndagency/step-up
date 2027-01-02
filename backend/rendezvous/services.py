"""Règles des rendez-vous (docs/rendez-vous.md) : places libres, demande, accord, jeton, entrée, rappels."""
import re
from collections import Counter
from datetime import date, datetime, timedelta

from django.db import transaction
from django.db.models import Max
from django.utils import timezone

from accounts import team
from accounts.models import Role, Statut, User
from accounts.verrou import verrouiller
from auditoires.services import managers, membership_of
from jobs.agenda import JOURS, MOIS
from messaging.services import system_message
from notifications.views import notify_users
from stages.flow import uni_of
from universites import espace
from .models import Responsable, RendezVous, nouveau_code

LIEN, LIEN_BUREAU, LIEN_CP = "#/rendez-vous", "#/rendez-vous", "#/e-valve?t=auditoire"
ST = RendezVous.Statut
OUVERTS = (ST.EN_ATTENTE, ST.VALIDE)
HEURE = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
MOIS_MAX = 12


class Refus(Exception):
    """Refus métier : message destiné à l'utilisateur."""


# ── Qui gère quoi ──
def coord(u):
    return u.role in (Role.COORDINATION, Role.SUPERADMIN)


def gere(u, university=None):
    """La Coordination STEP-Up gère tous les bureaux ; un établissement, le sien seulement."""
    if coord(u):
        return team.can(u, "coord.agenda.manage")
    if u.role != Role.UNIVERSITE or not uni_of(u) or not team.can(u, "uni.rdv.manage"):
        return False
    return university is None or espace.meme(university, uni_of(u))


def bureau(university):
    return university or "Coordination STEP-Up"


def responsables(u):
    """Responsables que ce compte peut voir : ceux de son établissement et ceux de STEP-Up ; tous pour la Coordination."""
    tous = list(Responsable.objects.all())
    if coord(u):
        return tous
    ici = espace.groupe(uni_of(u)) if u.role in (Role.ETUDIANT, Role.UNIVERSITE) and espace.entre(u) else lambda nom: False
    return [r for r in tous if not r.university or ici(r.university)]


def gestionnaires(r):
    """Comptes prévenus d'une demande : l'établissement, sinon la Coordination STEP-Up."""
    if r.university:
        l = [x for x in User.objects.filter(role=Role.UNIVERSITE, statut=Statut.ACTIF).select_related("team_of") if gere(x, r.university)]
        if l:
            return l
    return [x for x in User.objects.filter(role=Role.COORDINATION, statut=Statut.ACTIF).select_related("team_of") if gere(x)]


# ── Temps ──
def minutes(h):
    return int(h[:2]) * 60 + int(h[3:5])


def hhmm(m):
    return f"{m // 60:02d}:{m % 60:02d}"


def instant(jour, heure):
    return timezone.make_aware(datetime.combine(jour, datetime.min.time())) + timedelta(minutes=minutes(heure))


def quand(jour, heure):
    return f"{JOURS[jour.weekday()]} {'1er' if jour.day == 1 else jour.day} {MOIS[jour.month - 1]} {jour.year} à {int(heure[:2])} h {heure[3:]}"


def lire_jour(v):
    try:
        return date.fromisoformat(str(v or ""))
    except ValueError:
        raise Refus("Choisissez un jour et une heure.")


def heures(r):
    """Heures d'une journée type : un rendez-vous finit avant la fermeture et ne mord pas sur la pause."""
    l, m, fin = [], minutes(r.debut), minutes(r.fin)
    pd, pf = (minutes(r.pause_debut), minutes(r.pause_fin)) if r.pause_debut and r.pause_fin else (10 ** 6, -1)
    while m + r.duree <= fin:
        if m < pf and m + r.duree > pd:
            m = pf
            continue
        l.append(hhmm(m))
        m += r.duree
    return l


def ouvert(r, j):
    return j.isoweekday() in r.jours and j.isoformat() not in r.fermetures


def disponibilites(r, sauf=0):
    """Premier mois qui a encore une place, à partir de demain, et le mois suivant : un mois complet laisse la place au suivant
    (12 mois au plus). mois : les mois montrés ; jours : tous leurs jours ouverts, à la suite."""
    j = timezone.localdate() + timedelta(days=1)
    pris = Counter(r.rendez_vous.filter(jour__gte=j, statut__in=OUVERTS).exclude(pk=sauf).values_list("jour", "heure"))
    type_, complets, montres, tous = heures(r), [], [], []
    for _ in range(MOIS_MAX):
        mois, jours = f"{j:%Y-%m}", []
        while f"{j:%Y-%m}" == mois:
            if type_ and ouvert(r, j):
                libres = [(h, max(0, r.par_creneau - pris[(j, h)])) for h in type_]
                jours.append({"jour": j.isoformat(), "libres": sum(n for _, n in libres), "heures": [{"heure": h, "libres": n} for h, n in libres if n]})
            j += timedelta(days=1)
        if montres or any(x["libres"] for x in jours):
            if jours:
                montres.append(mois)
                tous += jours
            if len(montres) == 2 or not jours:
                break
        elif jours:
            complets.append(mois)
    premier = next((x for x in tous if x["libres"]), None)
    return {"mois": montres, "complets": complets, "jours": tous, "premier": premier and {"jour": premier["jour"], "heure": premier["heures"][0]["heure"]}}


def creneau_libre(r, jour, heure, sauf=0):
    d = disponibilites(r, sauf)
    x = next((x for x in d["jours"] if x["jour"] == jour.isoformat()), None)
    if not x or not any(h["heure"] == heure for h in x["heures"]):
        raise Refus("Cette heure vient d’être prise ou n’est plus ouverte : choisissez-en une autre.")


def pas_deux_a_la_fois(student, r, jour, heure):
    """L'étudiant ne peut pas être ici et à un entretien d'embauche au même moment."""
    from jobs.models import Appointment
    a = minutes(heure)
    for x in Appointment.objects.filter(student=student, date=jour, status="confirme"):
        if a < minutes(x.end) and a + r.duree > minutes(x.start):
            raise Refus(f"Un rendez-vous avec une entreprise occupe déjà ce moment, de {x.start} à {x.end}. Choisissez une autre heure.")


# ── État montré ──
def etat(v, now=None):
    """attente, valide, refuse, annule, et selon l'heure : expire (sans réponse à temps), venu, manque."""
    now = now or timezone.now()
    if v.statut == ST.VALIDE:
        if v.entre_le:
            return "venu"
        return "manque" if now > instant(v.jour, v.heure) + timedelta(minutes=v.responsable.tolerance) else "valide"
    return "expire" if v.statut == ST.EN_ATTENTE and now >= instant(v.jour, v.heure) else v.statut


def copie_cp(student):
    """Auditoire dont le CP reçoit une copie des demandes, ou None."""
    m = membership_of(student)
    return m.auditoire if m and m.role != "chef" and m.auditoire.chef_id else None


def _prevenir_cp(v, titre, corps):
    aud = copie_cp(v.student)
    if aud:
        notify_users([x for x in managers(aud) if x.pk != v.student_id], "agenda", titre, corps, LIEN_CP, actor=v.student)


# ── Demande, annulation, décision ──
@transaction.atomic
def demander(u, responsable_id, motif, jour, heure):
    motif = " ".join(str(motif or "").split())
    if len(motif) < 5:
        raise Refus("Écrivez le motif de votre rendez-vous.")
    if len(motif) > 500:
        raise Refus("Le motif est limité à 500 caractères.")
    # Écritures d'abord : deux demandes simultanées passent l'une après l'autre.
    verrouiller(User.objects.filter(pk=u.pk), "ville")
    verrouiller(Responsable.objects.filter(pk=responsable_id), "nom")
    r = next((x for x in responsables(u) if x.pk == responsable_id and x.recoit), None)
    if not r:
        raise Refus("Choisissez la personne à rencontrer.")
    if any(etat(v) in OUVERTS for v in u.rendez_vous.filter(statut__in=OUVERTS).select_related("responsable")):
        raise Refus("Vous avez déjà une demande en cours : annulez-la pour en faire une autre.")
    j = lire_jour(jour)
    creneau_libre(r, j, str(heure or ""))
    pas_deux_a_la_fois(u, r, j, heure)
    v = RendezVous.objects.create(student=u, responsable=r, university=r.university, motif=motif, jour=j, heure=heure)
    notify_users(gestionnaires(r), "agenda", f"Demande de rendez-vous · {r.fonction}", f"{u.get_full_name()} ({u.matricule}) · {quand(j, heure)}", LIEN_BUREAU, actor=u)
    _prevenir_cp(v, "Copie · demande de rendez-vous", f"{u.get_full_name()} ({u.matricule}) demande à voir {r.fonction}, {bureau(r.university)}, le {quand(j, heure)}.")
    return v


@transaction.atomic
def annuler(u, pk):
    verrouiller(RendezVous.objects.filter(pk=pk), "raison")
    v = RendezVous.objects.select_related("responsable", "student").filter(pk=pk, student=u).first()
    if not v or etat(v) not in OUVERTS or timezone.now() >= instant(v.jour, v.heure):
        raise Refus("Ce rendez-vous ne peut plus être annulé.")
    v.statut, v.decided_at = ST.ANNULE, timezone.now()
    v.save(update_fields=["statut", "decided_at"])
    notify_users(gestionnaires(v.responsable), "agenda", "Rendez-vous annulé par l’étudiant", f"{u.get_full_name()} · {quand(v.jour, v.heure)}", LIEN_BUREAU, actor=u)
    _prevenir_cp(v, "Copie · rendez-vous annulé", f"{u.get_full_name()} a annulé son rendez-vous du {quand(v.jour, v.heure)}.")
    return v


@transaction.atomic
def decider(agent, pk, accepter, raison="", jour=None, heure=None):
    """Accord (avec, si besoin, un autre créneau) ou refus. Un rendez-vous accordé se déplace ou s'annule de la même façon."""
    # Tout le bureau attend : la place et le numéro du jour sont donnés à une seule décision à la fois.
    verrouiller(Responsable.objects.filter(university__in=RendezVous.objects.filter(pk=pk).values("university")), "nom")
    v = RendezVous.objects.select_related("responsable", "student").filter(pk=pk).first()
    if not v or not gere(agent, v.university):
        raise Refus("Demande introuvable.")
    e, r, u = etat(v), v.responsable, v.student
    if e not in OUVERTS:
        raise Refus("Cette demande est déjà terminée (refusée, annulée ou passée).")
    deja = e == ST.VALIDE
    if not accepter:
        raison = str(raison or "").strip()[:300]
        if len(raison) < 3:
            raise Refus("Écrivez la raison : elle est envoyée à l’étudiant.")
        v.statut, v.raison, v.decided_at, v.decided_by = ST.REFUSE, raison, timezone.now(), agent
        v.save(update_fields=["statut", "raison", "decided_at", "decided_by"])
        system_message([u], f"Rendez-vous {'annulé' if deja else 'non accepté'} · {r.fonction}",
                       f"{'Votre rendez-vous' if deja else 'Votre demande de rendez-vous'} avec {r.nom} ({r.fonction}), {quand(v.jour, v.heure)}, {'est annulé' if deja else 'n’est pas accepté'}.\n"
                       f"Raison : {raison}\n{'Votre jeton n’est plus valable : ne vous déplacez pas. ' if deja else ''}Vous pouvez choisir une autre date dans « Rendez-vous ».", LIEN)
        _prevenir_cp(v, "Copie · rendez-vous non accordé", f"{u.get_full_name()} : le rendez-vous du {quand(v.jour, v.heure)} n’a pas lieu.")
        return v
    j, h = lire_jour(jour) if jour else v.jour, str(heure or v.heure)
    deplace = (j, h) != (v.jour, v.heure)
    if deja and not deplace:
        raise Refus("Ce rendez-vous est déjà accordé.")
    if deplace:
        creneau_libre(r, j, h, v.pk)
        pas_deux_a_la_fois(u, r, j, h)
    if not deja or j != v.jour:  # numéro du jour, unique pour ce bureau
        v.numero = (RendezVous.objects.filter(university=v.university, jour=j).aggregate(n=Max("numero"))["n"] or 0) + 1
    v.statut, v.jour, v.heure, v.code, v.decided_at, v.decided_by, v.rappels = ST.VALIDE, j, h, v.code or nouveau_code(), timezone.now(), agent, []
    v.save()
    system_message([u], f"Rendez-vous {'déplacé' if deja else 'accordé'} · {r.fonction}", "\n".join([
        f"Votre rendez-vous avec {r.nom} ({r.fonction}) {'a changé' if deja else 'est accordé'}{', à une autre heure' if deplace and not deja else ''}.",
        f"Date et heure : {quand(j, h)}.", f"Votre numéro : {v.numero:03d}.", f"Lieu : {r.lieu or bureau(r.university)}.",
        f"Venez à l’heure avec votre jeton (QR code), dans « Rendez-vous ». Après {r.tolerance} minutes de retard, il faut reprendre rendez-vous."]), LIEN)
    _prevenir_cp(v, "Copie · rendez-vous accordé", f"{u.get_full_name()} : {r.fonction}, {quand(j, h)}, numéro {v.numero:03d}.")
    return v


# ── Entrée ──
def examiner(v, now=None):
    """(refus, remarque) pour la personne qui se présente."""
    now, d = now or timezone.now(), instant(v.jour, v.heure)
    e, ecart = etat(v, now), int((now - d).total_seconds() // 60)
    if e == "venu":
        return "Jeton déjà utilisé.", ""
    if v.statut != ST.VALIDE:
        return "Ce rendez-vous n’est pas accordé.", ""
    if v.jour > timezone.localdate(now):
        return f"Pas aujourd’hui : le rendez-vous est le {quand(v.jour, v.heure)}.", ""
    if e == "manque":
        return f"En retard : le rendez-vous était le {quand(v.jour, v.heure)}. Il faut reprendre rendez-vous.", ""
    return "", f"Retard de {ecart} min, encore accepté." if ecart > 0 else f"En avance : rendez-vous à {v.heure}." if ecart < -30 else ""


def chercher(agent, code):
    """Jeton scanné, ou numéro du jour tapé à la porte."""
    code = str(code or "").strip()
    jeton = re.search(r"([A-Za-z0-9_-]{22})/?$", code)
    qs = RendezVous.objects.select_related("responsable", "student")
    if jeton:
        l = list(qs.filter(code=jeton.group(1)))
    elif code.isdigit():
        l = list(qs.filter(jour=timezone.localdate(), numero=int(code[:4])))
    else:
        # celui du jour, sinon le prochain : la réponse dit alors sa vraie date
        l = list(qs.filter(jour__gte=timezone.localdate(), student__matricule__iexact=code, statut=ST.VALIDE).order_by("jour", "heure")) if code else []
        l = [v for v in l if gere(agent, v.university)][:1]
    l = [v for v in l if gere(agent, v.university)]
    if len(l) > 1:  # la Coordination gère plusieurs bureaux : le numéro seul ne suffit pas
        raise Refus("Plusieurs bureaux ont ce numéro aujourd’hui : scannez le jeton ou tapez le matricule.")
    if not l:
        raise Refus("Aucun rendez-vous accordé pour ce jeton, ce numéro ou ce matricule.")
    return l[0]


@transaction.atomic
def entrer(agent, pk):
    verrouiller(RendezVous.objects.filter(pk=pk), "raison")
    v = RendezVous.objects.select_related("responsable", "student").filter(pk=pk).first()
    if not v or not gere(agent, v.university):
        raise Refus("Rendez-vous introuvable.")
    refus, _ = examiner(v)
    if refus:
        raise Refus(refus)
    v.entre_le, v.entre_par = timezone.now(), agent
    v.save(update_fields=["entre_le", "entre_par"])
    return v


# ── Rappels automatiques (commande rappels_activites, chaque heure) ──
def tick(now=None):
    """Étudiant : la veille et trois heures avant. Bureau : demandes sans réponse à moins de deux jours de la date."""
    now, n = now or timezone.now(), 0
    for v in RendezVous.objects.filter(statut__in=OUVERTS, entre_le__isnull=True, jour__gte=timezone.localdate(now), jour__lte=timezone.localdate(now) + timedelta(days=2)).select_related("responsable", "student"):
        reste, r = instant(v.jour, v.heure) - now, v.responsable
        if reste <= timedelta(0):
            continue
        if v.statut == ST.VALIDE:
            cle = "jour" if reste <= timedelta(hours=3) else "veille" if reste <= timedelta(hours=24) else ""
        else:
            cle = "bureau"
        if not cle or cle in v.rappels:
            continue
        # Réservé d'abord : deux passages simultanés n'envoient qu'un rappel.
        if not RendezVous.objects.filter(pk=v.pk, rappels=v.rappels).update(rappels=[*v.rappels, cle]):
            continue
        if cle == "bureau":
            n += notify_users(gestionnaires(r), "agenda", "Demande de rendez-vous sans réponse", f"{v.student.get_full_name()} attend votre accord pour {quand(v.jour, v.heure)}.", LIEN_BUREAU)
        else:
            n += notify_users([v.student], "agenda", f"Rappel · rendez-vous {'aujourd’hui' if v.jour == timezone.localdate(now) else 'demain'} à {v.heure}",
                              f"{r.nom} ({r.fonction}) · numéro {v.numero:03d} · {r.lieu or bureau(r.university)}. Préparez votre jeton.", LIEN)
    return n


# ── Réglages d'un responsable ──
def lire_responsable(d, r):
    """Contrôle les champs envoyés et les pose sur [r] ; un champ absent garde sa valeur."""
    def entier(k, a, b, msg):
        try:
            n = int(d.get(k, getattr(r, k)))
        except (TypeError, ValueError):
            raise Refus(msg)
        if not a <= n <= b:
            raise Refus(msg)
        setattr(r, k, n)

    for k, n in (("nom", 80), ("fonction", 80), ("lieu", 200)):
        setattr(r, k, " ".join(str(d.get(k, getattr(r, k)) or "").split())[:n])
    if len(r.nom) < 2 or len(r.fonction) < 2:
        raise Refus("Écrivez le nom et la fonction.")
    for k in ("affiche", "recoit"):
        if isinstance(d.get(k), bool):
            setattr(r, k, d[k])
    for k in ("debut", "fin", "pause_debut", "pause_fin"):
        setattr(r, k, str(d.get(k, getattr(r, k)) or ""))
    if not HEURE.match(r.debut) or not HEURE.match(r.fin) or r.fin <= r.debut:
        raise Refus("L’heure de fin doit être après l’heure de début.")
    if bool(r.pause_debut) != bool(r.pause_fin) or (r.pause_debut and not (HEURE.match(r.pause_debut) and HEURE.match(r.pause_fin) and r.pause_fin > r.pause_debut)):
        raise Refus("Pause : donnez un début et une fin, ou laissez les deux vides.")
    entier("rang", 1, 3, "Rang inconnu.")
    entier("duree", 5, 480, "Durée d’un rendez-vous : entre 5 minutes et 8 heures.")
    entier("par_creneau", 1, 100, "Personnes en même temps : entre 1 et 100.")
    entier("tolerance", 0, 240, "Retard accepté : entre 0 et 240 minutes.")
    if isinstance(d.get("jours"), list):
        r.jours = sorted({x for x in d["jours"] if isinstance(x, int) and 1 <= x <= 7})
    if isinstance(d.get("fermetures"), list):
        try:
            r.fermetures = sorted({date.fromisoformat(str(x)).isoformat() for x in d["fermetures"]})[-400:]
        except ValueError:
            raise Refus("Jour fermé invalide.")
    if r.recoit and (not r.jours or not heures(r)):
        raise Refus("Aucun rendez-vous possible avec ces réglages : choisissez au moins un jour et des heures assez longues.")
    return r


def hors_horaires(r):
    """Rendez-vous déjà pris qui ne tombent plus dans les heures ouvertes : gardés, et signalés à qui change les réglages."""
    t = heures(r)
    return sum(1 for v in r.rendez_vous.filter(statut__in=OUVERTS, jour__gte=timezone.localdate()) if etat(v) in OUVERTS and (not r.recoit or not ouvert(r, v.jour) or v.heure not in t))
