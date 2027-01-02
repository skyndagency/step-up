"""Règles des fiches Université : création, modification, noms reliés, comptes concernés."""
import re
from collections import defaultdict

from django.core import signing
from django.core.exceptions import ValidationError
from django.core.validators import URLValidator, validate_email
from django.db import transaction
from django.db.models import Count

from accounts.models import Role, Statut, User
from accounts.verrou import chacun_son_tour
from auditoires.models import AcademicYear, Auditoire, fold
from .models import Appellation, Universite, couleur

S = Universite.Statut
SALT = "image-universite"
TEXTES = {"nom": 160, "sigle": 20, "slogan": 160, "accueil": 400, "adresse": 200, "ville": 80, "province": 80, "telephone": 32, "annuaire": 40}
COULEURS = ("couleur_principale", "couleur_secondaire", "couleur_accent")
IMAGES = ("logo", "banniere")
# Étapes permises d'un statut à l'autre
SUITES = {S.PREPARATION: {S.ACTIVE, S.ARCHIVEE}, S.ACTIVE: {S.SUSPENDUE, S.ARCHIVEE}, S.SUSPENDUE: {S.ACTIVE, S.ARCHIVEE}, S.ARCHIVEE: {S.PREPARATION}}


class Refus(Exception):
    def __init__(self, message="Vérifiez les champs signalés.", champs=None):
        super().__init__(message)
        self.champs = champs or {}


def propre(v):
    return " ".join(str(v if v is not None else "").split())


def trouver(nom):
    """Fiche de l'université écrite ainsi dans un compte, ou None."""
    cle = fold(nom)
    a = Appellation.objects.select_related("universite").filter(cle=cle).first() if cle else None
    return a.universite if a else None


def nom_du_compte(u):
    return (u.universite or (u.organisation if u.role == Role.UNIVERSITE else "")).strip()


# ── Saisie ──
def lire(data, fiche=None):
    """Champs reçus, vérifiés. Seuls les champs présents sont modifiés."""
    f, err = {}, {}
    for k, maxi in TEXTES.items():
        if k in data:
            f[k] = propre(data[k])
            if len(f[k]) > maxi:
                err[k] = f"{maxi} caractères au plus."
    if fiche is None or "nom" in f:
        if len(f.get("nom", "")) < 4:
            err["nom"] = "Indiquez le nom officiel complet."
        elif not fold(f["nom"]):
            err["nom"] = "Écrivez le nom en lettres latines."
    for k in COULEURS:
        if k in data:
            f[k] = propre(data[k]).upper()
            try:
                if f[k]:
                    couleur(f[k])
            except ValidationError:
                err[k] = "Couleur invalide (exemple : #103B68)."
    if "email" in data:
        f["email"] = propre(data["email"]).lower()
        try:
            if f["email"]:
                validate_email(f["email"])
        except ValidationError:
            err["email"] = "Adresse e-mail invalide."
    if "site_web" in data:
        v = propre(data["site_web"])
        f["site_web"] = v = v if not v or "://" in v else "https://" + v
        try:
            if v:
                URLValidator(schemes=["http", "https"])(v)
            if len(v) > 200:
                raise ValidationError("")
        except ValidationError:
            err["site_web"] = "Adresse du site invalide."
    if "latitude" in data or "longitude" in data:
        lat, lon = data.get("latitude"), data.get("longitude")
        try:
            f["latitude"], f["longitude"] = (None, None) if lat in (None, "") and lon in (None, "") else (round(float(lat), 6), round(float(lon), 6))
            if f["latitude"] is not None and not (-90 <= f["latitude"] <= 90 and -180 <= f["longitude"] <= 180):  # NaN : refusé aussi
                raise ValueError
        except (TypeError, ValueError, OverflowError):
            err["latitude"] = "Position invalide."
    if "code" in data and (fiche or propre(data["code"])):
        f["code"] = propre(data["code"]).lower()
        if not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,28}[a-z0-9])", f["code"]):
            err["code"] = "2 à 30 lettres sans accent, chiffres ou tirets."
        elif Universite.objects.filter(code=f["code"]).exclude(pk=fiche.pk if fiche else None).exists():
            err["code"] = "Ce code est déjà pris par une autre université."
    if err:
        raise Refus(champs=err)
    return f


def nouveau_code(nom, sigle):
    base = fold(sigle or nom).replace(" ", "-")[:24].strip("-")
    base = base if len(base) > 1 else "univ"
    pris, n, code = set(Universite.objects.filter(code__startswith=base).values_list("code", flat=True)), 1, base
    while code in pris:
        n += 1
        code = f"{base}-{n}"
    return code


def relier(fiche, nom):
    """Ajoute un nom à la fiche. Renvoie faux s'il y était déjà."""
    nom, cle = propre(nom)[:160], fold(nom)[:160]
    if not cle:
        raise Refus("Écrivez un nom en lettres latines.", {"appellation": "Nom illisible."})
    a = Appellation.objects.select_related("universite").filter(cle=cle).first()
    if a and a.universite_id != fiche.pk:
        raise Refus(f"« {nom} » est déjà relié à la fiche {a.universite.nom}.", {"nom": "Ce nom appartient à une autre fiche."})
    if a:
        return False
    Appellation.objects.create(universite=fiche, nom=nom, cle=cle)
    return True


@transaction.atomic
def creer(data, par):
    chacun_son_tour("universites")
    f = lire(data)
    f.setdefault("code", nouveau_code(f["nom"], f.get("sigle", "")))
    fiche = Universite.objects.create(creee_par=par, **f)
    relier(fiche, fiche.nom)
    origine = propre(data.get("relier"))  # nom trouvé dans les comptes, à l'origine de la fiche
    if origine:
        relier(fiche, origine)
    return fiche


