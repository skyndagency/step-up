"""API des paiements (docs/paiements.md)."""
from decimal import Decimal, InvalidOperation

from django.db.models import Count, Q, Sum
from django.http import FileResponse
from django.utils.dateparse import parse_datetime
from rest_framework import status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, User, audit
from accounts.permissions import Inscrit, IsActive, IsCoordination
from . import providers, services
from .models import ACADEMIC_KINDS, CURRENCIES, KINDS, METHODS, OPERATORS, REMINDER_CHOICES, Activity, ActivityPhoto, Payment, Ticket


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def money(v):
    return f"{v:.2f}"


def share_count(a):
    from news.models import Share
    return Share.objects.filter(kind="activite", target=a.code).count()


def activity_public(a, user=None):
    d = {"code": a.code, "title": a.title, "description": a.description, "starts_at": a.starts_at, "place": a.place,
         "price": money(a.price), "currency": a.currency, "state": a.state, "state_label": Activity.STATES[a.state],
         "capacity": a.capacity, "remaining": services.remaining(a), "free": a.free, "poster": bool(a.poster),
         "photos": [{"id": p.id, "caption": p.caption} for p in a.photos.all()],
         "participants": a.tickets.filter(valid=True).count(), "shares": share_count(a),
         "kind": a.kind, "kind_label": KINDS.get(a.kind, ""), "academic": a.kind in ACADEMIC_KINDS, "ends_at": a.ends_at,
         "hours": float(a.hours) if a.hours is not None else None, "modules": a.modules or []}
    if user is not None:
        t = a.tickets.filter(user=user, valid=True).first()
        p = a.payments.filter(user=user).order_by("-created_at").first()
        d["mine"] = {"ticket": ticket_out(t) if t else None, "last_payment": payment_out(p) if p else None}
    return d


def ticket_out(t):
    return {"code": t.code, "card": services.card_code(t.user), "valid": t.valid, "scanned_at": t.scanned_at, "created_at": t.created_at,
            "activity": {"code": t.activity.code, "title": t.activity.title, "starts_at": t.activity.starts_at, "place": t.activity.place}}


def payment_out(p, with_user=False):
    d = {"id": p.id, "reference": p.reference, "amount": money(p.amount), "currency": p.currency, "method": p.method,
         "method_label": METHODS.get(p.method) or ("Inscription gratuite" if p.method == "gratuit" else p.method), "operator": p.operator, "operator_label": OPERATORS.get(p.operator, ""),
         "phone": p.phone, "status": p.status, "status_label": Payment.STATUS[p.status], "note": p.note, "provider": p.provider,
         "created_at": p.created_at, "confirmed_at": p.confirmed_at, "activity": {"code": p.activity.code, "title": p.activity.title}}
    if with_user:
        d["user"] = {"id": p.user_id, "name": p.user.get_full_name() or p.user.email, "email": p.user.email,
                     "university": p.user.universite, "promotion": p.user.promotion}
        d["ticket"] = getattr(p, "ticket", None) and {"code": p.ticket.code, "valid": p.ticket.valid, "scanned_at": p.ticket.scanned_at}
    return d


def find_activity(code):
    return Activity.objects.filter(code=str(code or "").strip().upper()).first()


# ─────────────── Étudiant (et tout compte actif) ───────────────

class ActivityView(APIView):
    """GET p/a/<code>/ : récapitulatif d'une activité payante, avec ma participation."""
    permission_classes = [IsActive]

    def get(self, request, code):
        a = find_activity(code)
        if not a:
            return refus("Code de paiement inconnu. Vérifiez-le auprès de la Coordination.", status.HTTP_404_NOT_FOUND)
        return Response({**activity_public(a, request.user), "methods": METHODS, "operators": OPERATORS, "test_mode": providers.current().test})


