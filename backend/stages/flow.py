"""Règles des stages académiques (miroir serveur de frontend/public/js/store.js : Stage, Interns, Threads, Companies, Requests).
Chaque vue est rendue au format attendu par les écrans (src/pages/Stages.jsx)."""
import secrets
from datetime import date, timedelta

from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts import team
from accounts.models import Role, Statut, User, audit
from accounts.verrou import chacun_son_tour
from jobs.models import Application, Offer
from messaging.services import system_message
from .models import Availability, Batch, CotationAudit, Internship, Rectification, StageCode, StageRequest, Thread, ThreadMessage, ThreadRead

B36 = "0123456789ABCDEFGHJKLMNPQRSTUVWXYZ"
CRIT = [("savoir_etre", "Savoir-être / Discipline", 8), ("competences", "Compétences techniques / Exécution", 8), ("initiative", "Initiative / Autonomie", 4)]
RECT_MOTIFS = {"saisie": "Erreur de saisie", "oubli": "Élément d’évaluation omis", "periode": "Réévaluation sur la fin de période",
               "contestation": "Contestation justifiée de l’étudiant", "autre": "Autre"}
ENT_ST = dict(Application.Ent.choices)


class Refus(Exception):
    pass


# ── Identités ──

def name(u):
    if u is None:
        return ""
    return (u.organisation if u.role in (Role.ENTREPRISE, Role.UNIVERSITE) and u.organisation else u.get_full_name()) or u.email


def who(u):
    return f"{u.get_full_name() or u.email} ({name(u.team_of)})" if u.team_of_id else name(u)


def org(u):
    return team.org_of(u)


def uni_of(u):
    """Établissement d'un compte (étudiant ou Département des stages), par son nom."""
    o = org(u)
    return (o.universite or (o.organisation if o.role == Role.UNIVERSITE else "")).strip()


def same_uni(a, b):
    return bool(a and b and a.strip().lower() == b.strip().lower())


def is_uni(u):
    return u.role == Role.UNIVERSITE


def is_coord(u):
    return u.role in (Role.COORDINATION, Role.SUPERADMIN)


def departments(university):
    return [x for x in User.objects.filter(role=Role.UNIVERSITE, statut=Statut.ACTIF, team_of__isnull=True) if same_uni(uni_of(x), university)]


def person(u, me):
    """Fiche d'un compte au format des écrans ; id local du compte connecté, sinon « srv-u<id> »."""
    if u is None:
        return {"id": None, "name": "Compte supprimé"}
    return {"id": f"srv-u{u.id}", "srv": u.id, "name": name(u), "prenom": u.first_name, "nom": u.last_name, "email": u.email,
            "filiere": u.filiere, "niveau": u.niveau, "suId": u.su_id, "ville": u.ville, "pays": u.pays, "adresse": u.adresse,
            "me": bool(me and org(me).pk == u.pk)}


# ── Code d'autorisation ──

def check_char(s):
    return B36[sum((B36.index(c) + 1) * (i + 3) for i, c in enumerate(s)) % len(B36)]


def clean_sigle(raw, university):
    s = "".join(c for c in str(raw or "").upper() if c.isalnum())[:8]
    if len(s) >= 2:
        return s
    initials = "".join(w[0] for w in university.split() if w[:1].isalpha() and w.lower() not in ("de", "du", "des", "la", "le", "et", "d'"))
    return (initials.upper() or "UNIV")[:8]


def new_code(sigle):
    while True:
        body = "27" + "".join(secrets.choice(B36) for _ in range(6))
        c = f"SA-{sigle}-{body}-{check_char(body)}"
        if not StageCode.objects.filter(code=c).exists():
            return c


def expire_codes():
    StageCode.objects.filter(status="active", expires_at__lt=timezone.localdate()).update(status="expired")


def code_view(c, me):
    st = c.student
    comps = []
    for i, cid in enumerate(c.companies or []):
        e = User.objects.filter(pk=cid).first()
        resp = (c.responses or {}).get(str(cid)) or ("cloturee" if c.status == "validated_and_locked" else "en_attente")
        comps.append({"id": f"srv-u{cid}", "srv": cid, "rank": i + 1, "name": name(e) or "Entreprise supprimée", "ville": e.ville if e else "",
                      "pays": e.pays if e else "", "adresse": e.adresse if e else "", "response": resp})
    uses = []
    for x in c.uses or []:
        a = Application.objects.filter(pk=x.get("application")).select_related("offer").first()
        e = User.objects.filter(pk=x.get("entreprise")).first()
        uses.append({"at": x.get("at"), "entreprise": name(e), "offre": a.offer.titre if a else "",
                     "statut": ("Clôturée" if a.withdrawn and a.coord_motif.startswith("Clôturée") else "Retirée") if a and a.withdrawn else ENT_ST.get(a.ent_status, "—") if a else "—"})
    v = {"id": f"sc-{c.id}", "srv": c.id, "code": c.code, "student_id": f"srv-u{c.student_id}", "university_id": c.university,
         "university": {"name": c.university, "sigle": c.sigle}, "student": person(st, me), "allowed_company_ids": [f"srv-u{x}" for x in c.companies or []],
         "company_responses": {f"srv-u{k}": v for k, v in (c.responses or {}).items()}, "company_motifs": {f"srv-u{k}": v for k, v in (c.motifs or {}).items()},
         "companies": comps, "expires_at": c.expires_at.isoformat() if c.expires_at else None, "max_uses": c.max_uses, "current_uses": c.current_uses,
         "status": c.status, "uses": c.uses or [], "uses_detail": uses, "locked_at": c.locked_at, "revoked_at": c.revoked_at, "revoke_motif": c.revoke_motif,
         "letter": c.letter, "letter_url": f"lettre:sc-{c.id}", "created_at": c.created_at, "locked_by_me": bool(me and c.locked_by_id == org(me).pk),
         "letter_text": letter_text(c)}
    if me and me.role == Role.ENTREPRISE:
        mine = str(org(me).pk)
        v["my_response"] = (c.responses or {}).get(mine)
        v["my_rank"] = (c.companies or []).index(org(me).pk) + 1 if org(me).pk in (c.companies or []) else 0
    return v


