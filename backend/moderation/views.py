"""API : signaler, bloquer, traiter les signalements.

POST   /api/moderation/signaler/            {type, id, motif, detail, bloquer}
GET    /api/moderation/blocages/            personnes que j'ai bloquées
POST   /api/moderation/blocages/            {type, id}  bloque l'auteur de ce contenu
DELETE /api/moderation/blocages/<id>/       débloquer
GET    /api/moderation/signalements/?statut=ouvert | traite     Coordination, super administrateur
POST   /api/moderation/signalements/<id>/   {action: retirer | classer | suspendre, note}
"""
from django.db import IntegrityError, transaction
from django.db.models import F
from django.utils import timezone
from rest_framework import status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, Statut, User, audit
from accounts.permissions import IsActive, IsCoordination
from notifications.views import notify_users

from .models import MOTIFS, STATUTS, TYPES, Blocage, Signalement
from .services import blocable


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def contenu(u, type_, pk):
    """(auteur, extrait) d'un contenu que cette personne peut voir ; None sinon."""
    if not str(pk).isdigit():
        return None
    if type_ == "message":
        from messaging.models import Message
        m = Message.objects.filter(pk=pk, recipients=u).select_related("sender").first()
        return (m.sender, f"{m.subject}\n{m.body}") if m and m.sender_id else None
    if type_ == "commentaire":
        from news.models import NewsComment
        c = NewsComment.objects.filter(pk=pk, removed_at__isnull=True, news__status="publie").select_related("author").first()
        return (c.author, c.body) if c else None
    if type_ == "communique":
        from auditoires.models import Communique
        c = Communique.objects.filter(pk=pk, auditoire__memberships__student=u).select_related("author").first()
        return (c.author, "\n".join(x for x in (c.title, c.text, c.file_name) if x)) if c and c.author_id else None
    if type_ == "staff":
        from auditoires.services import in_staff, membership_of
        m = membership_of(u)
        x = m.auditoire.staff_messages.filter(pk=pk).select_related("author").first() if in_staff(m) else None
        return (x.author, x.text) if x else None
    return None


def bloquer(moi, cible):
    try:
        with transaction.atomic():
            Blocage.objects.get_or_create(personne=moi, cible=cible)
    except IntegrityError:
        pass  # deux envois en même temps : déjà bloqué


def nom(u):
    return (u.get_full_name() or u.organisation or "").strip() if u else ""


class SignalerView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "valve"

    def post(self, request):
        u, d = request.user, request.data
        type_, motif = str(d.get("type") or ""), str(d.get("motif") or "")
        if type_ not in TYPES:
            return refus("Type de contenu inconnu.")
        if motif not in MOTIFS:
            return refus("Choisissez une raison.")
        x = contenu(u, type_, d.get("id"))
        if not x:
            return refus("Contenu introuvable.", status.HTTP_404_NOT_FOUND)
        cible, extrait = x
        if cible.pk == u.pk:
            return refus("Ce contenu est le vôtre.")
        detail = str(d.get("detail") or "").strip()[:500]
        if motif == "autre" and len(detail) < 5:
            return refus("Expliquez en quelques mots ce qui ne va pas.")
        valeurs = {"cible": cible, "extrait": extrait[:600], "motif": motif, "detail": detail}
        try:
            with transaction.atomic():
                s, neuf = Signalement.objects.update_or_create(auteur=u, type=type_, objet=int(d["id"]), statut="ouvert", defaults=valeurs)
        except IntegrityError:
            neuf = False
        bloque = bool(d.get("bloquer")) and blocable(u, cible)
        if bloque:
            bloquer(u, cible)
        if neuf:
            equipe = [p for p in User.objects.filter(role__in=(Role.COORDINATION, Role.SUPERADMIN), statut=Statut.ACTIF).exclude(pk=cible.pk).select_related("team_of")
                      if team.can(p, "coord.mod.view")]
            notify_users(equipe, "systeme", "Signalement à traiter", f"{TYPES[type_]} · {MOTIFS[motif]}", "#/coord/signalements")
        return Response({"ok": True, "bloque": bloque}, status=status.HTTP_201_CREATED if neuf else status.HTTP_200_OK)


class BlocagesView(APIView):
    permission_classes = [IsActive]

    def get(self, request):
        return Response({"blocages": [{"id": b.pk, "nom": nom(b.cible) or "Compte STEP-Up", "cree_le": b.cree_le}
                                      for b in request.user.blocages.select_related("cible")]})

    def post(self, request):
        u = request.user
        x = contenu(u, str(request.data.get("type") or ""), request.data.get("id"))
        if not x:
            return refus("Contenu introuvable.", status.HTTP_404_NOT_FOUND)
        if x[0].pk == u.pk:
            return refus("Vous ne pouvez pas vous bloquer vous-même.")
        if not blocable(u, x[0]):
            return refus("Un compte de l’administration STEP-Up ne peut pas être bloqué. Vous pouvez signaler ce contenu.", status.HTTP_403_FORBIDDEN)
        bloquer(u, x[0])
        return Response({"ok": True}, status=status.HTTP_201_CREATED)

    def delete(self, request, pk):
        request.user.blocages.filter(pk=pk).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


