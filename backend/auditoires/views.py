from django.http import FileResponse
from django.conf import settings
from django.db import transaction
from django.db.models import Count, F, Q
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, User, audit
from accounts.permissions import Inscrit, IsActive, IsCoordination
from accounts.photo import adresse
from accounts.verrou import verrouiller
from messaging.serializers import MessageSerializer
from notifications.views import notify_users
from paiements.services import image_type
from . import services as S
from .models import CATEGORIES, NEXT_PROMOTION, PROMOTIONS, REACTIONS, STAFF_MAX, STAFF_ROLES, VACATIONS, AcademicYear, Auditoire, ChefCandidature, Communique, CommuniqueRead, JoinRequest, Membership, promotion_key


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


WAIT_MSG = ("Votre inscription attend la validation de la Coordination : votre matricule STEP-Up vous sera attribué "
            "dès qu'elle sera validée. Pour ne pas attendre, scannez le QR code de la campagne de votre CP.")


def not_validated(u):
    """Rejoindre un auditoire ou devenir CP demande un matricule, donc une inscription validée."""
    return u.role == Role.ETUDIANT and u.inscription != "validee"


def aud_view(aud):
    return {"id": aud.id, "name": aud.name, "university": aud.university, "filiere": aud.filiere, "promotion": aud.promotion,
            "groupe": aud.groupe, "vacation": aud.vacation, "year": aud.year.label, "chef": {"name": aud.chef.get_full_name(), "matricule": aud.chef.matricule} if aud.chef else None}


def com_view(c, me, manager, membres):
    d = {"id": c.id, "kind": c.kind, "title": c.title, "text": c.text, "color": c.color, "pinned": c.pinned, "created_at": c.created_at,
         "expires_at": c.expires_at, "category": c.category, "archived_at": c.range_le, "author": c.author.get_full_name() if c.author else "", "file_kind": c.file_kind, "file_name": c.file_name,
         "file_size": c.file_size, "reactions": {k: 0 for k in REACTIONS}, "mine": c.author_id == me.pk}
    lus = {x.student_id: x for x in c.reads.all()}
    d["read"], d["reaction"] = me.pk in lus, lus[me.pk].reaction if me.pk in lus else ""
    # Comptés parmi les membres actuels, sans l'auteur.
    public = {i for i in membres if i != c.author_id}
    for i, x in lus.items():
        if x.reaction and i in public:
            d["reactions"][x.reaction] += 1
    if manager:
        d["reads"], d["audience"] = len(public & set(lus)), len(public)
    return d


class MeView(APIView):
    """État de l'étudiant pour l'année : profil d'auditoire, adhésion, demande en cours, candidature de chef."""
    permission_classes = [IsActive]

    def get(self, request):
        u, year = request.user, AcademicYear.current()
        S.run_reminders()
        m = S.membership_of(u, year) if u.role == Role.ETUDIANT else None
        pending = JoinRequest.objects.select_related("auditoire", "auditoire__chef").filter(student=u, status="pending", auditoire__year=year).first()
        declined = JoinRequest.objects.select_related("auditoire").filter(student=u, status="declined", auditoire__year=year).order_by(F("decided_at").desc(nulls_last=True)).first()
        cand = ChefCandidature.objects.filter(student=u, year=year).first()
        confirmed = u.promotion_year == year.label
        tetes = {x.role: x for x in m.auditoire.memberships.filter(role__in=("chef", "adjoint")).select_related("student")} if m else {}
        return Response({
            "year": year.label, "matricule": u.matricule, "role": u.role,
            "profile": {"university": u.universite, "filiere": u.filiere, "promotion": u.promotion, "groupe": u.groupe, "vacation": u.vacation, "confirmed": confirmed,
                        "missing": S.profile_missing(u), "suggestion": NEXT_PROMOTION.get(u.promotion, u.promotion) if u.promotion and not confirmed else u.promotion},
            "membership": {**aud_view(m.auditoire), "role": m.role, "members": m.auditoire.memberships.count(), "staff_role": m.staff_role,
                           "adjoint": tetes["adjoint"].student.get_full_name() if "adjoint" in tetes else "",
                           "cp": S.contact(tetes.get("chef"), u.pk), "cpa": S.contact(tetes.get("adjoint"), u.pk), "tel_visible": m.tel_visible,
                           "in_staff": S.in_staff(m), "staff_unread": S.staff_unread(m)} if m else None,
            "cp_open": self._cp_open(u, year, m, pending, cand, confirmed),
            "pending_request": {"auditoire": pending.auditoire.name, "chef": pending.auditoire.chef.get_full_name() if pending.auditoire.chef else "",
                                "created_at": pending.created_at} if pending else None,
            "last_declined": {"auditoire": declined.auditoire.name, "motif": declined.motif} if declined and not m and not pending else None,
            "candidature": {"status": cand.status, "note": cand.note} if cand else None,
            "promotions": PROMOTIONS, "vacations": VACATIONS,
        })

    @staticmethod
    def _cp_open(u, year, m, pending, cand, confirmed):
        """Étudiant validé, sans auditoire ni démarche en cours, dont la promotion n'a pas (à notre connaissance) de CP :
        l'accueil lui propose de se porter candidat."""
        if u.role != Role.ETUDIANT or not_validated(u) or m or pending or (cand and cand.status != "rejected") or "etu.aud.chef" in (u.disabled_tasks or []):
            return False
        if confirmed and u.promotion == "dip":
            return False
        return not Auditoire.objects.filter(year=year, key=S.student_key(u), chef__isnull=False).exists()