def fmt_date(d):
    if not d:
        return ""
    if isinstance(d, str):
        d = date.fromisoformat(d)
    mois = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    return f"{d.day} {mois[d.month - 1]} {d.year}"


def letter_text(c):
    s, L = c.student, c.letter or {}
    comps = [User.objects.filter(pk=x).first() for x in c.companies or []]
    lines = "\n".join(f"  {i + 1}. {name(e)}{' (' + e.ville + ')' if e and e.ville else ''}" for i, e in enumerate(comps) if e)
    return (f"{c.university}{' (' + c.sigle + ')' if c.sigle else ''}\nCoordination des stages · Réf. {L.get('ref', '')}\n\nLETTRE D’AUTORISATION DE STAGE ACADÉMIQUE\n\n"
            f"Nous certifions que {s.first_name} {s.last_name}, étudiant(e) régulièrement inscrit(e) en {L.get('promotion') or '—'} ({L.get('faculte') or s.filiere or ''}), "
            f"est autorisé(e) à effectuer un stage académique{' d’une durée de ' + L['duree'] if L.get('duree') else ''}, du {fmt_date(L.get('debut'))} au {fmt_date(L.get('fin'))}, "
            f"dans le cadre de la validation de son cursus.\nEncadreur académique : {L.get('encadreur', '')}.{chr(10) + 'Objet du stage : ' + L['objet'] if L.get('objet') else ''}"
            f"{chr(10) * 2 + 'Structures d’accueil autorisées :' + chr(10) + lines if lines else ''}\n\nCODE D’AUTORISATION : {c.code}\n\n"
            f"Ce code vaut lettre officielle de stage académique. Il n’est valable qu’auprès des deux structures ci-dessus et devient définitivement inutilisable "
            f"dès que l’une d’elles valide le stage. Il est vérifiable sur la plateforme STEP-Up.\n\nFait le {fmt_date(timezone.localtime(c.created_at).date())}\n"
            f"Pour la Coordination de l’établissement : {L.get('signataire', '')}")


def verify(student, raw, entreprise=None):
    """État d'un code saisi par l'étudiant (même règles que store.js Stage.verify)."""
    s = "".join(str(raw or "").split()).upper()
    import re
    m = re.match(r"^SA-([A-Z0-9]{2,8})-(27[A-Z0-9]{6})-([A-Z0-9])$", s)
    if not s:
        return None, "Saisissez le code d’autorisation remis par votre établissement."
    if not m:
        return None, "Format attendu : SA-SIGLE-27XXXXXX-X."
    if check_char(m.group(2)) != m.group(3):
        return None, "Code invalide : vérifiez la saisie (caractère de contrôle incorrect)."
    expire_codes()
    c = StageCode.objects.filter(code=s).first()
    if not c:
        return None, "Code inconnu : il n’a pas été délivré par un établissement partenaire."
    if c.student_id != student.pk:
        return None, "Ce code a été délivré à un autre étudiant."
    if c.status == "validated_and_locked":
        return None, "Code définitivement verrouillé : une entreprise a déjà validé votre admission en stage."
    if c.status == "revoked":
        return None, "Ce code a été révoqué par votre établissement."
    if c.status == "expired":
        return None, "Ce code a expiré."
    if entreprise is not None and c.companies and entreprise.pk not in c.companies:
        return None, "Ce code n’est valable qu’auprès de " + " et ".join(name(User.objects.filter(pk=x).first()) for x in c.companies) + "."
    used = {x.get("entreprise") for x in c.uses or []}
    if len(used) >= c.max_uses and (entreprise is None or entreprise.pk not in used):
        return None, f"Quota atteint : ce code a déjà été utilisé auprès de {c.max_uses} entreprises."
    if entreprise is not None:
        for x in c.uses or []:
            a = Application.objects.filter(pk=x.get("application")).first()
            if x.get("entreprise") == entreprise.pk and a and not a.withdrawn:
                return None, "Ce code est déjà utilisé auprès de cette entreprise."
    return c, ""


def use_code(c, app):
    """Candidature avec code : l'étape Coordination est validée automatiquement (le code vaut lettre de stage)."""
    keep = [x for x in c.uses or [] if x.get("application") != app.pk and x.get("entreprise") != app.offer.entreprise_id]  # nouvelle candidature après un retrait
    c.uses = keep + [{"application": app.pk, "offer": app.offer_id, "entreprise": app.offer.entreprise_id, "at": timezone.now().isoformat()}]
    c.save(update_fields=["uses"])


