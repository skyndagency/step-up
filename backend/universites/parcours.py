"""Parcours du coordonnateur d'université (docs/universites.md).

0. Invitation personnelle par WhatsApp : STEP-Up invite le numéro 1, STEP-Up ou le numéro 1 invite les coordonnateurs.
1. Avec ce lien, utilisable une fois, il s'inscrit : compte « université » dont les tâches restent fermées.
2. Il remplit à son rythme : université, adjoint, staff, premiers chefs de promotion.
3. Il envoie : le numéro 1 (RENEC) ou le super administrateur valide. Obligatoires : responsable des stages et un CP.
4. Validé : ses tâches s'ouvrent, son équipe reçoit ses liens, ses CP entrent en fonction, il en nomme et valide d'autres.

Un CP est toujours un étudiant déjà inscrit et validé : le coordonnateur le choisit par son matricule."""
from datetime import timedelta
from urllib.parse import quote

from django.conf import settings
from django.contrib.auth import password_validation
from django.core.exceptions import ValidationError
from django.core.files.base import ContentFile
from django.core.validators import validate_email
from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts import team
from accounts.models import Inscription, Role, Statut, TeamInvite, User
from accounts.verrou import chacun_son_tour
from notifications.views import notify_users
from . import services as S
from .models import ChefNomme, Coordination, InvitationCoordination, Membre
from .services import Refus, propre

C = Coordination.Statut
LIEN, LIEN_VALIDER = "#/universite/fiche", "#/admin/universites?tab=coordonnateurs"
STAFF_MAX = 10  # sans l'adjoint
MAILS_PAR_HEURE = 20
FERMEES = [t for t in team.role_tasks(Role.UNIVERSITE) if t != "uni.fiche.manage"]
STAGES = [t for t in team.role_tasks(Role.UNIVERSITE) if t.split(".")[1] in ("etu", "dem", "codes", "cot", "suivi")]
# Postes prévus. unique : une seule personne ; les autres peuvent être partagés.
POSTES = {
    "adjoint": {"nom": "Coordonnateur adjoint", "unique": True, "taches": team.role_tasks(Role.UNIVERSITE)},
    "stages": {"nom": "Responsable des stages", "unique": True, "obligatoire": True, "taches": STAGES},
    "communication": {"nom": "Chargé de communication", "taches": ["uni.etu.view", "uni.valve.publish", "uni.valve.manage"]},
    "suivi_stages": {"nom": "Chargé du suivi des stages académiques", "taches": ["uni.etu.view", "uni.suivi.view", "uni.suivi.threads", "uni.cot.view"]},
    "suivi_jobs": {"nom": "Chargé du suivi des jobs pour étudiants", "taches": ["uni.etu.view"]},
    "autre": {"nom": "Autre poste", "taches": ["uni.etu.view"]},  # accordé par STEP-Up
}


# ── Qui fait quoi ──
def est_numero1(u):
    c = None if team.is_member(u) else Coordination.objects.filter(compte=u, numero1=True).first()
    return c is not None


def est_admin(u):
    return u.role == Role.SUPERADMIN and team.can(u, "admin.ref.univ")


def peut_decider(u, c):
    """Le numéro 1 valide les autres coordonnateurs, jamais lui-même ; le super administrateur peut toujours valider."""
    return est_admin(u) or (est_numero1(u) and c.compte_id != u.pk)


def decideurs(c):
    return User.objects.filter(Q(role=Role.SUPERADMIN, team_of__isnull=True) | Q(coordination__numero1=True), statut=Statut.ACTIF).exclude(pk=c.compte_id)


def de(u):
    """Coordination du compte, ou de l'équipe dont il est membre."""
    return Coordination.objects.select_related("compte", "fiche", "decidee_par").filter(compte=team.org_of(u)).first()


def intitule(m):
    return m.titre if m.poste == "autre" else POSTES[m.poste]["nom"]


def manque(c):
    ok = concerne(c)
    postes = set(c.membres.values_list("poste", flat=True))
    return [l for ok, l in ((c.nom, "l’université"), (c.compte.telephone, "votre téléphone"),
                            ("stages" in postes, "le responsable des stages"), (any(ok(x.etudiant) for x in c.chefs.select_related("etudiant")), "un chef de promotion")) if not ok]


