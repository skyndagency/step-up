"""Espace privé d'une université (docs/universites.md, « Espace privé et partie commune »).

Toute comparaison d'universités passe par ici : deux écritures désignent la même université si elles ne diffèrent que par les
accents, les majuscules ou la ponctuation, ou si elles mènent à la même fiche (« UNIKIN » et « Université de Kinshasa »)."""
from django.db.models import Q

from accounts.models import Inscription, Role, User
from auditoires.models import fold
from .models import Appellation


def cles(nom):
    """Formes comparables de tous les noms de cette université."""
    k = fold(nom)
    if not k:
        return frozenset()
    return frozenset(Appellation.objects.filter(universite__appellations__cle=k).values_list("cle", flat=True)) | {k}


def groupe(nom):
    """Fonction « ce nom est-il celui de cette université ? » : une seule lecture en base pour toute une liste."""
    ici = cles(nom)
    return lambda autre: fold(autre) in ici


def meme(a, b):
    ka, kb = fold(a), fold(b)
    return bool(ka and kb) and (ka == kb or kb in cles(a))


def ecritures(nom):
    """Noms de cette université tels qu'ils sont écrits dans les comptes et sur sa fiche."""
    ici = cles(nom)
    if not ici:
        return []
    ecrits = {nom.strip(), *Appellation.objects.filter(cle__in=ici).values_list("nom", flat=True)}
    for champ in ("universite", "organisation"):
        qs = User.objects.exclude(**{champ: ""})
        qs = qs.filter(role=Role.UNIVERSITE) if champ == "organisation" else qs
        ecrits |= {n.strip() for n in qs.order_by().values_list(champ, flat=True).distinct() if fold(n) in ici}
    return sorted({n.lower(): n for n in ecrits}.values())


def filtre(champ, nom):
    """Filtre de base de données : lignes dont ce champ désigne cette université. Nom vide : lignes sans université."""
    q = Q(**{champ: ""}) if not (nom or "").strip() else Q(**{champ + "__iexact": nom.strip()})
    for n in ecritures(nom or ""):
        q |= Q(**{champ + "__iexact": n})
    return q


def entre(u):
    """L'espace privé s'ouvre à un étudiant quand son inscription est validée : jusque-là, son université n'est que déclarée."""
    return u.role != Role.ETUDIANT or u.inscription == Inscription.VALIDEE


REFUS_ETUDIANT = "Votre université est confirmée avec votre inscription. Pour en changer, écrivez à STEP-Up."
REFUS_COMPTE = "Le nom de l’université ouvre son espace privé : seul STEP-Up peut le changer."


def refus_de_changer(u, nouveau, champ="universite"):
    """Message de refus, ou "" : un compte ne passe pas de lui-même dans l'espace d'une autre université."""
    ancien = getattr(u, champ)
    if (nouveau or "").strip() == ancien.strip() or meme(ancien, nouveau):
        return ""
    if u.role == Role.UNIVERSITE:
        return REFUS_COMPTE
    if u.role == Role.ETUDIANT and champ == "universite" and ancien.strip() and u.inscription == Inscription.VALIDEE:
        return REFUS_ETUDIANT
    return ""
