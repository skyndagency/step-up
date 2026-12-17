"""Règles de la Cohorte 1 (mêmes règles que store.js) : formulaire, dépôt, grille, étapes, décisions."""
import re
import unicodedata

from django.db import transaction
from django.utils import timezone

from accounts import team
from accounts.models import Role, Statut, User
from messaging.services import system_message
from .models import Dossier, Piece

SEUIL, SEUIL_ETRANGER = 65, 80
CRITERIA = [("c1", "Parcours académique & rigueur", 20), ("c2", "Motivation, clarté du projet & engagement", 25), ("c3", "Compétences pratiques, numériques & langues", 20),
            ("c4", "Expérience, initiative & vie associative", 20), ("c5", "Posture professionnelle (entretien / pitch)", 15)]
ELIM = ["statut", "integrite", "disponibilite"]
MOBILITE = ["excellence", "langues", "interculturel", "passeport", "conformite", "financement", "accueil"]
STATUS = {"brouillon": "Brouillon", "deposee": "Dossier déposé", "preselection": "Présélection documentaire", "entretien": "Entretien & test pratique",
          "deliberation": "Délibération", "admis": "Admis en Cohorte 1", "attente": "Liste d’attente", "non_retenu": "Non retenu", "elimine": "Éliminé (critères de base)"}
FINAL = ("admis", "attente", "non_retenu", "elimine")
PIECES = {"identite", "statut_acad", "releve", "passeport", "cv"}


class Refus(Exception):
    def __init__(self, msg, issues=None):
        super().__init__(msg)
        self.issues = issues


def fold(s):
    return re.sub(r"\s+", " ", unicodedata.normalize("NFD", str(s or "")).encode("ascii", "ignore").decode().lower()).strip()


def name(u):
    return u.get_full_name() or u.email


def who(u):
    return f"{u.get_full_name() or u.email} ({team.org_of(u).get_full_name() or team.org_of(u).email})" if u.team_of_id else name(u)


def is_coord(u):
    return u.role in (Role.COORDINATION, Role.SUPERADMIN)


def coordination():
    return list(User.objects.filter(role=Role.COORDINATION, statut=Statut.ACTIF, team_of__isnull=True))


def blank_form(u):
    return {"A": {"nom": (u.last_name or "").upper(), "postnom": "", "prenom": u.first_name, "sexe": "", "naissance_date": "", "naissance_pays": "CD", "naissance_ville": "",
                  "nationalites": ["CD"], "adresse": {"commune": "", "quartier": "", "avenue": "", "numero": ""}, "pays": u.pays or "CD", "ville": u.ville or "Kinshasa",
                  "tel": u.telephone, "email": u.email, "liens": ""},
            "B": {"statut": "", "university_id": None, "faculte": "", "filiere": u.filiere, "niveau": u.niveau, "promotion": "", "annee_acad": "2026-2027", "resultat": "",
                  "dispo_heures": "", "dispo_jours": []},
            "C": {"volet1": "", "volet2": ""}, "D": {"bureautique": "", "digital": "", "francais": "", "anglais": "", "autres_langues": [], "experiences": ""},
            "E": {"zones": [], "passeport": "", "passeport_num": "", "passeport_exp": "", "cofinancement": "", "justification": ""},
            "F": {"motivation": "", "honneur": False, "fait_a": "Kinshasa", "signature": ""}}


# Parcours académique (section B) : mêmes règles que store.js (parcours).
PROM_RANK = {"g0": 0, "l1": 1, "l2": 2, "l3": 3, "m1": 4, "m2": 5, "doc": 8, "dip": 99}
PROM_FINAL = ("l2", "l3", "m2", "doc")
LEVEL_RANK = {"bac": 0, "pro": 1, "bac2": 2, "bac3": 3, "bac4": 4, "bac5": 5, "ing": 5, "doc": 8}