# ── Inscription ──
def personne(d, prefixe=True):
    """Prénom, nom, e-mail et téléphone d'une personne, vérifiés."""
    f = {"prenom": propre(d.get("prenom"))[:80], "nom": propre(d.get("nom"))[:80], "email": propre(d.get("email")).lower()[:150], "telephone": propre(d.get("telephone"))[:32]}
    err = {k: "À remplir." for k in ("prenom", "nom") if not f[k]}
    try:
        validate_email(f["email"])
    except ValidationError:
        err["email"] = "Adresse e-mail invalide."
    if f["telephone"] and sum(x.isdigit() for x in f["telephone"]) < 8:
        err["telephone"] = "Numéro incomplet."
    return f, err


def _titre(d):
    return d.get("titre") if d.get("titre") in dict(Coordination.TITRES) else "coordonnateur"


def peut_inviter(u):
    return u.statut == Statut.ACTIF and (est_admin(u) or est_numero1(u))


@transaction.atomic
def creer_invitation(d, par):
    """Le super administrateur invite le numéro 1 et les coordonnateurs ; le numéro 1 invite les coordonnateurs."""
    if not peut_inviter(par):
        raise Refus("Seuls STEP-Up et le numéro 1 des coordonnateurs envoient des invitations.")
    n1 = bool(d.get("numero1"))
    if n1 and not est_admin(par):
        raise Refus("Seul STEP-Up invite le numéro 1.")
    nom, tel, err = propre(d.get("nom"))[:120], propre(d.get("telephone"))[:32], {}
    if len(nom) < 3:
        err["nom"] = "Indiquez le nom de la personne."
    chiffres = "".join(x for x in tel if x.isdigit())
    if not tel.startswith("+") or not 10 <= len(chiffres) <= 15:
        err["telephone"] = "Indiquez le numéro WhatsApp complet, avec l’indicatif du pays."
    if err:
        raise Refus(champs=err)
    tel = "+" + chiffres
    # Nouvelle demande pour le même numéro : l'ancien lien ne marche plus.
    InvitationCoordination.objects.filter(telephone=tel, utilisee_le=None, annulee=False).update(annulee=True)
    return InvitationCoordination.objects.create(nom=nom, telephone=tel, numero1=n1, sans_universite=n1 and bool(d.get("sans_universite")), par=par)


def invitations(u):
    """Invitations pas encore utilisées : toutes pour STEP-Up, les siennes pour le numéro 1."""
    qs = InvitationCoordination.objects.filter(utilisee_le=None, annulee=False).select_related("par")
    return qs if est_admin(u) else qs.filter(par=u)


def annuler_invitation(u, pk):
    if not invitations(u).filter(pk=pk).update(annulee=True):
        raise Refus("Cette invitation est déjà utilisée ou annulée.")


def adresse_invitation(i):
    return f"{settings.SITE_URL}/app.html#/coordonnateur?code={i.code}"


def message_invitation(i):
    """Texte prêt dans WhatsApp ; c'est la personne qui invite qui l'envoie depuis son téléphone."""
    qui = "STEP-Up" if i.par.role == Role.SUPERADMIN else f"{i.par.get_full_name()}, numéro 1 des coordonnateurs,"
    quoi = "devenir le numéro 1 des coordonnateurs des universités" if i.numero1 else "ouvrir votre université"
    return (f"Bonjour {i.nom}, {qui} vous invite à {quoi} sur STEP-Up.\n\nOuvrez ce lien pour vous enregistrer :\n{adresse_invitation(i)}\n\nVotre code : {i.code}\n"
            f"Il est personnel, sert une seule fois et reste valable jusqu’au {timezone.localtime(i.expire_le):%d/%m/%Y}. Ne le transmettez à personne.")


def adresse_whatsapp(i):
    return f"https://wa.me/{i.telephone.lstrip('+')}?text={quote(message_invitation(i))}"


def lire_invitation(code, verrou=False):
    code = "".join(x for x in str(code or "").upper() if x.isalnum())[:12]
    code = f"{code[:4]}-{code[4:8]}-{code[8:]}"
    qs = InvitationCoordination.objects.select_for_update(of=("self",)) if verrou else InvitationCoordination.objects
    i = qs.select_related("par").filter(code=code).first()
    if not i or i.annulee or not peut_inviter(i.par):
        raise Refus("Cette invitation n’est pas valable. Demandez-en une nouvelle à la personne qui vous a invité.")
    if i.utilisee_le:
        raise Refus("Cette invitation a déjà servi. Elle ne marche qu’une seule fois : demandez-en une nouvelle.")
    if i.expire_le < timezone.now():
        raise Refus("Cette invitation a expiré. Demandez-en une nouvelle.")
    return i