@transaction.atomic
def lock_code(c, company, app=None, label="stage académique"):
    c = StageCode.objects.select_for_update().get(pk=c.pk)
    if c.status == "validated_and_locked":
        return c
    s = c.student
    c.status, c.locked_at, c.locked_by = "validated_and_locked", timezone.now(), company
    c.locked_application = app.pk if app else None
    c.responses = {**(c.responses or {}), str(company.pk): "validee"}
    c.save()
    for x in c.uses or []:
        a = Application.objects.filter(pk=x.get("application")).select_related("offer", "offer__entreprise").first()
        if a and (not app or a.pk != app.pk) and not a.withdrawn and a.ent_status not in ("retenue", "non_retenue"):
            a.withdrawn = True
            a.coord_motif = f"Clôturée automatiquement : admission en stage académique confirmée par {name(company)} (code {c.code} verrouillé)."
            a.history = list(a.history or []) + [{"at": timezone.now().isoformat(), "actor": "Système", "role": "systeme", "action": "Candidature clôturée (code de stage verrouillé)", "detail": name(company)}]
            a.save()
            system_message([a.offer.entreprise], f"Candidature clôturée · {a.offer.titre}",
                           f"La candidature de {name(s)} ({a.ref}) est clôturée : l’étudiant(e) a été admis(e) en stage académique dans une autre structure.", "#/candidatures")
    for cid in c.companies or []:
        if cid != company.pk:
            e = User.objects.filter(pk=cid).first()
            system_message([e], f"Autorisation de stage clôturée · {name(s)}", f"{name(s)} a été admis(e) en stage académique dans une autre structure. Le code {c.code} est désormais verrouillé.", "#/stagiaires")
    system_message(departments(c.university), f"Admission en stage académique · {name(s)}",
                   f"{name(company)} a validé l’admission de {name(s)} en stage académique ({label}).\nLe code {c.code} est désormais verrouillé.", "#/universite/codes")
    system_message([s], "Admission en stage académique confirmée",
                   f"Bonjour {s.first_name},\n\n{name(company)} a validé votre admission en stage académique. Votre code {c.code} est désormais verrouillé et vos autres candidatures de stage académique sont clôturées.\n\nL’équipe STEP-Up", "#/stage-academique")
    return c


def next_ref(model, prefix):
    chacun_son_tour("numero", model._meta.label)
    n = 0
    for r in model.objects.exclude(ref="").values_list("ref", flat=True):
        try:
            n = max(n, int(r.rsplit("-", 1)[1]))
        except (ValueError, IndexError):
            pass
    return f"{prefix}{n + 1:04d}"


def parse_day(v, label):
    try:
        return date.fromisoformat(str(v or ""))
    except ValueError:
        raise Refus(f"Indiquez {label}.")


@transaction.atomic
def generate(dept, student, d, request=None):
    """Code + lettre + notifications (une seule opération, tout ou rien)."""
    chacun_son_tour("code de stage")  # un seul code actif par étudiant, numéro de lettre suivant
    university = uni_of(dept)
    if not student or student.role != Role.ETUDIANT or not same_uni(student.universite, university):
        raise Refus("Étudiant introuvable dans votre établissement.")
    expire_codes()
    if StageCode.objects.filter(student=student, status="active").exists():
        raise Refus("Cet étudiant a déjà un code actif. Révoquez-le avant d’en générer un nouveau.")
    debut, fin = parse_day(d.get("debut"), "le début du stage"), parse_day(d.get("fin"), "la fin du stage")
    if fin <= debut:
        raise Refus("Indiquez une période de stage valide (début et fin).")
    if not str(d.get("encadreur") or "").strip():
        raise Refus("Indiquez l’encadreur académique.")
    comps = [int(str(x).removeprefix("srv-u")) for x in (d.get("companies") or []) if str(x).removeprefix("srv-u").isdigit()]
    if len(comps) != 2:
        raise Refus("Choisissez les 2 entreprises autorisées.")
    if comps[0] == comps[1]:
        raise Refus("Les 2 entreprises doivent être différentes.")
    avail = {c["srv"] for c in available()}
    bad = [User.objects.filter(pk=x).first() for x in comps if x not in avail]
    if bad:
        raise Refus(", ".join(name(b) or "Entreprise" for b in bad) + " n’est plus disponible pour le stage académique.")
    sigle = clean_sigle(d.get("sigle"), university)
    n = StageCode.objects.filter(university__iexact=university).count() + 1
    letter = {"ref": f"LSA/{sigle}/027/{n:04d}", "debut": debut.isoformat(), "fin": fin.isoformat(), "duree": str(d.get("duree") or "").strip()[:60],
              "faculte": str(d.get("faculte") or "").strip()[:160], "promotion": str(d.get("promotion") or "").strip()[:60],
              "encadreur": str(d.get("encadreur")).strip()[:160], "objet": str(d.get("objet") or "").strip()[:500], "signataire": name(dept)}
    c = StageCode.objects.create(code=new_code(sigle), student=student, university=university, sigle=sigle, created_by=dept, companies=comps,
                                 expires_at=fin, letter=letter)
    system_message([student], f"Votre code d’autorisation de stage académique · {sigle}",
                   letter_text(c) + "\n\nVotre lettre est téléchargeable en PDF depuis votre espace STEP-Up > Mon stage académique.", "#/stage-academique")
    for i, cid in enumerate(comps):
        e = User.objects.get(pk=cid)
        system_message([e], f"Autorisation de stage académique · {name(student)}",
                       f"{university} autorise {name(student)} ({student.filiere or '—'}) à effectuer un stage académique dans votre structure (choix n° {i + 1}), "
                       f"du {debut:%d/%m/%Y} au {fin:%d/%m/%Y}.\nCode d’autorisation : {c.code}\n\nValidez ou déclinez ce stage dans votre espace > Stagiaires et cotations.", "#/stagiaires")
    return c