def parcours_issues(B):
    st, prom, lv = B.get("statut"), B.get("promotion") or "", B.get("niveau") or ""
    I = []
    if st == "jeune_diplome":
        if lv and LEVEL_RANK.get(lv, -1) < 1:
            I.append("B · niveau d’étude : indiquez le diplôme obtenu")
        return I
    if not prom:
        I.append("B · promotion / année d’études")
        return I
    if prom == "dip" or prom not in PROM_RANK:
        I.append("B · promotion incompatible avec votre statut")
    elif st == "finaliste" and prom not in PROM_FINAL:
        I.append("B · promotion : choisissez une promotion de fin de cycle")
    elif lv and LEVEL_RANK.get(lv, -1) > PROM_RANK[prom]:
        I.append("B · niveau d’étude supérieur à la promotion")
    return I


def normalize_parcours(B):
    """Jeune diplômé : ni promotion ni année académique en cours."""
    if B.get("statut") == "jeune_diplome":
        B["promotion"], B["annee_acad"] = "dip", ""


def wants_abroad(f):
    return f.get("C", {}).get("volet1") == "2C" or f.get("C", {}).get("volet2") == "2C"


def form_issues(f, pieces):
    g = lambda s, k: (f.get(s) or {}).get(k)  # noqa: E731
    I = []
    A, B, D, E, F = (f.get(k) or {} for k in "ABDEF")
    adr = A.get("adresse") or {}
    if not A.get("nom") or not A.get("prenom"): I.append("A · nom et prénom")  # noqa: E701
    if not A.get("sexe"): I.append("A · sexe")  # noqa: E701
    if not A.get("naissance_date") or not A.get("naissance_ville"): I.append("A · date et lieu de naissance")  # noqa: E701
    if not A.get("nationalites"): I.append("A · nationalité")  # noqa: E701
    if not adr.get("commune") or not adr.get("avenue"): I.append("A · adresse (commune, avenue)")  # noqa: E701
    if not A.get("tel"): I.append("A · téléphone")  # noqa: E701
    if not re.match(r"^[^@\s]+@[^@\s]+\.[^@\s]+$", str(A.get("email") or "")): I.append("A · e-mail")  # noqa: E701
    for k, l in (("statut", "statut actuel"), ("university_id", "université / institut"), ("filiere", "filière"), ("niveau", "niveau d’étude"),
                 ("resultat", "résultat de la dernière année"), ("dispo_heures", "disponibilité hebdomadaire")):
        if not B.get(k):
            I.append("B · " + l)
    if B.get("statut"):
        I.extend(parcours_issues(B))
    if not g("C", "volet1"): I.append("C · volet principal")  # noqa: E701
    if g("C", "volet2") and g("C", "volet2") == g("C", "volet1"): I.append("C · le volet secondaire doit être différent")  # noqa: E701
    if not all(D.get(k) for k in ("bureautique", "digital", "francais", "anglais")): I.append("D · niveaux (outils et langues)")  # noqa: E701
    if wants_abroad(f):
        if not E.get("zones"): I.append("E · pays ou zones souhaités")  # noqa: E701
        if not E.get("passeport"): I.append("E · passeport")  # noqa: E701
        if E.get("passeport") == "oui" and (not E.get("passeport_num") or not E.get("passeport_exp")): I.append("E · numéro et expiration du passeport")  # noqa: E701
        if not E.get("cofinancement"): I.append("E · cofinancement")  # noqa: E701
        if len(str(E.get("justification") or "").strip()) < 200: I.append("E · justification (200 caractères minimum)")  # noqa: E701
    if len(str(F.get("motivation") or "").strip()) < 300: I.append("F · motivation (300 caractères minimum)")  # noqa: E701
    if not F.get("honneur"): I.append("F · déclaration sur l’honneur")  # noqa: E701
    sig = fold(F.get("signature"))
    if sig not in (fold(f"{A.get('prenom', '')} {A.get('postnom', '')} {A.get('nom', '')}"), fold(f"{A.get('prenom', '')} {A.get('nom', '')}")) or not sig:
        I.append("F · signature (votre nom complet)")
    for k, l in (("identite", "pièce d’identité"), ("statut_acad", "justificatif académique"), ("cv", "CV")):
        if not (pieces or {}).get(k):
            I.append("Pièce · " + l)
    return I