class PayView(APIView):
    """POST a/<code>/pay/ {method, operator, phone} : ouvre un paiement en attente de confirmation."""
    permission_classes = [Inscrit]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "payment"

    def post(self, request, code):
        a = find_activity(code)
        if not a:
            return refus("Code de paiement inconnu.", status.HTTP_404_NOT_FOUND)
        if a.state != "open":
            return refus(f"Paiements fermés pour cette activité ({Activity.STATES[a.state].lower()}).", status.HTTP_409_CONFLICT)
        if a.kind == "carte":
            from cohorte.models import MemberCard
            if not MemberCard.objects.filter(user=request.user).exists():
                return refus("Votre carte de membre n’est pas encore générée : déposez d’abord votre candidature à la Cohorte.", status.HTTP_409_CONFLICT)
            if a.tickets.filter(user=request.user, valid=True).exists():
                return refus("Votre carte de membre est déjà réglée.", status.HTTP_409_CONFLICT)
        if a.tickets.filter(user=request.user, valid=True).exists():
            return refus("Votre participation est déjà payée : votre code Keyer est dans « Paiements ».", status.HTTP_409_CONFLICT)
        if a.free:
            return refus("Activité gratuite : réservez votre place, sans paiement.")
        method = str(request.data.get("method") or "")
        if method not in METHODS:
            return refus("Choisissez un moyen de paiement.")
        operator, phone = "", ""
        if method == "mobile_money":
            operator = str(request.data.get("operator") or "")
            phone = "".join(c for c in str(request.data.get("phone") or "") if c.isdigit() or c == "+")
            if operator not in OPERATORS:
                return refus("Choisissez votre opérateur Mobile Money.")
            if len(phone.lstrip("+")) < 9:
                return refus("Numéro Mobile Money incomplet.")
        # Les paiements en attente du même compte ne prennent pas une place de plus.
        request.user.payments.filter(activity=a, status="pending").update(status="cancelled", note="Remplacé par un nouveau paiement.")
        if a.capacity is not None and services.remaining(a) <= 0:
            return refus("Plus de place disponible pour cette activité.", status.HTTP_409_CONFLICT)
        prov = providers.current()
        p = Payment.objects.create(activity=a, user=request.user, amount=a.price, currency=a.currency, method=method,
                                   operator=operator, phone=phone, provider=prov.name)
        return Response({**payment_out(p), "instructions": prov.start(p), "test_mode": prov.test}, status=status.HTTP_201_CREATED)


class ReserveView(APIView):
    """POST a/<code>/reserve/ : activité gratuite, place réservée en un clic (QR code d'entrée)."""
    permission_classes = [Inscrit]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "payment"

    def post(self, request, code):
        a = find_activity(code)
        if not a:
            return refus("Activité inconnue.", status.HTTP_404_NOT_FOUND)
        if not a.free:
            return refus("Cette activité est payante.")
        try:
            t, new = services.reserve(a, request.user)
        except ValueError as e:
            return refus(str(e), status.HTTP_409_CONFLICT)
        if new:
            audit(request, "activity_reserve", a.title, a.code)
        return Response({**activity_public(a, request.user), "ticket": ticket_out(t)}, status=status.HTTP_201_CREATED if new else status.HTTP_200_OK)


class DiffusionView(APIView):
    """GET diffusion/?lieu=actualites|publique|universite|auditoire : fiches d'activité affichées à cet endroit."""
    permission_classes = [IsActive]

    def get(self, request):
        lieu = request.query_params.get("lieu") or ""
        if lieu not in services.LIEUX:
            return refus("Lieu inconnu.")
        return Response({"activities": [activity_public(a, request.user) for a in services.visible_for(request.user, lieu)]})


class MediaView(APIView):
    """GET media/<code>/affiche/ ou media/<code>/photo/<id>/ : images de l'activité (comptes connectés)."""
    permission_classes = [IsActive]

    def get(self, request, code, kind, pk=None):
        a = find_activity(code)
        if not a:
            return refus("Activité inconnue.", status.HTTP_404_NOT_FOUND)
        if kind == "affiche" and a.poster:
            f, ct = a.poster, a.poster_type or "image/jpeg"
        elif kind == "photo":
            ph = a.photos.filter(pk=pk).first()
            if not ph:
                return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
            f, ct = ph.file, ph.content_type
        else:
            return refus("Image introuvable.", status.HTTP_404_NOT_FOUND)
        resp = FileResponse(f.open("rb"), content_type=ct)
        resp["X-Content-Type-Options"] = "nosniff"
        resp["Cache-Control"] = "private, max-age=3600"
        return resp


