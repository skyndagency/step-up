"""Verrou d'une ligne, valable aussi sous SQLite où select_for_update est sans effet."""
import hashlib

from django.db import connection
from django.db.models import F


def verrouiller(qs, champ):
    """Écriture sans effet, à faire en PREMIER dans un bloc transaction.atomic : la requête suivante attend son tour,
    puis lit l'état laissé par la précédente. Une lecture faite avant, dans le même bloc, ferait échouer l'attente."""
    return qs.update(**{champ: F(champ)})


def chacun_son_tour(*cle):
    """File d'attente pour une opération sans ligne à réserver (numéro suivant, première demande) : à appeler avant de lire,
    dans un bloc transaction.atomic. Le tour passe à la fin du bloc. SQLite n'écrit déjà qu'une opération à la fois."""
    if connection.vendor == "postgresql":
        n = int.from_bytes(hashlib.sha256("|".join(map(str, cle)).encode()).digest()[:8], "big", signed=True)
        with connection.cursor() as c:
            c.execute("SELECT pg_advisory_xact_lock(%s)", [n])
