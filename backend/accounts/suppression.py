"""Suppression d'un compte étudiant (règle décidée le 27/12/2026, expliquée dans confidentialite.html).

POST /api/auth/account/delete/   password (ou, pour un compte Google sans mot de passe, confirm = son adresse e-mail)

· Effacé tout de suite : identité, coordonnées, CV, photos, pièces, candidatures, notifications, sessions.
· Gardé sans le nom : paiements, billets, points, participation aux élections. La ligne du compte reste, vidée (« Compte supprimé »).
· Gardé avec le nom : les stages déjà cotés. Ils passent sur une fiche d'archive séparée, sans e-mail ni accès, et sans aucun
  lien avec la ligne vidée : on ne peut pas retrouver, par le stage, à qui étaient les paiements.
Un compte d'université, d'entreprise ou d'équipe fait seulement l'objet d'une demande : d'autres personnes en dépendent.

Toute nouvelle table liée à un compte doit être classée ici : tests_suppression.py le vérifie.
"""
import re
import uuid
from datetime import datetime, timedelta

from django.apps import apps
from django.contrib.auth.hashers import make_password
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework import status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from .models import AuditLog, AuthEvent, Role, Statut, User, audit
from .permissions import IsActive

# Lignes effacées avec le compte.
EFFACER = """universites.ChefNomme.etudiant accounts.PhotoProfil.user accounts.UserSession.user accounts.AuthEvent.user notifications.Device.user notifications.AdresseMail.user notifications.Notification.user notifications.Notification.actor
jobs.Application.student jobs.Appointment.student cv.CV.user cv.CVPhoto.user cv.CVProposal.user cohorte.Dossier.user cohorte.MemberCard.user
auditoires.ChefCandidature.student auditoires.Membership.student auditoires.JoinRequest.student auditoires.CommuniqueRead.student auditoires.StaffMessage.author rendezvous.RendezVous.student
campagnes.ActivationRequest.student stages.StageRequest.student stages.Internship.student stages.StageCode.student
news.NewsRead.user news.NewsComment.author valve.NoticeSeen.user moderation.Blocage.personne moderation.Blocage.cible""".split()
# Lignes gardées, désormais au nom de « Compte supprimé ».
GARDER = """paiements.Payment.user paiements.Ticket.user elections.Candidate.user elections.Voter.user elections.Access.user elections.EnrolCode.used_by
points.Profil.user points.Profil.parrain points.MissionParticipant.membre points.Pointage.membre points.Information.membre points.Ajustement.membre
points.Candidature.membre points.SeanceBeneficiaire.membre points.Conversion.membre points.Mouvement.membre points.Attente.membre
sondages.Participation.user campagnes.CampaignSignup.user messaging.Message.sender news.NewsLike.user news.PollVote.user news.Share.user token_blacklist.OutstandingToken.user""".split()
DEMANDE = "Suppression de compte demandée"


class Impossible(Exception):
    """Suppression refusée pour le moment, avec la raison à afficher."""


def _lignes(cle, user):
    modele, champ = cle.rsplit(".", 1)
    return apps.get_model(modele).objects.filter(**{champ: user})


def _fichiers(user):
    """Fichiers à effacer du disque (une suppression en masse ne les efface pas d'elle-même)."""
    from cohorte.models import Piece
    lots = (Piece.objects.filter(dossier__user=user), user.cv_photos.all())
    return [x.file for lot in lots for x in lot if x.file] + [c.photo for c in user.candidatures_election.all() if c.photo]


def _archiver_stages(user):
    """Stages déjà cotés et transmis : l'université en a besoin comme document officiel."""
    cotes = [i for i in user.internships.all() if i.cotation.get("status") in ("transmitted_locked", "unlocked") or i.cotation.get("transmitted_at")]
    if not cotes:
        return
    archive = User.objects.create(email=f"archive-{uuid.uuid4().hex}@stepup.invalid", password=make_password(None), role="", statut=Statut.SUPPRIME, is_active=False,
                                  first_name=user.first_name, last_name=user.last_name, postnom=user.postnom, universite=user.universite, niveau=user.niveau,
                                  filiere=user.filiere, promotion=user.promotion, vacation=user.vacation,
                                  # Date neutre : l'heure de la suppression relierait l'archive à la ligne vidée.
                                  date_joined=timezone.make_aware(datetime(min(i.debut.year if i.debut else timezone.localdate().year for i in cotes), 1, 1, 12)))
    user.stage_codes.filter(pk__in=[i.code_id for i in cotes if i.code_id]).update(student=archive, uses=[], locked_application=None)
    user.internships.filter(pk__in=[i.pk for i in cotes]).update(student=archive)


