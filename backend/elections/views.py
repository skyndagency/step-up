"""API du module Élections (docs/elections.md)."""
from decimal import Decimal, InvalidOperation

from django.db import transaction
from django.db.models import F
from django.http import FileResponse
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
from paiements.services import image_type
from . import services as S
from .models import PHASES, SCOPES, Access, Ballot, Candidate, Election, EnrolCode, Post, Voter


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def get_election(pk):
    return Election.objects.filter(pk=pk).first()


def staff_users():
    return User.objects.filter(role__in=[Role.COORDINATION, Role.SUPERADMIN], statut="actif", team_of__isnull=True)


def base(e, now=None):
    ph = e.phase(now)
    return {"id": e.id, "title": e.title, "description": e.description, "scope": e.scope, "scope_label": S.scope_label(e),
            "phase": ph, "phase_label": PHASES[ph], "cand_start": e.cand_start, "cand_end": e.cand_end,
            "vote_start": e.vote_start, "vote_end": e.vote_end, "enrol_price": f"{e.enrol_price:.2f}", "currency": e.currency,
            "free": e.enrol_price == 0, "pay_code": e.enrol_activity.code if e.enrol_activity_id else "",
            "youtube_channel": e.youtube_channel, "posts_count": e.posts.count()}


def cand_out(c, full=False):
    d = {"id": c.id, "post": c.post_id, "name": c.user.get_full_name() or c.user.email, "university": c.user.universite,
         "promotion": c.user.promotion, "slogan": c.slogan, "programme": c.programme, "youtube_id": c.youtube_id,
         "photo": bool(c.photo), "status": c.status, "status_label": Candidate.STATUS[c.status]}
    if full:
        d.update({"email": c.user.email, "note": c.note, "created_at": c.created_at,
                  "correct_until": S.correct_until(c), "can_edit": S.can_edit(c), "can_withdraw": S.can_withdraw(c)})
    return d


def posts_out(e, staff=False):
    out = []
    for p in e.posts.all():
        qs = p.candidates.select_related("user", "post__election")
        cands = list(qs) if staff else S.randomized(qs.filter(status="approved"))
        out.append({"id": p.id, "title": p.title, "seats": p.seats, "allow_blank": p.allow_blank, "conditions": p.conditions,
                    "candidates": [cand_out(c, staff) for c in cands]})
    return out


# ─────────────── Étudiant ───────────────

class ListView(APIView):
    """GET : élections de ma portée (verrouillées tant que le code d'accès n'est pas saisi)."""
    permission_classes = [IsActive]

    def get(self, request):
        u, out = request.user, []
        for e in Election.objects.select_related("enrol_activity"):
            if not (S.is_staff(u) or S.in_scope(u, e) or e.observers.filter(pk=u.pk).exists()):
                continue
            v = e.voters.filter(user=u).first()
            out.append({**base(e), "open": S.can_open(u, e), "enrolled": bool(v), "voted": bool(v and v.has_voted)})
        return Response({"elections": out})


