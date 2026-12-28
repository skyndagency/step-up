from accounts.models import Role

from .models import Blocage


def bloques_par(u):
    """Comptes que cette personne a bloqués."""
    return set(Blocage.objects.filter(personne=u).values_list("cible_id", flat=True))


def ont_bloque(u):
    """Comptes qui ont bloqué cette personne."""
    return set(Blocage.objects.filter(cible=u).values_list("personne_id", flat=True))


def blocable(moi, cible):
    """Les comptes de l'administration restent joignables : ils portent les décisions officielles (signaler reste possible)."""
    return bool(cible) and cible.pk != moi.pk and cible.role not in (Role.COORDINATION, Role.SUPERADMIN)
