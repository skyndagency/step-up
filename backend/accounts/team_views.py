"""API Équipe : le compte principal (ou un membre qui en a la tâche) invite des sous-utilisateurs
et leur attribue une fonction et des tâches. Le membre accepte par un lien à usage unique.

GET    /api/auth/team/                  membres et invitations en attente
POST   /api/auth/team/                  inviter (email, first_name, last_name, fonction, preset, tasks)
PATCH  /api/auth/team/<id>/             modifier fonction, tâches ou statut (actif / suspendu)
DELETE /api/auth/team/<id>/             retirer de l'équipe
PATCH  /api/auth/team/invites/<id>/     renouveler : nouveau lien, 7 jours de plus
DELETE /api/auth/team/invites/<id>/     annuler une invitation
GET    /api/auth/invitation/<token>/    lire une invitation (public)
POST   /api/auth/invitation/<token>/    accepter : password, password_confirm → compte créé et connecté
"""
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import password_validation
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.utils import timezone
from rest_framework import permissions, status
from rest_framework.response import Response
from rest_framework.views import APIView

from . import team
from .models import Statut, TeamInvite, User, _invite_expiry, _invite_token, audit
from .mot_de_passe import _ecrire, en_fond
from .permissions import HasRole
from .views import _open_session, _tokens_response


MAX_MAILS_PAR_HEURE = 20  # par équipe : au-delà, le lien se transmet à la main


class CanManageTeam(HasRole):
    roles = tuple(team.CATALOG)


def _member(m, manager):
    return {"id": m.pk, "email": m.email, "first_name": m.first_name, "last_name": m.last_name, "fonction": m.fonction,
            "tasks": list(m.tasks or []), "statut": m.statut, "last_login": m.last_login, "date_joined": m.date_joined,
            "manageable": team.can_manage_member(manager, m), "self": m.pk == manager.pk}


def _invite(i):
    return {"id": i.pk, "email": i.email, "first_name": i.first_name, "last_name": i.last_name, "fonction": i.fonction,
            "preset": i.preset, "tasks": list(i.tasks), "invited_by": str(i.invited_by) if i.invited_by else "",
            "created_at": i.created_at, "expires_at": i.expires_at, "expired": i.expired, "token": i.token}


def _envoyer_lien(inv):
    _ecrire(inv, "Rejoindre l’équipe", [
        f"Bonjour {inv.first_name}, {inv.invited_by or inv.owner} vous invite à rejoindre son équipe sur STEP-Up comme « {inv.fonction} ». Ouvrez ce lien pour créer votre accès :",
        "Il est valable 7 jours et ne sert qu’une fois. Ne le transmettez à personne.",
        "Si vous n’attendiez pas cette invitation, ignorez ce message."], f"{settings.SITE_URL}/i/{inv.token}")


def _text(data, key, size):
    return str(data.get(key) or "").strip()[:size]