class AccessView(APIView):
    """POST {code} : ouvre le module de l'élection avec le code d'accès remis par la Coordination."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    def post(self, request):
        raw = "".join(str(request.data.get("code") or "").split()).upper()
        if raw and not raw.startswith("ELX-"):
            raw = "ELX-" + raw.replace("ELX", "")
        e = Election.objects.filter(access_code=raw).first()
        if not e:
            return refus("Code d'accès inconnu. Vérifiez-le auprès de la Coordination.", status.HTTP_404_NOT_FOUND)
        if not (S.in_scope(request.user, e) or S.is_staff(request.user)):
            return refus("Cette élection ne concerne pas votre établissement ou votre promotion.", status.HTTP_403_FORBIDDEN)
        if e.phase() == "preparation":
            return refus(f"Le module ouvrira le {timezone.localtime(e.cand_start):%d/%m à %Hh%M}.", status.HTTP_409_CONFLICT)
        Access.objects.get_or_create(election=e, user=request.user)
        return Response({"id": e.id, "title": e.title})


class DetailView(APIView):
    permission_classes = [IsActive]

    def get(self, request, pk):
        e, u = get_election(pk), request.user
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        ph = e.phase()
        if not (S.can_open(u, e) or (ph == "resultats" and S.in_scope(u, e))):
            return refus("Saisissez le code d'accès remis par la Coordination pour ouvrir ce module.", status.HTTP_403_FORBIDDEN)
        v = e.voters.filter(user=u).first()
        c = S.my_candidature(u, e)
        mine = [cand_out(c, True)] if c else []
        d = {**base(e), "posts": posts_out(e), "observer": e.observers.filter(pk=u.pk).exists(),
             "me": {"eligible": u.role == Role.ETUDIANT and S.in_scope(u, e), "enrolled": bool(v), "via": v.via if v else "",
                    "voted": bool(v and v.has_voted), "token": v.token_reveal if v else "", "candidatures": mine,
                    "inscription_ok": u.inscription == "validee"},
             "stats": {"voters": e.voters.count(), "ballots": e.ballots.count()}}
        if ph == "resultats":
            ok, bad = S.verify_chain(e)
            d["results"] = S.results(e)
            d["chain"] = {"valid": ok, "broken_at": bad}
            d["stats"]["eligible"] = S.scope_users(e).count()
        return Response(d)


class EnrolView(APIView):
    """POST {code?} : enrôlement (code acheté auprès de la Coordination, ou gratuit). Le paiement en ligne passe par /payer/."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    def post(self, request, pk):
        e = get_election(pk)
        if not e or not S.can_open(request.user, e):
            return refus("Ouvrez d'abord le module avec le code d'accès.", status.HTTP_403_FORBIDDEN)
        c = str(request.data.get("code") or "").strip()
        try:
            if c:
                v, new = S.enrol(e, request.user, "code", enrol_code=c)
            elif e.enrol_price == 0:
                v, new = S.enrol(e, request.user, "gratuit")
            else:
                return refus("Saisissez votre code d'enrôlement, ou payez l'enrôlement en ligne.")
        except S.Refus as x:
            return refus(str(x), status.HTTP_409_CONFLICT)
        if new:
            audit(request, "Enrôlement électeur", e.title, v.get_via_display())
        return Response({"enrolled": True, "token": v.token_reveal}, status=status.HTTP_201_CREATED if new else status.HTTP_200_OK)


class TokenSeenView(APIView):
    """POST : « J'ai noté mon jeton » — le jeton n'est plus affiché (seule son empreinte reste au serveur)."""
    permission_classes = [IsActive]

    def post(self, request, pk):
        Voter.objects.filter(election_id=pk, user=request.user).update(token_reveal="")
        return Response({"ok": True})


