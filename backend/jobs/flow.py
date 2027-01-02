"""Offres et candidatures partagées entre tous les comptes (phase 3a) — au format de l'interface (store.js).

Parcours : l'entreprise publie une offre → l'étudiant postule (lettre) → la Coordination vérifie
(liste de contrôle, note interne, motif) et transmet, demande un complément ou refuse → l'entreprise
examine, convoque à un entretien, retient ou non. Chaque étape est tracée (historique) et prévient
les personnes concernées par un message automatique et une notification.
"""
from datetime import date

from django.db import transaction
from django.db.models import Max, Q
from django.utils import timezone

from accounts import team
from accounts.models import Role, Statut, User
from accounts.verrou import chacun_son_tour, verrouiller
from messaging.services import system_message
from notifications.views import notify_users
from .models import Application, Offer

CONTRATS = dict(Offer.Contrat.choices)
COORD = dict(Application.Coord.choices)
ENT = dict(Application.Ent.choices)
CHECKS = ("profil", "cv", "lettre", "eligibilite")


class Refus(Exception):
    pass


def name(u):
    return (u.organisation if u.role in (Role.ENTREPRISE, Role.UNIVERSITE) and u.organisation else u.get_full_name()) or u.email


def who(u):
    if u.team_of_id:
        return f"{u.get_full_name() or u.email} ({name(u.team_of)})"
    return name(u)


def coordination():
    return list(User.objects.filter(role=Role.COORDINATION, statut=Statut.ACTIF, team_of__isnull=True))


def push(a, u, action, detail=""):
    a.history = list(a.history or []) + [{"at": timezone.now().isoformat(), "actor": who(u), "role": u.role, "action": action, "detail": detail[:600]}]


def is_coord(u):
    return u.role in (Role.COORDINATION, Role.SUPERADMIN)


# ── Vues au format de l'interface ──

def person(u, full=True):
    d = {"srv": u.id, "email": u.email, "name": name(u), "prenom": u.first_name, "nom": u.last_name, "role": u.role}
    if full:
        d.update({"tel": u.telephone, "univ": u.universite, "suId": u.su_id, "statut": u.statut, "matricule": u.matricule or ""})
    return d


def offer_view(o, stats=None):
    d = {"id": f"so-{o.id}", "srv": o.id, "ref": o.ref or f"EMP-{o.id:04d}", "_entreprise": person(o.entreprise, full=False),
         "titre": o.titre, "contrat": o.contrat, "desc": o.description, "profil": o.profil, "niveau_min": o.niveau_min,
         "filieres": list(o.filieres or []), "pays": o.pays, "ville": o.ville, "limite": o.date_limite.isoformat() if o.date_limite else "",
         "salaire": o.salaire, "statut": o.statut, "created_at": o.created_at, "updated_at": o.updated_at,
         "published_at": o.published_at, "closed_at": o.closed_at}
    if stats is not None:
        d["_stats"] = stats
    return d


def app_view(a, viewer):
    coord = {"status": a.coord_status, "checklist": a.coord_checklist or {}, "motif": a.coord_motif,
             "message_entreprise": a.coord_message, "reviewed_at": a.reviewed_at, "reviewed_by": a.reviewed_by,
             "note": a.coord_note if is_coord(viewer) else ""}
    ent = {"status": a.ent_status or None, "interview": a.ent_interview, "updated_at": a.ent_updated_at,
           "note": a.ent_note if viewer.role == Role.ENTREPRISE else ""}
    return {"id": f"sa-{a.id}", "srv": a.id, "ref": a.ref or f"CAN-{a.id:04d}", "offer_id": f"so-{a.offer_id}",
            "_student": person(a.student), "_entreprise": person(a.offer.entreprise, full=False), "letter": a.letter,
            "submitted_at": a.created_at, "withdrawn": a.withdrawn, "stage_code_text": a.stage_code,
            "coord": coord, "ent": {**ent, "appointment_id": appointment_of(a)}, "history": a.history or [], "cv": cv_for(a.student)}


def appointment_of(a):
    r = a.appointments.filter(status="confirme").order_by("-created_at").first()
    return f"sr-{r.id}" if r else None


def cv_for(student):
    from cv.services import for_application  # CV joint : lu en direct, visible de qui voit la candidature
    return for_application(student)