class TeamView(APIView):
    permission_classes = [CanManageTeam]
    team_tasks = {"get": team.TEAM_MANAGE, "post": team.TEAM_MANAGE}

    def get(self, request):
        org = team.org_of(request.user)
        return Response({
            "members": [_member(m, request.user) for m in org.team_members.order_by("last_name", "first_name")],
            "invites": [_invite(i) for i in org.team_invites.filter(status=TeamInvite.Status.PENDING)],
            "catalog": team.role_tasks(org.role), "mine": team.tasks_of(request.user),
        })

    def post(self, request):
        u, d = request.user, request.data
        org = team.org_of(u)
        from universites.parcours import STAFF_MAX, equipe_pleine
        if equipe_pleine(org):
            return Response({"detail": f"Votre équipe est complète : {STAFF_MAX} personnes et l’adjoint."}, status=status.HTTP_400_BAD_REQUEST)
        email = _text(d, "email", 254).lower()
        first, last = _text(d, "first_name", 150), _text(d, "last_name", 150)
        if not email or "@" not in email:
            return Response({"email": ["Adresse e-mail invalide."]}, status=status.HTTP_400_BAD_REQUEST)
        if User.objects.filter(email__iexact=email).exists():
            return Response({"email": ["Un compte STEP-Up existe déjà avec cette adresse e-mail."]}, status=status.HTTP_400_BAD_REQUEST)
        if TeamInvite.objects.filter(email__iexact=email, status=TeamInvite.Status.PENDING, expires_at__gt=timezone.now()).exists():
            return Response({"email": ["Une invitation est déjà en attente pour cette adresse."]}, status=status.HTTP_400_BAD_REQUEST)
        if not first or not last:
            return Response({"last_name": ["Indiquez le prénom et le nom."]}, status=status.HTTP_400_BAD_REQUEST)
        try:
            tasks = team.clean_tasks(u, d.get("tasks"))
        except ValueError as e:
            return Response({"tasks": [str(e)]}, status=status.HTTP_400_BAD_REQUEST)
        inv = TeamInvite.objects.create(owner=org, invited_by=u, email=email, first_name=first, last_name=last, tasks=tasks,
                                        fonction=_text(d, "fonction", 120) or "Fonction personnalisée", preset=_text(d, "preset", 40))
        audit(request, "Membre invité", f"{first} {last}", f"{inv.fonction} · {len(tasks)} tâche(s)")
        mailed = settings.EMAIL_ACTIF and org.team_invites.filter(created_at__gte=timezone.now() - timedelta(hours=1)).count() <= MAX_MAILS_PAR_HEURE
        if mailed:
            en_fond(_envoyer_lien, inv)
        return Response({**_invite(inv), "mailed": mailed}, status=status.HTTP_201_CREATED)


class TeamMemberView(APIView):
    permission_classes = [CanManageTeam]
    team_tasks = {"patch": team.TEAM_MANAGE, "delete": team.TEAM_MANAGE}

    def _get(self, request, pk):
        m = User.objects.filter(pk=pk, team_of=team.org_of(request.user)).first()
        if m is None:
            return None, Response({"detail": "Membre introuvable."}, status=status.HTTP_404_NOT_FOUND)
        if not team.can_manage_member(request.user, m):
            return None, Response({"detail": "Ce membre a des tâches que vous n'avez pas : seul un responsable plus large peut le modifier."},
                                  status=status.HTTP_403_FORBIDDEN)
        return m, None

    def patch(self, request, pk):
        m, err = self._get(request, pk)
        if err:
            return err
        d, fields = request.data, []
        if "tasks" in d:
            try:
                m.tasks = team.clean_tasks(request.user, d.get("tasks"))
            except ValueError as e:
                return Response({"tasks": [str(e)]}, status=status.HTTP_400_BAD_REQUEST)
            fields.append("tasks")
        if "fonction" in d:
            m.fonction = _text(d, "fonction", 120) or m.fonction
            fields.append("fonction")
        if "statut" in d:
            if d["statut"] not in (Statut.ACTIF, Statut.SUSPENDU):
                return Response({"statut": ["Statut inconnu."]}, status=status.HTTP_400_BAD_REQUEST)
            m.statut = d["statut"]
            fields.append("statut")
            if m.statut == Statut.SUSPENDU:
                for s in m.sessions.filter(ended_at__isnull=True):
                    s.end("Accès suspendu par l'équipe")
        if fields:
            m.save(update_fields=fields)
            audit(request, "Membre modifié", m, ", ".join(fields))
        return Response(_member(m, request.user))

    def delete(self, request, pk):
        m, err = self._get(request, pk)
        if err:
            return err
        label = f"{m.get_full_name()} <{m.email}>"
        m.delete()
        audit(request, "Membre retiré de l'équipe", label)
        return Response(status=status.HTTP_204_NO_CONTENT)


