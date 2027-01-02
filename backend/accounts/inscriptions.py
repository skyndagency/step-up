"""Validation des inscriptions étudiantes par la Coordination.

Un étudiant inscrit en ligne attend la validation (inscription = « attente ») : il peut se connecter et
compléter son profil, mais n'a pas encore de matricule STEP-Up. Dès que la Coordination, l'administrateur
ou un membre d'équipe ayant la tâche « coord.insc.validate » accepte, le matricule est attribué
automatiquement et l'étudiant est notifié.
Exception : inscrit (ou rattaché) par une campagne ouverte, Coordination ou CP, l'étudiant est validé aussitôt.

GET  /api/auth/inscriptions/?statut=attente|refusee|validee&q=   liste (Coordination)
POST /api/auth/inscriptions/<id>/  {action: accepter | refuser, note?}
POST /api/auth/inscriptions/lot/   {ids: [...]}                  accepter plusieurs inscriptions
POST /api/auth/inscription/reexamen/                               l'étudiant refusé redemande l'examen
"""
from django.db import transaction
from django.db.models import F, Q
from django.utils import timezone
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from . import team
from .models import Inscription, Role, Statut, User, audit
from .permissions import IsActive, IsCoordination
from .photo import adresse
from .verrou import verrouiller

LINK = "#/coord/inscriptions"


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def pending_count():
    return User.objects.filter(role=Role.ETUDIANT, inscription=Inscription.ATTENTE).count()


def validators():
    """Comptes qui valident : Coordination et super administrateur actifs ; membres d'équipe seulement avec la tâche."""
    out = []
    for u in User.objects.filter(role__in=[Role.COORDINATION, Role.SUPERADMIN], statut=Statut.ACTIF).select_related("team_of"):
        if team.can(u, "coord.insc.view"):
            out.append(u)
    return out


def notify_staff(student):
    """Une seule notification non lue par validateur, mise à jour avec le nombre d'inscriptions en attente."""
    from notifications.models import Notification
    from notifications.views import notify_users
    n = pending_count()
    if not n:
        return
    title = "Inscription étudiante à valider" if n == 1 else f"{n} inscriptions étudiantes à valider"
    body = f"Dernière : {student.get_full_name() or student.email}" + (f" · {student.universite}" if student.universite else "")
    fresh = []
    for u in validators():
        old = Notification.objects.filter(user=u, link=LINK, read_at__isnull=True).first()
        if old:
            old.title, old.body, old.actor = title, body, student
            old.save(update_fields=["title", "body", "actor"])
        else:
            fresh.append(u)
    if fresh:
        notify_users(fresh, "compte", title, body, LINK, actor=student)


def _relire(student):
    """Compte réservé puis relu (bloc atomic) : deux décisions simultanées passent l'une après l'autre."""
    verrouiller(User.objects.filter(pk=student.pk), "inscription")
    student.refresh_from_db(fields=["inscription", "matricule", "inscription_note", "inscription_source", "inscription_at", "inscription_by"])


def validate(student, by=None, source="coordination"):
    """Accepte l'inscription : le matricule est attribué (User.save) et l'étudiant est notifié. Sans effet si déjà validée."""
    if student.role != Role.ETUDIANT or student.inscription == Inscription.VALIDEE:
        return False
    from notifications.views import notify_users
    with transaction.atomic():
        _relire(student)
        if student.inscription == Inscription.VALIDEE:
            return False  # validée entre-temps par quelqu'un d'autre : un seul matricule, une seule notification
        student.inscription, student.inscription_note = Inscription.VALIDEE, ""
        student.inscription_source, student.inscription_at, student.inscription_by = source, timezone.now(), by
        student.save()
    via = " lors de la campagne" if source == "campagne" else " par la Coordination"
    notify_users([student], "compte", "Votre inscription est validée",
                 f"Bienvenue sur STEP-Up ! Votre inscription a été validée{via}. Votre matricule STEP-Up : {student.matricule}. "
                 "Ajoutez votre photo de profil, puis contactez votre CP pour une seconde validation et demandez votre carte de membre.",
                 "#/tableau", actor=by)
    return True


def confirm_cp(student, by=None):
    """Seconde validation : le CP accepte l'étudiant dans le groupe de son auditoire. Le matricule est définitif."""
    if student.role != Role.ETUDIANT or student.cp_validated_at:
        return False
    from notifications.views import notify_users
    student.cp_validated_at = timezone.now()
    student.save(update_fields=["cp_validated_at"])
    notify_users([student], "compte", "Inscription confirmée par votre CP",
                 f"Votre chef de promotion a confirmé votre inscription. Votre matricule {student.matricule or ''} est définitif.", "#/tableau", actor=by)
    from points.services import apres_cp
    apres_cp(student)  # invitation : le point du parrain passe au vert
    return True