def visible_apps(u):
    qs = Application.objects.select_related("offer", "offer__entreprise", "student")
    if u.role == Role.ETUDIANT:
        return qs.filter(student=u)
    if is_coord(u):
        return qs if team.can(u, "coord.cand.view") else qs.none()
    if u.role == Role.ENTREPRISE:
        if not team.can(u, "ent.cand.view"):
            return qs.none()
        return qs.filter(offer__entreprise=team.org_of(u), coord_status=Application.Coord.VALIDEE)
    return qs.none()


def snapshot(u):
    """Tout ce que l'interface de ce compte peut afficher : offres publiées, les siennes, candidatures visibles."""
    today = timezone.localdate()
    offers = Offer.objects.select_related("entreprise").filter(statut=Offer.Statut.PUBLIEE).exclude(date_limite__lt=today)
    ids = set(offers.values_list("id", flat=True))
    own = Offer.objects.none()
    if u.role == Role.ENTREPRISE:
        own = Offer.objects.select_related("entreprise").filter(entreprise=team.org_of(u))
    apps = list(visible_apps(u))
    extra = {a.offer_id for a in apps} - ids
    out, seen = [], set()
    for o in list(own) + list(offers) + list(Offer.objects.select_related("entreprise").filter(id__in=extra)):
        if o.id in seen:
            continue
        seen.add(o.id)
        stats = None
        if u.role == Role.ENTREPRISE and o.entreprise_id == team.org_of(u).id:
            L = o.applications.filter(withdrawn=False)
            stats = {"total": L.count(), "transmises": L.filter(coord_status="validee").count(), "retenues": L.filter(ent_status="retenue").count()}
        out.append(offer_view(o, stats))
    from . import agenda as AG
    apps = list(apps)
    return {"offers": out, "applications": [app_view(a, u) for a in apps],
            "appointments": [AG.view(r) for r in AG.visible(u)], "busy": AG.busy_for(u, apps)}


# ── Offres (entreprise) ──

def issues(o):
    I = []
    if not o.titre.strip():
        I.append("titre du poste")
    if o.contrat not in CONTRATS:
        I.append("type de contrat")
    if len(o.description.strip()) < 50:
        I.append("description (50 caractères minimum)")
    if not o.niveau_min:
        I.append("niveau d’étude minimum")
    if not o.filieres:
        I.append("au moins une filière ciblée")
    if len(o.pays or "") != 2:
        I.append("pays")
    if not o.ville.strip():
        I.append("ville")
    if not o.date_limite:
        I.append("date limite")
    elif o.date_limite < timezone.localdate():
        I.append("date limite future")
    return I


def next_ref(model, prefix, width=4):
    chacun_son_tour("numero", model._meta.label)
    n = 0
    for r in model.objects.exclude(ref="").values_list("ref", flat=True):
        try:
            n = max(n, int(r.rsplit("-", 1)[1]))
        except (ValueError, IndexError):
            pass
    return f"{prefix}{n + 1:0{width}d}"


def announce_offer(o, by):
    students = User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF)
    notify_users(list(students), "offre", f"Nouvelle offre · {o.titre}",
                 f"{name(o.entreprise)} · {CONTRATS.get(o.contrat, o.contrat)}{' · ' + o.ville if o.ville else ''}", "#/emplois", actor=by)


@transaction.atomic
def save_offer(u, data, publish=False):
    org = team.org_of(u)
    srv = data.get("srv") or (str(data.get("id") or "").removeprefix("so-") if str(data.get("id") or "").startswith("so-") else None)
    o = Offer.objects.select_for_update().filter(pk=srv, entreprise=org).first() if srv else None
    if srv and not o:
        raise Refus("Offre introuvable.")
    if o and o.statut == Offer.Statut.CLOTUREE:
        raise Refus("Une offre clôturée ne peut plus être modifiée. Dupliquez-la.")
    titre = str(data.get("titre") or "").strip()
    if not titre:
        raise Refus("Indiquez au moins le titre du poste.")
    team.check(u, "ent.offres.edit")
    if publish or (o and o.statut == Offer.Statut.PUBLIEE):
        if publish:
            team.check(u, "ent.offres.publish")
    o = o or Offer(entreprise=org, statut=Offer.Statut.BROUILLON)
    o.titre = titre[:160]
    o.contrat = str(data.get("contrat") or "") if str(data.get("contrat") or "") in CONTRATS else (o.contrat or "")
    o.description = str(data.get("desc") or "").strip()[:8000]
    o.profil = str(data.get("profil") or "").strip()[:4000]
    o.niveau_min = str(data.get("niveau_min") or "").strip()[:20]
    o.filieres = [str(f).strip()[:120] for f in (data.get("filieres") or []) if str(f).strip()][:20]
    o.pays = str(data.get("pays") or "").strip().upper()[:2]
    o.ville = str(data.get("ville") or "").strip()[:80]
    o.salaire = str(data.get("salaire") or "").strip()[:120]
    lim = str(data.get("limite") or "").strip()
    try:
        o.date_limite = date.fromisoformat(lim) if lim else None
    except ValueError:
        raise Refus("Date limite invalide.")
    if publish or o.statut == Offer.Statut.PUBLIEE:
        I = issues(o)
        if I:
            raise Refus("Pour publier, complétez : " + ", ".join(I) + ".")
    if not o.contrat:
        o.contrat = Offer.Contrat.CDI if publish else (o.contrat or Offer.Contrat.CDI)
    if not o.ref:
        o.ref = next_ref(Offer, "EMP-2027-")
    first = publish and o.statut != Offer.Statut.PUBLIEE
    if first:
        o.statut, o.published_at = Offer.Statut.PUBLIEE, timezone.now()
    o.save()
    if first:
        announce_offer(o, u)
    return o