@transaction.atomic
def inscrire(d, mot_de_passe):
    """Compte du représentant, uniquement avec son invitation. Le numéro est celui qui a reçu l'invitation."""
    i = lire_invitation(d.get("code"), verrou=True)
    f, err = personne({**d, "telephone": i.telephone})
    u = User(email=f["email"], first_name=f["prenom"], last_name=f["nom"], telephone=f["telephone"], role=Role.UNIVERSITE, statut=Statut.ACTIF, pays="CD",
             disabled_tasks=list(FERMEES))
    try:
        password_validation.validate_password(mot_de_passe, u)
    except ValidationError as e:
        err["mot_de_passe"] = " ".join(e.messages)
    if "email" not in err:
        chacun_son_tour("email", f["email"])
        if User.objects.filter(email__iexact=f["email"]).exists():
            err["email"] = "Un compte existe déjà avec cette adresse e-mail."
    if err:
        raise Refus(champs=err)
    u.set_password(mot_de_passe)
    u.save()
    if i.numero1:  # un seul à la fois : le précédent garde son université
        chacun_son_tour("numero1")
        Coordination.objects.filter(numero1=True).update(numero1=False)
    c = Coordination.objects.create(compte=u, titre=_titre(d), numero1=i.numero1, sans_universite=i.sans_universite)
    i.utilisee_le, i.compte = timezone.now(), u
    i.save(update_fields=["utilisee_le", "compte"])
    notify_users([i.par], "compte", "Invitation acceptée", f"{u.get_full_name()} s’est enregistré.", LIEN_VALIDER if i.par.role == Role.SUPERADMIN else LIEN + "?tab=valider", actor=u)
    return c


def commencer(u):
    """Compte université déjà ouvert par STEP-Up : il peut suivre le parcours, ses tâches restent ouvertes."""
    if team.is_member(u):
        raise Refus("Seul le responsable du compte peut ouvrir la fiche de l’université.")
    nom = S.nom_du_compte(u)
    return Coordination.objects.get_or_create(compte=u, defaults={"ferme": False, "nom": nom, "ville": u.ville})[0]


# ── Saisie ──
def _pour_modifier(c):
    return Coordination.objects.select_for_update().get(pk=c.pk)


BROUILLON = ("nom", "sigle", "annuaire", "adresse", "ville", "province", "latitude", "longitude")
# Une fois validé : apparence et coordonnées de la fiche. Le nom, le sigle et le code restent à STEP-Up.
FICHE = ("slogan", "accueil", "couleur_principale", "couleur_secondaire", "couleur_accent", "adresse", "ville", "province", "telephone", "email", "site_web", "latitude", "longitude")


@transaction.atomic
def enregistrer(c, data):
    c = _pour_modifier(c)
    if c.statut == C.VALIDEE:
        if not c.fiche:
            raise Refus("La fiche de votre université n’existe plus. Contactez STEP-Up.")
        c.fiche, change = S.modifier(c.fiche, {k: data[k] for k in FICHE if k in data})
        return c, change
    f = S.lire({k: data[k] for k in BROUILLON if k in data}, c)
    if c.statut == C.ENVOYEE and any(k in f and S.fold(f[k]) != S.fold(getattr(c, k)) for k in ("nom", "sigle")):
        raise Refus("Votre demande est en cours d’examen : l’université ne change plus.")
    change = [k for k, v in f.items() if getattr(c, k) != v and not setattr(c, k, v)]
    if "titre" in data:
        c.titre = _titre(data)
    c.save()
    if "telephone" in data:
        tel = propre(data["telephone"])[:32]
        if sum(x.isdigit() for x in tel) < 8:
            raise Refus(champs={"telephone": "Numéro incomplet."})
        User.objects.filter(pk=c.compte_id).update(telephone=tel)
    return c, change