class ProfileView(APIView):
    """Confirmation annuelle de la promotion (et correction du profil d'auditoire)."""
    permission_classes = [IsActive]

    def post(self, request):
        u, year = request.user, AcademicYear.current()
        if u.role != Role.ETUDIANT:
            return refus("Réservé aux étudiants.")
        d = {k: str(request.data.get(k, "")).strip() for k in ("university", "filiere", "promotion", "groupe", "vacation")}
        if d["promotion"] == "dip":  # « J'ai terminé » : plus d'auditoire
            u.promotion, u.promotion_year = "dip", year.label
            u.save(update_fields=["promotion", "promotion_year"])
            return Response({"ok": True})
        if d["promotion"] not in PROMOTIONS:
            return refus("Choisissez votre promotion.")
        if not d["university"] or not d["filiere"]:
            return refus("Indiquez votre établissement et votre filière.")
        if d["vacation"] not in VACATIONS:
            return refus("Choisissez votre vacation : jour ou soir.")
        m = S.membership_of(u, year)
        if m and promotion_key(d["university"], d["filiere"], d["promotion"], d["groupe"], d["vacation"]) != m.auditoire.key:
            return refus(f"Vous êtes membre de l’auditoire {m.auditoire.name} : quittez-le avant de changer de promotion.")
        u.universite, u.filiere, u.promotion, u.groupe, u.vacation, u.promotion_year = d["university"][:160], d["filiere"][:120], d["promotion"], d["groupe"][:40], d["vacation"], year.label
        u.save(update_fields=["universite", "filiere", "promotion", "groupe", "vacation", "promotion_year"])
        audit(request, "Promotion confirmée", u, f"{year.label} · {S.describe_user(u)}")
        return Response({"ok": True})


class CandidatureView(APIView):
    """L'étudiant se porte candidat chef de promotion ; la Coordination valide."""
    permission_classes = [IsActive]
    team_tasks = {"post": "etu.aud.chef"}  # tâche retirable par le super administrateur (accounts/team.py)

    def post(self, request):
        u, year = request.user, AcademicYear.current()
        if not_validated(u):
            return refus(WAIT_MSG, status.HTTP_403_FORBIDDEN)
        try:
            S.require_confirmed(u, year)
        except S.Refus as e:
            return refus(str(e))
        if S.membership_of(u, year):
            return refus("Vous faites déjà partie d’un auditoire cette année.")
        if ChefCandidature.objects.filter(student=u, year=year, status__in=("pending", "approved")).exists():
            return refus("Votre candidature est déjà enregistrée.")
        aud = Auditoire.objects.filter(year=year, key=S.student_key(u)).select_related("chef").first()
        if aud and aud.chef:
            return refus(f"Votre promotion a déjà un chef : {aud.chef.get_full_name()} (matricule {aud.chef.matricule}). Demandez-lui l’accès.")
        ChefCandidature.objects.create(year=year, student=u, key=S.student_key(u), motivation=str(request.data.get("motivation", ""))[:500])
        notify_users(User.objects.filter(role__in=S.STAFF, statut="actif"), "valve", "Candidature de chef de promotion",
                     f"{u.get_full_name()} · {S.describe_user(u)}", "#/coord/auditoires", actor=u)
        audit(request, "Candidature chef de promotion", u, year.label)
        return Response({"ok": True}, status=status.HTTP_201_CREATED)


class RequestView(APIView):
    """Demande d'accès avec le matricule du chef de promotion."""
    permission_classes = [IsActive]
    team_tasks = {"post": "etu.aud.join"}
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "auditoire"

    def post(self, request):
        if not_validated(request.user):
            return refus(WAIT_MSG, status.HTTP_403_FORBIDDEN)
        try:
            r, aud = S.request_access(request.user, request.data.get("matricule") or request.data.get("q"), correct=bool(request.data.get("confirm")))
        except S.Refus as e:
            return refus(str(e))
        audit(request, "Demande d’accès · auditoire", aud.name, request.user.get_full_name())
        return Response({"ok": True, "auditoire": aud.name, "chef": aud.chef.get_full_name() if aud.chef else ""}, status=status.HTTP_201_CREATED)