def _elections(user):
    for c in user.candidatures_election.select_related("post__election"):
        phase = c.post.election.phase()
        if phase in ("preparation", "candidatures", "campagne"):
            c.delete()
        else:  # les bulletins désignent le candidat par son numéro : la ligne reste, vidée
            type(c).objects.filter(pk=c.pk).update(photo="", photo_type="", slogan="", programme="", youtube_id="", note="")
    user.election_voters.update(token_reveal="")


def _sans_nom(user):
    """Remplace, dans un texte libre, tout ce qui désigne la personne. Un homonyme existe : son nom reste, les autres repères partent."""
    from cv.models import CV
    p, n, m = user.first_name.strip(), user.last_name.strip(), user.postnom.strip()
    reperes = [user.email, user.matricule, user.su_id, *CV.objects.filter(user=user).values_list("slug", flat=True)]
    if not User.objects.filter(first_name__iexact=p, last_name__iexact=n).exclude(pk=user.pk).exclude(statut=Statut.SUPPRIME).exists() and p and n:
        reperes += [f"{p} {n} {m}", f"{p} {m} {n}", f"{n} {m} {p}", f"{m} {n} {p}", f"{p} {n}", f"{n} {p}", f"{p} {n[0]}."]
    reperes = sorted({" ".join(str(x or "").split()) for x in reperes} - {""}, key=len, reverse=True)
    motif = re.compile(r"(?<![\w.+-])(?:" + "|".join(map(re.escape, reperes)) + r")(?![\w-])", re.I)
    return reperes, lambda t: motif.sub("Compte supprimé", t)


def _expurger(user):
    """Journal, messages automatiques et notifications des autres personnes : la ligne reste, sans le nom."""
    reperes, sans = _sans_nom(user)
    AuditLog.objects.filter(actor=user).update(ip=None, actor=None)
    from messaging.models import Message
    from notifications.models import Notification
    from points.models import Attente
    for qs, champs in ((AuditLog.objects, ("target", "detail")), (Message.objects.filter(sender__isnull=True), ("subject", "body")),
                       (Notification.objects, ("title", "body")), (Attente.objects, ("motif",))):
        ou = Q()
        for c in champs:
            for r in reperes:
                ou |= Q(**{c + "__icontains": r})
        for x in qs.filter(ou):
            avant = [getattr(x, c) for c in champs]
            for c, t in zip(champs, avant):
                setattr(x, c, sans(t)[:x._meta.get_field(c).max_length])
            if avant != [getattr(x, c) for c in champs]:
                x.save(update_fields=list(champs))
    AuthEvent.objects.filter(email__iexact=user.email).delete()


def _points(user):
    from points.models import Profil
    if user.points_conversions.filter(statut="EN_ATTENTE").exists():
        raise Impossible("Un échange de points attend encore son paiement. Attendez-le ou annulez-le, puis supprimez votre compte.")
    user.points_conversions.update(numero_mm="", operateur="")
    Profil.objects.filter(user=user).update(mm_numero="", mm_operateur="", code=None)
    user.points_attente.filter(verse_le__isnull=True).delete()


