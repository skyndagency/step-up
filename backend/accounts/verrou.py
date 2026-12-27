"""Verrou d'une ligne, valable aussi sous SQLite où select_for_update est sans effet."""
from django.db.models import F


def verrouiller(qs, champ):
    """Écriture sans effet, à faire en PREMIER dans un bloc transaction.atomic : la requête suivante attend son tour,
    puis lit l'état laissé par la précédente. Une lecture faite avant, dans le même bloc, ferait échouer l'attente."""
    return qs.update(**{champ: F(champ)})