def company_decline(u, c, motif):
    e = org(u)
    if e.pk not in (c.companies or []):
        raise Refus("Autorisation introuvable.")
    if c.status != "active":
        raise Refus("Ce code n’est plus actif.")
    motif = str(motif or "").strip()
    if not motif:
        raise Refus("Indiquez un motif pour l’étudiant.")
    c.responses = {**(c.responses or {}), str(e.pk): "declinee"}
    c.motifs = {**(c.motifs or {}), str(e.pk): motif[:500]}
    c.save(update_fields=["responses", "motifs"])
    s = c.student
    system_message([s], f"Stage académique · réponse de {name(e)}",
                   f"Bonjour {s.first_name},\n\n{name(e)} ne peut pas vous accueillir en stage académique.\nMotif : {motif}\n\nVotre code reste valable auprès de l’autre entreprise autorisée.\n\nL’équipe STEP-Up", "#/stage-academique")
    system_message(departments(c.university), f"Stage décliné · {name(s)}", f"{name(e)} a décliné le stage académique de {name(s)} (code {c.code}). Motif : {motif}", "#/universite/codes")


def blank_cot():
    from .models import blank_cotation
    return blank_cotation()


def create_internship(student, entreprise, university, intitule, typ, debut, fin, maitre, code=None, application=None):
    it = Internship.objects.create(ref=next_ref(Internship, "STG-027-"), student=student, entreprise=entreprise, university=university, intitule=intitule[:200],
                                   type=typ, debut=debut, fin=fin, maitre=maitre, code=code, application=application)
    if university:
        Thread.objects.get_or_create(type="groupe", university=university, entreprise=entreprise, internship=None)
        Thread.objects.get_or_create(type="individuel", university=university, entreprise=entreprise, internship=it)
    return it


@transaction.atomic
def company_validate(u, c, d):
    e, c = org(u), StageCode.objects.select_for_update(of=("self",)).select_related("student").get(pk=c.pk)  # relu : deux entreprises ne valident pas le même code
    if e.pk not in (c.companies or []):
        raise Refus("Autorisation introuvable.")
    if c.status != "active":
        raise Refus("Code déjà verrouillé : le stage a été validé par une entreprise." if c.status == "validated_and_locked" else "Ce code n’est plus actif.")
    debut, fin = parse_day(d.get("debut"), "les dates de début et de fin du stage"), parse_day(d.get("fin"), "les dates de début et de fin du stage")
    if fin <= debut:
        raise Refus("Indiquez les dates de début et de fin du stage.")
    maitre = str(d.get("maitre") or "").strip()
    if not maitre:
        raise Refus("Indiquez le maître de stage.")
    intitule = str(d.get("intitule") or "Stage académique").strip()
    lock_code(c, e, label=f"« {intitule} »")
    return create_internship(c.student, e, c.university, intitule, "STAGE_ACA", debut, fin,
                             {"nom": maitre[:160], "fonction": "Maître de stage", "email": e.email, "tel": str(d.get("tel") or "").strip()[:32]}, code=c)


def on_hired(app, rdv_date=None, contact=""):
    """Candidature retenue (jobs.flow.ent_update) : code verrouillé, stage créé pour un stage académique ou professionnel."""
    o = app.offer
    c = StageCode.objects.filter(pk=app.stage_code_ref_id).first() if getattr(app, "stage_code_ref_id", None) else None
    if c:
        lock_code(c, o.entreprise, app=app, label=f"« {o.titre} »")
    if o.contrat in (Offer.Contrat.STAGE_ACA, Offer.Contrat.STAGE_PRO) and not Internship.objects.filter(application=app).exists():
        start = rdv_date or timezone.localdate()
        fin = start + timedelta(days=61 if o.contrat == Offer.Contrat.STAGE_ACA else 122)
        e = o.entreprise
        create_internship(app.student, e, app.student.universite, o.titre, o.contrat, start, fin,
                          {"nom": contact or e.get_full_name() or name(e), "fonction": "Maître de stage", "email": e.email, "tel": e.telephone}, code=c, application=app)


# ── Entreprises disponibles ──

def availability(e):
    a = Availability.objects.filter(entreprise=e).first()
    return {"open": bool(a and a.open), "capacity": a.capacity if a else None, "fields": list(a.fields) if a else [], "updated_at": a.updated_at if a else None}


def available(q=""):
    today = timezone.localdate()
    out = []
    for e in User.objects.filter(role=Role.ENTREPRISE, statut=Statut.ACTIF, team_of__isnull=True):
        a = availability(e)
        offers = Offer.objects.filter(entreprise=e, contrat=Offer.Contrat.STAGE_ACA, statut=Offer.Statut.PUBLIEE).filter(Q(date_limite__isnull=True) | Q(date_limite__gte=today)).count()
        if not (a["open"] or offers):
            continue
        if q and q.lower() not in f"{name(e)} {e.ville}".lower():
            continue
        out.append({"id": f"srv-u{e.id}", "srv": e.id, "name": name(e), "ville": e.ville, "pays": e.pays, "open": a["open"], "capacity": a["capacity"], "fields": a["fields"],
                    "offers": offers, "badges": [b for b in ("Ouvert aux demandes de stage" if a["open"] else None, f"Offre active{' (' + str(offers) + ')' if offers > 1 else ''}" if offers else None) if b]})
    return sorted(out, key=lambda x: x["name"].lower())


# ── Demandes d'autorisation ──

def req_view(r, me, avail_ids=None):
    avail_ids = avail_ids if avail_ids is not None else {c["srv"] for c in available()}

    def comp(e):
        resp = None
        if r.code_id:
            resp = (r.code.responses or {}).get(str(e.pk)) or ("cloturee" if r.code.status == "validated_and_locked" else "en_attente")
        badges = next((c["badges"] for c in available() if c["srv"] == e.pk), []) if e.pk in avail_ids else []
        return {"id": f"srv-u{e.pk}", "srv": e.pk, "name": name(e), "ville": e.ville, "badges": badges, "available": e.pk in avail_ids, "response": resp}
    return {"id": f"rq-{r.id}", "srv": r.id, "status": r.status, "status_label": StageRequest.STATUS[r.status], "student": person(r.student, me),
            "university": {"name": r.university}, "company_choice_1_id": f"srv-u{r.company1_id}", "company_choice_2_id": f"srv-u{r.company2_id}",
            "company_1": comp(r.company1), "company_2": comp(r.company2), "academic_year": r.academic_year,
            "desired_period": {"debut": r.debut.isoformat(), "fin": r.fin.isoformat()}, "motivation": r.motivation, "rejection_reason": r.rejection_reason,
            "generated_code": r.code.code if r.code_id else None, "code_id": f"sc-{r.code_id}" if r.code_id else None,
            "code": code_view(r.code, me) if r.code_id else None, "validated_by": name(r.validated_by) if r.validated_by_id else None,
            "validated_at": r.validated_at, "created_at": r.created_at}