def score(d):
    ev = list((d.evals or {}).values())
    full = [e for e in ev if all(e.get("scores", {}).get(c) not in ("", None) for c, _, _ in CRITERIA)]
    per = {}
    for c, _, _ in CRITERIA:
        vals = [float(e["scores"][c]) for e in ev if e.get("scores", {}).get(c) not in ("", None)]
        per[c] = round(sum(vals) / len(vals) * 10) / 10 if vals else None
    if full:
        total = round(sum(sum(float(e["scores"][c]) for c, _, _ in CRITERIA) for e in full) / len(full) * 10) / 10
    else:
        total = round(sum(v or 0 for v in per.values()) * 10) / 10
    return {"total": total, "complete": len(full), "jurors": len(ev), "per": per}


def view(d, me):
    u, sc = d.user, score(d)
    out = {"id": f"sd-{d.id}", "srv": d.id, "ref": d.ref, "user_id": f"srv-u{u.id}", "status": d.status, "form": d.form, "pieces": d.pieces, "elim": d.elim,
           "mobilite": d.mobilite, "decision": d.decision, "history": d.history, "created_at": d.created_at, "updated_at": d.updated_at, "submitted_at": d.submitted_at,
           "university_name": d.university_name, "student": {"id": f"srv-u{u.id}", "name": name(u), "prenom": u.first_name, "nom": u.last_name, "email": u.email,
                                                             "suId": u.matricule or "", "matricule": u.matricule or "", "matricule_label": matricule_label(u), "statut": u.statut},
           "score": sc, "abroad": wants_abroad(d.form),
           "eligible_abroad": wants_abroad(d.form) and sc["total"] >= SEUIL_ETRANGER and all((d.mobilite or {}).get(k) for k in MOBILITE)}
    if is_coord(me):
        out["evals"] = {f"srv-u{k}": v for k, v in (d.evals or {}).items()}
        from cv.services import for_application
        out["cv"] = for_application(u)
    else:
        out["evals"] = {}  # le candidat ne voit ni les notes ni les commentaires du jury
        out["score"] = {"total": None, "complete": 0, "jurors": 0, "per": {}}
    return out


def mine(u):
    d = Dossier.objects.filter(user=u).first()
    if not d:
        d = Dossier.objects.create(user=u, form=blank_form(u))
    return d


def save_draft(u, form, pieces):
    d = mine(u)
    if d.status != "brouillon":
        raise Refus("Le dossier déposé ne peut plus être modifié.")
    if not isinstance(form, dict) or not all(isinstance(form.get(k), dict) for k in "ABCDEF"):
        raise Refus("Formulaire invalide.")
    import json
    if len(json.dumps(form)) > 60_000:
        raise Refus("Formulaire trop volumineux.")
    clean = {}
    own = {p.pk: p for p in d.files.all()}
    for k, v in (pieces or {}).items():
        if k not in PIECES or not isinstance(v, dict):
            continue
        if v.get("online") and k == "cv":
            clean[k] = {"name": "CV STEP-Up en ligne", "online": True, "size": 0}
        elif isinstance(v.get("srv"), int) and v["srv"] in own:
            p = own[v["srv"]]
            clean[k] = {"name": p.name, "size": p.size, "type": p.mime, "srv": p.pk}
    for pk, p in own.items():  # pièces retirées ou remplacées
        if pk not in {x.get("srv") for x in clean.values()}:
            p.delete()
    normalize_parcours(form["B"])
    d.form, d.pieces = form, clean
    d.save()
    return d