class PaymentView(APIView):
    """GET p/<ref>/ : état de mon paiement (l'écran interroge jusqu'à la confirmation)."""
    permission_classes = [IsActive]

    def get(self, request, ref):
        p = Payment.objects.filter(reference=ref, user=request.user).select_related("activity").first()
        if not p:
            return refus("Paiement introuvable.", status.HTTP_404_NOT_FOUND)
        t = Ticket.objects.filter(payment=p).first()
        prov = providers.current()
        extra = {"instructions": prov.start(p), "test_mode": prov.test} if p.status == "pending" else {}
        return Response({**payment_out(p), **extra, "ticket": ticket_out(t) if t else None})


class TestConfirmView(APIView):
    """POST p/<ref>/test/ {outcome: success|fail} : MODE TEST seulement, simule la réponse de l'opérateur.
    En production réelle, la confirmation arrive du prestataire (webhook signé), jamais du navigateur."""
    permission_classes = [IsActive]

    def post(self, request, ref):
        if not providers.current().test:
            return refus("Mode test désactivé.", status.HTTP_404_NOT_FOUND)
        p = Payment.objects.filter(reference=ref, user=request.user).first()
        if not p:
            return refus("Paiement introuvable.", status.HTTP_404_NOT_FOUND)
        if p.status != "pending":
            return refus("Ce paiement n'est plus en attente.", status.HTTP_409_CONFLICT)
        if request.data.get("outcome") == "fail":
            services.fail(p, "Mode test : paiement refusé par l'opérateur (simulation).")
        else:
            services.confirm(p.id, provider_ref="TEST-" + p.reference)
        return PaymentView().get(request, ref)


class MineView(APIView):
    """GET mine/ : ma carte membre (code Keyer), mes participations et mes reçus."""
    permission_classes = [IsActive]

    def get(self, request):
        u = request.user
        tickets = Ticket.objects.filter(user=u).select_related("activity", "user")
        pays = Payment.objects.filter(user=u).select_related("activity").exclude(status="cancelled")[:50]
        from cohorte.flow import card_paid
        # Carte membre (matricule en QR code) : seulement une fois la carte de membre réglée.
        return Response({"card": services.card_code(u) if card_paid(u) else "", "name": u.get_full_name() or u.email,
                         "tickets": [ticket_out(t) for t in tickets], "payments": [payment_out(p) for p in pays],
                         "test_mode": providers.current().test})


# ─────────────── Coordination ───────────────

def activity_admin(a):
    agg = a.payments.aggregate(paid=Count("id", filter=Q(status="confirmed")), pending=Count("id", filter=Q(status="pending")),
                               total=Sum("amount", filter=Q(status="confirmed")))
    return {**activity_public(a), "id": a.id, "unlock_tasks": a.unlock_tasks, "created_at": a.created_at,
            "diffusion": a.diffusion or {}, "reminder_hours": a.reminder_hours, "last_reminder_at": a.last_reminder_at,
            "shares_detail": __import__("news.views", fromlist=["shares_of"]).shares_of("activite", a.code, detail=True),
            "paid": agg["paid"], "pending": agg["pending"], "collected": money(agg["total"] or 0),
            "entered": a.tickets.filter(valid=True, scanned_at__isnull=False).count(),
            "scanners": [{"id": s.id, "name": s.get_full_name() or s.email, "email": s.email} for s in a.scanners.all()],
            "cv_closed_at": a.cv_closed_at, "cv_proposed": a.cv_proposals.count(), "cv_accepted": a.cv_proposals.filter(status="accepted").count()}


