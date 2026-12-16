from rest_framework.permissions import BasePermission

from . import team
from .models import Role, Statut


class HasRole(BasePermission):
    roles: tuple = ()
    message = "Action non autorisée pour votre rôle."

    def has_permission(self, request, view):
        u = request.user
        if not (u and u.is_authenticated and u.statut == Statut.ACTIF and u.role in self.roles):
            return False
        # Compte Google pas encore complété : seuls « mon compte » et la complétion du profil restent ouverts.
        if not u.profile_completed and not getattr(view, "allow_incomplete_profile", False):
            self.message = "Complétez votre inscription pour accéder à STEP-Up."
            return False
        # Membre d'équipe : organisation active.
        if u.team_of_id and u.team_of.statut != Statut.ACTIF:
            self.message = "L'organisation de ce compte n'est pas active sur STEP-Up."
            return False
        # Tâche exigée : attribuée (membre d'équipe) et non retirée par le super administrateur (tout compte).
        if u.team_of_id or u.disabled_tasks:
            need = team.required(view, request)
            if need and not team.can(u, need):
                self.message = team.deny_message(u, need)
                return False
        return True


class IsActive(HasRole):
    roles = tuple(Role.values)


class IsSuperAdmin(HasRole):
    roles = (Role.SUPERADMIN,)


class IsCoordination(HasRole):
    roles = (Role.COORDINATION, Role.SUPERADMIN)


class IsEntreprise(HasRole):
    roles = (Role.ENTREPRISE,)


class IsEtudiant(HasRole):
    roles = (Role.ETUDIANT,)
