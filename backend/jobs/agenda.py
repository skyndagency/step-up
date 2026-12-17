"""Agenda partagé (phase 3d) : rendez-vous entreprise / candidat, miroir de store.js Agenda.
Créneaux de 07:00 à 20:00, 15 minutes au moins, dans le futur, sans chevauchement ni pour l'entreprise
ni pour le candidat ; lieu précis (adresse et contact) ou lien de visioconférence ; note de convocation."""
import re
from datetime import date, datetime

from django.utils import timezone

from accounts import team
from .models import Appointment

JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


class Refus(Exception):
    pass


def to_min(t):
    m = re.match(r"^(\d{2}):(\d{2})$", str(t or ""))
    return int(m.group(1)) * 60 + int(m.group(2)) if m else None


def busy(day, entreprise, student, ignore_app=None, ignore_kind=None):
    qs = Appointment.objects.filter(status="confirme", date=day).filter(entreprise=entreprise) | Appointment.objects.filter(status="confirme", date=day, student=student)
    return [a for a in qs.distinct() if not (a.application_id == ignore_app and a.kind == ignore_kind)]


def check(p, entreprise, student, app, kind):
    if not isinstance(p, dict):
        raise Refus("Choisissez un créneau dans le calendrier.")
    try:
        day = date.fromisoformat(str(p.get("date") or ""))
    except ValueError:
        raise Refus("Choisissez une date.")
    s, e = to_min(p.get("start")), to_min(p.get("end"))
    if s is None or e is None:
        raise Refus("Indiquez l’heure de début et de fin.")
    if e <= s:
        raise Refus("L’heure de fin doit être après l’heure de début.")
    if e - s < 15:
        raise Refus("Durée minimale : 15 minutes.")
    if s < 7 * 60 or e > 20 * 60:
        raise Refus("Créneau hors des heures d’ouverture (07:00 – 20:00).")
    when = timezone.make_aware(datetime.combine(day, datetime.min.time())).replace(hour=s // 60, minute=s % 60)
    if when <= timezone.now():
        raise Refus("Le rendez-vous doit être dans le futur.")
    for b in busy(day, entreprise, student, app.pk, kind):
        if s < to_min(b.end) and e > to_min(b.start):
            who = "votre agenda" if b.entreprise_id == entreprise.pk else "le candidat"
            raise Refus(f"Créneau indisponible : {who} a déjà « {'Convocation' if b.kind == 'convocation' else 'Entretien'} » de {b.start} à {b.end}.")
    if p.get("mode") == "visio":
        if not re.match(r"^https?://\S+\.\S+", str(p.get("lien") or "")):
            raise Refus("Indiquez un lien de visioconférence valide (https://…).")
    else:
        if len(str(p.get("adresse") or "").strip()) < 8:
            raise Refus("Indiquez l’adresse précise du lieu de rendez-vous.")
        if not str(p.get("contact") or "").strip():
            raise Refus("Indiquez la personne à contacter sur place.")
    if len(str(p.get("note") or "").strip()) < 20:
        raise Refus("La note de convocation est obligatoire (20 caractères minimum).")
    return day


def book(u, app, kind, p):
    o = app.offer
    day = check(p, o.entreprise, app.student, app, kind)
    Appointment.objects.filter(application=app, kind=kind, status="confirme").update(status="remplace")
    visio = p.get("mode") == "visio"
    lieu = {"lien": str(p["lien"]).strip()[:500]} if visio else {
        "adresse": str(p.get("adresse")).strip()[:300], "salle": str(p.get("salle") or "").strip()[:120],
        "contact": str(p.get("contact")).strip()[:120], "contact_tel": str(p.get("contact_tel") or "").strip()[:32]}
    return Appointment.objects.create(application=app, kind=kind, entreprise=o.entreprise, student=app.student, date=day, start=p["start"], end=p["end"],
                                      mode="visio" if visio else "site", lieu=lieu, note=str(p.get("note")).strip()[:2000], created_by=u)


def when(r):
    d = r.date
    return f"{JOURS[d.weekday()]} {d.day} {MOIS[d.month - 1]} {d.year}, {r.start} – {r.end}"


def summary(r):
    return f"{when(r)} · {'Visioconférence' if r.mode == 'visio' else r.lieu.get('adresse', '')}"


def recap(r):
    L = [f"📅 {when(r)}"]
    if r.mode == "visio":
        L.append(f"💻 Visioconférence : {r.lieu.get('lien', '')}")
    else:
        L.append(f"📍 {r.lieu.get('adresse', '')}{' · ' + r.lieu['salle'] if r.lieu.get('salle') else ''}")
        L.append(f"👤 Contact sur place : {r.lieu.get('contact', '')}{' (' + r.lieu['contact_tel'] + ')' if r.lieu.get('contact_tel') else ''}")
    L.append(f"\nNote de convocation :\n{r.note}")
    return "\n".join(L)


def interview(r):
    """Résumé du rendez-vous gardé sur la candidature (même format qu'avant la phase 3d)."""
    return {"kind": r.kind, "summary": summary(r), "recap": recap(r), "date": r.date.isoformat(), "start": r.start, "end": r.end, "mode": r.mode,
            "place": r.lieu.get("lien", "") if r.mode == "visio" else " · ".join(x for x in (r.lieu.get("adresse"), r.lieu.get("salle")) if x)}


def view(r):
    from .flow import name
    a = r.application
    return {"id": f"sr-{r.id}", "srv": r.id, "kind": r.kind, "application_id": f"sa-{a.id}", "offer_id": f"so-{a.offer_id}",
            "entreprise_id": f"srv-u{r.entreprise_id}", "student_id": f"srv-u{r.student_id}", "date": r.date.isoformat(), "start": r.start, "end": r.end,
            "mode": r.mode, "lieu": r.lieu, "note": r.note, "status": r.status, "cancel_motif": r.cancel_motif, "created_at": r.created_at,
            "student": name(r.student), "student_email": r.student.email, "entreprise": name(r.entreprise), "offer": a.offer.titre, "ref": a.ref}


def visible(u):
    from .flow import is_coord
    qs = Appointment.objects.exclude(status="remplace").select_related("application__offer", "student", "entreprise")
    if is_coord(u):
        return qs if team.can(u, team.Any("coord.agenda.view", "coord.agenda.manage")) else qs.none()
    if u.role == "entreprise":
        return qs.filter(entreprise=team.org_of(u)) if team.can(u, team.Any("ent.agenda.view", "ent.agenda.manage", "ent.cand.interview", "ent.cand.hire")) else qs.none()
    if u.role == "etudiant":
        return qs.filter(student=u)
    return qs.none()


def busy_for(u, apps):
    """Entreprise : créneaux occupés (les siens et ceux de ses candidats, sans détail) pour le calendrier de planification."""
    if u.role != "entreprise":
        return []
    ent = team.org_of(u)
    students = {a.student_id for a in apps}
    today = timezone.localdate()
    qs = Appointment.objects.filter(status="confirme", date__gte=today).filter(entreprise=ent) | Appointment.objects.filter(status="confirme", date__gte=today, student_id__in=students)
    return [{"date": r.date.isoformat(), "start": r.start, "end": r.end, "kind": r.kind, "application_id": f"sa-{r.application_id}",
             "entreprise_id": f"srv-u{r.entreprise_id}", "student_id": f"srv-u{r.student_id}"} for r in qs.distinct()]
