"""API des sondages (docs/sondages.md)."""
from django.db import transaction
from django.db.models import Count
from rest_framework import status
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Inscription, audit
from accounts.permissions import IsCoordination, IsEtudiant
from accounts.verrou import verrouiller
from points import conseil
from points.services import Refus
from . import services as S
from .models import SCOPES, STATUTS, Sondage

ETATS = {"brouillon": "Brouillon", "a_venir": "À venir", "ouvert": "Ouvert", "clos": "Clos", "annule": "Annulé"}


def base(s):
    e = s.etat()
    return {"id": s.pk, "titre": s.titre, "description": s.description, "debut": s.debut, "fin": s.fin, "points": s.points,
            "resultats_direct": s.resultats_direct, "etat": e, "etat_label": ETATS[e], "scope_label": S.scope_label(s)}


# ─────────────── Étudiant ───────────────

class Etudiant(IsEtudiant):
    def has_permission(self, request, view):
        if not super().has_permission(request, view):
            return False
        if request.user.inscription != Inscription.VALIDEE:
            self.message = "Les sondages s’ouvriront dès que votre inscription sera validée."
            return False
        return True


def visibles(u):
    return Sondage.objects.filter(S.pour_etudiant(u), statut__in=("PUBLIE", "CLOS"))


class ListView(APIView):
    permission_classes = [Etudiant]

    def get(self, request):
        faits = set(request.user.sondages_participations.values_list("sondage_id", flat=True))
        rang = {"ouvert": 0, "a_venir": 1, "clos": 2}
        out = [{**base(s), "questions_count": s.nq, "repondu": s.pk in faits} for s in visibles(request.user).annotate(nq=Count("questions"))[:100]]
        return Response({"sondages": sorted(out, key=lambda x: (rang[x["etat"]], x["repondu"]))})


class DetailView(APIView):
    permission_classes = [Etudiant]

    def get(self, request, pk):
        s = visibles(request.user).filter(pk=pk).first()
        if not s:
            raise Refus("Sondage introuvable", 404)
        repondu = s.participations.filter(user=request.user).exists()
        voir = s.etat() == "clos" or (s.resultats_direct and repondu)
        return Response({**base(s), "repondu": repondu, "resultats_visibles": voir, "questions": S.questions_out(s, voir),
                         **({"participants": s.participations.count()} if voir else {})})


class RepondreView(APIView):
    """POST {reponses: [{question, choix: [id], autre}]}"""
    permission_classes = [Etudiant]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    def post(self, request, pk):
        d = request.data if isinstance(request.data, dict) else {}
        points, attente = S.repondre(request.user, pk, d.get("reponses"))
        return Response({"points": points, "points_en_attente": attente}, status=status.HTTP_201_CREATED)


# ─────────────── Coordination ───────────────

def admin_out(s, u, detail=False):
    d = {**base(s), "scope": s.scope, "scope_value": s.scope_value, "statut": s.statut, "statut_label": STATUTS[s.statut],
         "participants": s.participations.count(), "questions_count": s.questions.count(), "conseil": conseil.infos(s, u) if s.points else None}
    if s.points and not s.proposable:
        d["conseil"].update(a_proposer=False, a_signer=False)
    if detail:
        d.update(questions=S.questions_out(s, s.statut != "BROUILLON", textes=True), concernes=S.concernes(s).count(), budget_pret=S.budget_pret(s))
    return d


def trouver(pk):
    s = Sondage.objects.filter(pk=pk).first()
    if not s:
        raise Refus("Sondage introuvable", 404)
    return s


class Gestion(APIView):
    permission_classes = [IsCoordination]
    team_tasks = {"get": "coord.sond.view", "post": "coord.sond.manage", "put": "coord.sond.manage", "delete": "coord.sond.manage"}


def exiger_budget(s, u):
    """Les points viennent du budget d'une université : seule sa coordination (ou STEP-Up) les engage."""
    if s.points:
        conseil.exiger(u, s.universite)


class AdminListView(Gestion):
    def get(self, request):
        from auditoires.models import AcademicYear, Auditoire
        auds = Auditoire.objects.filter(year=AcademicYear.current()).order_by("university", "filiere", "promotion")
        return Response({"sondages": [admin_out(s, request.user) for s in Sondage.objects.all()[:300]], "scopes": SCOPES,
                         "auditoires": [{"id": a.id, "name": a.name, "university": a.university} for a in auds[:500]]})

    @transaction.atomic
    def post(self, request):
        f, questions = S.lire(request.data)
        s = Sondage(cree_par=request.user, **f)
        exiger_budget(s, request.user)
        s.save()
        S.ecrire_questions(s, questions)
        audit(request, "Sondage créé", s.titre, f"{S.scope_label(s)} · {len(questions)} question(s) · {s.points} point(s)")
        return Response(admin_out(s, request.user, True), status=status.HTTP_201_CREATED)


class AdminDetailView(Gestion):
    def get(self, request, pk):
        return Response(admin_out(trouver(pk), request.user, True))

    @transaction.atomic
    def put(self, request, pk):
        verrouiller(Sondage.objects.filter(pk=pk), "titre")
        s = trouver(pk)
        if s.statut != "BROUILLON":
            raise Refus("Un sondage publié ne se modifie plus")
        exiger_budget(s, request.user)
        f, questions = S.lire(request.data)
        for k, v in f.items():
            setattr(s, k, v)
        exiger_budget(s, request.user)
        conseil.effacer_signatures(s)  # le conseil signe ce qu'il a lu : une modification se propose à nouveau
        s.save()
        S.ecrire_questions(s, questions)
        audit(request, "Sondage modifié", s.titre)
        return Response(admin_out(s, request.user, True))

    @transaction.atomic
    def delete(self, request, pk):
        verrouiller(Sondage.objects.filter(pk=pk), "titre")
        s = trouver(pk)
        if s.statut != "BROUILLON":
            raise Refus("Seul un brouillon se supprime")
        exiger_budget(s, request.user)
        audit(request, "Sondage supprimé", s.titre, "Brouillon")
        s.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class AdminActionView(Gestion):
    """publier (avec des points : proposer au conseil), clore, annuler."""

    @transaction.atomic
    def post(self, request, pk, action):
        verrouiller(Sondage.objects.filter(pk=pk), "titre")
        s, u = trouver(pk), request.user
        if action == "publier":
            if s.statut != "BROUILLON":
                raise Refus("Ce sondage n’est plus un brouillon")
            if s.points:
                conseil.agir(request, "sondage", pk, "proposer")
                return Response(admin_out(trouver(pk), u, True))
            S.mettre_en_ligne(s, u)
        elif action == "clore":
            if s.statut != "PUBLIE":
                raise Refus("Seul un sondage publié se clôture")
            S.clore(s, u)
        elif action == "annuler":
            if s.statut != "PUBLIE":
                raise Refus("Seul un sondage publié s’annule")
            s.statut = "ANNULEE"
        else:
            raise Refus("Action inconnue", 404)
        s.save()
        audit(request, {"publier": "Sondage publié", "clore": "Sondage clos", "annuler": "Sondage annulé"}[action], s.titre)
        return Response(admin_out(s, u, True))