def refuse(student, by, note):
    """Refuse l'inscription et prévient l'étudiant. Sans effet si elle vient d'être validée."""
    from notifications.views import notify_users
    with transaction.atomic():
        _relire(student)
        if student.inscription == Inscription.VALIDEE:
            return False
        student.inscription, student.inscription_note = Inscription.REFUSEE, note
        student.inscription_source, student.inscription_at, student.inscription_by = "coordination", timezone.now(), by
        student.save(update_fields=["inscription", "inscription_note", "inscription_source", "inscription_at", "inscription_by"])
    notify_users([student], "compte", "Votre inscription n'a pas été validée",
                 f"Motif : {note.rstrip('.')}. Corrigez votre profil, puis demandez un nouvel examen.", "#/profil", actor=by)
    return True


def row(u):
    return {"id": u.id, "name": u.get_full_name(), "email": u.email, "telephone": u.telephone, "universite": u.universite,
            "filiere": u.filiere, "niveau": u.niveau, "vacation": u.vacation, "ville": u.ville, "pays": u.pays,
            "date_joined": u.date_joined, "profile_completed": u.profile_completed, "inscription": u.inscription,
            "note": u.inscription_note, "at": u.inscription_at, "source": u.inscription_source, "matricule": u.matricule,
            "by": str(u.inscription_by) if u.inscription_by_id else "", "photo": adresse(u)}


class InscriptionListView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.insc.view"}

    def get(self, request):
        st = request.query_params.get("statut") or Inscription.ATTENTE
        if st not in Inscription.values:
            return refus("Statut inconnu.")
        qs = User.objects.filter(role=Role.ETUDIANT, inscription=st).select_related("inscription_by", "photo_profil")
        q = str(request.query_params.get("q") or "").strip()
        if q:
            qs = qs.filter(Q(first_name__icontains=q) | Q(last_name__icontains=q) | Q(email__icontains=q)
                           | Q(universite__icontains=q) | Q(telephone__icontains=q) | Q(matricule__iexact=q))
        qs = qs.order_by("date_joined" if st == Inscription.ATTENTE else F("inscription_at").desc(nulls_last=True))
        counts = {s: User.objects.filter(role=Role.ETUDIANT, inscription=s).count() for s in (Inscription.ATTENTE, Inscription.REFUSEE)}
        return Response({"results": [row(u) for u in qs[:300]], "counts": counts})


class InscriptionDecideView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.insc.validate"}

    def post(self, request, pk):
        u = User.objects.filter(pk=pk, role=Role.ETUDIANT).first()
        if not u:
            return refus("Étudiant introuvable.", status.HTTP_404_NOT_FOUND)
        action = str(request.data.get("action") or "")
        if action == "accepter":
            if not validate(u, by=request.user):
                return refus("Cette inscription est déjà validée.", status.HTTP_409_CONFLICT)
            audit(request, "Inscription validée", u, f"matricule {u.matricule}")
            return Response(row(u))
        if action == "refuser":
            note = str(request.data.get("note") or "").strip()[:300]
            if len(note) < 5:
                return refus("Indiquez le motif du refus : l'étudiant le recevra.")
            if not refuse(u, request.user, note):
                return refus("Cette inscription est déjà validée : suspendez le compte si nécessaire.", status.HTTP_409_CONFLICT)
            audit(request, "Inscription refusée", u, note)
            return Response(row(u))
        return refus("Action inconnue.")


class InscriptionBatchView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.insc.validate"}

    def post(self, request):
        ids = [int(i) for i in (request.data.get("ids") or []) if str(i).isdigit()][:300]
        done = 0
        for u in User.objects.filter(pk__in=ids, role=Role.ETUDIANT, inscription=Inscription.ATTENTE):
            if validate(u, by=request.user):
                done += 1
        if done:
            audit(request, "Inscriptions validées par lot", f"{done} étudiant(s)")
        return Response({"done": done})


class ReexamenView(APIView):
    """L'étudiant dont l'inscription a été refusée, après correction de son profil, redemande l'examen."""
    permission_classes = [IsActive]

    def post(self, request):
        u = request.user
        if u.role != Role.ETUDIANT or u.inscription != Inscription.REFUSEE:
            return refus("Aucune inscription refusée à réexaminer.")
        u.inscription = Inscription.ATTENTE
        u.save(update_fields=["inscription"])
        audit(request, "Nouvel examen d'inscription demandé", u, actor=u)
        notify_staff(u)
        from .serializers import UserSerializer
        return Response({"user": UserSerializer(u).data})
