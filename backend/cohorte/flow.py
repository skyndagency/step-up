"""Règles des cohortes (mêmes règles que store.js) : formulaire, dépôt, grille, étapes, décisions.
Plusieurs cohortes (Cohorte 1, Cohorte 2…) se succèdent ; une seule accepte les dépôts à la fois (models.Cohort)."""
import json
import re
import unicodedata

from django.db import transaction
from django.utils import timezone

from accounts import team
from accounts.models import Role, Statut, User
from accounts.verrou import verrouiller
from messaging.services import system_message
from universites import espace
from .models import Cohort, Dossier, Piece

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
            "B": {"statut": "", "university_id": None, "faculte": "", "filiere": u.filiere, "niveau": u.niveau, "promotion": u.promotion if u.promotion in PROM_RANK and u.promotion != "dip" else "", "annee_acad": "2026-2027", "resultat": "",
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


def aligner_brouillon(u, cp=None):
    """Le CP est la référence : le brouillon de l'étudiant prend la filière, la promotion et le niveau de son auditoire, et la faculté
    écrite par le CP dans son propre dossier. Un dossier déjà déposé ne change pas."""
    d = Dossier.objects.select_for_update().filter(user=u, status="brouillon").order_by("-pk").first() if u.pk else None
    B = d and isinstance(d.form, dict) and d.form.get("B")
    if not isinstance(B, dict):
        return
    B["filiere"] = u.filiere
    if B.get("statut") != "jeune_diplome":
        B["promotion"], B["niveau"] = u.promotion, u.niveau
        if B.get("statut") == "finaliste" and u.promotion not in PROM_FINAL:
            B["statut"] = "en_cours"
    sien = Dossier.objects.filter(user=cp).order_by("-pk").first() if cp and cp.pk != u.pk else None
    fac = str(((sien.form or {}).get("B") or {}).get("faculte") or "").strip() if sien else ""
    if fac:
        B["faculte"] = fac[:200]
    d.save()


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
           "score": sc, "abroad": wants_abroad(d.form), "cohort": cohort_view(d.cohort) if d.cohort_id else None,
           "eligible_abroad": wants_abroad(d.form) and sc["total"] >= seuils(d)[1] and all((d.mobilite or {}).get(k) for k in MOBILITE)}
    if is_coord(me):
        out["evals"] = {f"srv-u{k}": v for k, v in (d.evals or {}).items()}
        from cv.services import for_application
        out["cv"] = for_application(u)
    else:
        out["evals"] = {}  # le candidat ne voit ni les notes ni les commentaires du jury
        out["score"] = {"total": None, "complete": 0, "jurors": 0, "per": {}}
    return out


def seuils(d):
    c = d.cohort
    return (c.seuil, c.seuil_etranger) if c else (SEUIL, SEUIL_ETRANGER)


def cohort_view(c):
    return {"id": c.pk, "number": c.number, "code": c.code, "name": c.name, "year": c.year, "state": c.state, "state_label": Cohort.STATES[c.state],
            "apply_open": c.apply_open, "apply_close": c.apply_close, "selection_end": c.selection_end, "launch": c.launch,
            "journey_end": c.journey_end, "closing": c.closing, "seuil": c.seuil, "seuil_etranger": c.seuil_etranger, "places": c.places}


def open_cohort():
    """La cohorte qui accepte les dépôts (au plus une)."""
    return Cohort.objects.filter(state="candidatures").order_by("-number").first()


def latest_dossier(u):
    return Dossier.objects.filter(user=u).select_related("cohort").order_by("-cohort__number", "-pk").first()


def mine(u):
    """Dossier de l'étudiant pour la cohorte ouverte. Un admis garde son dossier ; un non-admis repostule avec son
    ancien formulaire recopié (pièces à rejoindre). Sans cohorte ouverte : son dernier dossier, ou None."""
    c, last = open_cohort(), latest_dossier(u)
    if not c:
        return last
    d = Dossier.objects.filter(user=u, cohort=c).first()
    if d:
        return d
    if last and last.status == "admis":
        return last  # déjà admis dans une cohorte : il ne repostule pas
    if last and last.status == "brouillon":  # brouillon d'une cohorte précédente jamais déposé : il passe à la cohorte ouverte
        last.cohort = c
        last.save(update_fields=["cohort"])
        return last
    form = json.loads(json.dumps(last.form)) if last and last.form else blank_form(u)
    if last:
        form.setdefault("F", {})["honneur"] = False  # nouvelle déclaration sur l'honneur pour la nouvelle cohorte
    d = Dossier.objects.create(user=u, cohort=c, form=form, history=[{"at": timezone.now().isoformat(), "actor": "Système", "role": "systeme",
                                                                    "action": f"Dossier ouvert pour la {c.name}",
                                                                    "detail": f"Formulaire repris de la {last.cohort.name}" if last and last.cohort_id else ""}])
    d.refresh_from_db(fields=["form", "history"])  # PostgreSQL range les clés à sa façon : même réponse dès la première lecture
    return d