class LookupView(APIView):
    """Aperçu avant la demande : « Le CP que vous avez demandé s'appelle X… Voulez-vous confirmer ? »
    (par matricule STEP-Up ou numéro de téléphone du chef), avec les corrections que le profil recevra."""
    permission_classes = [IsActive]
    team_tasks = {"post": "etu.aud.join"}
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "auditoire"

    def post(self, request):
        if request.user.role != Role.ETUDIANT:
            return refus("Réservé aux étudiants.")
        if not_validated(request.user):
            return refus(WAIT_MSG, status.HTTP_403_FORBIDDEN)
        if S.membership_of(request.user):
            return refus("Vous faites déjà partie d’un auditoire cette année.")
        try:
            return Response(S.chef_preview(request.user, request.data.get("q")))
        except S.Refus as e:
            return refus(str(e))


CAMPAIGN_HOURS = 72


def chef_campaign_view(c):
    return {"code": c.code, "state": c.state(), "starts_at": c.starts_at, "ends_at": c.ends_at,
            "signups": c.signups.count(),
            "pending": JoinRequest.objects.filter(auditoire=c.auditoire, status="pending").count()}


class ChefCampaignView(APIView):
    """Chef (ou adjoint) : campagne de 72 heures pour faire identifier les étudiants de l'auditoire
    (lien + QR code à afficher). Chaque étudiant qui scanne demande à rejoindre ; le chef valide."""
    permission_classes = [IsActive]

    def mine(self, request):
        m = S.membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            raise S.Refus("Réservé au chef de promotion.")
        return m.auditoire

    def get(self, request):
        try:
            aud = self.mine(request)
        except S.Refus as e:
            return refus(str(e), status.HTTP_403_FORBIDDEN)
        c = aud.campaigns.order_by("-created_at").first()
        return Response({"campaign": chef_campaign_view(c) if c else None, "hours": CAMPAIGN_HOURS})

    def post(self, request):
        from campagnes.models import Campaign
        try:
            aud = self.mine(request)
        except S.Refus as e:
            return refus(str(e), status.HTTP_403_FORBIDDEN)
        if not aud.chef:
            return refus("L'auditoire doit avoir un chef de promotion.")
        cur = aud.campaigns.order_by("-created_at").first()
        if cur and cur.state() == "open":
            return Response({"campaign": chef_campaign_view(cur), "hours": CAMPAIGN_HOURS})
        now = timezone.now()
        c = Campaign.objects.create(name=f"Auditoire {aud.name}", audience="etudiant", auditoire=aud,
                                    description=f"{aud.university} · chef de promotion : {aud.chef.get_full_name()}",
                                    starts_at=now, ends_at=now + timezone.timedelta(hours=CAMPAIGN_HOURS), created_by=request.user)
        audit(request, "Campagne d'auditoire", aud.name, f"{c.code} · {CAMPAIGN_HOURS} h")
        return Response({"campaign": chef_campaign_view(c), "hours": CAMPAIGN_HOURS}, status=status.HTTP_201_CREATED)


class ManageView(APIView):
    """Interface du chef (et de l'adjoint) : demandes à valider et membres."""
    permission_classes = [IsActive]

    def get(self, request):
        m = S.membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            return refus("Réservé au chef de promotion.", status.HTTP_403_FORBIDDEN)
        S.run_reminders()
        aud = m.auditoire
        reqs = aud.requests.select_related("student").filter(status="pending")
        mems = list(aud.memberships.select_related("student__photo_profil").order_by("role", "student__last_name"))
        vus, ligne = S.presence([x.student_id for x in mems])
        return Response({
            "role": m.role,
            "requests": [{"id": r.id, "name": r.student.get_full_name(), "matricule": r.student.matricule, "email": r.student.email, "created_at": r.created_at} for r in reqs],
            "members": [{"id": x.student_id, "name": x.student.get_full_name(), "matricule": x.student.matricule, "role": x.role, "staff_role": x.staff_role,
                         "photo": S.portrait(x) or adresse(x.student), "online": x.student_id in ligne, "last_seen": vus.get(x.student_id), "joined_at": x.joined_at} for x in mems],
            "online": len(ligne), "staff_max": STAFF_MAX, "staff_count": S.staff_of(aud).count(),
            "staff_roles": [{"key": k, "label": a, "help": b} for k, (a, b) in STAFF_ROLES.items()],
        })