def read_activity(data, a=None):
    """Valide les champs ; renvoie (champs, erreur)."""
    out = {}
    if a is None or "title" in data:
        t = str(data.get("title") or "").strip()
        if not t:
            return None, "Donnez un titre à l'activité."
        out["title"] = t[:140]
    for f, n in (("description", 600), ("place", 160)):
        if f in data:
            out[f] = str(data.get(f) or "").strip()[:n]
    if "starts_at" in data:
        out["starts_at"] = parse_datetime(str(data.get("starts_at") or "")) if data.get("starts_at") else None
    if "ends_at" in data:
        out["ends_at"] = parse_datetime(str(data.get("ends_at") or "")) if data.get("ends_at") else None
    if "kind" in data:
        if data["kind"] not in KINDS:
            return None, "Type d’activité inconnu."
        out["kind"] = data["kind"]
    if "hours" in data:
        raw = str(data.get("hours") or "").replace(",", ".").strip()
        try:
            h = Decimal(raw) if raw else None
        except InvalidOperation:
            return None, "Durée invalide (en heures)."
        if h is not None and not (Decimal("0.5") <= h <= Decimal("2000")):
            return None, "Durée : entre 0,5 et 2 000 heures."
        out["hours"] = h
    if "modules" in data:
        mods = data.get("modules") or []
        if isinstance(mods, str):
            mods = mods.splitlines()
        out["modules"] = [str(m).strip()[:160] for m in mods if str(m).strip()][:30]
    if a is None or "price" in data:
        try:
            price = Decimal(str(data.get("price")).replace(",", ".").replace(" ", ""))
        except (InvalidOperation, TypeError):
            return None, "Montant invalide."
        if price < 0:
            return None, "Le montant ne peut pas être négatif (0 : activité gratuite)."
        if a is not None and price != a.price and a.payments.filter(status__in=("pending", "confirmed")).exists():
            return None, "Des paiements existent déjà : le montant ne peut plus changer."
        out["price"] = price.quantize(Decimal("0.01"))
    if a is None or "currency" in data:
        c = str(data.get("currency") or "CDF").upper()
        if c not in CURRENCIES:
            return None, "Monnaie : CDF ou USD."
        if a is not None and c != a.currency and a.payments.filter(status__in=("pending", "confirmed")).exists():
            return None, "Des paiements existent déjà : la monnaie ne peut plus changer."
        out["currency"] = c
    if "capacity" in data:
        cap = data.get("capacity")
        out["capacity"] = int(cap) if str(cap or "").strip().isdigit() and int(cap) > 0 else None
    if "state" in data:
        if data["state"] not in Activity.STATES:
            return None, "État inconnu."
        out["state"] = data["state"]
    if "diffusion" in data:
        out["diffusion"] = services.clean_diffusion(data.get("diffusion"))
    if "reminder_hours" in data:
        h = int(data.get("reminder_hours") or 0) if str(data.get("reminder_hours") or "0").isdigit() else -1
        if h not in REMINDER_CHOICES:
            return None, "Rappels : toutes les 24, 48 ou 72 heures, ou aucun."
        out["reminder_hours"] = h
    if "unlock_tasks" in data:
        allowed = set(team.USER_TASKS.get("etudiant", []))
        out["unlock_tasks"] = [t for t in (data.get("unlock_tasks") or []) if t in allowed]
    return out, None


class AdminActivitiesView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.pay.view", "post": "coord.pay.manage"}

    def get(self, request):
        from auditoires.models import AcademicYear, Auditoire
        auds = Auditoire.objects.filter(year=AcademicYear.current()).order_by("university", "filiere", "promotion")
        return Response({"activities": [activity_admin(a) for a in Activity.objects.prefetch_related("scanners", "photos")],
                         "test_mode": providers.current().test, "unlockable": team.USER_TASKS.get("etudiant", []),
                         "auditoires": [{"id": x.id, "name": x.name, "university": x.university} for x in auds[:500]],
                         "reminder_choices": REMINDER_CHOICES})

    def post(self, request):
        f, err = read_activity(request.data)
        if err:
            return refus(err)
        a = Activity.objects.create(created_by=request.user, **f)
        audit(request, "activity_create", a.title, f"{a.code} · {a.price} {a.currency}")
        services.announce(a, first=True)  # annonce immédiate aux personnes visées par la diffusion
        return Response(activity_admin(a), status=status.HTTP_201_CREATED)


class AdminActivityView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.pay.view", "patch": "coord.pay.manage"}

    def get(self, request, pk):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        pays = a.payments.select_related("user", "ticket").exclude(status="cancelled")
        return Response({**activity_admin(a), "payments": [payment_out(p, True) for p in pays]})

    def patch(self, request, pk):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        f, err = read_activity(request.data, a)
        if err:
            return refus(err)
        for k, v in f.items():
            setattr(a, k, v)
        a.save()
        audit(request, "activity_edit", a.title, ", ".join(f) or "—")
        return self.get(request, pk)