def editable(u):
    """Brouillon modifiable de la cohorte ouverte, sinon refus explicite."""
    c = open_cohort()
    if not c:
        raise Refus("Les candidatures sont fermées pour le moment : la Coordination annoncera l’ouverture de la prochaine cohorte.")
    d = mine(u)
    if d.status != "brouillon":
        raise Refus("Votre dossier est déjà déposé." if d.cohort_id == c.pk else "Vous êtes déjà admis(e) dans une cohorte STEP-Up.")
    return d


def save_draft(u, form, pieces):
    d = editable(u)
    if not isinstance(form, dict) or not all(isinstance(form.get(k), dict) for k in "ABCDEF"):
        raise Refus("Formulaire invalide.")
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
    d = editable(u)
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
    d = Dossier.objects.select_for_update(of=("self",)).select_related("cohort").get(pk=editable(u).pk)
    issues = form_issues(d.form, d.pieces)
    if issues:
        raise Refus("Dossier incomplet", issues)
    c = d.cohort
    n = 0
    for r in Dossier.objects.filter(cohort=c).exclude(ref="").values_list("ref", flat=True):
        try:
            n = max(n, int(r.split("-")[2]))
        except (IndexError, ValueError):
            pass
    d.ref, d.status, d.submitted_at = f"{c.code}-{c.year[-4:][1:]}-{n + 1:04d}", "deposee", timezone.now()  # C1-027-0001
    d.university_name = str(university_name or "").strip()[:200]
    push(d, u, "Dossier déposé")
    d.save()
    B, A = d.form["B"], d.form["A"]
    from auditoires.services import membership_of
    membre = membership_of(u) is not None  # son profil suit celui de son CP : le dossier ne le change pas
    if not membre:
        u.filiere, u.niveau = str(B.get("filiere") or u.filiere)[:120], str(B.get("niveau") or u.niveau)[:20]
    u.pays, u.ville = str(A.get("pays") or u.pays)[:2], str(A.get("ville") or u.ville)[:120]
    if d.university_name and not membre and not espace.refus_de_changer(u, d.university_name):
        u.universite = d.university_name
    u.save()
    from .models import MemberCard
    card, _ = MemberCard.objects.get_or_create(user=u, defaults={"cohort": c.code})  # carte de membre générée au dépôt
    if card.cohort != c.code:
        card.cohort = c.code
        card.save(update_fields=["cohort"])
    system_message(coordination(), f"Nouveau dossier {c.name} · {d.ref}", f"{name(u)} a déposé son dossier de candidature (volet principal {d.form['C'].get('volet1')}).\nÀ traiter dans Coordination > {c.name}.", "#/coord/cohorte")
    system_message([u], f"Dossier déposé · {d.ref}", f"Bonjour {u.first_name},\n\nVotre dossier de candidature à la {c.name} a bien été déposé (référence {d.ref}).\n"
                   "Étapes : présélection documentaire, entretien individuel et test pratique, délibération.\n\n"
                   "Votre carte de membre STEP-Up est générée : réglez-la depuis votre tableau de bord pour la débloquer.\n\nL’équipe STEP-Up", "#/cohorte")
    return d


def get_for_coord(u, srv):
    d = Dossier.objects.select_related("user").filter(pk=srv).exclude(status="brouillon").first()
    if not d or not is_coord(u):
        raise Refus("Dossier introuvable.")
    return d


def relire(d):
    """Dossier réservé puis relu, dans un bloc atomic : deux enregistrements simultanés ne s'écrasent pas."""
    verrouiller(Dossier.objects.filter(pk=d.pk), "status")
    return Dossier.objects.select_related("user", "cohort").get(pk=d.pk)


@transaction.atomic
def save_eval(u, d, scores, comment=""):
    d = relire(d)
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


@transaction.atomic
def set_checks(u, d, kind, values):
    d = relire(d)
    team.check(u, "coord.coh.eval")
    if kind not in ("elim", "mobilite") or d.status in FINAL:
        raise Refus("Contrôle impossible.")
    keys = ELIM if kind == "elim" else MOBILITE
    cur = dict(getattr(d, kind) or {})
    cur.update({k: bool(v) for k, v in (values or {}).items() if k in keys})
    setattr(d, kind, cur)
    d.save(update_fields=[kind, "updated_at"])