@transaction.atomic
def poser_logo(c, fichier, type_):
    c = _pour_modifier(c)
    ancien, stock = c.logo.name, c.logo.storage
    c.logo_type = type_ if fichier else ""
    if fichier:
        c.logo.save("logo", fichier, save=False)
    else:
        c.logo = ""
    c.save(update_fields=["logo", "logo_type"])
    if ancien:
        transaction.on_commit(lambda: stock.delete(ancien))
    return c


def _adresse_libre(c, email, sauf=None):
    """Une personne, un seul rôle dans l'université."""
    if email == c.compte.email or c.membres.filter(email=email).exclude(pk=sauf).exists():
        raise Refus(champs={"email": "Cette adresse sert déjà à une autre personne de votre université."})


def places(c):
    """Places prises dans le staff, l'adjoint non compté."""
    return c.membres.exclude(poste="adjoint").count()


@transaction.atomic
def nommer(c, d, par):
    c = _pour_modifier(c)
    f, err = personne(d)
    poste = str(d.get("poste") or "")
    titre = propre(d.get("titre"))[:80] if poste == "autre" else ""
    if poste not in POSTES:
        err["poste"] = "Choisissez le poste."
    elif poste == "autre" and len(titre) < 4:
        err["titre"] = "Donnez le nom du poste."
    elif POSTES[poste].get("unique") and c.membres.filter(poste=poste).exists():
        err["poste"] = "Ce poste est déjà occupé. Retirez d’abord la personne en place."
    elif poste != "adjoint" and places(c) >= STAFF_MAX:
        err["poste"] = f"Le staff compte déjà {STAFF_MAX} personnes."
    if err:
        raise Refus(champs=err)
    _adresse_libre(c, f["email"])
    if User.objects.filter(email__iexact=f["email"]).exists():
        raise Refus(champs={"email": "Un compte STEP-Up existe déjà avec cette adresse : donnez-en une autre pour ce poste."})
    m = Membre.objects.create(coordination=c, poste=poste, titre=titre, accord="attente" if poste == "autre" else "accepte", **f)
    if poste == "autre" and c.statut == C.VALIDEE:
        _prevenir_poste(c, [m], par)
    inviter(c, m, par)
    return m


def _prevenir_poste(c, membres, par):
    for m in membres:
        notify_users(User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF, team_of__isnull=True), "compte", "Nouveau poste proposé",
                     f"{m.titre} · {c.nom}", LIEN_VALIDER, actor=par)


def compte_du_membre(c, m):
    return User.objects.filter(team_of=c.compte, email__iexact=m.email).first()


def _peut_ecrire(n_heure):
    return settings.EMAIL_ACTIF and n_heure <= MAILS_PAR_HEURE


def inviter(c, m, par):
    """Lien d'accès de la personne nommée : seulement si le coordonnateur est validé et le poste accepté."""
    if c.statut != C.VALIDEE or m.accord != "accepte" or compte_du_membre(c, m):
        return None
    TeamInvite.objects.filter(owner=c.compte, email=m.email, status=TeamInvite.Status.PENDING).update(status=TeamInvite.Status.REVOKED)
    if User.objects.filter(email__iexact=m.email).exists():
        raise Refus(f"Un compte STEP-Up existe déjà avec l’adresse de {m.prenom} {m.nom}. Retirez cette personne, puis nommez-la avec une autre adresse.")
    inv = TeamInvite.objects.create(owner=c.compte, invited_by=par if team.org_of(par) == c.compte else c.compte, email=m.email, first_name=m.prenom, last_name=m.nom,
                                    fonction=intitule(m), tasks=list(POSTES[m.poste]["taches"]))
    m.invitation = inv
    m.save(update_fields=["invitation"])
    if _peut_ecrire(c.compte.team_invites.filter(created_at__gte=timezone.now() - timedelta(hours=1)).count()):
        from accounts.mot_de_passe import en_fond
        from accounts.team_views import _envoyer_lien
        transaction.on_commit(lambda: en_fond(_envoyer_lien, inv))
    return inv