class DecideView(APIView):
    permission_classes = [IsActive]

    def post(self, request, pk):
        try:
            r = S.decide_request(request.user, pk, bool(request.data.get("accept")), request.data.get("motif", ""))
        except S.Refus as e:
            return refus(str(e))
        audit(request, "Demande d’auditoire " + ("acceptée" if r.status == "accepted" else "refusée"), r.auditoire.name, r.student.get_full_name())
        return Response({"ok": True, "status": r.status})


class MemberView(APIView):
    """Chef : retirer un membre, nommer ou retirer l'adjoint (un seul), composer son staff ({role} ; vide : retirer)."""
    permission_classes = [IsActive]

    def post(self, request, pk, action):
        m = S.membership_of(request.user)
        if not m or m.role != "chef":
            return refus("Réservé au chef de promotion.", status.HTTP_403_FORBIDDEN)
        if action == "remove":
            target = m.auditoire.memberships.filter(student_id=pk).exclude(role="chef").select_related("student").first()
            if not target:
                return refus("Membre introuvable.")
            target.delete()
            notify_users([target.student], "valve", f"Retiré de l’auditoire · {m.auditoire.name}", "Le chef de promotion vous a retiré de l’auditoire.", S.LINK, actor=request.user)
        elif action in ("adjoint", "staff"):
            try:
                _, target = S.toggle_adjoint(request.user, pk) if action == "adjoint" else S.set_staff(request.user, pk, request.data.get("role"))
            except S.Refus as e:
                return refus(str(e))
        else:
            return refus("Action inconnue.")
        audit(request, f"Auditoire · {action}", m.auditoire.name, target.student.get_full_name())
        return Response({"ok": True})


def staff_msg_view(x, m, staff=None):
    """[staff] : membres du groupe, pour le CP et son adjoint, qui voient qui a lu."""
    lecture = {}
    if staff is not None:
        autres = [y for y in staff if y.student_id != x.author_id]
        lu = [y.student.get_full_name() for y in autres if y.staff_lu and y.staff_lu >= x.created_at]
        lecture = {"read": lu, "unread": [y.student.get_full_name() for y in autres if not (y.staff_lu and y.staff_lu >= x.created_at)]}
    return {**lecture, "id": x.id, "text": x.text, "orientation": x.orientation, "created_at": x.created_at, "author": x.author.get_full_name(),
            "mine": x.author_id == m.student_id, "can_delete": x.author_id == m.student_id or m.role == "chef"}


class StaffView(APIView):
    """Le CP, son adjoint et ses responsables : visibles par tous les membres de l'auditoire."""
    permission_classes = [IsActive]

    def get(self, request):
        m = S.membership_of(request.user)
        if not m:
            return refus("Réservé aux membres de l’auditoire.", status.HTTP_403_FORBIDDEN)
        ordre = list(STAFF_ROLES)
        l = sorted(S.staff_of(m.auditoire).select_related("student"), key=lambda x: (x.role != "adjoint", ordre.index(x.staff_role) if x.staff_role in ordre else -1, x.student.last_name))
        return Response({
            "chef": m.auditoire.chef.get_full_name() if m.auditoire.chef else "", "role": m.role, "in_staff": S.in_staff(m), "unread": S.staff_unread(m), "max": STAFF_MAX,
            "roles": [{"key": k, "label": a, "help": b} for k, (a, b) in STAFF_ROLES.items()],
            "members": [{"id": x.student_id, "name": x.student.get_full_name(), "adjoint": x.role == "adjoint", "staff_role": x.staff_role, "me": x.student_id == request.user.pk} for x in l],
        })


class StaffMessagesView(APIView):
    """Groupe du staff : le CP, son adjoint et ses responsables seulement. L'appartenance est revérifiée à chaque appel."""
    permission_classes = [IsActive]
    throttle_scope = "valve"

    def get_throttles(self):
        return [ScopedRateThrottle()] if self.request.method == "POST" else []

    def _m(self, request):
        m = S.membership_of(request.user)
        return m if S.in_staff(m) else None

    def get(self, request):
        """Les 50 derniers (?avant=<id> : les précédents), du plus récent au plus ancien. Ouvrir le groupe vaut lecture."""
        m = self._m(request)
        if not m:
            return refus("Réservé au staff du chef de promotion.", status.HTTP_403_FORBIDDEN)
        qs, avant = S.staff_messages(m).select_related("author"), str(request.query_params.get("avant") or "")
        l = list((qs.filter(id__lt=int(avant)) if avant.isdigit() else qs)[:51])
        if not avant:
            Membership.objects.filter(pk=m.pk).update(staff_lu=timezone.now())
        epinglee = qs.filter(orientation=True).first()
        staff = [y for y in m.auditoire.memberships.select_related("student") if S.in_staff(y)] if m.role in ("chef", "adjoint") else None
        return Response({"results": [staff_msg_view(x, m, staff) for x in l[:50]], "more": len(l) > 50, "role": m.role,
                         "orientation": staff_msg_view(epinglee, m, staff) if epinglee else None})

    def post(self, request):
        m = self._m(request)
        if not m:
            return refus("Réservé au staff du chef de promotion.", status.HTTP_403_FORBIDDEN)
        try:
            x = S.post_staff(m, request.data.get("text"), request.data.get("orientation") is True, request.data.get("cle"))
        except S.Refus as e:
            return refus(str(e))
        return Response(staff_msg_view(x, m), status=status.HTTP_201_CREATED)


