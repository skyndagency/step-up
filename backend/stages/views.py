"""API des stages académiques : GET /api/stages/sync/ · POST /api/stages/<action>/ (docs/stages-academiques.md)."""
from django.db import transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, User, audit
from accounts.permissions import IsActive
from . import flow as F
from .models import Availability, Internship, Rectification, StageCode, StageRequest, Thread, ThreadRead


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def pk(raw, prefix):
    s = str(raw or "").removeprefix(prefix)
    return int(s) if s.isdigit() else 0


class SyncView(APIView):
    permission_classes = [IsActive]

    def get(self, request):
        return Response(F.snapshot(request.user))


def need(u, role, task=None):
    if u.role != role:
        raise F.Refus({"entreprise": "Action réservée aux entreprises.", "universite": "Réservé au Département des stages de l’établissement.",
                       "etudiant": "Réservé aux étudiants."}[role])
    if task:
        team.check(u, task)


def code_for_uni(u, raw):
    c = StageCode.objects.filter(pk=pk(raw, "sc-")).select_related("student").first()
    if not c or not F.same_uni(c.university, F.uni_of(u)):
        raise F.Refus("Code introuvable.")
    return c


def code_for_company(u, raw):
    c = StageCode.objects.filter(pk=pk(raw, "sc-")).select_related("student").first()
    if not c or F.org(u).pk not in (c.companies or []):
        raise F.Refus("Autorisation introuvable.")
    return c


def it_for_company(u, raw):
    it = Internship.objects.filter(pk=pk(raw, "st-"), entreprise=F.org(u)).select_related("student", "entreprise").first()
    if not it:
        raise F.Refus("Stage introuvable.")
    return it


def it_for_uni(u, raw):
    it = Internship.objects.filter(pk=pk(raw, "st-")).select_related("student", "entreprise").first()
    if not it or not F.same_uni(it.university, F.uni_of(u)):
        raise F.Refus("Stage introuvable.")
    return it


def thread_for(u, raw):
    t = Thread.objects.filter(pk=pk(raw, "th-")).select_related("entreprise", "internship__student").first()
    ok = t and ((F.is_uni(u) and F.same_uni(t.university, F.uni_of(u)) and team.can(u, "uni.suivi.threads"))
                or (u.role == Role.ENTREPRISE and t.entreprise_id == F.org(u).pk and team.can(u, "ent.etab.threads")))
    if not ok:
        raise F.Refus("Fil introuvable.")
    return t