@transaction.atomic
def retirer_membre(c, pk):
    c = _pour_modifier(c)
    m = c.membres.filter(pk=pk).first()
    if not m:
        raise Refus("Cette personne n’est plus dans votre équipe.")
    if c.statut == C.ENVOYEE and POSTES[m.poste].get("obligatoire"):
        raise Refus("Votre demande est en cours d’examen : le responsable des stages est obligatoire.")
    TeamInvite.objects.filter(owner=c.compte, email=m.email, status=TeamInvite.Status.PENDING).update(status=TeamInvite.Status.REVOKED)
    u = compte_du_membre(c, m)
    if u:
        u.delete()
    nom = f"{m.prenom} {m.nom}"
    m.delete()
    return nom


# ── Chefs de promotion ──
def cles(c):
    """Noms de l'université du coordonnateur, tels que les étudiants peuvent les avoir écrits."""
    fiche = (c.fiche if c.statut == C.VALIDEE else None) or (S.trouver(c.nom) if c.nom else None)
    return set(fiche.appellations.values_list("cle", flat=True)) if fiche else {S.fold(c.nom)} - {""}


def concerne(c):
    ici = cles(c)
    return lambda u: S.fold(u.universite) in ici


def inscrits(c):
    """Étudiants inscrits et validés (donc avec leur matricule) de l'université du coordonnateur."""
    ici = cles(c)
    valides = User.objects.filter(role=Role.ETUDIANT, statut=Statut.ACTIF, inscription=Inscription.VALIDEE).exclude(matricule="").exclude(matricule=None)
    noms = [n for n in valides.exclude(universite="").order_by().values_list("universite", flat=True).distinct() if S.fold(n) in ici]
    return valides.filter(universite__in=noms)


def chercher(c, q="", promotion="", max_=60):
    """Liste à dérouler pour nommer un chef. Réservée au coordonnateur validé : avant, il saisit un matricule exact."""
    if c.statut != C.VALIDEE:
        return []
    qs = inscrits(c)
    if promotion:
        qs = qs.filter(promotion=promotion)
    for mot in propre(q).split()[:5]:
        qs = qs.filter(Q(matricule__icontains=mot) | Q(first_name__icontains=mot) | Q(last_name__icontains=mot) | Q(postnom__icontains=mot) | Q(filiere__icontains=mot))
    return list(qs.order_by("promotion", "filiere", "last_name", "first_name", "pk")[:max_])


@transaction.atomic
def nommer_cp(c, matricule, par, remplacer=False):
    """Avant la validation : l'étudiant est retenu. Après : il devient chef aussitôt."""
    from auditoires import services as A
    c = _pour_modifier(c)
    if not c.nom:
        raise Refus("Choisissez et enregistrez d’abord votre université.")
    mat = propre(str(matricule or "")).split("·")[0].strip().upper()  # la mention de Cohorte n'en fait pas partie
    u = inscrits(c).filter(matricule__iexact=mat).first() if mat else None
    if not u:
        raise Refus(champs={"matricule": "Aucun étudiant inscrit de votre université n’a ce matricule. Il doit d’abord s’inscrire comme étudiant et être validé."})
    if not (u.filiere and u.promotion in A.NIVEAUX):
        raise Refus(champs={"matricule": "Cet étudiant doit d’abord compléter sa filière et sa promotion dans son profil."})
    if c.statut == C.VALIDEE:
        _chef(u, par, remplacer)
        c.chefs.filter(etudiant=u).delete()
        return u
    if c.chefs.filter(etudiant=u).exists():
        raise Refus("Vous avez déjà nommé cet étudiant.")
    if any(A.student_key(x.etudiant) == A.student_key(u) for x in c.chefs.select_related("etudiant")):
        raise Refus("Vous avez déjà nommé un chef pour cette promotion.")
    ChefNomme.objects.create(coordination=c, etudiant=u)
    return u


def _chef(u, par, remplacer=False):
    from auditoires import services as A
    from auditoires.models import AcademicYear
    with transaction.atomic():
        aud = A.auditoire_de(u, AcademicYear.current())
        if aud.chef_id and aud.chef_id != u.pk and not remplacer:
            e = A.Refus(f"Cette promotion a déjà un chef : {aud.chef.get_full_name()}.")
            e.conflit = True
            raise e
        A.set_chef(aud, u, par)


def installer_cp(c, x, par):
    """À la validation : l'étudiant retenu devient chef. Sinon la raison est montrée au coordonnateur."""
    from auditoires import services as A
    u = x.etudiant
    try:
        if not inscrits(c).filter(pk=u.pk).exists():
            raise Refus("Cet étudiant n’est plus inscrit dans votre université.")
        _chef(u, par)
        x.delete()
    except (Refus, A.Refus) as e:
        x.probleme = str(e)[:300]
        x.save(update_fields=["probleme"])