def context(u):
    university = uni_of(u)
    dept = bool(departments(university)) if university else False
    expire_codes()
    active = StageCode.objects.filter(student=u, status="active").exists()
    pending = StageRequest.objects.filter(student=u, status="pending_department").exists()
    block = ("Renseignez votre université dans votre profil." if not university else
             "Le Département des stages de votre établissement n’est pas encore inscrit sur STEP-Up." if not dept else
             "Vous avez déjà un code d’autorisation actif." if active else "Une demande est déjà en attente de validation." if pending else "")
    from accounts.models import Inscription
    if not block and u.inscription != Inscription.VALIDEE:
        block = "Votre inscription doit d’abord être validée par la Coordination."
    return {"university": {"name": university, "status": "validee"} if university else None, "filiere": u.filiere, "niveau": u.niveau,
            "department": dept, "can_request": not block, "block": block}


def create_request(u, d):
    ctx = context(u)
    if not ctx["can_request"]:
        raise Refus(ctx["block"])
    ids = [str(d.get(k) or "").removeprefix("srv-u") for k in ("company_choice_1_id", "company_choice_2_id")]
    if not all(x.isdigit() for x in ids):
        raise Refus("Choisissez 2 entreprises.")
    c1, c2 = int(ids[0]), int(ids[1])
    if c1 == c2:
        raise Refus("Les deux entreprises doivent être différentes.")
    avail = {c["srv"] for c in available()}
    bad = [x for x in (c1, c2) if x not in avail]
    if bad:
        raise Refus(", ".join(name(User.objects.filter(pk=x).first()) for x in bad) + " n’accepte pas de stage académique pour le moment.")
    debut, fin = parse_day(d.get("debut"), "une période souhaitée valide"), parse_day(d.get("fin"), "une période souhaitée valide")
    if fin <= debut:
        raise Refus("Indiquez une période souhaitée valide.")
    if debut < timezone.localdate():
        raise Refus("La période doit commencer dans le futur.")
    r = StageRequest.objects.create(student=u, university=uni_of(u), company1_id=c1, company2_id=c2, debut=debut, fin=fin,
                                    academic_year=str(d.get("academic_year") or "2026-2027")[:9], motivation=str(d.get("motivation") or "").strip()[:3000])
    system_message(departments(r.university), f"Demande d’autorisation de stage · {name(u)}",
                   f"{name(u)} ({u.filiere or '—'}) demande un code d’autorisation de stage académique pour :\n  1. {name(r.company1)}\n  2. {name(r.company2)}\n"
                   f"Période souhaitée : du {debut:%d/%m/%Y} au {fin:%d/%m/%Y}.\n\nÀ traiter dans votre espace > Codes de stage > Demandes d’autorisation.", "#/universite/codes")
    return r


# ── Stages, cotations ──

def mention(t):
    return "La plus grande distinction" if t >= 18 else "Grande distinction" if t >= 16 else "Distinction" if t >= 14 else "Satisfaction" if t >= 10 else "Ajourné"


def total_of(sc):
    return round(sum(float(sc.get(k, 0) or 0) for k, _, _ in CRIT) * 10) / 10


def caudit(it, u, action, before=None, after=None, motif=""):
    CotationAudit.objects.create(internship=it, actor=name(u) if u else "Système", role=u.role if u else "systeme", action=action[:200], before=before, after=after, motif=str(motif)[:1000])


def relock_expired():
    now = timezone.now()
    for it in Internship.objects.filter(cotation__status="unlocked"):
        c = it.cotation
        until = c.get("unlock_until")
        if until and until < now.isoformat():
            c["status"], c["unlock_until"] = "transmitted_locked", None
            it.cotation = c
            it.save(update_fields=["cotation"])
            Rectification.objects.filter(internship=it, status="approuvee").update(status="expiree", closed_at=now)
            caudit(it, None, "Reverrouillage automatique (délai de rectification expiré)", None, {"scores": c["scores"], "total": c["total"]})


def it_view(it, me):
    rect = list(it.rectifications.all())
    pending = next((r for r in rect if r.status == "en_attente"), None)
    b = it.batches.first()
    return {"id": f"st-{it.id}", "srv": it.id, "ref": it.ref, "intitule": it.intitule, "type": it.type, "debut": it.debut.isoformat(), "fin": it.fin.isoformat(),
            "maitre": it.maitre, "status": it.status, "created_at": it.created_at, "cotation": it.cotation, "university_id": it.university,
            "student": person(it.student, me), "entreprise": {"id": f"srv-u{it.entreprise_id}", "name": name(it.entreprise), "email": it.entreprise.email},
            "university": {"name": it.university}, "rectifications": [rect_view(r) for r in rect], "pending_rect": rect_view(pending) if pending else None,
            "batch": {"id": f"lot-{b.id}", "ref": b.ref, "sent_at": b.sent_at} if b else None,
            "audit": [{"id": a.id, "at": a.at, "actor": a.actor, "role": a.role, "action": a.action, "before": a.before, "after": a.after, "motif": a.motif} for a in it.audit.all()],
            "code": it.code.code if it.code_id else None}