def set_offer_status(u, srv, statut):
    o = Offer.objects.filter(pk=srv, entreprise=team.org_of(u)).first()
    if not o:
        raise Refus("Offre introuvable.")
    team.check(u, "ent.offres.publish")
    if statut == "publiee":
        I = issues(o)
        if I:
            raise Refus("Pour publier, complétez : " + ", ".join(I) + ".")
        o.published_at = timezone.now()
        announce_offer(o, u)
    elif statut == "cloturee":
        o.closed_at = timezone.now()
    elif statut == "brouillon":
        if o.applications.exists():
            raise Refus("Cette offre a déjà reçu des candidatures : clôturez-la plutôt.")
    else:
        raise Refus("Statut inconnu.")
    o.statut = statut
    o.save()
    return o


def delete_offer(u, srv):
    o = Offer.objects.filter(pk=srv, entreprise=team.org_of(u)).first()
    team.check(u, "ent.offres.delete")
    if not o or o.statut != Offer.Statut.BROUILLON or o.applications.exists():
        raise Refus("Seul un brouillon sans candidature peut être supprimé.")
    o.delete()


# ── Candidatures ──

def get_app(u, srv):
    a = visible_apps(u).filter(pk=srv).first()
    if not a:
        raise Refus("Candidature introuvable.")
    return a