@transaction.atomic
def retirer_cp(c, pk):
    c = _pour_modifier(c)
    x = c.chefs.filter(pk=pk).first()
    if not x:
        raise Refus("Ce chef de promotion n’est plus dans votre liste.")
    if c.statut == C.ENVOYEE and c.chefs.count() == 1:
        raise Refus("Votre demande est en cours d’examen : gardez au moins un chef de promotion.")
    x.delete()


def candidatures(c):
    from auditoires.models import AcademicYear, ChefCandidature
    if c.statut != C.VALIDEE:
        return []
    ok = concerne(c)
    return [x for x in ChefCandidature.objects.filter(year=AcademicYear.current(), status="pending").select_related("student").order_by("created_at") if ok(x.student)]


def auditoires(c):
    from auditoires.models import AcademicYear, Auditoire
    if c.statut != C.VALIDEE or not c.fiche:
        return []
    ici = cles(c)
    return [a for a in Auditoire.objects.filter(year=AcademicYear.current()).select_related("chef") if S.fold(a.university) in ici]


def prevenir_candidature(etudiant, promotion):
    """Candidature de CP : le coordonnateur validé de cette université est prévenu."""
    fiche = S.trouver(etudiant.universite)
    comptes = User.objects.filter(coordination__fiche=fiche, coordination__statut=C.VALIDEE, statut=Statut.ACTIF) if fiche else []
    if comptes:
        notify_users(comptes, "valve", "Candidature de chef de promotion", f"{etudiant.get_full_name()} · {promotion}", LIEN, actor=etudiant)


# ── Envoi et décision ──
@transaction.atomic
def envoyer(c, par):
    c = _pour_modifier(c)
    if c.statut not in (C.BROUILLON, C.REFUSEE):
        raise Refus("Votre demande est déjà envoyée.")
    if c.sans_universite:
        raise Refus("Ce compte n’a pas d’université.")
    if manque(c):
        raise Refus("Il manque encore " + ", ".join(manque(c)) + ".")
    c.statut, c.envoyee_le, c.motif = C.ENVOYEE, timezone.now(), ""
    c.save(update_fields=["statut", "envoyee_le", "motif"])
    for u in decideurs(c):
        notify_users([u], "compte", "Coordonnateur à valider", f"{c.compte.get_full_name()} · {c.nom}", LIEN_VALIDER if u.role == Role.SUPERADMIN else LIEN + "?tab=valider", actor=par)
    return c


def autres(c):
    """Comptes université déjà actifs pour la même université (à montrer avant de valider)."""
    cles = {S.fold(c.nom)}
    fiche = S.trouver(c.nom)
    if fiche:
        cles |= set(fiche.appellations.values_list("cle", flat=True))
    return [u for u in User.objects.filter(role=Role.UNIVERSITE, statut=Statut.ACTIF, team_of__isnull=True).exclude(pk=c.compte_id).select_related("coordination")
            if S.fold(S.nom_du_compte(u)) in cles]


