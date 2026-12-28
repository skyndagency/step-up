from django.http import FileResponse
from django.conf import settings
from django.db import transaction
from django.db.models import Count, Q
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, User, audit
from accounts.permissions import IsActive, IsCoordination
from accounts.verrou import verrouiller
from notifications.views import notify_users
from . import services as S
from .models import NEXT_PROMOTION, PROMOTIONS, VACATIONS, AcademicYear, Auditoire, ChefCandidature, Communique, CommuniqueRead, JoinRequest, Membership, promotion_key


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


def com_view(c, me, manager):
    d = {"id": c.id, "kind": c.kind, "title": c.title, "text": c.text, "color": c.color, "pinned": c.pinned, "created_at": c.created_at,
         "expires_at": c.expires_at, "author": c.author.get_full_name() if c.author else "", "file_kind": c.file_kind, "file_name": c.file_name,
         "file_size": c.file_size, "read": c.reads.filter(student=me).exists()}
    if manager:
        d["reads"] = c.reads.count()
    return d


class MeView(APIView):
    """État de l'étudiant pour l'année : profil d'auditoire, adhésion, demande en cours, candidature de chef."""
    permission_classes = [IsActive]

    def get(self, request):
        u, year = request.user, AcademicYear.current()
        S.run_reminders()
        m = S.membership_of(u, year) if u.role == Role.ETUDIANT else None
        pending = JoinRequest.objects.select_related("auditoire", "auditoire__chef").filter(student=u, status="pending", auditoire__year=year).first()
        declined = JoinRequest.objects.select_related("auditoire").filter(student=u, status="declined", auditoire__year=year).order_by("-decided_at").first()
        cand = ChefCandidature.objects.filter(student=u, year=year).first()
        confirmed = u.promotion_year == year.label
        return Response({
            "year": year.label, "matricule": u.matricule, "role": u.role,
            "profile": {"university": u.universite, "filiere": u.filiere, "promotion": u.promotion, "groupe": u.groupe, "vacation": u.vacation, "confirmed": confirmed,
                        "missing": S.profile_missing(u), "suggestion": NEXT_PROMOTION.get(u.promotion, u.promotion) if u.promotion and not confirmed else u.promotion},
            "membership": {**aud_view(m.auditoire), "role": m.role, "members": m.auditoire.memberships.count()} if m else None,
            "pending_request": {"auditoire": pending.auditoire.name, "chef": pending.auditoire.chef.get_full_name() if pending.auditoire.chef else "",
                                "created_at": pending.created_at} if pending else None,
            "last_declined": {"auditoire": declined.auditoire.name, "motif": declined.motif} if declined and not m and not pending else None,
            "candidature": {"status": cand.status, "note": cand.note} if cand else None,
            "promotions": PROMOTIONS, "vacations": VACATIONS,
        })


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
        mems = aud.memberships.select_related("student").order_by("role", "student__last_name")
        return Response({
            "role": m.role,
            "requests": [{"id": r.id, "name": r.student.get_full_name(), "matricule": r.student.matricule, "email": r.student.email, "created_at": r.created_at} for r in reqs],
            "members": [{"id": x.student_id, "name": x.student.get_full_name(), "matricule": x.student.matricule, "role": x.role} for x in mems],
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
    """Chef : retirer un membre, nommer ou retirer l'adjoint."""
    permission_classes = [IsActive]

    def post(self, request, pk, action):
        m = S.membership_of(request.user)
        if not m or m.role != "chef":
            return refus("Réservé au chef de promotion.", status.HTTP_403_FORBIDDEN)
        target = m.auditoire.memberships.filter(student_id=pk).exclude(role="chef").select_related("student").first()
        if not target:
            return refus("Membre introuvable.")
        if action == "remove":
            target.delete()
            notify_users([target.student], "valve", f"Retiré de l’auditoire · {m.auditoire.name}", "Le chef de promotion vous a retiré de l’auditoire.", S.LINK, actor=request.user)
        elif action == "adjoint":
            target.role = "membre" if target.role == "adjoint" else "adjoint"
            target.save(update_fields=["role"])
            if target.role == "adjoint":
                notify_users([target.student], "valve", f"Vous êtes chef adjoint · {m.auditoire.name}", "Vous pouvez valider les demandes et publier des communiqués.", S.LINK, actor=request.user)
        else:
            return refus("Action inconnue.")
        audit(request, f"Auditoire · {action}", m.auditoire.name, target.student.get_full_name())
        return Response({"ok": True})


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
        now = timezone.now()
        qs = m.auditoire.communiques.select_related("author").filter(Q(expires_at__isnull=True) | Q(expires_at__gt=now))
        manager = m.role in ("chef", "adjoint")
        return Response({"results": [com_view(c, request.user, manager) for c in qs], "members": m.auditoire.memberships.count()})

    def post(self, request):
        m = S.membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            return refus("Seul le chef de promotion (ou son adjoint) publie.", status.HTTP_403_FORBIDDEN)
        kind = request.data.get("kind")
        title = str(request.data.get("title", "")).strip()[:120]
        text = str(request.data.get("text", "")).strip()
        c = Communique(auditoire=m.auditoire, author=request.user, title=title, pinned=str(request.data.get("pinned", "")).lower() in ("1", "true", "on"))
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
            c.kind, c.text, c.color, c.expires_at = "postit", text, color if color in Communique.COLORS else "jaune", exp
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
        return Response(com_view(c, request.user, True), status=status.HTTP_201_CREATED)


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
        """Accusé de lecture (post-it) ou épinglage (chef)."""
        if request.data.get("action") == "pin":
            c, err = self._get(request, pk, manage=True)
            if err:
                return err
            c.pinned = not c.pinned; c.save(update_fields=["pinned"])
            return Response({"pinned": c.pinned})
        c, err = self._get(request, pk)
        if err:
            return err
        CommuniqueRead.objects.get_or_create(communique=c, student=request.user)
        return Response({"ok": True})

    def delete(self, request, pk):
        c, err = self._get(request, pk, manage=True)
        if err:
            return err
        c.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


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