def retenir_su_id(su_id):
    """Un identifiant STEP-Up n'est jamais redonné : le plus haut numéro d'un compte supprimé reste retenu."""
    from .models import Compteur
    try:
        n = int(su_id.split("-")[3])
    except (IndexError, ValueError):
        return
    c, _ = Compteur.objects.get_or_create(nom="su_id")
    Compteur.objects.filter(pk=c.pk, valeur__lt=n).update(valeur=n)


def next_su_id():
    from .models import Compteur
    n = Compteur.objects.filter(nom="su_id").values_list("valeur", flat=True).first() or 0
    for s in User.objects.exclude(su_id="").values_list("su_id", flat=True):
        try:
            n = max(n, int(s.split("-")[3]))
        except (IndexError, ValueError):
            pass
    return f"SU-C1-027-{n + 1:04d}"


@transaction.atomic
def advance(u, d, to, motif=""):
    d = relire(d)
    team.check(u, "coord.coh.decide" if to in FINAL else "coord.coh.advance")
    s, sc, motif = d.user, score(d), str(motif or "").strip()
    SEUIL_C = seuils(d)[0]
    cname = d.cohort.name if d.cohort_id else "Cohorte"
    all_elim = all((d.elim or {}).get(k) for k in ELIM)
    rules = {
        "preselection": lambda: d.status == "deposee" or "Étape impossible.",
        "entretien": lambda: ((all_elim or "Les trois critères éliminatoires doivent être validés.") if d.status == "preselection" else "Étape impossible."),
        "elimine": lambda: ((bool(motif) or "Indiquez le motif d’élimination.") if d.status in ("deposee", "preselection") else "Étape impossible."),
        "deliberation": lambda: ((bool(sc["complete"]) or "Au moins une grille complète (5 critères) est nécessaire.") if d.status == "entretien" else "Étape impossible."),
        "admis": lambda: ((sc["total"] >= SEUIL_C or f"Score {sc['total']}/100 inférieur au seuil de {SEUIL_C}.") if d.status == "deliberation" else "Étape impossible."),
        "attente": lambda: ((sc["total"] >= SEUIL_C or f"Score inférieur au seuil de {SEUIL_C} : choisissez « Non retenu ».") if d.status == "deliberation" else "Étape impossible."),
        "non_retenu": lambda: ((bool(motif) or "Indiquez le motif communiqué au candidat.") if d.status == "deliberation" else "Étape impossible."),
    }
    ok = rules[to]() if to in rules else "Étape inconnue."
    if ok is not True:
        raise Refus(ok)
    d.status = to
    if to in FINAL:
        d.decision = {"at": timezone.now().isoformat(), "by": who(u), "motif": motif, "score": sc["total"]}
    label = {"preselection": "Présélection documentaire ouverte", "entretien": "Présélection validée · convoqué(e) à l’entretien", "elimine": "Éliminé (critères de base)",
             "deliberation": "Passage en délibération", "admis": f"Admis en {cname}", "attente": "Placé(e) sur liste d’attente", "non_retenu": "Non retenu"}[to]
    push(d, u, label, f"Score {sc['total']}/100" if to in ("admis", "attente") else motif)
    d.save()
    # Le matricule est l'identifiant unique et à vie : il n'y a plus d'identifiant séparé à l'admission.
    msgs = {
        "entretien": f"Votre dossier {d.ref} a passé la présélection documentaire. Vous serez convoqué(e) à un entretien individuel et à un test pratique"
                     f"{' (avec un entretien complémentaire pour la mobilité internationale)' if wants_abroad(d.form) else ''}.",
        "elimine": f"Votre dossier {d.ref} ne remplit pas les critères de base du programme :\n{motif}",
        "admis": f"Félicitations ! Vous êtes admis(e) en {cname} du STEP-Up Program (score {sc['total']}/100).\nVotre matricule : {matricule_label(s)}.\n"
                 + (f"Lancement de la cohorte : {d.cohort.launch:%d/%m/%Y}." if d.cohort_id and d.cohort.launch else ""),
        "attente": f"Votre dossier {d.ref} atteint le seuil d’admission ({sc['total']}/100) et figure sur la liste d’attente, sous réserve des quotas disponibles.",
        "non_retenu": f"Votre dossier {d.ref} n’a pas été retenu pour la {cname}.\n{motif}\n\nVous pourrez repostuler à la prochaine cohorte, avec votre formulaire déjà rempli.",
    }
    if to in msgs:
        system_message([s], f"{cname} · {STATUS[to].replace('Cohorte 1', cname)}", f"Bonjour {s.first_name},\n\n{msgs[to]}\n\nL’équipe STEP-Up", "#/cohorte")
    return d, matricule_label(s)