def put_piece(u, kind, f):
    d = mine(u)
    if d.status != "brouillon":
        raise Refus("Le dossier déposé ne peut plus être modifié.")
    if kind not in PIECES:
        raise Refus("Pièce inconnue.")
    if not f or not f.size:
        raise Refus("Le fichier est vide.")
    if f.size > 5 * 1024 * 1024:
        raise Refus(f"{f.name} dépasse 5 Mo.")
    head = f.read(8)
    f.seek(0)
    mime = "application/pdf" if head.startswith(b"%PDF-") else "image/jpeg" if head.startswith(b"\xff\xd8\xff") else "image/png" if head.startswith(b"\x89PNG") else None
    if not mime or (kind == "cv" and mime != "application/pdf"):
        raise Refus(f"Format non accepté : {f.name} (PDF{', JPG ou PNG' if kind != 'cv' else ''}).")
    p = Piece(dossier=d, kind=kind, name=re.sub(r'[\\/:*?"<>|]+', "_", f.name)[:160], mime=mime, size=f.size)
    p.file.save("piece", f, save=True)
    return p


def push(d, u, action, detail=""):
    d.history = list(d.history or []) + [{"at": timezone.now().isoformat(), "actor": who(u) if u else "Système", "role": u.role if u else "systeme", "action": action, "detail": detail}]


@transaction.atomic
def submit(u, university_name=""):
    d = Dossier.objects.select_for_update().get(pk=mine(u).pk)
    if d.status != "brouillon":
        raise Refus("Dossier déjà déposé.")
    issues = form_issues(d.form, d.pieces)
    if issues:
        raise Refus("Dossier incomplet", issues)
    n = 0
    for r in Dossier.objects.exclude(ref="").values_list("ref", flat=True):
        try:
            n = max(n, int(r.split("-")[2]))
        except (IndexError, ValueError):
            pass
    d.ref, d.status, d.submitted_at = f"C1-027-{n + 1:04d}", "deposee", timezone.now()
    d.university_name = str(university_name or "").strip()[:200]
    push(d, u, "Dossier déposé")
    d.save()
    B, A = d.form["B"], d.form["A"]
    u.filiere, u.niveau = str(B.get("filiere") or u.filiere)[:120], str(B.get("niveau") or u.niveau)[:20]
    u.pays, u.ville = str(A.get("pays") or u.pays)[:2], str(A.get("ville") or u.ville)[:120]
    if d.university_name:
        u.universite = d.university_name
    u.save()
    from .models import MemberCard
    MemberCard.objects.get_or_create(user=u, defaults={"cohort": COHORT_CODE})  # carte de membre générée au dépôt
    system_message(coordination(), f"Nouveau dossier Cohorte 1 · {d.ref}", f"{name(u)} a déposé son dossier de candidature (volet principal {d.form['C'].get('volet1')}).\nÀ traiter dans Coordination > Cohorte 1.", "#/coord/cohorte")
    system_message([u], f"Dossier déposé · {d.ref}", f"Bonjour {u.first_name},\n\nVotre dossier de candidature à la Cohorte 1 a bien été déposé (référence {d.ref}).\n"
                   "Étapes : présélection documentaire, entretien individuel et test pratique, délibération.\n\n"
                   "Votre carte de membre STEP-Up est générée : réglez-la depuis votre tableau de bord pour la débloquer.\n\nL’équipe STEP-Up", "#/cohorte")
    return d


def get_for_coord(u, srv):
    d = Dossier.objects.select_related("user").filter(pk=srv).exclude(status="brouillon").first()
    if not d or not is_coord(u):
        raise Refus("Dossier introuvable.")
    return d


def save_eval(u, d, scores, comment=""):
    team.check(u, "coord.coh.eval")
    if d.status in FINAL:
        raise Refus("Dossier déjà délibéré.")
    clean = {}
    for c, label, mx in CRITERIA:
        v = (scores or {}).get(c)
        if v in ("", None):
            clean[c] = ""
            continue
        try:
            n = float(v)
        except (TypeError, ValueError):
            raise Refus(f"{label} : note entre 0 et {mx}.")
        if not 0 <= n <= mx:
            raise Refus(f"{label} : note entre 0 et {mx}.")
        clean[c] = n
    d.evals = {**(d.evals or {}), str(u.pk): {"scores": clean, "comment": str(comment or "")[:2000], "juror": name(u), "at": timezone.now().isoformat()}}
    d.save(update_fields=["evals", "updated_at"])
    return score(d)