@transaction.atomic
def decider(pk, par, valider, motif=""):
    chacun_son_tour("coordonnateurs")
    c = Coordination.objects.select_for_update(of=("self",)).select_related("compte").filter(pk=pk).first()
    if not c or not peut_decider(par, c):
        raise Refus("Demande introuvable.")
    if c.statut != C.ENVOYEE:
        raise Refus("Cette demande est déjà traitée.")
    motif = propre(motif)[:300]
    c.decidee_le, c.decidee_par = timezone.now(), par
    if not valider:
        if not motif:
            raise Refus("Indiquez le motif du refus.")
        c.statut, c.motif = C.REFUSEE, motif
        c.save()
        notify_users([c.compte], "compte", "Demande à corriger", f"Motif : {motif}", LIEN, actor=par)
        return c
    if c.compte.statut != Statut.ACTIF:
        raise Refus("Le compte de cette personne n’est pas actif.")
    if manque(c):
        raise Refus("Il manque encore " + ", ".join(manque(c)) + ".")
    fiche = S.trouver(c.nom)
    if fiche and fiche.statut in ("suspendue", "archivee"):
        raise Refus("La fiche de cette université est suspendue ou archivée. STEP-Up doit d’abord la rouvrir.")
    if fiche and Coordination.objects.filter(fiche=fiche, statut=C.VALIDEE, compte__statut=Statut.ACTIF).exclude(pk=c.pk).exists():
        raise Refus("Cette université a déjà un coordonnateur validé. STEP-Up doit d’abord suspendre son compte.")
    repris = {k: getattr(c, k) for k in BROUILLON if k not in ("nom", "latitude", "longitude")}
    if not fiche:
        fiche = S.creer({"nom": c.nom, **repris, "latitude": c.latitude, "longitude": c.longitude}, par)
    else:  # fiche déjà tenue par STEP-Up : seuls les vides sont remplis
        for k, v in repris.items():
            if v and not getattr(fiche, k):
                setattr(fiche, k, v)
        if fiche.latitude is None:
            fiche.latitude, fiche.longitude = c.latitude, c.longitude
        fiche.save()
    if c.logo and not fiche.logo:
        with c.logo.open("rb") as h:
            fiche = S.poser_image(fiche, "logo", ContentFile(h.read()), c.logo_type)
    c.statut, c.motif, c.fiche = C.VALIDEE, "", fiche
    c.save()
    u = c.compte
    u.universite = u.organisation = fiche.nom
    u.ville, u.adresse = fiche.ville or u.ville, fiche.adresse or u.adresse
    if c.ferme:
        u.disabled_tasks = []
    u.save(update_fields=["universite", "organisation", "ville", "adresse", "disabled_tasks"])
    attente = []
    for m in c.membres.all():
        if m.accord == "attente":
            attente.append(m)
            continue
        try:
            with transaction.atomic():
                inviter(c, m, u)
        except Refus:
            pass  # adresse prise depuis : montré au coordonnateur (« sans accès »)
    _prevenir_poste(c, attente, u)
    for x in c.chefs.select_related("etudiant"):
        installer_cp(c, x, u)
    notify_users([u], "compte", "Vous êtes validé comme coordonnateur", f"{fiche.nom} est ouverte. Votre équipe reçoit ses liens et vos chefs de promotion entrent en fonction.", LIEN, actor=par)
    return c


# ── STEP-Up : numéro 1, postes proposés, formation ──
@transaction.atomic
def donner_numero1(pk):
    """Un seul numéro 1 : le précédent reste coordonnateur, ses validations restent valables."""
    chacun_son_tour("numero1")
    c = Coordination.objects.select_related("compte").filter(pk=pk).first()
    if not c:
        raise Refus("Coordonnateur introuvable.")
    if c.compte.statut != Statut.ACTIF:
        raise Refus("Ce compte n’est pas actif.")
    if not c.sans_universite and not c.numero1 and c.statut != C.VALIDEE:
        raise Refus("Validez d’abord ce coordonnateur.")
    Coordination.objects.filter(numero1=True).update(numero1=False)
    Coordination.objects.filter(pk=c.pk).update(numero1=True)
    notify_users([c.compte], "compte", "Vous êtes le numéro 1", "Vous validez maintenant les coordonnateurs des autres universités.", LIEN + "?tab=valider")
    return c


@transaction.atomic
def accorder_poste(pk, accepter, par):
    m = Membre.objects.select_for_update(of=("self",)).select_related("coordination__compte", "coordination__fiche").filter(pk=pk, poste="autre").first()
    if not m or m.accord != "attente":
        raise Refus("Ce poste est déjà traité.")
    m.accord = "accepte" if accepter else "refuse"
    m.save(update_fields=["accord"])
    if accepter:
        inviter(m.coordination, m, par)
    notify_users([m.coordination.compte], "compte", "Poste accepté" if accepter else "Poste refusé", f"{m.titre} · {m.prenom} {m.nom}", LIEN, actor=par)
    return m


def equipe_pleine(owner):
    """Limite du staff, aussi pour une invitation faite depuis « Équipe »."""
    if not Coordination.objects.filter(compte=owner, statut=C.VALIDEE).exists():
        return False
    return owner.team_members.count() + owner.team_invites.filter(status=TeamInvite.Status.PENDING, expires_at__gt=timezone.now()).count() > STAFF_MAX