def mention(u):
    """Mention de cohorte accolée au matricule, d'après le dernier dossier déposé : « C2 » candidat, « C1-A » admis.
    Un admis garde sa mention d'admission (il ne repostule pas)."""
    if not u or u.role != Role.ETUDIANT:
        return ""
    D = Dossier.objects.filter(user=u).exclude(status="brouillon").select_related("cohort")
    adm = D.filter(status="admis").order_by("-cohort__number").first()
    if adm:
        return f"{adm.cohort.code if adm.cohort_id else 'C1'}-A"
    d = D.order_by("-cohort__number").first()
    return (d.cohort.code if d.cohort_id else "C1") if d else ""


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
    from accounts.photo import adresse
    cv = for_application(u) or {}
    du_cv = cv.get("passport_photo_url") and cv.get("show_passport_photo", True)  # sinon : la photo de profil
    return {"step": "payee" if paid else "paiement", "card": {
        "name": u.get_full_name(), "nom": u.last_name, "postnom": u.postnom, "prenom": u.first_name, "university": u.universite,
        "matricule": u.matricule, "matricule_label": matricule_label(u), "mention": mention(u), "cohort": c.cohort,
        "issued_at": c.issued_at, "paid": paid, "cp_validated": bool(u.cp_validated_at),
        "photo": cv["passport_photo_url"] if du_cv else adresse(u, api=True) or None,
        "crop": cv.get("passport_crop_data") if du_cv else None,
        "pay_code": a.code, "price": str(int(a.price)) if a.price == int(a.price) else str(a.price), "currency": a.currency}}


def counts(u, cohort=None):
    if not is_coord(u):
        return 0
    qs = Dossier.objects.filter(status__in=("deposee", "preselection"))
    return (qs.filter(cohort=cohort) if cohort else qs).count()


# ── Cohortes : calendrier de 12 mois, une seule ouverte aux dépôts ──

def add_year(d):
    if not d:
        return None
    try:
        return d.replace(year=d.year + 1)
    except ValueError:  # 29 février
        return d.replace(year=d.year + 1, day=28)


def next_cohort_defaults():
    """Cohorte suivante : même calendrier que la précédente, un an plus tard."""
    import datetime
    last = Cohort.objects.order_by("-number").first()
    if not last:
        y = timezone.localdate().year
        return {"number": 1, "year": f"{y}-{y + 1}", "apply_open": datetime.date(y, 10, 1), "apply_close": datetime.date(y + 1, 1, 31),
                "selection_end": datetime.date(y + 1, 3, 31), "launch": datetime.date(y + 1, 4, 1), "journey_end": datetime.date(y + 1, 12, 31),
                "closing": datetime.date(y + 2, 3, 31)}
    a, b = (int(x) for x in last.year.split("-"))
    out = {"number": last.number + 1, "year": f"{a + 1}-{b + 1}", "seuil": last.seuil, "seuil_etranger": last.seuil_etranger, "places": last.places}
    for f in ("apply_open", "apply_close", "selection_end", "launch", "journey_end", "closing"):
        out[f] = add_year(getattr(last, f))
    return out


def set_state(u, c, state):
    team.check(u, "coord.coh.decide")
    if state not in Cohort.STATES:
        raise Refus("État inconnu.")
    if state == "candidatures":
        other = Cohort.objects.filter(state="candidatures").exclude(pk=c.pk).first()
        if other:
            raise Refus(f"La {other.name} accepte déjà les candidatures : passez-la d’abord en sélection.")
    c.state = state
    c.save(update_fields=["state"])
    if state == "candidatures":
        from notifications.views import notify_users
        last = Dossier.objects.exclude(cohort=c).exclude(status__in=("admis", "brouillon")).values_list("user_id", flat=True)
        again = list(User.objects.filter(pk__in=set(last), statut=Statut.ACTIF))  # non retenus, liste d'attente, éliminés : invités à repostuler
        if again:
            notify_users(again, "cohorte", f"La {c.name} est ouverte", "Vous pouvez repostuler : votre formulaire précédent est déjà rempli, il suffit de le mettre à jour.", "#/cohorte")
    return c


def auto_close_applications(today=None):
    """Tâche horaire : à la date de clôture, la cohorte passe en sélection (plus de dépôts)."""
    today = today or timezone.localdate()
    n = 0
    for c in Cohort.objects.filter(state="candidatures", apply_close__lt=today):
        c.state = "selection"
        c.save(update_fields=["state"])
        n += 1
    return n


def can_view(u):
    return is_coord(u) and team.can(u, team.Any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide"))