def set_checks(u, d, kind, values):
    team.check(u, "coord.coh.eval")
    if kind not in ("elim", "mobilite") or d.status in FINAL:
        raise Refus("Contrôle impossible.")
    keys = ELIM if kind == "elim" else MOBILITE
    cur = dict(getattr(d, kind) or {})
    cur.update({k: bool(v) for k, v in (values or {}).items() if k in keys})
    setattr(d, kind, cur)
    d.save(update_fields=[kind, "updated_at"])


def next_su_id():
    n = 0
    for s in User.objects.exclude(su_id="").values_list("su_id", flat=True):
        try:
            n = max(n, int(s.split("-")[3]))
        except (IndexError, ValueError):
            pass
    return f"SU-C1-027-{n + 1:04d}"


@transaction.atomic
def advance(u, d, to, motif=""):
    team.check(u, "coord.coh.decide" if to in FINAL else "coord.coh.advance")
    d = Dossier.objects.select_for_update().select_related("user").get(pk=d.pk)
    s, sc, motif = d.user, score(d), str(motif or "").strip()
    all_elim = all((d.elim or {}).get(k) for k in ELIM)
    rules = {
        "preselection": lambda: d.status == "deposee" or "Étape impossible.",
        "entretien": lambda: ((all_elim or "Les trois critères éliminatoires doivent être validés.") if d.status == "preselection" else "Étape impossible."),
        "elimine": lambda: ((bool(motif) or "Indiquez le motif d’élimination.") if d.status in ("deposee", "preselection") else "Étape impossible."),
        "deliberation": lambda: ((bool(sc["complete"]) or "Au moins une grille complète (5 critères) est nécessaire.") if d.status == "entretien" else "Étape impossible."),
        "admis": lambda: ((sc["total"] >= SEUIL or f"Score {sc['total']}/100 inférieur au seuil de {SEUIL}.") if d.status == "deliberation" else "Étape impossible."),
        "attente": lambda: ((sc["total"] >= SEUIL or f"Score inférieur au seuil de {SEUIL} : choisissez « Non retenu ».") if d.status == "deliberation" else "Étape impossible."),
        "non_retenu": lambda: ((bool(motif) or "Indiquez le motif communiqué au candidat.") if d.status == "deliberation" else "Étape impossible."),
    }
    ok = rules[to]() if to in rules else "Étape inconnue."
    if ok is not True:
        raise Refus(ok)
    d.status = to
    if to in FINAL:
        d.decision = {"at": timezone.now().isoformat(), "by": who(u), "motif": motif, "score": sc["total"]}
    label = {"preselection": "Présélection documentaire ouverte", "entretien": "Présélection validée · convoqué(e) à l’entretien", "elimine": "Éliminé (critères de base)",
             "deliberation": "Passage en délibération", "admis": "Admis en Cohorte 1", "attente": "Placé(e) sur liste d’attente", "non_retenu": "Non retenu"}[to]
    push(d, u, label, f"Score {sc['total']}/100" if to in ("admis", "attente") else motif)
    d.save()
    # Le matricule est l'identifiant unique et à vie : il n'y a plus d'identifiant séparé à l'admission.
    msgs = {
        "entretien": f"Votre dossier {d.ref} a passé la présélection documentaire. Vous serez convoqué(e) à un entretien individuel et à un test pratique"
                     f"{' (avec un entretien complémentaire pour la mobilité internationale)' if wants_abroad(d.form) else ''}.",
        "elimine": f"Votre dossier {d.ref} ne remplit pas les critères de base du programme :\n{motif}",
        "admis": f"Félicitations ! Vous êtes admis(e) en Cohorte 1 du STEP-Up Program (score {sc['total']}/100).\nVotre matricule : {matricule_label(s)}.\n"
                 "La liste officielle sera publiée avant le lancement d’avril 2027 au Centre Wallonie-Bruxelles.",
        "attente": f"Votre dossier {d.ref} atteint le seuil d’admission ({sc['total']}/100) et figure sur la liste d’attente, sous réserve des quotas disponibles.",
        "non_retenu": f"Votre dossier {d.ref} n’a pas été retenu pour la Cohorte 1.\n{motif}",
    }
    if to in msgs:
        system_message([s], f"Cohorte 1 · {STATUS[to]}", f"Bonjour {s.first_name},\n\n{msgs[to]}\n\nL’équipe STEP-Up", "#/cohorte")
    return d, matricule_label(s)