@transaction.atomic
def apply(u, data):
    if u.role != Role.ETUDIANT:
        raise Refus("Seuls les comptes étudiants peuvent postuler.")
    chacun_son_tour("candidature")  # double envoi, code de stage utilisé deux fois
    team.check(u, "etu.offres.apply")
    srv = str(data.get("offer") or "").removeprefix("so-")
    today = timezone.localdate()
    o = Offer.objects.select_related("entreprise").filter(pk=srv if srv.isdigit() else 0, statut=Offer.Statut.PUBLIEE).exclude(date_limite__lt=today).first()
    if not o:
        raise Refus("Cette offre n’est plus disponible (clôturée ou date limite dépassée).")
    if Application.objects.filter(offer=o, student=u, withdrawn=False).exists():
        raise Refus("Vous avez déjà postulé à cette offre.")
    if o.contrat != Offer.Contrat.STAGE_ACA:
        # Droits : stages professionnels et emplois réservés aux candidats de la Cohorte (dossier déposé) ;
        # sans candidature, seul le stage académique reste ouvert.
        from cohorte.models import Dossier
        if not Dossier.objects.filter(user=u).exclude(status="brouillon").exists():
            raise Refus("Déposez d’abord votre candidature à la Cohorte (menu Cohorte 1) : elle ouvre l’accès aux stages professionnels et aux emplois. "
                        "Sans elle, seuls les stages académiques sont ouverts.")
    letter = str(data.get("letter") or "").strip()
    if len(letter) < 100:
        raise Refus("Votre lettre doit contenir au moins 100 caractères.")
    code = str(data.get("code") or "").strip().upper()[:40]
    sc = None
    if o.contrat == Offer.Contrat.STAGE_ACA:
        from stages import flow as SF
        sc, msg = SF.verify(u, code, o.entreprise)
        if not sc:
            raise Refus(msg)
    old = Application.objects.filter(offer=o, student=u, withdrawn=True).first()
    a = old or Application(offer=o, student=u)
    a.letter, a.stage_code, a.withdrawn = letter, code, False
    a.coord_status, a.coord_motif, a.coord_checklist, a.coord_note, a.coord_message = "a_examiner", "", {}, "", ""
    a.ent_status, a.ent_note, a.ent_interview, a.reviewed_at, a.reviewed_by = "", "", None, None, ""
    a.ref = a.ref or next_ref(Application, "CAN-027-")
    push(a, u, "Candidature envoyée", f"Code de stage {code}" if code else "")
    a.stage_code_ref = sc
    if sc:  # le code vaut lettre officielle de stage : étape Coordination validée automatiquement
        from stages import flow as SF
        a.coord_status, a.coord_checklist = "validee", {k: True for k in CHECKS}
        a.reviewed_at, a.reviewed_by = timezone.now(), f"Code {sc.code} ({sc.sigle or sc.university})"
        a.coord_message = f"Stage académique autorisé par {sc.university} : le code {sc.code} vaut lettre officielle de stage. Étape Coordination validée automatiquement."
        a.ent_status, a.ent_updated_at = "nouvelle", timezone.now()
        a.save()
        SF.use_code(sc, a)
        push(a, u, "Étape Coordination validée par code de stage académique", f"{sc.code} · utilisation {sc.current_uses}/{sc.max_uses}")
        a.save()
        system_message([o.entreprise], f"Candidature de stage académique · {o.titre}",
                       f"{name(u)} postule à « {o.titre} » avec le code d’autorisation {sc.code} délivré par {sc.university}.\nCe code vaut lettre officielle de stage académique.\n\nÀ traiter dans votre espace > Candidatures reçues.", "#/candidatures")
        system_message([u], f"Candidature envoyée · {o.titre}",
                       f"Bonjour {u.first_name},\n\nVotre code {sc.code} a été accepté : votre candidature est transmise directement à {name(o.entreprise)}.\nUtilisations du code : {sc.current_uses} sur {sc.max_uses}.\n\nL’équipe STEP-Up", "#/emplois")
        return a
    a.save()
    system_message(coordination(), f"Nouvelle candidature à examiner · {o.titre}",
                   f"{name(u)} a postulé à l’offre {o.ref} ({o.titre}).\nRéférence : {a.ref}."
                   + "\n\nÀ examiner dans l’espace Coordination > Candidatures.",
                   "#/coord/candidatures")
    return a


@transaction.atomic
def resubmit(u, srv, letter):
    verrouiller(Application.objects.filter(pk=srv, student=u), "coord_status")
    a = Application.objects.select_related("offer").filter(pk=srv, student=u).first()
    if not a or a.coord_status != "complement" or a.withdrawn:
        raise Refus("Cette candidature ne peut pas être modifiée.")
    letter = str(letter or "").strip()
    if len(letter) < 100:
        raise Refus("Votre lettre doit contenir au moins 100 caractères.")
    a.letter, a.coord_status, a.coord_motif = letter, "a_examiner", ""
    push(a, u, "Complément envoyé")
    a.save()
    system_message(coordination(), f"Complément reçu · {a.ref}", f"{name(u)} a complété sa candidature {a.ref} ({a.offer.titre}).", "#/coord/candidatures")
    return a


@transaction.atomic
def withdraw(u, srv):
    verrouiller(Application.objects.filter(pk=srv, student=u), "coord_status")
    a = Application.objects.filter(pk=srv, student=u).first()
    if not a or a.withdrawn or a.ent_status in ("retenue", "non_retenue") or a.coord_status == "refusee":
        raise Refus("Cette candidature ne peut plus être retirée.")
    a.withdrawn = True
    push(a, u, "Candidature retirée par l’étudiant")
    a.save()
    return a