class StaffMessageView(APIView):
    permission_classes = [IsActive]

    def delete(self, request, pk):
        m = S.membership_of(request.user)
        x = m.auditoire.staff_messages.filter(pk=pk).first() if S.in_staff(m) else None
        if not x or not (x.author_id == request.user.pk or m.role == "chef"):
            return refus("Message introuvable.", status.HTTP_404_NOT_FOUND)
        x.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class LeaveView(APIView):
    permission_classes = [IsActive]

    def post(self, request):
        m = S.membership_of(request.user)
        if not m:
            return refus("Vous n’êtes membre d’aucun auditoire.")
        if m.role == "chef":
            return refus("Le chef de promotion ne peut pas quitter l’auditoire : la Coordination STEP-Up désigne son remplaçant.")
        m.delete()
        return Response({"ok": True})


FILE_SIGS = {"pdf": (b"%PDF-", "application/pdf"), "jpeg": (b"\xff\xd8\xff", "image/jpeg")}


class CommuniqueListView(APIView):
    """Communiqués de mon auditoire (membres) ; publication par le chef ou l'adjoint (PDF, JPEG ou post-it)."""
    permission_classes = [IsActive]
    parser_classes = [JSONParser, MultiPartParser, FormParser]

    def get(self, request):
        m = S.membership_of(request.user)
        if not m:
            return refus("Réservé aux membres de l’auditoire.", status.HTTP_403_FORBIDDEN)
        tous, rangs = m.auditoire.communiques.select_related("author"), Communique.archives()
        archives = request.query_params.get("archives") == "1"
        qs = tous.filter(rangs).order_by("-created_at")[:300] if archives else tous.exclude(pk__in=tous.filter(rangs).values("pk"))
        manager = m.role in ("chef", "adjoint")
        membres = set(m.auditoire.memberships.values_list("student_id", flat=True))
        # « members » : les lecteurs attendus (l'auteur ne se compte pas) ; les anciennes applications affichent « lu par x sur members ».
        return Response({"results": [com_view(c, request.user, manager, membres) for c in qs.prefetch_related("reads")],
                         "archives": tous.filter(rangs).count(), "categories": CATEGORIES, "members": len(membres) - 1 if manager else len(membres)})

    def post(self, request):
        m = S.membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            return refus("Seul le chef de promotion (ou son adjoint) publie.", status.HTTP_403_FORBIDDEN)
        kind = request.data.get("kind")
        title = str(request.data.get("title", "")).strip()[:120]
        text = str(request.data.get("text", "")).strip()
        cat = str(request.data.get("category") or "annonce")
        if cat not in CATEGORIES:
            return refus("Classement inconnu.")
        try:
            fin = S.duree(request.data.get("duree"))
        except S.Refus as e:
            return refus(str(e))
        c = Communique(auditoire=m.auditoire, author=request.user, title=title, category=cat, expires_at=fin, pinned=str(request.data.get("pinned", "")).lower() in ("1", "true", "on"))
        if kind == "postit":
            if not text:
                return refus("Écrivez le texte du post-it.")
            if len(text) > 500:
                return refus("Le post-it est limité à 500 caractères.")
            color = request.data.get("color", "jaune")
            exp = parse_datetime(str(request.data.get("expires_at") or "")) if request.data.get("expires_at") else None
            if request.data.get("expires_at") and not exp:
                return refus("Date d’expiration invalide.")
            if exp and timezone.is_naive(exp):
                exp = timezone.make_aware(exp)
            if exp and exp <= timezone.now():
                return refus("La date d’expiration doit être dans le futur.")
            c.kind, c.text, c.color, c.expires_at = "postit", text, color if color in Communique.COLORS else "jaune", fin or exp
        elif kind == "file":
            f = request.FILES.get("file")
            if not f:
                return refus("Choisissez un fichier PDF ou JPEG.")
            ext = f.name.rsplit(".", 1)[-1].lower() if "." in f.name else ""
            fk = "pdf" if ext == "pdf" else "jpeg" if ext in ("jpg", "jpeg") else None
            if not fk:
                return refus("Format refusé : seuls les fichiers .pdf, .jpg et .jpeg sont acceptés.")
            if f.size > settings.AUDITOIRE_FILE_MAX:
                return refus("Fichier trop volumineux : 10 Mo maximum.")
            head = f.read(5); f.seek(0)
            if not head.startswith(FILE_SIGS[fk][0]):
                return refus("Le contenu du fichier ne correspond pas à son extension." if head else "Le fichier est vide.")
            if not title:
                return refus("Donnez un titre au communiqué.")
            c.kind, c.text, c.file_kind, c.file_name, c.file_size = "file", text[:500], fk, f.name[:160], f.size
            c.save()
            c.file.save("x", f, save=True)
        else:
            return refus("Type de communiqué inconnu.")
        c.save()
        others = User.objects.filter(auditoire_memberships__auditoire=m.auditoire).exclude(pk=request.user.pk)
        notify_users(others, "valve", f"Communiqué · {title or (text[:60] + ('…' if len(text) > 60 else ''))}", m.auditoire.name, S.LINK, actor=request.user)
        audit(request, "Communiqué publié · auditoire", m.auditoire.name, title or "post-it")
        return Response(com_view(c, request.user, True, set(m.auditoire.memberships.values_list("student_id", flat=True))), status=status.HTTP_201_CREATED)