COHORT_CODE = "C1"  # cohorte en cours (Cohorte 2 : « C2 »)


def mention(u):
    """Mention de Cohorte accolée au matricule : « C1 » après le dépôt, « C1-A » une fois admis."""
    if not u or u.role != Role.ETUDIANT:
        return ""
    d = Dossier.objects.filter(user=u).exclude(status="brouillon").only("status").first()
    if not d:
        return ""
    return f"{COHORT_CODE}-A" if d.status == "admis" else COHORT_CODE


def matricule_label(u):
    if not u or not u.matricule:
        return ""
    m = mention(u)
    return f"{u.matricule} · {m}" if m else u.matricule


# ── Carte de membre ──
CARD_TITLE = "Carte de membre STEP-Up"
CARD_PRICE = 5000  # CDF, modifiable par la Coordination (Activités > Carte de membre STEP-Up)


def card_activity():
    """Activité de paiement de la carte (créée une fois, jamais diffusée ni annoncée)."""
    from decimal import Decimal
    from paiements.models import Activity
    a = Activity.objects.filter(kind="carte").exclude(state="cancelled").order_by("id").first()
    if not a:
        a = Activity.objects.create(title=CARD_TITLE, kind="carte", price=Decimal(CARD_PRICE), currency="CDF", diffusion={}, reminder_hours=0,
                                    description="Carte de membre numérique : matricule, QR code d’entrée aux activités, valable à vie.")
    return a


def card_paid(u):
    from paiements.models import Ticket
    return Ticket.objects.filter(activity__kind="carte", user=u, valid=True).exists()


def card_view(u):
    """Carte de l'étudiant, ou ce qui manque pour l'obtenir."""
    if not u.matricule:
        return {"card": None, "step": "matricule", "message": "Votre matricule n’est pas encore attribué : la Coordination valide votre inscription."}
    from .models import MemberCard
    c = MemberCard.objects.filter(user=u).first()
    if not c:
        return {"card": None, "step": "cohorte", "message": "Remplissez et déposez votre candidature à la Cohorte : votre carte est générée aussitôt."}
    a, paid = card_activity(), card_paid(u)
    from cv.services import for_application
    cv = for_application(u)
    return {"step": "payee" if paid else "paiement", "card": {
        "name": u.get_full_name(), "nom": u.last_name, "postnom": u.postnom, "prenom": u.first_name, "university": u.universite,
        "matricule": u.matricule, "matricule_label": matricule_label(u), "mention": mention(u), "cohort": c.cohort,
        "issued_at": c.issued_at, "paid": paid, "cp_validated": bool(u.cp_validated_at),
        "photo": (cv or {}).get("passport_photo_url") if (cv or {}).get("show_passport_photo", True) else None,
        "crop": (cv or {}).get("passport_crop_data"),
        "pay_code": a.code, "price": str(int(a.price)) if a.price == int(a.price) else str(a.price), "currency": a.currency}}


def counts(u):
    return Dossier.objects.filter(status__in=("deposee", "preselection")).count() if is_coord(u) else 0


def can_view(u):
    return is_coord(u) and team.can(u, team.Any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide"))