class TeamInviteView(APIView):
    permission_classes = [CanManageTeam]
    team_tasks = {"patch": team.TEAM_MANAGE, "delete": team.TEAM_MANAGE}

    def _get(self, request, pk):
        return TeamInvite.objects.filter(pk=pk, owner=team.org_of(request.user), status=TeamInvite.Status.PENDING).first()

    def patch(self, request, pk):
        inv = self._get(request, pk)
        if inv is None:
            return Response({"detail": "Invitation introuvable."}, status=status.HTTP_404_NOT_FOUND)
        inv.token, inv.expires_at = _invite_token(), _invite_expiry()
        inv.save(update_fields=["token", "expires_at"])
        audit(request, "Invitation renouvelée", inv.email)
        return Response(_invite(inv))

    def delete(self, request, pk):
        inv = self._get(request, pk)
        if inv is None:
            return Response({"detail": "Invitation introuvable."}, status=status.HTTP_404_NOT_FOUND)
        inv.status = TeamInvite.Status.REVOKED
        inv.save(update_fields=["status"])
        audit(request, "Invitation annulée", inv.email)
        return Response(status=status.HTTP_204_NO_CONTENT)


class InvitationView(APIView):
    """Lien d'invitation (public) : lecture puis acceptation avec choix du mot de passe."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def _find(self, token):
        inv = TeamInvite.objects.select_related("owner").filter(token=token).first()
        if inv is None:
            return None, "Lien d'invitation invalide ou renouvelé."
        if inv.status == TeamInvite.Status.ACCEPTED:
            return None, "Cette invitation a déjà été utilisée. Connectez-vous avec votre adresse e-mail."
        if inv.status != TeamInvite.Status.PENDING:
            return None, "Cette invitation a été annulée."
        if inv.expired:
            return None, "Cette invitation a expiré. Demandez-en une nouvelle."
        if inv.owner.statut != Statut.ACTIF:
            return None, "L'organisation qui vous invite n'est pas active."
        return inv, None

    def get(self, request, token):
        inv, err = self._find(token)
        if err:
            return Response({"detail": err}, status=status.HTTP_404_NOT_FOUND)
        return Response({"email": inv.email, "first_name": inv.first_name, "last_name": inv.last_name, "fonction": inv.fonction,
                         "organisation": str(inv.owner), "role": inv.owner.role, "tasks": inv.tasks,
                         "invited_by": str(inv.invited_by) if inv.invited_by else str(inv.owner)})

    def post(self, request, token):
        inv, err = self._find(token)
        if err:
            return Response({"detail": err}, status=status.HTTP_404_NOT_FOUND)
        pw, pw2 = request.data.get("password") or "", request.data.get("password_confirm")
        if pw2 is not None and pw != pw2:
            return Response({"password_confirm": ["Les deux mots de passe ne correspondent pas."]}, status=status.HTTP_400_BAD_REQUEST)
        owner = inv.owner
        member = User(email=inv.email, first_name=inv.first_name, last_name=inv.last_name, role=owner.role, statut=Statut.ACTIF,
                      organisation=owner.organisation, universite=owner.universite, pays=owner.pays, ville=owner.ville,
                      team_of=owner, fonction=inv.fonction, tasks=list(inv.tasks))
        try:
            password_validation.validate_password(pw, member)
        except DjangoValidationError as e:
            return Response({"password": list(e.messages)}, status=status.HTTP_400_BAD_REQUEST)
        member.set_password(pw)
        with transaction.atomic():
            # L'invitation est prise en premier : deux envois simultanés ne créent qu'un compte.
            if not TeamInvite.objects.filter(pk=inv.pk, token=token, status=TeamInvite.Status.PENDING).update(status=TeamInvite.Status.ACCEPTED, accepted_at=timezone.now()):
                return Response({"detail": "Cette invitation a déjà été utilisée. Connectez-vous avec votre adresse e-mail."}, status=status.HTTP_409_CONFLICT)
            if User.objects.filter(email__iexact=inv.email).exists():
                transaction.set_rollback(True)
                return Response({"detail": "Un compte existe déjà avec cette adresse e-mail."}, status=status.HTTP_409_CONFLICT)
            member.last_login = timezone.now()
            member.save()
        audit(request, "Invitation acceptée", member, member.fonction, actor=member)
        return _tokens_response(member, http_status=status.HTTP_201_CREATED, session=_open_session(request, member))