class CommuniqueView(APIView):
    permission_classes = [IsActive]

    def _get(self, request, pk, manage=False):
        m = S.membership_of(request.user)
        c = Communique.objects.filter(pk=pk, auditoire=m.auditoire).first() if m else None
        if not c or (manage and m.role not in ("chef", "adjoint")):
            return None, refus("Communiqué introuvable ou accès refusé.", status.HTTP_404_NOT_FOUND)
        return c, None

    def get(self, request, pk):
        """Fichier du communiqué : l'appartenance à l'auditoire est revérifiée à chaque lecture."""
        c, err = self._get(request, pk)
        if err:
            return err
        if c.kind != "file" or not c.file:
            return refus("Ce communiqué n’a pas de fichier.")
        CommuniqueRead.objects.get_or_create(communique=c, student=request.user)
        resp = FileResponse(c.file.open("rb"), content_type=FILE_SIGS[c.file_kind][1],
                            as_attachment=request.query_params.get("download") == "1", filename=c.file_name)
        resp["X-Content-Type-Options"] = "nosniff"
        resp["Cache-Control"] = "private, no-store"
        return resp

    def post(self, request, pk):
        """Accusé de lecture (post-it), signe {action: react, reaction: jaime | merci | recu | vide} ;
        chef : épinglage, {action: archive} et {action: restore, duree} pour remettre un communiqué à l'affiche."""
        if request.data.get("action") in ("archive", "restore"):
            c, err = self._get(request, pk, manage=True)
            if err:
                return err
            if request.data["action"] == "archive":
                if not c.range_le:
                    c.archived_at, c.pinned = timezone.now(), False
            else:
                try:
                    c.expires_at, c.archived_at = S.duree(request.data.get("duree")), None
                except S.Refus as e:
                    return refus(str(e))
            c.save(update_fields=["archived_at", "expires_at", "pinned"])
            return Response({"archived_at": c.range_le, "expires_at": c.expires_at})
        if request.data.get("action") == "pin":
            c, err = self._get(request, pk, manage=True)
            if err:
                return err
            c.pinned = not c.pinned; c.save(update_fields=["pinned"])
            return Response({"pinned": c.pinned})
        c, err = self._get(request, pk)
        if err:
            return err
        lu, _ = CommuniqueRead.objects.get_or_create(communique=c, student=request.user)
        if request.data.get("action") == "react":
            signe = str(request.data.get("reaction") or "")
            if signe and signe not in REACTIONS:
                return refus("Signe inconnu.")
            if c.author_id == request.user.pk:
                return refus("Ce communiqué est le vôtre.")
            lu.reaction = signe
            lu.save(update_fields=["reaction"])
            return Response({"reaction": signe})
        return Response({"ok": True})

    def delete(self, request, pk):
        c, err = self._get(request, pk, manage=True)
        if err:
            return err
        c.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class PortraitView(APIView):
    """GET : portrait du CP ou de son adjoint, pour les membres de l'auditoire. L'appartenance est revérifiée à chaque lecture."""
    permission_classes = [IsActive]

    def get(self, request, pk):
        m = S.membership_of(request.user)
        x = m.auditoire.memberships.filter(student_id=pk, role__in=("chef", "adjoint")).first() if m else None
        if not x or not x.photo:
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        r = FileResponse(x.photo.open("rb"), content_type=x.photo_type or "image/jpeg")
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, max-age=86400"
        return r


