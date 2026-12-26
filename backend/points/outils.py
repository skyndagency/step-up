"""Lecture des formulaires et droits d'accès des vues Points."""
from datetime import date, time

from rest_framework.views import APIView

from accounts.models import Inscription
from accounts.permissions import IsCoordination, IsEtudiant
from .services import MAX_INT, Refus


class EstMembre(IsEtudiant):
    message = "Réservé aux étudiants membres de STEP-Up."

    def has_permission(self, request, view):
        if not super().has_permission(request, view):
            return False
        if request.user.inscription != Inscription.VALIDEE:
            self.message = "Votre inscription n’est pas encore validée : vos points s’ouvriront juste après."
            return False
        return True


class Membre(APIView):
    permission_classes = [EstMembre]


class Gestion(APIView):
    """Coordination et super administrateur ; un membre d'équipe seulement avec la tâche."""
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.points.view", **{m: "coord.points.manage" for m in ("post", "put", "patch", "delete")}}


class Controle(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.points.scan", "post": "coord.points.scan"}


class Champs:
    """Lit et vérifie un formulaire ; `fin()` refuse avec toutes les erreurs, champ par champ."""

    def __init__(self, data, **defauts):
        self.d = {**defauts, **(data if isinstance(data, dict) else {})}
        self.erreurs = {}

    def erreur(self, k, msg):
        self.erreurs.setdefault(k, msg)

    def texte(self, k, maxi=200, mini=0, msg="Trop court"):
        v = str(self.d.get(k) if self.d.get(k) is not None else "").strip()[:maxi]
        if len(v) < mini:
            self.erreur(k, msg)
        return v

    def choix(self, k, valeurs, defaut):
        return self.d.get(k) if self.d.get(k) in list(valeurs) else defaut

    def entier(self, k, mini=0, maxi=MAX_INT, msg="Nombre invalide", defaut=None, requis=False):
        v = self.d.get(k)
        if v in (None, ""):
            if requis:
                self.erreur(k, msg)
            return defaut
        n = nombre(v)
        if n is None or not mini <= n <= maxi:
            self.erreur(k, msg)
            return defaut
        return n

    def date(self, k):
        v = self.d.get(k)
        if not v or isinstance(v, date):
            return v or None
        try:
            return date.fromisoformat(str(v)[:10])
        except ValueError:
            self.erreur(k, "Date invalide")

    def heure(self, k):
        try:
            return time.fromisoformat(str(self.d.get(k))[:5]) if self.d.get(k) else None
        except ValueError:
            self.erreur(k, "Heure invalide")

    def periode(self, a, b):
        x, y = self.date(a), self.date(b)
        if x and y and y < x:
            self.erreur(b, "La fin est avant le début")
        return x, y

    def fin(self):
        if self.erreurs:
            raise Refus(next(iter(self.erreurs.values())), 422, self.erreurs)


def nombre(v):
    """Entier d'un formulaire, ou None."""
    if isinstance(v, bool):
        return None
    try:
        n = int(v) if not isinstance(v, float) or v.is_integer() else None
    except (TypeError, ValueError, OverflowError):
        return None
    return n if n is not None and abs(n) <= MAX_INT * 10 else None


def ids(liste):
    return sorted({n for n in (nombre(x) for x in (liste if isinstance(liste, list) else [])) if n and n > 0})[:2000]


def trouver(modele, pk, message):
    x = modele.objects.filter(pk=pk).first()
    if not x:
        raise Refus(message, 404)
    return x