class CandidatureView(APIView):
    """POST (formulaire) : poste, slogan, programme, lien YouTube du discours, photo. Pendant le dépôt des candidatures,
    ou pendant le délai de correction après un refus. Une seule candidature par personne et par élection.
    DELETE : retrait par le candidat, avant l'ouverture du vote."""
    permission_classes = [IsActive]
    parser_classes = [MultiPartParser, FormParser, JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    @transaction.atomic
    def post(self, request, pk):
        e, u, d = get_election(pk), request.user, request.data
        if not e or not S.can_open(u, e):
            return refus("Ouvrez d'abord le module avec le code d'accès.", status.HTTP_403_FORBIDDEN)
        # Écriture sans effet : verrouille l'électeur, deux envois simultanés ne créent pas deux candidatures.
        Voter.objects.filter(election=e, user=u).update(via=F("via"))
        c, ph = S.my_candidature(u, e), e.phase()
        if ph != "candidatures" and not (c and S.can_edit(c)):
            late = c and c.status == "rejected" and ph == "campagne"
            return refus("Le délai de correction est dépassé." if late else "Le dépôt des candidatures n'est pas ouvert.", status.HTTP_409_CONFLICT)
        if not S.candidate_user_ok(u, e):
            return refus("Enrôlez-vous d'abord comme électeur : seuls les électeurs enrôlés peuvent se porter candidats.", status.HTTP_403_FORBIDDEN)
        if c and c.status == "approved":
            return refus("Candidature déjà validée : contactez la Coordination pour la modifier.", status.HTTP_409_CONFLICT)
        p = e.posts.filter(pk=d.get("post")).first()
        if not p:
            return refus("Choisissez le poste visé.")
        if c and ph != "candidatures" and p.pk != c.post_id:
            return refus("Le dépôt est clos : corrigez votre candidature sans changer de poste.", status.HTTP_409_CONFLICT)
        yt = S.youtube_id(d.get("youtube"))
        if yt is None:
            return refus("Lien YouTube non reconnu : collez le lien de la vidéo (youtube.com/watch?v=… ou youtu.be/…).")
        programme = str(d.get("programme") or "").strip()[:4000]
        if len(programme) < 30:
            return refus("Présentez votre programme (30 caractères au moins).")
        f = request.FILES.get("photo")
        ct = image_type(f) if f else ""
        if f and not ct:
            return refus("Photo : image JPEG, PNG ou WebP de 6 Mo au plus.")
        c = c or Candidate(user=u)
        if not f and not c.photo:
            return refus("Ajoutez votre photo de candidat.")
        # Anciennes candidatures sur d'autres postes (avant la règle « une seule ») : remplacées par celle-ci.
        Candidate.objects.filter(post__election=e, user=u).exclude(pk=c.pk).delete()
        c.post, c.programme, c.slogan = p, programme, str(d.get("slogan") or "").strip()[:140]
        c.youtube_id, c.status, c.note, c.rejected_at = yt, "pending", "", None
        if f:
            if c.photo:
                c.photo.delete(save=False)
            c.photo.save("photo", f, save=False)
            c.photo_type = ct
        c.save()
        notify_users(staff_users(), "systeme", f"Candidature à valider · {e.title}", f"{u.get_full_name()} · {p.title}", f"#/coord/elections?id={e.id}", actor=u)
        audit(request, "Candidature élection", e.title, p.title)
        return Response(cand_out(c, True), status=status.HTTP_201_CREATED)

    @transaction.atomic
    def delete(self, request, pk):
        e, u = get_election(pk), request.user
        if not e or not S.can_open(u, e):
            return refus("Ouvrez d'abord le module avec le code d'accès.", status.HTTP_403_FORBIDDEN)
        c = S.my_candidature(u, e)
        if not c or c.status == "withdrawn":
            return refus("Aucune candidature à retirer.", status.HTTP_404_NOT_FOUND)
        if not S.can_withdraw(c):
            return refus("Cette candidature ne peut plus être retirée.", status.HTTP_409_CONFLICT)
        c.status, c.note, c.rejected_at = "withdrawn", "", None
        c.save(update_fields=["status", "note", "rejected_at"])
        notify_users(staff_users(), "systeme", f"Candidature retirée · {e.title}", f"{u.get_full_name()} · {c.post.title}", f"#/coord/elections?id={e.id}", actor=u)
        audit(request, "Candidature retirée", e.title, c.post.title)
        return Response(cand_out(c, True))


class PhotoView(APIView):
    permission_classes = [IsActive]

    def get(self, request, pk, cid):
        e = get_election(pk)
        c = Candidate.objects.filter(pk=cid, post__election_id=pk).first()
        if not e or not c or not c.photo:
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        if not (S.can_open(request.user, e) or (e.phase() == "resultats" and S.in_scope(request.user, e))):
            return refus("Accès refusé.", status.HTTP_403_FORBIDDEN)
        if c.status != "approved" and not (S.is_staff(request.user) or c.user_id == request.user.pk):
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        resp = FileResponse(c.photo.open("rb"), content_type=c.photo_type or "image/jpeg")
        resp["X-Content-Type-Options"] = "nosniff"
        resp["Cache-Control"] = "private, max-age=3600"
        return resp


class VoteView(APIView):
    """POST {token, choices: {poste: [candidats]}} : vote unique et secret ; renvoie le reçu à vérifier dans l'urne."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "vote"

    def post(self, request, pk):
        e = get_election(pk)
        if not e or not S.can_open(request.user, e):
            return refus("Ouvrez d'abord le module avec le code d'accès.", status.HTTP_403_FORBIDDEN)
        try:
            b = S.cast(e, request.user, request.data.get("token"), request.data.get("choices"))
        except S.Refus as x:
            return refus(str(x), status.HTTP_409_CONFLICT)
        # Aucune trace horodatée liée au compte (journal, notification) : le secret du vote est préservé.
        return Response({"receipt": b.receipt, "seq": b.seq, "hash": b.hash}, status=status.HTTP_201_CREATED)


class UrneView(APIView):
    """GET ?recu= : urne publique (numéro, reçu, empreintes). Le contenu des bulletins n'apparaît qu'à la clôture."""
    permission_classes = [IsActive]

    def get(self, request, pk):
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        closed = e.phase() == "resultats"
        if not (S.can_open(request.user, e) or (closed and S.in_scope(request.user, e))):
            return refus("Accès refusé.", status.HTTP_403_FORBIDDEN)
        qs = e.ballots.all()
        r = str(request.query_params.get("recu") or "").strip().upper()
        found = qs.filter(receipt=r).first() if r else None
        ok, bad = S.verify_chain(e)
        rows = [{"seq": b.seq, "receipt": b.receipt, "hash": b.hash, "prev_hash": b.prev_hash, **({"choices": b.choices} if closed else {})} for b in qs]
        return Response({"election": e.id, "genesis": S.genesis(e), "closed": closed, "total": len(rows), "valid": ok, "broken_at": bad,
                         "ballots": rows, "search": ({"found": bool(found), "seq": found.seq if found else None} if r else None)})


# ─────────────── Coordination ───────────────

def read_election(d, e=None):
    out = {}
    if e is None or "title" in d:
        t = str(d.get("title") or "").strip()
        if not t:
            raise ValueError("Donnez un titre à l'élection.")
        out["title"] = t[:160]
    if "description" in d:
        out["description"] = str(d.get("description") or "").strip()[:1200]
    if e is None or "scope" in d:
        sc = str(d.get("scope") or "tous")
        if sc not in SCOPES:
            raise ValueError("Portée inconnue.")
        out["scope"] = sc
        out["scope_value"] = str(d.get("scope_value") or "").strip()[:160]
        if sc != "tous" and not out["scope_value"]:
            raise ValueError("Précisez l'université ou l'auditoire concerné.")
    for f in ("cand_start", "cand_end", "vote_start", "vote_end"):
        if e is None or f in d:
            v = parse_datetime(str(d.get(f) or ""))
            if not v:
                raise ValueError("Indiquez toutes les dates : candidatures (début, fin) et vote (début, fin).")
            out[f] = v
    dates = [out.get(f, getattr(e, f, None)) for f in ("cand_start", "cand_end", "vote_start", "vote_end")]
    if all(dates) and not (dates[0] < dates[1] <= dates[2] < dates[3]):
        raise ValueError("Ordre des dates : début des candidatures < fin des candidatures ≤ début du vote < fin du vote.")
    if e is None or "enrol_price" in d:
        try:
            price = Decimal(str(d.get("enrol_price") or "0").replace(",", ".").replace(" ", ""))
        except InvalidOperation:
            raise ValueError("Prix de l'enrôlement invalide.")
        if price < 0:
            raise ValueError("Prix de l'enrôlement invalide.")
        out["enrol_price"] = price.quantize(Decimal("0.01"))
    if "currency" in d:
        cur = str(d.get("currency") or "CDF").upper()
        if cur not in ("CDF", "USD"):
            raise ValueError("Monnaie : CDF ou USD.")
        out["currency"] = cur
    if "youtube_channel" in d:
        ch = S.channel_url(d.get("youtube_channel"))
        if ch is None:
            raise ValueError("Chaîne YouTube : lien youtube.com/@… attendu.")
        out["youtube_channel"] = ch
    return out


def sync_activity(e):
    """Enrôlement payant : activité de paiement liée (lien /payer/, QR code, Mobile Money ou virement)."""
    from paiements.models import Activity
    if e.enrol_price > 0:
        a = e.enrol_activity or Activity(created_by=e.created_by, reminder_hours=0)
        a.title, a.price, a.currency = f"Enrôlement · {e.title}"[:140], e.enrol_price, e.currency
        a.description = "Code d'enrôlement électeur : donne votre jeton de vote personnel."
        a.save()
        if not e.enrol_activity_id:
            e.enrol_activity = a
            e.save(update_fields=["enrol_activity"])
    elif e.enrol_activity_id:
        e.enrol_activity.state = "closed"
        e.enrol_activity.save(update_fields=["state"])


def admin_out(e):
    ok, bad = S.verify_chain(e)
    codes = e.enrol_codes.all()
    return {**base(e), "access_code": e.access_code, "scope_value": e.scope_value, "posts": posts_out(e, staff=True),
            "stats": {"eligible": S.scope_users(e).count(), "accesses": e.accesses.count(), "voters": e.voters.count(),
                      "voted": e.voters.filter(has_voted=True).count(), "ballots": e.ballots.count(),
                      "pending": Candidate.objects.filter(post__election=e, status="pending").count()},
            "codes": {"total": codes.count(), "used": codes.filter(used_by__isnull=False).count()},
            "chain": {"valid": ok, "broken_at": bad},
            "observers": [{"id": o.id, "name": o.get_full_name() or o.email, "email": o.email} for o in e.observers.all()],
            "results": S.results(e) if e.phase() == "resultats" else None}


class AdminListView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.elec.view", "post": "coord.elec.manage"}

    def get(self, request):
        from auditoires.models import AcademicYear, Auditoire
        auds = Auditoire.objects.filter(year=AcademicYear.current()).order_by("university", "filiere", "promotion")
        return Response({"elections": [admin_out(e) for e in Election.objects.all()], "scopes": SCOPES,
                         "auditoires": [{"id": a.id, "name": a.name, "university": a.university} for a in auds[:500]]})

    def post(self, request):
        try:
            f = read_election(request.data)
        except ValueError as x:
            return refus(str(x))
        posts = [p for p in (request.data.get("posts") or []) if str((p or {}).get("title") or "").strip()]
        if not posts:
            return refus("Ajoutez au moins un poste à pourvoir (ex. Président, Délégués…).")
        with transaction.atomic():  # jamais d'élection sans tous ses postes
            e = Election.objects.create(created_by=request.user, **f)
            for i, p in enumerate(posts[:20]):
                seats = int(p.get("seats") or 1) if str(p.get("seats") or "1").isdigit() else 1
                Post.objects.create(election=e, title=str(p["title"]).strip()[:120], seats=max(1, min(seats, 30)),
                                    allow_blank=p.get("allow_blank", True) is not False, order=i,
                                    conditions=str(p.get("conditions") or "").strip()[:1000])
            sync_activity(e)
            audit(request, "Élection créée", e.title, f"{S.scope_label(e)} · code {e.access_code}")
        return Response(admin_out(e), status=status.HTTP_201_CREATED)


class AdminDetailView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.elec.view", "patch": "coord.elec.manage"}

    def get(self, request, pk):
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        d = admin_out(e)
        d["voters"] = [{"id": v.id, "name": v.user.get_full_name() or v.user.email, "email": v.user.email, "via": v.get_via_display(),
                        "voted": v.has_voted, "enrolled_at": v.enrolled_at} for v in e.voters.select_related("user")]
        return Response(d)

    @transaction.atomic
    def patch(self, request, pk):
        # Un collègue qui enregistre pendant la clôture ne doit pas remettre l'ancienne date de fin.
        verrouiller(Election.objects.filter(pk=pk), "title")
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        if request.data.get("action") == "cloturer":
            if e.phase() != "vote":
                return refus("Seul un vote en cours peut être clôturé.")
            e.vote_end = timezone.now()
            e.save(update_fields=["vote_end"])
            audit(request, "Vote clôturé", e.title)
            return self.get(request, pk)
        ph = e.phase()
        data = dict(request.data)
        if ph in ("vote", "resultats"):
            blocked = [k for k in ("vote_start", "scope", "scope_value", "enrol_price") if k in data]
            if blocked:
                return refus("Le vote a commencé : la portée, le prix et l'ouverture du vote ne changent plus.")
            # Champs que le site renvoie sans les avoir changés : acceptés s'ils sont identiques (dates à la minute), refusés sinon.
            # Sans cela, une nouvelle date de clôture rouvrirait un vote dont les résultats sont déjà publics.
            for k in ("cand_start", "cand_end", "currency", *(("vote_end",) if ph == "resultats" else ())):
                if k not in data:
                    continue
                v, now = data.pop(k), getattr(e, k)
                if k != "currency":
                    d = parse_datetime(str(v or ""))
                    same = bool(d and timezone.is_aware(d) and abs((d - now).total_seconds()) < 60)
                else:
                    same = str(v or "").upper() == now
                if not same:
                    return refus("Le vote est clos : ses dates ne changent plus." if ph == "resultats" else
                                 "Le vote a commencé : les dates de candidature et la monnaie ne changent plus.", status.HTTP_409_CONFLICT)
        try:
            f = read_election(data, e)
        except ValueError as x:
            return refus(str(x))
        for k, v in f.items():
            setattr(e, k, v)
        e.save()
        sync_activity(e)
        audit(request, "Élection modifiée", e.title, ", ".join(f) or "—")
        return self.get(request, pk)


class AdminPostView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.elec.manage", "patch": "coord.elec.manage", "delete": "coord.elec.manage"}

    def post(self, request, pk):
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        if e.phase() in ("vote", "resultats"):
            return refus("Le vote a commencé : les postes ne changent plus.", status.HTTP_409_CONFLICT)
        t = str(request.data.get("title") or "").strip()
        if not t:
            return refus("Nom du poste ?")
        seats = int(request.data.get("seats") or 1) if str(request.data.get("seats") or "1").isdigit() else 1
        Post.objects.create(election=e, title=t[:120], seats=max(1, min(seats, 30)), allow_blank=request.data.get("allow_blank", True) is not False,
                            order=e.posts.count(), conditions=str(request.data.get("conditions") or "").strip()[:1000])
        return AdminDetailView().get(request, pk)

    def patch(self, request, pk, pid):
        """PATCH {conditions} : conditions pour se porter candidat à ce poste."""
        e = get_election(pk)
        p = e and e.posts.filter(pk=pid).first()
        if not p:
            return refus("Poste introuvable.", status.HTTP_404_NOT_FOUND)
        if e.phase() in ("vote", "resultats"):
            return refus("Le vote a commencé : les postes ne changent plus.", status.HTTP_409_CONFLICT)
        p.conditions = str(request.data.get("conditions") or "").strip()[:1000]
        p.save(update_fields=["conditions"])
        audit(request, "Conditions du poste modifiées", e.title, p.title)
        return AdminDetailView().get(request, pk)

    def delete(self, request, pk, pid):
        e = get_election(pk)
        if not e or e.phase() in ("vote", "resultats"):
            return refus("Le vote a commencé : les postes ne changent plus.", status.HTTP_409_CONFLICT)
        e.posts.filter(pk=pid).delete()
        return AdminDetailView().get(request, pk)


class AdminCandidateView(APIView):
    """POST {action: approve | reject, note} : validation des candidatures (avant le vote)."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.elec.manage"}

    @transaction.atomic
    def post(self, request, pk, cid):
        verrouiller(Candidate.objects.filter(pk=cid, post__election_id=pk), "status")  # deux décisions simultanées : la seconde lit la première
        e = get_election(pk)
        c = Candidate.objects.filter(pk=cid, post__election_id=pk).select_related("user", "post__election").first()
        if not e or not c:
            return refus("Candidature introuvable.", status.HTTP_404_NOT_FOUND)
        if e.phase() in ("vote", "resultats"):
            return refus("Le vote a commencé : les candidatures sont figées.", status.HTTP_409_CONFLICT)
        if c.status == "withdrawn":
            return refus("Le candidat a retiré sa candidature.", status.HTTP_409_CONFLICT)
        act, note = request.data.get("action"), str(request.data.get("note") or "").strip()[:300]
        if (act, c.status) == ("approve", "approved") or (act, c.status, c.note) == ("reject", "rejected", note):
            return AdminDetailView().get(request, pk)  # même décision envoyée deux fois : le candidat n'est prévenu qu'une fois
        body = f"Élection « {e.title} » : votre page de candidat est publiée."
        if act == "approve":
            if Candidate.objects.filter(post__election=e, user=c.user, status="approved").exclude(pk=c.pk).exists():
                return refus("Cet étudiant a déjà une candidature validée dans cette élection.", status.HTTP_409_CONFLICT)
            c.status, c.note, c.rejected_at = "approved", "", None
            title = f"Candidature validée · {c.post.title}"
        elif act == "reject":
            if len(note) < 5:
                return refus("Indiquez le motif du refus : le candidat le recevra.")
            c.status, c.note, c.rejected_at = "rejected", note, timezone.now()
            body = f"{note} · Corrigez et renvoyez avant le {timezone.localtime(S.correct_until(c)):%d/%m à %Hh%M}."
            title = f"Candidature refusée · {c.post.title}"
        else:
            return refus("Action inconnue.")
        c.save(update_fields=["status", "note", "rejected_at"])
        notify_users([c.user], "systeme", title, body, S.LINK, actor=request.user)
        audit(request, title, c.user, e.title)
        return AdminDetailView().get(request, pk)