def rect_view(r):
    return {"id": f"rc-{r.id}", "srv": r.id, "internship_id": f"st-{r.internship_id}", "requested_by": r.requested_by, "at": r.at, "motif": r.motif,
            "justification": r.justification, "current": r.current, "proposed": r.proposed, "status": r.status, "decided_by": r.decided_by,
            "decided_at": r.decided_at, "decision_note": r.decision_note, "unlock_until": r.unlock_until, "closed_at": r.closed_at}


def read_scores(d):
    sc = {}
    for k, label, mx in CRIT:
        v = (d or {}).get(k)
        try:
            v = float(v)
        except (TypeError, ValueError):
            raise Refus(f"{label} : note manquante.")
        if v < 0 or v > mx:
            raise Refus(f"{label} : note entre 0 et {mx}.")
        sc[k] = round(v * 2) / 2
    return sc


@transaction.atomic
def save_cotation(u, it, d):
    relock_expired()
    it.refresh_from_db()
    c = dict(it.cotation)
    if c["status"] == "transmitted_locked":
        raise Refus("Cotation transmise et verrouillée : demandez une rectification.")
    sc = read_scores(d.get("scores"))
    before = {"scores": dict(c.get("scores") or {}), "total": c.get("total")}
    ap = d.get("appreciations") or {}
    c.update({"scores": sc, "total": total_of(sc), "mention": mention(total_of(sc)), "recommandation": str(d.get("recommandation") or "")[:40],
              "appreciations": {k: str(ap.get(k) or "").strip()[:3000] for k in ("points_forts", "axes", "commentaire")}, "updated_at": timezone.now().isoformat()})
    if c["status"] == "a_faire":
        c["status"] = "brouillon"
    if c["status"] == "unlocked":
        if not c["appreciations"]["commentaire"] and not c["appreciations"]["points_forts"]:
            raise Refus("Appréciation qualitative obligatoire.")
        c.update({"status": "transmitted_locked", "unlock_until": None, "version": (c.get("version") or 0) + 1, "transmitted_at": timezone.now().isoformat(),
                  "univ": {**(c.get("univ") or {}), "status": "recue", "validated_at": None, "validated_by": None}})
        r = Rectification.objects.filter(internship=it, status="approuvee").first()
        if r:
            r.status, r.closed_at = "appliquee", timezone.now()
            r.save(update_fields=["status", "closed_at"])
        it.cotation = c
        it.save(update_fields=["cotation"])
        caudit(it, u, "Cotation rectifiée et reverrouillée", before, {"scores": sc, "total": c["total"]}, r.justification if r else "")
        system_message(departments(it.university), f"Cotation rectifiée · {name(it.student)}",
                       f"{name(org(u))} a rectifié la cotation de {name(it.student)} : {before['total']}/20 → {c['total']}/20 ({c['mention']}).\nLa cotation est de nouveau verrouillée et attend votre validation académique.", "#/universite/cotations")
        return True
    it.cotation = c
    it.save(update_fields=["cotation"])
    caudit(it, u, "Cotation enregistrée (brouillon)", before if before["total"] is not None else None, {"scores": sc, "total": c["total"]})
    return False


@transaction.atomic
def send_batch(u, its):
    if not its:
        raise Refus("Sélectionnez au moins une cotation.")
    bad = [it for it in its if it.cotation.get("status") != "brouillon" or it.cotation.get("total") is None]
    if bad:
        raise Refus("Cotation incomplète ou déjà transmise : " + ", ".join(name(it.student) for it in bad) + ".")
    no_app = [it for it in its if not it.cotation["appreciations"].get("commentaire") and not it.cotation["appreciations"].get("points_forts")]
    if no_app:
        raise Refus("Appréciation qualitative manquante : " + ", ".join(name(it.student) for it in no_app) + ".")
    groups = {}
    for it in its:
        groups.setdefault(it.university.strip().lower(), []).append(it)
    refs = []
    for items in groups.values():
        b = Batch.objects.create(ref=next_ref(Batch, "LOT-027-"), entreprise=org(u), university=items[0].university, sent_by=who(u))
        b.internships.set(items)
        for it in items:
            c = dict(it.cotation)
            c.update({"status": "transmitted_locked", "batch_id": f"lot-{b.id}", "transmitted_at": timezone.now().isoformat(), "version": (c.get("version") or 0) + 1,
                      "univ": {"status": "recue", "validated_at": None, "validated_by": None}})
            it.cotation = c
            it.save(update_fields=["cotation"])
            caudit(it, u, f"Transmise dans le lot {b.ref} et verrouillée", None, {"scores": c["scores"], "total": c["total"]})
        system_message(departments(b.university), f"Lot de cotations reçu · {b.ref}",
                       f"{name(org(u))} vous transmet {len(items)} cotation{'s' if len(items) > 1 else ''} de stage :\n"
                       + "\n".join(f"· {name(it.student)} : {it.cotation['total']}/20 ({it.cotation['mention']})" for it in items) + "\n\nÀ valider dans votre espace > Cotations reçues.", "#/universite/cotations")
        refs.append(b.ref)
    return refs