@transaction.atomic
def review(u, srv, decision, checklist=None, note=None, motif="", message=""):
    """checklist et note absentes (None) : celles déjà enregistrées sont gardées."""
    if not is_coord(u):
        raise Refus("Action réservée à la Coordination.")
    verrouiller(Application.objects.filter(pk=srv), "coord_status")
    team.check(u, {"validee": "coord.cand.validate", "complement": "coord.cand.complement", "refusee": "coord.cand.refuse"}.get(decision, "coord.cand.validate"))
    a = Application.objects.select_for_update(of=("self",)).select_related("offer", "offer__entreprise", "student").filter(pk=srv).first()
    if not a:
        raise Refus("Candidature introuvable.")
    if a.withdrawn:
        raise Refus("L’étudiant a retiré cette candidature.")
    if a.coord_status == "validee":
        raise Refus("Déjà transmise à l’entreprise.")
    if a.coord_status != "a_examiner":  # une décision est définitive ; après un complément, c'est à l'étudiant de renvoyer
        raise Refus("Cette candidature a déjà été traitée.")
    if decision not in ("validee", "complement", "refusee"):
        raise Refus("Décision inconnue.")
    motif, message = str(motif or "").strip()[:500], str(message or "").strip()[:1000]
    if decision != "validee" and not motif:
        raise Refus("Indiquez un motif pour l’étudiant.")
    o, s, e = a.offer, a.student, a.offer.entreprise
    a.coord_status, a.coord_motif, a.coord_message = decision, motif, message
    if checklist is not None:
        a.coord_checklist = {k: bool(checklist.get(k)) for k in CHECKS}
    if note is not None:
        a.coord_note = str(note)[:4000]
    a.reviewed_at, a.reviewed_by = timezone.now(), who(u)
    if decision == "validee":
        a.ent_status, a.ent_updated_at = "nouvelle", timezone.now()
        push(a, u, "Validée et transmise", message)
        system_message([s], f"Candidature transmise · {o.titre}",
                       f"Bonjour {s.first_name},\n\nLa Coordination STEP-Up a validé votre candidature {a.ref} et l’a transmise à {name(e)}.\nVous serez informé(e) de la suite directement dans votre espace.\n\nL’équipe STEP-Up", "#/emplois")
        system_message([e], f"Nouvelle candidature vérifiée · {o.titre}",
                       f"Bonjour,\n\nLa Coordination STEP-Up vous transmet la candidature de {name(s)} pour l’offre {o.ref} ({o.titre})."
                       + (f"\n\nMot de la Coordination : {message}" if message else "") + "\n\nÀ traiter dans votre espace > Candidatures.", "#/candidatures")
    else:
        push(a, u, "Complément demandé" if decision == "complement" else "Refusée par la Coordination", motif)
        intro = (f"Avant de transmettre votre candidature {a.ref}, la Coordination vous demande un complément :" if decision == "complement"
                 else f"Votre candidature {a.ref} n’a pas été transmise à l’entreprise :")
        outro = "Complétez-la depuis votre espace > Offres et candidatures." if decision == "complement" else "N’hésitez pas à postuler à d’autres offres."
        system_message([s], f"Complément demandé · {o.titre}" if decision == "complement" else f"Candidature non transmise · {o.titre}",
                       f"Bonjour {s.first_name},\n\n{intro}\n{motif}\n\n{outro}\n\nL’équipe STEP-Up", "#/emplois")
    a.save()
    return a


def coord_note(u, srv, note, checklist=None):
    if not is_coord(u):
        raise Refus("Action réservée à la Coordination.")
    team.check(u, "coord.cand.note")
    a = Application.objects.filter(pk=srv).first()
    if not a:
        raise Refus("Candidature introuvable.")
    a.coord_note, champs = str(note or "")[:4000], ["coord_note", "updated_at"]
    if checklist is not None:
        a.coord_checklist = {k: bool(checklist.get(k)) for k in CHECKS}
        champs.append("coord_checklist")
    a.save(update_fields=champs)
    return a


ENT_LABEL = {"examen": "Passée en examen", "entretien": "Entretien planifié", "retenue": "Retenu par l’entreprise · convocation envoyée",
             "non_retenue": "Candidature non retenue", "nouvelle": "Remise en « Nouvelle »"}