@transaction.atomic
def modifier(fiche, data):
    """Renvoie (fiche, champs changés). Après un changement de nom, l'ancien continue de mener à la fiche."""
    chacun_son_tour("universites")
    fiche = Universite.objects.select_for_update().get(pk=fiche.pk)
    change = [k for k, v in lire(data, fiche).items() if getattr(fiche, k) != v and not setattr(fiche, k, v)]
    if change:
        if fiche.statut == S.ACTIVE and manque(fiche):
            raise Refus("Une université active garde son sigle et sa couleur principale.")
        fiche.save()
        if "nom" in change:
            relier(fiche, fiche.nom)
    return fiche, change


def manque(fiche):
    """Ce qu'il faut encore pour activer la fiche."""
    return [l for ok, l in ((fiche.sigle, "le sigle"), (fiche.logo, "le logo"), (fiche.couleur_principale, "la couleur principale")) if not ok]


@transaction.atomic
def changer_statut(fiche, statut):
    fiche = Universite.objects.select_for_update().get(pk=fiche.pk)
    if statut not in SUITES[fiche.statut]:
        raise Refus("Ce changement de statut n’est pas possible.")
    if statut == S.ACTIVE and manque(fiche):
        raise Refus("Avant d’activer, ajoutez " + ", ".join(manque(fiche)) + ".")
    fiche.statut = statut
    fiche.save(update_fields=["statut", "modifiee_le"])
    return fiche


@transaction.atomic
def poser_image(fiche, quoi, fichier, type_):
    """Remplace (ou retire : fichier vide) le logo ou la bannière ; l'ancien fichier part une fois l'enregistrement fait."""
    fiche = Universite.objects.select_for_update().get(pk=fiche.pk)
    champ = getattr(fiche, quoi)
    ancien, stock = champ.name, champ.storage
    if fichier:
        setattr(fiche, quoi + "_type", type_)
        champ.save(quoi, fichier, save=False)
    else:
        if quoi == "logo" and fiche.statut == S.ACTIVE:
            raise Refus("Une université active garde un logo : remplacez-le au lieu de le retirer.")
        setattr(fiche, quoi, "")
        setattr(fiche, quoi + "_type", "")
    fiche.save(update_fields=[quoi, quoi + "_type", "modifiee_le"])
    if ancien:
        transaction.on_commit(lambda: stock.delete(ancien))
    return fiche


@transaction.atomic
def supprimer(fiche):
    """Seulement une fiche jamais activée ; les comptes ne changent pas, leur nom redevient « sans fiche »."""
    fiche = Universite.objects.select_for_update().get(pk=fiche.pk)
    if fiche.statut != S.PREPARATION:
        raise Refus("Seule une fiche en préparation se supprime. Archivez-la.")
    noms = [(getattr(fiche, q).name, getattr(fiche, q).storage) for q in IMAGES if getattr(fiche, q)]
    fiche.delete()
    transaction.on_commit(lambda: [st.delete(n) for n, st in noms])


# ── Comptes concernés ──
def recensement():
    """(par fiche, sans fiche) : étudiants, comptes de l'université et auditoires de l'année, selon le nom écrit."""
    fiche_de = dict(Appellation.objects.values_list("cle", "universite_id"))
    vide = lambda: {"etudiants": 0, "comptes": 0, "auditoires": 0}  # noqa: E731
    par_fiche, sans, noms = defaultdict(vide), defaultdict(vide), defaultdict(dict)

    def compter(nom, quoi, n):
        cle = fold(nom)
        if not cle:
            return
        pk = fiche_de.get(cle)
        (par_fiche[pk] if pk else sans[cle])[quoi] += n
        if not pk:
            noms[cle][nom.strip()] = noms[cle].get(nom.strip(), 0) + n

    vivants = User.objects.exclude(statut=Statut.SUPPRIME).order_by()
    for nom, n in vivants.filter(role=Role.ETUDIANT).exclude(universite="").values_list("universite").annotate(n=Count("pk")):
        compter(nom, "etudiants", n)
    for uni, org, n in vivants.filter(role=Role.UNIVERSITE).values_list("universite", "organisation").annotate(n=Count("pk")):
        compter(uni or org, "comptes", n)
    for nom, n in Auditoire.objects.filter(year=AcademicYear.current()).order_by().values_list("university").annotate(n=Count("pk")):
        compter(nom, "auditoires", n)
    liste = [{"nom": max(noms[c].items(), key=lambda x: (x[1], x[0]))[0], **v} for c, v in sans.items()]
    return par_fiche, sorted(liste, key=lambda x: (-x["etudiants"] - x["comptes"], x["nom"]))


# ── Images ──
def adresse_image(fiche, quoi, genre=""):
    """Adresse signée, qui change avec l'image. genre « c » : logo encore dans la demande du coordonnateur."""
    f = getattr(fiche, quoi)
    return f"/universites/image/?t={signing.Signer(salt=SALT).sign(f'{genre}{fiche.pk}.{quoi}.{f.name[-12:]}')}" if f else ""


def _de_coordination(pk):
    from .models import Coordination
    return Coordination.objects.filter(pk=pk).first()


def image_de(jeton):
    try:
        pk, quoi, marque = signing.Signer(salt=SALT).unsign(jeton).split(".")
    except (signing.BadSignature, ValueError):
        return None
    fiche = _de_coordination(pk[1:]) if pk.startswith("c") else Universite.objects.filter(pk=pk).first()
    f = getattr(fiche, quoi, None) if fiche and quoi in IMAGES else None
    return (f, getattr(fiche, quoi + "_type")) if f and f.name[-12:] == marque else None