def request_rectification(u, it, d):
    if it.cotation.get("status") != "transmitted_locked":
        raise Refus("Seule une cotation transmise et verrouillée peut faire l’objet d’une rectification.")
    if it.rectifications.filter(status__in=("en_attente", "approuvee")).exists():
        raise Refus("Une demande est déjà en cours pour cette cotation.")
    if d.get("motif") not in RECT_MOTIFS:
        raise Refus("Choisissez un motif.")
    just = str(d.get("justification") or "").strip()
    if len(just) < 30:
        raise Refus("Justification obligatoire (30 caractères minimum).")
    sc = read_scores(d.get("proposed"))
    cur = {"scores": it.cotation.get("scores"), "total": it.cotation.get("total")}
    if total_of(sc) == cur["total"] and all(sc[k] == (cur["scores"] or {}).get(k) for k, _, _ in CRIT):
        raise Refus("La note proposée est identique à la note transmise.")
    prop = {"scores": sc, "total": total_of(sc), "mention": mention(total_of(sc))}
    r = Rectification.objects.create(internship=it, requested_by=who(u), motif=d["motif"], justification=just[:2000], current=cur, proposed=prop)
    caudit(it, u, "Demande de rectification soumise", cur, prop, f"{RECT_MOTIFS[d['motif']]} · {just}")
    system_message(departments(it.university), f"Demande de rectification · {name(it.student)}",
                   f"{name(org(u))} demande à rectifier la cotation de {name(it.student)} : {cur['total']}/20 → {prop['total']}/20.\nMotif : {RECT_MOTIFS[d['motif']]}\n{just}\n\nÀ traiter dans votre espace > Cotations reçues > Rectifications.", "#/universite/cotations")
    return r


def validate(u, its, note=""):
    n = skipped = 0
    for it in its:
        c = dict(it.cotation)
        if c.get("status") != "transmitted_locked" or (c.get("univ") or {}).get("status") == "validee":
            skipped += 1
            continue
        c["univ"] = {"status": "validee", "validated_at": timezone.now().isoformat(), "validated_by": who(u), "note": str(note)[:500]}
        it.cotation = c
        it.save(update_fields=["cotation"])
        n += 1
        caudit(it, u, "Validation académique", None, {"total": c["total"], "mention": c["mention"]}, note)
        system_message([it.student], "Cotation de stage validée",
                       f"Bonjour {it.student.first_name},\n\nVotre cotation de stage chez {name(it.entreprise)} a été validée par votre établissement : {c['total']}/20 ({c['mention']}).\n\nL’équipe STEP-Up", "#/stage-academique")
    return n, skipped


@transaction.atomic
def decide_rectification(u, r, approve, note="", hours=48):
    if r.status != "en_attente":
        raise Refus("Demande déjà traitée.")
    note = str(note or "").strip()
    if not approve and not note:
        raise Refus("Indiquez le motif du refus.")
    it = r.internship
    r.status, r.decided_by, r.decided_at, r.decision_note = ("approuvee" if approve else "refusee"), name(u), timezone.now(), note[:1000]
    if approve:
        hours = max(1, min(int(hours or 48), 168))
        until = timezone.now() + timedelta(hours=hours)
        c = dict(it.cotation)
        c["status"], c["unlock_until"] = "unlocked", until.isoformat()
        it.cotation = c
        it.save(update_fields=["cotation"])
        r.unlock_until = until
        caudit(it, u, f"Rectification approuvée · déverrouillage temporaire ({hours} h)", r.current, r.proposed, note)
        system_message([it.entreprise], f"Rectification approuvée · {name(it.student)}",
                       f"{name(org(u))} a approuvé votre demande de rectification pour {name(it.student)}.\nLa cotation est déverrouillée jusqu’au {timezone.localtime(until):%d/%m/%Y à %Hh%M}. "
                       f"Enregistrez la note corrigée : elle sera retransmise et reverrouillée automatiquement.{chr(10) * 2 + note if note else ''}", "#/stagiaires")
    else:
        caudit(it, u, "Rectification refusée", r.current, r.proposed, note)
        system_message([it.entreprise], f"Rectification refusée · {name(it.student)}", f"{name(org(u))} a refusé la demande de rectification pour {name(it.student)}.\nMotif : {note}", "#/stagiaires")
    r.save()


# ── Fils établissement ↔ entreprise ──

def threads_for(u):
    if is_uni(u):
        qs = [t for t in Thread.objects.select_related("entreprise", "internship__student") if same_uni(t.university, uni_of(u))]
    elif u.role == Role.ENTREPRISE:
        qs = list(Thread.objects.filter(entreprise=org(u)).select_related("entreprise", "internship__student"))
    else:
        qs = []
    return qs


def thread_view(t, me):
    msgs = list(t.messages.select_related("sender"))
    seen = ThreadRead.objects.filter(thread=t, user=me).first()
    members = sorted({name(x.student) for x in Internship.objects.filter(entreprise=t.entreprise).select_related("student") if same_uni(x.university, t.university)})
    out = [{"id": m.id, "from": f"srv-u{org(m.sender).pk}", "from_me": org(m.sender).pk == org(me).pk,
            "from_name": name(org(m.sender)) if not m.sender.team_of_id else who(m.sender), "role": m.sender.role, "at": m.at, "body": m.body} for m in msgs]
    return {"id": f"th-{t.id}", "srv": t.id, "type": t.type, "university_id": t.university, "entreprise": name(t.entreprise), "university": t.university,
            "university_sigle": "", "student": name(t.internship.student) if t.internship_id else None, "stage": t.internship.intitule if t.internship_id else None,
            "members": members, "messages": out, "last": out[-1] if out else None, "created_at": t.created_at,
            "unread": sum(1 for m in msgs if (not seen or m.at > seen.at) and org(m.sender).pk != org(me).pk)}