def supprimer(user):
    """Applique la règle à un compte étudiant. Tout ou rien."""
    from auditoires.models import Auditoire
    from cohorte.flow import retenir_su_id
    from notifications.views import notify_users
    if user.role != Role.ETUDIANT:
        raise Impossible("Seul un compte étudiant peut être supprimé ainsi.")
    with transaction.atomic():
        # Écriture d'abord : deux demandes simultanées passent l'une après l'autre.
        if not User.objects.filter(pk=user.pk, role=Role.ETUDIANT).update(statut=Statut.SUPPRIME):
            raise Impossible("Ce compte est déjà supprimé.")
        if any(c.status == "approved" and c.post.election.phase() == "vote" for c in user.candidatures_election.select_related("post__election")):
            raise Impossible("Vous êtes candidat à une élection dont le vote est en cours. Vous pourrez supprimer votre compte dès la fin du vote.")
        email, fichiers = user.email, _fichiers(user)
        _archiver_stages(user)
        _elections(user)
        _points(user)
        _expurger(user)
        retenir_su_id(user.su_id)
        orphelins = list(Auditoire.objects.filter(chef=user))
        Auditoire.objects.filter(chef=user).update(chef=None)
        for cle in EFFACER:
            _lignes(cle, user).delete()
        user.received_messages.filter(sender__isnull=True, recipients=user).exclude(recipients__in=User.objects.exclude(pk=user.pk)).delete()  # messages automatiques reçus par cette seule personne
        user.payments.update(phone="", note="")
        user.signalements_recus.update(extrait="")
        user.signalements.update(detail="")
        user.campaign_signups.update(birth_date=None)
        for m2m in (user.scan_activities, user.observed_elections):
            m2m.clear()
        vide = {f.name: "" for f in User._meta.concrete_fields if f.get_internal_type() == "CharField" and f.name not in ("password", "statut", "matricule")}
        User.objects.filter(pk=user.pk).update(**{
            **vide, "email": f"supprime-{user.pk}@stepup.invalid", "password": make_password(None), "first_name": "Compte", "last_name": "supprimé",
            "role": "", "statut": Statut.SUPPRIME, "is_active": False, "matricule": None, "inscription": "validee", "inscription_at": None, "inscription_by": None,
            "cp_validated_at": None, "last_login": None, "locked_until": None, "failed_logins": 0, "tasks": [], "disabled_tasks": []})
        transaction.on_commit(lambda: [_effacer_fichier(f) for f in fichiers])
        if orphelins:
            staff = User.objects.filter(role__in=[Role.COORDINATION, Role.SUPERADMIN], statut=Statut.ACTIF)
            notify_users(staff, "valve", "Auditoire sans chef de promotion", ", ".join(a.name for a in orphelins)[:500], "#/coord/auditoires")
    return email


def _effacer_fichier(f):
    import logging
    try:
        f.storage.delete(f.name)
    except OSError:
        logging.getLogger(__name__).error("Fichier d'un compte supprimé resté sur le disque : %s", f.name)


def _adieu(email):
    from .mot_de_passe import _ecrire
    _ecrire(User(email=email), "Votre compte est supprimé", [
        "Bonjour, votre compte STEP-Up vient d’être supprimé, comme vous l’avez demandé. Vous ne pouvez plus vous y connecter.",
        "Si ce n’est pas vous, contactez tout de suite la Coordination STEP-Up."])


class AccountDeleteView(APIView):
    permission_classes = [IsActive]
    allow_incomplete_profile = True
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "account_delete"

    def post(self, request):
        from django.conf import settings
        from .mot_de_passe import en_fond
        u, d = request.user, request.data if isinstance(request.data, dict) else {}
        if u.has_usable_password():
            if not u.check_password(str(d.get("password") or "")[:128]):
                return Response({"password": ["Mot de passe incorrect."]}, status=status.HTTP_400_BAD_REQUEST)
        elif str(d.get("confirm") or "").strip().lower() != u.email.lower():
            return Response({"confirm": ["Saisissez exactement l’adresse e-mail de votre compte."]}, status=status.HTTP_400_BAD_REQUEST)
        if u.role != Role.ETUDIANT:
            return self.demander(request, u)
        try:
            email = supprimer(u)
        except Impossible as e:
            return Response({"detail": str(e)}, status=status.HTTP_409_CONFLICT)
        AuditLog.objects.create(action="Compte supprimé par son titulaire", target="Compte supprimé")
        if settings.EMAIL_ACTIF:
            en_fond(_adieu, email)
        resp = Response({"deleted": True, "detail": "Votre compte est supprimé."})
        c = settings.REFRESH_COOKIE
        resp.delete_cookie(c["key"], path=c["path"])
        return resp

    def demander(self, request, u):
        from notifications.views import notify_users
        if not AuditLog.objects.filter(action=DEMANDE, actor=u, at__gte=timezone.now() - timedelta(days=1)).exists():
            audit(request, DEMANDE, u, u.get_role_display())
            admins = User.objects.filter(statut=Statut.ACTIF).filter(Q(role=Role.SUPERADMIN, team_of__isnull=True) | Q(pk=u.team_of_id or 0)).exclude(pk=u.pk)
            notify_users(admins, "compte", "Demande de suppression de compte", f"{u} · {u.get_role_display()}", "#/", actor=u)
        return Response({"deleted": False, "detail": "Votre demande est transmise à l’administration de STEP-Up. D’autres personnes dépendent de ce compte : elle vous répondra avant de le supprimer."},
                        status=status.HTTP_202_ACCEPTED)