def ligne(s, moi, compte):
    c = s.cible
    return {"id": s.pk, "type": s.type, "type_label": TYPES[s.type], "motif": s.motif, "motif_label": MOTIFS[s.motif], "detail": s.detail, "extrait": s.extrait,
            "statut": s.statut, "statut_label": STATUTS[s.statut], "note": s.note, "cree_le": s.cree_le, "traite_le": s.traite_le, "traite_par": nom(s.traite_par),
            "auteur": nom(s.auteur) or "Compte supprimé", "cible": nom(c) or "Compte supprimé", "cible_role": c.get_role_display() if c else "", "cible_matricule": (c.matricule or "") if c else "",
            "cible_statut": c.statut if c else "", "recus": compte.get(s.cible_id, 0),
            "traitable": s.statut == "ouvert" and s.cible_id != moi.pk and team.can(moi, "coord.mod.act"),
            "suspendable": bool(c) and peut_suspendre(moi, c)}


def peut_suspendre(moi, c):
    return moi.role == Role.SUPERADMIN and team.can(moi, "admin.users.status") and c.pk != moi.pk and c.role != Role.SUPERADMIN and c.statut == Statut.ACTIF


class SignalementsView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.mod.view", "post": "coord.mod.act"}

    def get(self, request):
        ouverts = Signalement.objects.filter(statut="ouvert")
        qs = Signalement.objects.exclude(statut="ouvert").order_by(F("traite_le").desc(nulls_last=True)) if request.query_params.get("statut") == "traite" else ouverts.order_by("cree_le")
        l = list(qs.select_related("auteur", "cible", "traite_par")[:200])
        compte = {}
        for c in Signalement.objects.filter(cible_id__in={s.cible_id for s in l if s.cible_id}).exclude(statut="classe").values_list("cible_id", flat=True):
            compte[c] = compte.get(c, 0) + 1
        return Response({"signalements": [ligne(s, request.user, compte) for s in l], "ouverts": ouverts.count()})

    def post(self, request, pk):
        u, act = request.user, request.data.get("action")
        note = str(request.data.get("note") or "").strip()[:500]
        if act not in ("retirer", "classer", "suspendre"):
            return refus("Action inconnue.")
        with transaction.atomic():
            s = Signalement.objects.select_for_update(of=("self",)).filter(pk=pk).select_related("cible", "auteur").first()
            if not s:
                return refus("Signalement introuvable.", status.HTTP_404_NOT_FOUND)
            if s.statut != "ouvert":
                return refus("Ce signalement est déjà traité.", status.HTTP_409_CONFLICT)
            if s.cible_id == u.pk:
                return refus("Ce signalement vous concerne : une autre personne doit le traiter.", status.HTTP_403_FORBIDDEN)
            if act == "suspendre" and not (s.cible and peut_suspendre(u, s.cible)):
                return refus("Seul le super administrateur peut suspendre ce compte.", status.HTTP_403_FORBIDDEN)
            if act != "classer":
                retirer(s, u)
            if act == "suspendre":
                s.cible.statut = Statut.SUSPENDU
                s.cible.save(update_fields=["statut"])
                for x in s.cible.sessions.filter(ended_at__isnull=True):
                    x.end("Compte suspendu")
            # Une décision vaut pour toutes les personnes qui ont signalé ce même contenu.
            freres = Signalement.objects.filter(type=s.type, objet=s.objet, statut="ouvert")
            auteurs = list(User.objects.filter(pk__in=freres.values("auteur"), statut=Statut.ACTIF))
            freres.update(statut={"retirer": "retire", "classer": "classe", "suspendre": "suspendu"}[act], note=note, traite_par=u, traite_le=timezone.now())
            audit(request, "Signalement traité", nom(s.cible), f"{TYPES[s.type]} · {MOTIFS[s.motif]} · {act}")
        notify_users(auteurs, "systeme", "Votre signalement a été examiné",
                     "Aucune règle n’a été enfreinte. Vous pouvez bloquer cette personne." if act == "classer" else "Le contenu a été retiré. Merci de votre vigilance.", "#/notifications")
        if act == "retirer" and s.cible and s.cible.statut == Statut.ACTIF:
            from messaging.services import system_message
            system_message([s.cible], "Contenu retiré", f"Bonjour {s.cible.first_name},\n\nUn de vos contenus ({TYPES[s.type].lower()}) a été retiré, car il ne respecte pas les règles de STEP-Up.\n"
                           + (f"Remarque : {note}\n" if note else "") + "\nL’équipe STEP-Up")
        return Response({"ok": True})


def retirer(s, par):
    """Retire le contenu signalé ; sans effet s'il a déjà disparu."""
    if s.type == "message":
        from messaging.models import Message
        m = Message.objects.filter(pk=s.objet).first()
        if m:
            m.deleted_by.add(*m.recipients.all())
    elif s.type == "commentaire":
        from news.models import NewsComment
        NewsComment.objects.filter(pk=s.objet, removed_at__isnull=True).update(removed_by=par, removed_at=timezone.now())
    elif s.type == "staff":
        from auditoires.models import StaffMessage
        StaffMessage.objects.filter(pk=s.objet).delete()
    else:
        from auditoires.models import Communique
        c = Communique.objects.filter(pk=s.objet).first()
        if c:
            c.delete()