@transaction.atomic
def ent_update(u, srv, status=None, note=None, interview=None, message="", appointment=None):
    if u.role != Role.ENTREPRISE:
        raise Refus("Action réservée aux entreprises.")
    verrouiller(Application.objects.filter(pk=srv), "coord_status")
    a = Application.objects.select_for_update(of=("self",)).select_related("offer", "offer__entreprise", "student").filter(
        pk=srv, offer__entreprise=team.org_of(u), coord_status="validee").first()
    if not a:
        raise Refus("Candidature introuvable.")
    if a.withdrawn:
        raise Refus("Le candidat a retiré sa candidature.")
    if note is not None:
        team.check(u, "ent.cand.note")
        a.ent_note = str(note)[:4000]
    o, s = a.offer, a.student
    if status and (status != a.ent_status or interview):
        if status not in ENT:
            raise Refus("Statut inconnu.")
        team.check(u, {"entretien": "ent.cand.interview", "retenue": "ent.cand.hire"}.get(status, "ent.cand.triage"))
        rdv = interview if isinstance(interview, dict) else None
        if status in ("entretien", "retenue") and isinstance(appointment, dict):  # agenda partagé (phase 3d)
            from . import agenda as AG
            try:
                r = AG.book(u, a, "convocation" if status == "retenue" else "entretien", appointment)
            except AG.Refus as e:
                raise Refus(str(e))
            rdv = AG.interview(r)
            system_message([o.entreprise], f"Confirmation · rendez-vous {a.ref}",
                           f"Rendez-vous enregistré dans votre agenda STEP-Up avec {name(s)} (« {o.titre} »).\n\n{rdv['recap']}", "#/agenda")
        if status in ("entretien", "retenue") and not (rdv and str(rdv.get("recap") or "").strip()):
            raise Refus("Précisez le rendez-vous (date, heure, lieu).")
        prev = a.ent_status
        a.ent_status, a.ent_updated_at = status, timezone.now()
        if rdv:
            a.ent_interview = {k: str(rdv.get(k) or "")[:1500] for k in ("kind", "summary", "recap", "date", "start", "end", "mode", "place")}
        label = ENT_LABEL[status]
        if status == "entretien" and prev == "entretien":
            label = "Entretien reprogrammé"
        if status == "retenue" and prev == "retenue":
            label = "Convocation modifiée"
        push(a, u, label, (rdv or {}).get("summary", "") or str(message or ""))
        recap = str((rdv or {}).get("recap") or "")
        say = {"entretien": f"{name(o.entreprise)} vous invite à un entretien pour le poste « {o.titre} ».\n\n{recap}",
               "retenue": f"Bonne nouvelle : {name(o.entreprise)} a retenu votre candidature pour le poste « {o.titre} ».\nVous êtes convoqué(e) :\n\n{recap}\n\nLa Coordination STEP-Up vous accompagnera pour la convention.",
               "non_retenue": f"{name(o.entreprise)} n’a pas retenu votre candidature pour le poste « {o.titre} »."
                              + (f"\n\nMessage de l’entreprise : {message}" if message else "") + "\n\nContinuez : d’autres offres vous attendent sur STEP-Up."}.get(status)
        if say:
            subj = {"retenue": "Convocation", "entretien": "Entretien"}.get(status, "Votre candidature")
            system_message([s], f"{subj} · {o.titre}", f"Bonjour {s.first_name},\n\n{say}\n\nL’équipe STEP-Up", "#/emplois")
        if status == "retenue" and prev != "retenue":
            from stages import flow as SF
            day = None
            try:
                day = date.fromisoformat(str((rdv or {}).get("date") or ""))
            except ValueError:
                pass
            a.save()
            SF.on_hired(a, day)
        if status == "retenue":
            system_message(coordination(), f"Candidat retenu · {a.ref}", f"{name(o.entreprise)} a retenu {name(s)} pour « {o.titre} ».\n\n{recap}\n\nPréparer la convention tripartite.", "#/coord/candidatures")
    a.save()
    return a


@transaction.atomic
def cancel_appointment(u, srv, motif):
    from . import agenda as AG
    from .models import Appointment
    r = Appointment.objects.select_related("application__offer", "student", "entreprise").filter(pk=srv).first()
    ok = r and ((u.role == Role.ENTREPRISE and r.entreprise_id == team.org_of(u).pk and team.can(u, "ent.agenda.manage"))
                or (is_coord(u) and team.can(u, "coord.agenda.manage")))
    if not ok:
        raise Refus("Rendez-vous introuvable.")
    if r.status != "confirme":
        raise Refus("Ce rendez-vous n’est plus actif.")
    motif = str(motif or "").strip()
    if not motif:
        raise Refus("Indiquez le motif de l’annulation.")
    r.status, r.cancel_motif = "annule", motif[:500]
    r.save()
    a = r.application
    push(a, u, "Rendez-vous annulé", motif)
    a.save()
    system_message([r.student], "Rendez-vous annulé", f"Bonjour {r.student.first_name},\n\nLe rendez-vous du {AG.when(r)} est annulé.\nMotif : {motif}\n\nL’équipe STEP-Up", "#/agenda")
    return r


def counts(u):
    if is_coord(u):
        return Application.objects.filter(withdrawn=False, coord_status="a_examiner").count()
    if u.role == Role.ENTREPRISE:
        return visible_apps(u).filter(withdrawn=False, ent_status="nouvelle").count()
    if u.role == Role.ETUDIANT:
        return Application.objects.filter(student=u, withdrawn=False, coord_status="complement").count()
    return 0


__all__ = ["Refus", "Q"]