class ContactView(APIView):
    """CP et adjoint : leur portrait ({photo}, ou {retirer: true}) et l'affichage de leur numéro ({tel_visible})."""
    permission_classes = [IsActive]
    parser_classes = [JSONParser, MultiPartParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "valve"

    def post(self, request):
        m = S.membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            return refus("Réservé au chef de promotion et à son adjoint.", status.HTTP_403_FORBIDDEN)
        if isinstance(request.data.get("tel_visible"), bool):
            m.tel_visible = request.data["tel_visible"]
            m.save(update_fields=["tel_visible"])
        f, ancien = request.FILES.get("photo"), m.photo.name if m.photo else ""
        if f:
            ct = image_type(f)
            if not ct:
                return refus("Photo refusée : image JPEG, PNG ou WebP de 6 Mo au plus.")
            m.photo.save("portrait", f, save=False)
            m.photo_type = ct
        elif request.data.get("retirer"):
            m.photo, m.photo_type = "", ""
        if f or request.data.get("retirer"):
            m.save(update_fields=["photo", "photo_type"])
            if ancien:
                transaction.on_commit(lambda: m.photo.storage.delete(ancien))
        return Response(S.contact(m, request.user.pk) | {"tel_visible": m.tel_visible})


class EcrireView(APIView):
    """Un membre écrit à son CP (ou à l'adjoint) : le message part dans la messagerie, avec son matricule dans l'objet."""
    permission_classes = [Inscrit]
    team_tasks = {"post": "etu.msg.send"}
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "valve"

    def post(self, request):
        u, m = request.user, S.membership_of(request.user)
        role = "adjoint" if request.data.get("a") == "adjoint" else "chef"
        x = m.auditoire.memberships.filter(role=role).exclude(student=u).select_related("student").first() if m else None
        if not x:
            return refus("Votre auditoire n’a pas de responsable à qui écrire pour le moment." if m else "Réservé aux membres de l’auditoire.", status.HTTP_404_NOT_FOUND)
        texte, objet = str(request.data.get("text") or "").strip(), str(request.data.get("subject") or "").strip()
        if len(texte) < 2:
            return refus("Écrivez votre message.")
        ser = MessageSerializer(data={"to": [x.student.email], "subject": f"{u.matricule} · {objet or 'Message à mon CP'}"[:200], "body": texte[:5000]}, context={"request": request})
        if not ser.is_valid():
            return refus(str(next(iter(ser.errors.values()))[0]))
        ser.save()
        return Response({"ok": True, "name": x.student.get_full_name()}, status=status.HTTP_201_CREATED)


class LecteursView(APIView):
    """Chef et adjoint : qui a lu ce communiqué, avec quel signe, et qui ne l'a pas encore lu (membres actuels, sans l'auteur)."""
    permission_classes = [IsActive]

    def get(self, request, pk):
        m = S.membership_of(request.user)
        c = Communique.objects.filter(pk=pk, auditoire=m.auditoire).first() if m and m.role in ("chef", "adjoint") else None
        if not c:
            return refus("Communiqué introuvable ou accès refusé.", status.HTTP_404_NOT_FOUND)
        lus = {x.student_id: x for x in c.reads.all()}
        membres = [x.student for x in m.auditoire.memberships.exclude(student_id=c.author_id).select_related("student").order_by("student__last_name", "student__first_name")]
        qui = lambda u: {"id": u.pk, "name": u.get_full_name(), "matricule": u.matricule}  # noqa: E731
        return Response({"read": sorted(({**qui(u), "read_at": lus[u.pk].read_at, "reaction": lus[u.pk].reaction} for u in membres if u.pk in lus), key=lambda x: x["read_at"], reverse=True),
                         "unread": [qui(u) for u in membres if u.pk not in lus]})


# ── Coordination STEP-Up ──
class AdminView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.aud.view"}  # membre d'équipe : accounts/team.py

    def get(self, request):
        year = AcademicYear.current()
        S.run_reminders()
        auds = (Auditoire.objects.filter(year=year).select_related("chef")
                .annotate(n=Count("memberships", distinct=True), p=Count("requests", filter=Q(requests__status="pending"), distinct=True)))
        cands = ChefCandidature.objects.filter(year=year, status="pending").select_related("student")
        late = JoinRequest.objects.filter(auditoire__year=year, status="pending", escalated_at__isnull=False).select_related("student", "auditoire", "auditoire__chef")
        return Response({
            "year": year.label,
            "candidatures": [{"id": c.id, "name": c.student.get_full_name(), "matricule": c.student.matricule, "email": c.student.email, "motivation": c.motivation,
                              "promotion": S.describe_user(c.student), "created_at": c.created_at} for c in cands],
            "auditoires": [{**aud_view(a), "members": a.n, "pending": a.p,
                            "adjoints": [x.student.get_full_name() for x in a.memberships.filter(role="adjoint").select_related("student")]} for a in auds],
            "late_requests": [{"id": r.id, "student": r.student.get_full_name(), "auditoire": r.auditoire.name, "chef": r.auditoire.chef.get_full_name() if r.auditoire.chef else "",
                               "created_at": r.created_at} for r in late],
            "closure": {"auditoires": auds.count(), "members": Membership.objects.filter(auditoire__year=year).count(),
                        "communiques": Communique.objects.filter(auditoire__year=year).count()},
            "history": list(AcademicYear.objects.filter(is_open=False).values("label", "closed_at", "summary")[:5]),
        })


class AdminCandidatureView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.aud.chefs"}

    @transaction.atomic
    def post(self, request, pk):
        verrouiller(ChefCandidature.objects.filter(pk=pk), "note")  # deux décisions simultanées : la seconde est refusée
        year = AcademicYear.current()
        c = ChefCandidature.objects.filter(pk=pk, year=year, status="pending").select_related("student").first()
        if not c:
            return refus("Candidature introuvable ou déjà traitée.")
        note = str(request.data.get("note", "")).strip()[:300]
        st = c.student
        if request.data.get("approve"):
            if S.student_key(st) != c.key:
                return refus("La promotion de cet étudiant a changé depuis sa candidature.")
            aud, _ = Auditoire.objects.get_or_create(year=year, key=c.key, defaults={"university": st.universite, "filiere": st.filiere, "promotion": st.promotion, "groupe": st.groupe, "vacation": st.vacation})
            if aud.chef and not request.data.get("replace"):
                return refus(f"Cette promotion a déjà un chef : {aud.chef.get_full_name()}. Confirmez le remplacement.", status.HTTP_409_CONFLICT)
            try:
                with transaction.atomic():  # refus : le chef en place garde son rôle
                    S.set_chef(aud, st, request.user)
            except S.Refus as e:
                return refus(str(e))
            c.status = "approved"
        else:
            if not note:
                return refus("Indiquez le motif du refus.")
            c.status = "rejected"
            notify_users([st], "valve", "Candidature de chef de promotion refusée", f"Motif : {note}", S.LINK, actor=request.user)
        c.note, c.decided_by, c.decided_at = note, request.user, timezone.now()
        c.save()
        audit(request, f"Candidature chef {'validée' if c.status == 'approved' else 'refusée'}", st, year.label)
        return Response({"ok": True, "status": c.status})


class AdminChefView(APIView):
    """Remplacer le chef d'un auditoire en cours d'année (abandon, abus) : par matricule d'un étudiant de la promotion."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.aud.chefs"}

    def post(self, request, pk):
        aud = Auditoire.objects.filter(pk=pk, year=AcademicYear.current()).first()
        if not aud:
            return refus("Auditoire introuvable.")
        st = User.objects.filter(matricule__iexact=str(request.data.get("matricule", "")).strip(), role=Role.ETUDIANT).first()
        if not st:
            return refus("Aucun étudiant ne porte ce matricule.")
        if S.student_key(st) != aud.key:
            return refus(f"Cet étudiant n’est pas de cette promotion (profil : {S.describe_user(st)}).")
        try:
            S.set_chef(aud, st, request.user)
        except S.Refus as e:
            return refus(str(e))
        audit(request, "Chef de promotion remplacé", aud.name, st.get_full_name())
        return Response({"ok": True})


class AdminClosureView(APIView):
    """Clôture de l'année académique : confirmation en deux étapes (on retape le libellé de l'année)."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.aud.close"}

    @transaction.atomic
    def post(self, request):
        verrouiller(AcademicYear.objects.filter(is_open=True), "label")  # deux clôtures simultanées : la seconde ne reconnaît plus l'année
        year = AcademicYear.current()
        if str(request.data.get("confirm", "")).strip() != year.label:
            return refus(f"Pour confirmer, saisissez exactement « {year.label} ».")
        old, nxt, summary = S.close_year(request.user)
        audit(request, "Clôture de l’année académique", old.label, ", ".join(f"{k} : {v}" for k, v in summary.items()))
        return Response({"closed": old.label, "opened": nxt.label, "summary": summary})