class ActionView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request, action):
        u, d = request.user, request.data
        try:
            with transaction.atomic():
                out = self.run(request, u, d, action)
        except F.Refus as e:
            return refus(str(e))
        except PermissionDenied as e:
            return refus(str(e.detail), status.HTTP_403_FORBIDDEN)
        return Response({"ok": True, **(out or {})})

    def run(self, request, u, d, action):
        if action == "disponibilite":
            need(u, Role.ENTREPRISE, "ent.aca.dispo")
            a, _ = Availability.objects.get_or_create(entreprise=F.org(u))
            if "open" in d:
                a.open = bool(d.get("open"))
            if "capacity" in d:
                v = d.get("capacity")
                if v in ("", None):
                    a.capacity = None
                else:
                    try:
                        v = int(v)
                    except (TypeError, ValueError):
                        v = 0
                    if not 1 <= v <= 200:
                        raise F.Refus("Nombre de places : entier entre 1 et 200, ou vide.")
                    a.capacity = v
            if "fields" in d:
                a.fields = list(dict.fromkeys(str(x).strip()[:120] for x in (d.get("fields") or []) if str(x).strip()))[:30]
            a.save()
            if "open" in d:
                audit(request, "Ouvert aux demandes de stage académique" if a.open else "Fermé aux demandes de stage académique", F.name(F.org(u)))
            return {"academic": F.availability(F.org(u))}
        if action == "demande":
            need(u, Role.ETUDIANT, "etu.stage.request")
            r = F.create_request(u, d)
            audit(request, "Demande d’autorisation de stage", F.name(u), f"{F.name(r.company1)} / {F.name(r.company2)}")
            return {"request": F.req_view(r, u)}
        if action == "demande-valider":
            need(u, Role.UNIVERSITE, "uni.dem.approve")
            team.check(u, "uni.codes.generate")
            r = StageRequest.objects.select_for_update().filter(pk=pk(d.get("id"), "rq-")).first()
            if not r or not F.same_uni(r.university, F.uni_of(u)):
                raise F.Refus("Demande introuvable.")
            if r.status != "pending_department":
                raise F.Refus("Demande déjà traitée.")
            L = dict(d.get("letter") or {})
            L.setdefault("debut", r.debut.isoformat())
            L.setdefault("fin", r.fin.isoformat())
            L["debut"], L["fin"] = L.get("debut") or r.debut.isoformat(), L.get("fin") or r.fin.isoformat()
            c = F.generate(u, r.student, {**L, "companies": [r.company1_id, r.company2_id], "sigle": d.get("sigle")})
            r.status, r.code, r.validated_by, r.validated_at = "approved", c, u, timezone.now()
            r.save()
            audit(request, "Code de stage généré", c.code, f"{F.name(r.student)} · demande validée")
            return {"code": F.code_view(c, u), "request": F.req_view(r, u)}
        if action == "demande-refuser":
            need(u, Role.UNIVERSITE, "uni.dem.reject")
            r = StageRequest.objects.filter(pk=pk(d.get("id"), "rq-")).first()
            if not r or not F.same_uni(r.university, F.uni_of(u)):
                raise F.Refus("Demande introuvable.")
            if r.status != "pending_department":
                raise F.Refus("Demande déjà traitée.")
            reason = str(d.get("reason") or "").strip()
            if not reason:
                raise F.Refus("Indiquez le motif du refus.")
            r.status, r.rejection_reason, r.validated_by, r.validated_at = "rejected", reason[:500], u, timezone.now()
            r.save()
            from messaging.services import system_message
            system_message([r.student], "Demande d’autorisation de stage refusée",
                           f"Bonjour {r.student.first_name},\n\nLe Département des stages de votre établissement n’a pas validé votre demande.\nMotif : {reason}\n\nVous pouvez déposer une nouvelle demande depuis votre espace > Mon stage académique.\n\nL’équipe STEP-Up", "#/stage-academique")
            audit(request, "Demande d’autorisation refusée", F.name(r.student), reason)
            return {}
        if action == "generer":
            need(u, Role.UNIVERSITE, "uni.codes.generate")
            s = User.objects.filter(pk=pk(d.get("student"), "srv-u"), role=Role.ETUDIANT).first()
            c = F.generate(u, s, d)
            audit(request, "Code de stage généré", c.code, F.name(s))
            return {"code": F.code_view(c, u)}
        if action == "revoquer":
            need(u, Role.UNIVERSITE, "uni.codes.revoke")
            c = code_for_uni(u, d.get("id"))
            if c.status != "active":
                raise F.Refus("Seul un code actif peut être révoqué.")
            motif = str(d.get("motif") or "").strip()
            if not motif:
                raise F.Refus("Indiquez le motif.")
            c.status, c.revoked_at, c.revoke_motif = "revoked", timezone.now(), motif[:300]
            c.save()
            from messaging.services import system_message
            system_message([c.student], "Code de stage révoqué", f"Bonjour {c.student.first_name},\n\nVotre code {c.code} a été révoqué par votre établissement.\nMotif : {motif}", "#/stage-academique")
            audit(request, "Code de stage révoqué", c.code, motif)
            return {}
        if action == "decliner":
            need(u, Role.ENTREPRISE, "ent.aca.decide")
            c = code_for_company(u, d.get("id"))
            F.company_decline(u, c, d.get("motif"))
            audit(request, "Stage académique décliné", c.code, F.name(F.org(u)))
            return {}
        if action == "accueillir":
            need(u, Role.ENTREPRISE, "ent.aca.decide")
            c = code_for_company(u, d.get("id"))
            it = F.company_validate(u, c, d)
            audit(request, "Stage académique validé", c.code, it.ref)
            return {"internship": F.it_view(it, u)}
        if action == "cotation":
            need(u, Role.ENTREPRISE, "ent.stag.cotation")
            it = it_for_company(u, d.get("id"))
            relocked = F.save_cotation(u, it, d)
            return {"relocked": relocked}
        if action == "lot":
            need(u, Role.ENTREPRISE, "ent.stag.send")
            its = [it_for_company(u, x) for x in (d.get("ids") or [])]
            refs = F.send_batch(u, its)
            for r in refs:
                audit(request, "Lot de cotations envoyé", r, F.name(F.org(u)))
            return {"refs": refs}
        if action == "rectification":
            need(u, Role.ENTREPRISE, "ent.stag.rectif")
            it = it_for_company(u, d.get("id"))
            F.request_rectification(u, it, d)
            return {}
        if action == "valider":
            need(u, Role.UNIVERSITE, "uni.cot.validate")
            its = []
            for x in d.get("ids") or []:
                try:
                    its.append(it_for_uni(u, x))
                except F.Refus:
                    pass
            n, skipped = F.validate(u, its, d.get("note") or "")
            if n:
                audit(request, "Validation académique groupée", F.name(F.org(u)), f"{n} cotation(s)")
            return {"n": n, "skipped": skipped}
        if action == "rectification-decider":
            need(u, Role.UNIVERSITE, "uni.cot.rectif")
            r = Rectification.objects.select_related("internship").filter(pk=pk(d.get("id"), "rc-")).first()
            if not r or not F.same_uni(r.internship.university, F.uni_of(u)):
                raise F.Refus("Demande introuvable.")
            F.decide_rectification(u, r, bool(d.get("approve")), d.get("note") or "", d.get("hours") or 48)
            audit(request, "Rectification approuvée" if d.get("approve") else "Rectification refusée", r.internship.ref, d.get("note") or "")
            return {}
        if action == "fil-envoyer":
            t = thread_for(u, d.get("id"))
            F.send_thread(u, t, d.get("body"))
            return {}
        if action == "fil-lu":
            t = thread_for(u, d.get("id"))
            ThreadRead.objects.update_or_create(thread=t, user=u, defaults={"at": timezone.now()})
            return {}
        raise F.Refus("Action inconnue.")