def send_thread(u, t, body):
    body = str(body or "").strip()
    if not body:
        raise Refus("Message vide.")
    ThreadMessage.objects.create(thread=t, sender=u, body=body[:5000])
    ThreadRead.objects.update_or_create(thread=t, user=u, defaults={"at": timezone.now()})
    subject = ("Groupe de stagiaires" if t.type == "groupe" else f"Stage de {name(t.internship.student)}") + f" · message de {name(org(u))}"
    to = [t.entreprise] if is_uni(u) else departments(t.university)
    system_message(to, subject, f"{body}\n\n— Répondez depuis votre espace STEP-Up > {'Messagerie établissements' if is_uni(u) else 'Messagerie maîtres de stage'}.", "#/stages/messages")


# ── Instantané par rôle ──

def snapshot(u):
    relock_expired()
    expire_codes()
    out = {"codes": [], "students": [], "requests": [], "internships": [], "received": [], "ongoing": [], "batches": [], "rectifications": [], "threads": [],
           "available": available(), "availability": None, "context": None, "counts": 0, "pending_requests": 0, "me": f"srv-u{org(u).pk}"}
    if u.role == Role.ETUDIANT:
        out["codes"] = [code_view(c, u) for c in StageCode.objects.filter(student=u).select_related("student")]
        out["requests"] = [req_view(r, u) for r in StageRequest.objects.filter(student=u).select_related("student", "company1", "company2", "code")]
        out["context"] = context(u)
        out["internships"] = [it_view(it, u) for it in Internship.objects.filter(student=u).select_related("student", "entreprise")]
    elif u.role == Role.ENTREPRISE:
        e = org(u)
        out["availability"] = availability(e)
        if team.can(u, team.Any("ent.aca.dispo", "ent.aca.decide", "ent.stag.view")):
            out["codes"] = [code_view(c, u) for c in StageCode.objects.exclude(status="revoked").select_related("student") if e.pk in (c.companies or [])]
        if team.can(u, "ent.stag.view"):
            its = list(Internship.objects.filter(entreprise=e).select_related("student", "entreprise"))
            out["internships"] = [it_view(it, u) for it in its]
            out["rectifications"] = [{**rect_view(r), "internship": it_view(r.internship, u)} for r in Rectification.objects.filter(internship__entreprise=e)]
            out["counts"] = sum(1 for it in its if it.cotation.get("status") in ("a_faire", "brouillon", "unlocked"))
        out["batches"] = [batch_view(b) for b in Batch.objects.filter(entreprise=e)]
        if team.can(u, "ent.etab.threads"):
            out["threads"] = [thread_view(t, u) for t in threads_for(u)]
    elif is_uni(u):
        uni = uni_of(u)
        if team.can(u, team.Any("uni.codes.generate", "uni.codes.revoke", "uni.codes.letters", "uni.etu.view")):
            codes = [c for c in StageCode.objects.select_related("student") if same_uni(c.university, uni)]
            out["codes"] = [code_view(c, u) for c in codes]
            studs = [s for s in User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF) if same_uni(s.universite, uni)]
            by = {}
            for cv, c in zip(out["codes"], codes):
                by.setdefault(c.student_id, []).append(cv)
            out["students"] = [{**person(s, u), "codes": by.get(s.pk, [])} for s in studs]
        if team.can(u, "uni.dem.view"):
            reqs = [r for r in StageRequest.objects.select_related("student", "company1", "company2", "code") if same_uni(r.university, uni)]
            avail_ids = {c["srv"] for c in out["available"]}
            out["requests"] = sorted([req_view(r, u, avail_ids) for r in reqs], key=lambda r: (r["status"] != "pending_department", -r["created_at"].timestamp()))
            out["pending_requests"] = sum(1 for r in reqs if r.status == "pending_department")
        its = [it for it in Internship.objects.select_related("student", "entreprise") if same_uni(it.university, uni)]
        if team.can(u, team.Any("uni.cot.view", "uni.suivi.view")):
            out["ongoing"] = [it_view(it, u) for it in its]
            out["received"] = [it_view(it, u) for it in its if it.cotation.get("status") in ("transmitted_locked", "unlocked")]
            out["rectifications"] = [{**rect_view(r), "internship": it_view(r.internship, u)} for r in Rectification.objects.select_related("internship") if same_uni(r.internship.university, uni)]
            out["counts"] = sum(1 for it in its if it.cotation.get("status") == "transmitted_locked" and (it.cotation.get("univ") or {}).get("status") != "validee") \
                + sum(1 for r in out["rectifications"] if r["status"] == "en_attente")
        out["batches"] = [batch_view(b) for b in Batch.objects.all() if same_uni(b.university, uni)]
        if team.can(u, "uni.suivi.threads"):
            out["threads"] = [thread_view(t, u) for t in threads_for(u)]
    elif is_coord(u):
        out["codes"] = [code_view(c, u) for c in StageCode.objects.select_related("student")]
        its = list(Internship.objects.select_related("student", "entreprise"))
        out["internships"] = [it_view(it, u) for it in its]
        out["received"] = [it_view(it, u) for it in its if it.cotation.get("status") in ("transmitted_locked", "unlocked")]
        out["batches"] = [batch_view(b) for b in Batch.objects.all()]
        out["rectifications"] = [{**rect_view(r), "internship": it_view(r.internship, u)} for r in Rectification.objects.select_related("internship")]
    for k in ("received", "rectifications"):
        out[k].sort(key=lambda x: str((x.get("cotation") or {}).get("transmitted_at") or x.get("at") or ""), reverse=True)
    out["threads"].sort(key=lambda t: str(t["last"]["at"]) if t["last"] else "", reverse=True)
    return out


def batch_view(b):
    return {"id": f"lot-{b.id}", "ref": b.ref, "entreprise": name(b.entreprise), "university_id": b.university, "sent_at": b.sent_at, "sent_by": b.sent_by,
            "count": b.internships.count(), "internship_ids": [f"st-{x}" for x in b.internships.values_list("id", flat=True)]}


__all__ = ["Refus", "audit"]