class AdminCloseTrainingView(APIView):
    """POST : clôture d'une formation (activité académique) : l'ajout au CV est proposé à chaque participant badgé."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.pay.manage"}

    def post(self, request, pk):
        from cv.services import propose_from_activity
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        if a.kind not in ACADEMIC_KINDS:
            return refus("Seules les formations, ateliers, séances de travail et autres activités académiques s’ajoutent au CV.")
        n = propose_from_activity(a, force=True)
        audit(request, "activity_close_training", a.title, f"{n} proposition(s) d’ajout au CV")
        return Response({"proposed": n, **activity_admin(a)})


class AdminMediaView(APIView):
    """POST admin/<id>/affiche/ (fichier) · POST admin/<id>/photos/ (fichiers + légende) · DELETE admin/<id>/photos/<pid>/."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.pay.manage", "delete": "coord.pay.manage"}
    parser_classes = [MultiPartParser, FormParser, JSONParser]

    def post(self, request, pk, kind):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        files = request.FILES.getlist("file") or request.FILES.getlist("files")
        if not files:
            return refus("Choisissez une image (JPEG, PNG ou WebP).")
        if kind == "affiche":
            ct = services.image_type(files[0])
            if not ct:
                return refus("Affiche : image JPEG, PNG ou WebP de 6 Mo au plus.")
            if a.poster:
                a.poster.delete(save=False)
            a.poster.save("affiche", files[0], save=False)
            a.poster_type = ct
            a.save(update_fields=["poster", "poster_type"])
            audit(request, "activity_poster", a.title, a.code)
        elif kind == "photos":
            if a.photos.count() + len(files) > 40:
                return refus("40 photos au plus par activité.")
            caption = str(request.data.get("caption") or "").strip()[:160]
            for f in files:
                ct = services.image_type(f)
                if not ct:
                    return refus(f"« {f.name[:60]} » : image JPEG, PNG ou WebP de 6 Mo au plus.")
            for f in files:
                ph = ActivityPhoto(activity=a, content_type=services.image_type(f), caption=caption, created_by=request.user)
                ph.file.save("photo", f, save=True)
            audit(request, "activity_photos", a.title, f"{len(files)} photo(s)")
        else:
            return refus("Type inconnu.", status.HTTP_404_NOT_FOUND)
        return Response(activity_admin(a))

    def delete(self, request, pk, kind, pid=None):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        if kind == "affiche":
            if a.poster:
                a.poster.delete(save=False)
            a.poster, a.poster_type = "", ""
            a.save(update_fields=["poster", "poster_type"])
        else:
            ph = a.photos.filter(pk=pid).first()
            if ph:
                ph.file.delete(save=False)
                ph.delete()
        return Response(activity_admin(a))


class AdminRemindView(APIView):
    """POST admin/<id>/rappel/ : rappel immédiat aux personnes visées pas encore inscrites."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.pay.manage"}

    def post(self, request, pk):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        if not services.diffused(a):
            return refus("Cochez d'abord au moins un endroit de diffusion : le rappel part aux personnes visées.")
        if a.state != "open":
            return refus("Les inscriptions sont fermées.")
        if services.remaining(a) == 0:
            return refus("C'est complet : aucun rappel à envoyer.")
        n = services.announce(a)
        audit(request, "activity_remind", a.title, f"{n} personne(s)")
        return Response({"sent": n, **activity_admin(a)})


class AdminPaymentView(APIView):
    """POST payments/<id>/<action>/ : confirm (virement reçu) · refund (participation annulée)."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.pay.manage"}

    def post(self, request, pk, action):
        p = Payment.objects.filter(pk=pk).select_related("activity", "user").first()
        if not p:
            return refus("Paiement introuvable.", status.HTTP_404_NOT_FOUND)
        note = str(request.data.get("note") or "").strip()[:300]
        if action == "confirm":
            if p.status not in ("pending", "failed"):
                return refus("Ce paiement n'est pas en attente.", status.HTTP_409_CONFLICT)
            if p.activity.tickets.filter(user=p.user, valid=True).exclude(payment=p).exists():
                return refus("Cet étudiant a déjà une participation payée pour cette activité.", status.HTTP_409_CONFLICT)
            services.confirm(p.id, provider_ref=note, by=request.user)
            audit(request, "payment_confirm", p.reference, f"{p.activity.title} · {p.user.email}")
        elif action == "refund":
            if p.status != "confirmed":
                return refus("Seul un paiement confirmé peut être annulé.", status.HTTP_409_CONFLICT)
            p.status, p.note = "refunded", note or "Participation annulée par la Coordination."
            p.save(update_fields=["status", "note"])
            Ticket.objects.filter(payment=p).update(valid=False)
            from notifications.views import notify_users
            notify_users([p.user], "paiement", f"Participation annulée : {p.activity.title}", p.note, "#/paiements", actor=request.user)
            audit(request, "payment_refund", p.reference, f"{p.activity.title} · {p.user.email} · {p.note}")
        else:
            return refus("Action inconnue.", status.HTTP_404_NOT_FOUND)
        return AdminActivityView().get(request, p.activity_id)