class AdminCodesView(APIView):
    """GET : codes d'enrôlement (à imprimer et vendre) · POST {count} : nouveaux codes."""
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.elec.view", "post": "coord.elec.manage"}

    def get(self, request, pk):
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        return Response({"codes": [{"code": c.code, "used": bool(c.used_by_id), "used_at": c.used_at} for c in e.enrol_codes.all()]})

    def post(self, request, pk):
        e = get_election(pk)
        if not e:
            return refus("Élection introuvable.", status.HTTP_404_NOT_FOUND)
        n = int(request.data.get("count") or 0) if str(request.data.get("count") or "").isdigit() else 0
        if not 1 <= n <= 500:
            return refus("Entre 1 et 500 codes à la fois.")
        made = S.make_codes(e, n)
        audit(request, "Codes d'enrôlement générés", e.title, f"{n} code(s)")
        return Response({"made": made, **self.get(request, pk).data}, status=status.HTTP_201_CREATED)


class AdminObserverView(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.elec.manage"}

    def post(self, request, pk):
        e = get_election(pk)
        u = User.objects.filter(email__iexact=str(request.data.get("email") or "").strip()).first()
        if not e or not u:
            return refus("Aucun compte STEP-Up avec cet e-mail.", status.HTTP_404_NOT_FOUND)
        if request.data.get("remove"):
            e.observers.remove(u)
        else:
            e.observers.add(u)
            notify_users([u], "systeme", f"Observateur · {e.title}", "Vous suivez la participation et l'intégrité de l'urne, sans pouvoir rien modifier.", S.LINK, actor=request.user)
        audit(request, "Observateur d'élection", e.title, f"{'retiré' if request.data.get('remove') else 'ajouté'} : {u.email}")
        return AdminDetailView().get(request, pk)


class AdminTokenView(APIView):
    """POST : nouveau jeton pour un électeur qui a perdu le sien (seulement s'il n'a pas voté)."""
    permission_classes = [IsCoordination]
    team_tasks = {"post": "coord.elec.manage"}

    def post(self, request, pk, vid):
        v = Voter.objects.filter(pk=vid, election_id=pk).select_related("user", "election").first()
        if not v:
            return refus("Électeur introuvable.", status.HTTP_404_NOT_FOUND)
        if v.has_voted:
            return refus("Cet électeur a déjà voté.", status.HTTP_409_CONFLICT)
        S.set_token(v)
        v.save(update_fields=["token_hash", "token_reveal"])
        notify_users([v.user], "systeme", f"Nouveau jeton de vote · {v.election.title}", "Votre nouveau jeton vous attend dans le module Élections. L'ancien ne fonctionne plus.", S.LINK, actor=request.user)
        audit(request, "Jeton de vote réémis", v.user, v.election.title)
        return Response({"ok": True})


class ObservationView(APIView):
    """Observateurs (et Coordination) : participation en direct et intégrité de l'urne, sans les choix avant la clôture."""
    permission_classes = [IsActive]

    def get(self, request, pk):
        e = get_election(pk)
        if not e or not (S.is_staff(request.user) or e.observers.filter(pk=request.user.pk).exists()):
            return refus("Réservé aux observateurs de l'élection.", status.HTTP_403_FORBIDDEN)
        ok, bad = S.verify_chain(e)
        return Response({**base(e), "chain": {"valid": ok, "broken_at": bad},
                         "stats": {"eligible": S.scope_users(e).count(), "voters": e.voters.count(), "voted": e.voters.filter(has_voted=True).count(),
                                   "ballots": e.ballots.count()},
                         "emargement": [{"name": v.user.get_full_name() or v.user.email, "voted": v.has_voted} for v in e.voters.select_related("user")]})