class AdminScannersView(APIView):
    """POST activities/<id>/scanners/ {email, remove?} : donne ou retire le droit de scanner les entrées."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.pay.manage"}

    def post(self, request, pk):
        a = Activity.objects.filter(pk=pk).first()
        if not a:
            return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        u = User.objects.filter(email__iexact=str(request.data.get("email") or "").strip()).first()
        if not u:
            return refus("Aucun compte STEP-Up avec cet e-mail.", status.HTTP_404_NOT_FOUND)
        if request.data.get("remove"):
            a.scanners.remove(u)
        else:
            a.scanners.add(u)
            from notifications.views import notify_users
            notify_users([u], "paiement", f"Accueil : vous scannez les entrées de « {a.title} »",
                         "Ouvrez « Scanner les entrées » le jour de l'activité.", "#/scan", actor=request.user)
        audit(request, "activity_scanner", a.title, f"{'retiré' if request.data.get('remove') else 'ajouté'} : {u.email}")
        return Response(activity_admin(a))


# ─────────────── Entrée ───────────────

class ScanView(APIView):
    """GET scan/ : activités que je peux scanner · POST scan/ {activity, code} : contrôle d'un code Keyer."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "scan"

    def mine(self, user):
        qs = Activity.objects.exclude(state="cancelled").exclude(kind="carte")  # la carte de membre n'est pas une entrée
        if not (user.role in (Role.COORDINATION, Role.SUPERADMIN) and team.can(user, "coord.pay.scan")):
            qs = qs.filter(scanners=user)
        return qs

    def get(self, request):
        return Response({"activities": [{"id": a.id, "code": a.code, "title": a.title, "starts_at": a.starts_at, "place": a.place,
                                         "paid": a.tickets.filter(valid=True).count(),
                                         "entered": a.tickets.filter(valid=True, scanned_at__isnull=False).count()}
                                        for a in self.mine(request.user)]})

    def post(self, request):
        a = self.mine(request.user).filter(pk=request.data.get("activity")).first()
        if not a:
            return refus("Vous n'êtes pas chargé de l'accueil de cette activité.", status.HTTP_403_FORBIDDEN)
        r = services.scan(a, request.data.get("code"), request.user)
        r["entered"] = a.tickets.filter(valid=True, scanned_at__isnull=False).count()
        r["paid"] = a.tickets.filter(valid=True).count()
        return Response(r)


class EntreesView(ScanView):
    """Contrôle sans réseau. GET scan/<id>/ : liste à garder sur le téléphone · POST {entries, now} : entrées faites sans réseau."""
    MAX = 200

    def get(self, request, pk):
        a = self.mine(request.user).filter(pk=pk).first()
        return Response(services.liste_entrees(a)) if a else refus("Vous n'êtes pas chargé de l'accueil de cette activité.", status.HTTP_403_FORBIDDEN)

    def post(self, request, pk):
        a = self.mine(request.user).filter(pk=pk).first()
        if not a:
            return refus("Vous n'êtes pas chargé de l'accueil de cette activité.", status.HTTP_403_FORBIDDEN)
        l = request.data.get("entries")
        if not isinstance(l, list) or len(l) > self.MAX:
            return refus("Liste d'entrées non valable.")
        r = services.entrees_differees(a, l, request.user, request.data.get("now"))
        for x in r:
            if x["result"] in ("double", "cancelled"):
                audit(request, "entree_sans_reseau", a.title, f"{'billet déjà utilisé' if x['result'] == 'double' else 'participation annulée'} : {x['name']}")
        return Response({"results": r, "entered": a.tickets.filter(valid=True, scanned_at__isnull=False).count(), "paid": a.tickets.filter(valid=True).count()})
