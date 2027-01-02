"""Espace administrateur d'une université (docs/universites.md) : vue d'ensemble, étudiants, auditoires et journal de son équipe.

Chaque lecture est limitée à l'université du compte connecté, et à la tâche du membre d'équipe. Un étudiant pas encore validé n'est que
déclaré : on montre son nom et sa promotion, sans matricule. STEP-Up garde la validation des inscriptions."""
from django.core.paginator import Paginator
from django.db.models import Count, Q
from django.utils import timezone
from rest_framework.response import Response

from accounts import team
from accounts.models import AuditLog, Inscription, Role, Statut, User
from accounts.permissions import HasRole
from auditoires.models import PROMOTIONS, AcademicYear, Auditoire, ChefCandidature, Membership
from . import espace
from . import modules as M
from . import services as S
from .vues_parcours import Base

PAR_PAGE = 50
VOIR_ETUDIANTS, VOIR_AUDITOIRES, VOIR_JOURNAL = "uni.etu.view", "uni.cp.view", team.TEAM_MANAGE


def etudiants_de(nom):
    return User.objects.filter(espace.filtre("universite", nom), role=Role.ETUDIANT).exclude(statut=Statut.SUPPRIME)


def auditoires_de(nom):
    return Auditoire.objects.filter(espace.filtre("university", nom), year=AcademicYear.current())


class Administration(Base):
    class permission(HasRole):
        roles = (Role.UNIVERSITE,)

    permission_classes = [permission]

    def nom(self):
        """Nom de l'université du compte. Un coordonnateur pas encore validé n'en a pas : son espace n'est pas ouvert."""
        nom = S.nom_du_compte(team.org_of(self.request.user))
        if not nom:
            raise S.Refus("Votre espace s’ouvrira après la validation de votre demande.")
        return nom


class VueView(Administration):
    team_tasks = {"get": team.Any(VOIR_ETUDIANTS, VOIR_AUDITOIRES, VOIR_JOURNAL)}

    def get(self, request):
        u, nom = request.user, self.nom()
        droits = {"etudiants": team.can(u, VOIR_ETUDIANTS), "auditoires": team.can(u, VOIR_AUDITOIRES), "journal": team.can(u, VOIR_JOURNAL)}
        out = {"droits": droits, "annee": AcademicYear.current().label, "a_faire": self.a_faire(u, nom)}
        if droits["etudiants"]:
            qs = etudiants_de(nom)
            valides = qs.filter(inscription=Inscription.VALIDEE)
            n = dict(valides.order_by().values_list("promotion").annotate(n=Count("pk")))
            out["etudiants"] = {"valides": sum(n.values()), "attente": qs.filter(inscription=Inscription.ATTENTE).count(),
                                "confirmes": valides.filter(cp_validated_at__isnull=False).count(),
                                "promotions": [{"id": k, "nom": l, "n": n[k]} for k, l in PROMOTIONS.items() if n.get(k)],
                                "sans_promotion": sum(v for k, v in n.items() if k not in PROMOTIONS)}
        if droits["auditoires"]:
            a = auditoires_de(nom)
            out["auditoires"] = {"total": a.count(), "sans_cp": a.filter(chef=None).count()}
        return Response(out)

    def a_faire(self, u, nom):
        """Ce qui attend une décision de ce compte, selon ses tâches et les modules ouverts."""
        l, fiche = [], M.fiche_du_compte(u)
        fermes = fiche.modules_fermes if fiche else []

        def ajouter(tache, texte, n, lien, module=""):
            if n and team.can(u, tache) and module not in fermes:
                l.append({"texte": texte, "n": n, "lien": lien})
        from rendezvous.models import RendezVous
        from stages.models import StageRequest
        ajouter("uni.cp.validate", "Candidatures de chefs de promotion", ChefCandidature.objects.filter(
            espace.filtre("student__universite", nom), year=AcademicYear.current(), status="pending").count(), "#/universite/fiche?tab=cp")
        ajouter("uni.cp.view", "Auditoires sans chef de promotion", auditoires_de(nom).filter(chef=None).count(), "#/universite/administration?tab=auditoires")
        ajouter("uni.dem.view", "Demandes de stage", StageRequest.objects.filter(espace.filtre("university", nom), status="pending_department").count(), "#/universite/codes", "stage")
        ajouter("uni.rdv.manage", "Demandes de rendez-vous", RendezVous.objects.filter(
            espace.filtre("university", nom), statut="attente", jour__gte=timezone.localdate()).count(), "#/rendez-vous", "rendezvous")
        return l


class EtudiantsView(Administration):
    team_tasks = {"get": VOIR_ETUDIANTS}

    def get(self, request):
        p, qs = request.query_params, etudiants_de(self.nom())
        n = dict(qs.order_by().values_list("inscription").annotate(n=Count("pk")))
        etat = p.get("etat") if p.get("etat") in (Inscription.VALIDEE, Inscription.ATTENTE) else Inscription.VALIDEE
        qs = qs.filter(inscription=etat)
        filieres = sorted({f.strip() for f in qs.order_by().values_list("filiere", flat=True).distinct() if f.strip()}, key=S.fold)
        if p.get("promotion") in PROMOTIONS:
            qs = qs.filter(promotion=p["promotion"])
        if p.get("filiere"):
            qs = qs.filter(filiere__iexact=p["filiere"].strip())
        for mot in (p.get("q") or "").split()[:4]:
            ici = Q(first_name__icontains=mot) | Q(last_name__icontains=mot) | Q(postnom__icontains=mot)
            qs = qs.filter(ici | Q(matricule__icontains=mot) if etat == Inscription.VALIDEE else ici)
        page = Paginator(qs.order_by("last_name", "first_name", "pk"), PAR_PAGE).get_page(p.get("page"))
        roles = {m.student_id: m for m in Membership.objects.filter(student__in=[u.pk for u in page], auditoire__year=AcademicYear.current()).select_related("auditoire")}
        valide = etat == Inscription.VALIDEE

        def ligne(u):
            m = roles.get(u.pk)
            return {"id": u.pk, "nom": " ".join(x for x in (u.last_name, u.postnom, u.first_name) if x), "promotion": PROMOTIONS.get(u.promotion, ""), "filiere": u.filiere,
                    "matricule": u.matricule if valide else "", "confirme": bool(u.cp_validated_at), "suspendu": u.statut == Statut.SUSPENDU,
                    "auditoire": m.auditoire.name if m else "", "role": m.get_role_display() if m and m.role != Membership.Role.MEMBRE else ""}
        return Response({"etudiants": [ligne(u) for u in page], "total": page.paginator.count, "page": page.number, "pages": page.paginator.num_pages,
                         "filieres": filieres, "promotions": [{"id": k, "nom": v} for k, v in PROMOTIONS.items()],
                         "comptes": {"validee": n.get(Inscription.VALIDEE, 0), "attente": n.get(Inscription.ATTENTE, 0)}})


class AuditoiresView(Administration):
    team_tasks = {"get": VOIR_AUDITOIRES}

    def get(self, request):
        ordre = list(PROMOTIONS)
        auds = auditoires_de(self.nom()).select_related("chef").prefetch_related("memberships__student").annotate(
            attente=Count("requests", filter=Q(requests__status="pending"), distinct=True))
        rang = lambda a: (S.fold(a.filiere), ordre.index(a.promotion) if a.promotion in ordre else 99, a.pk)
        return Response({"annee": AcademicYear.current().label, "auditoires": [
            {"id": a.pk, "nom": a.name, "chef": a.chef.get_full_name() if a.chef else "", "attente": a.attente, "membres": len(a.memberships.all()),
             "adjoint": next((m.student.get_full_name() for m in a.memberships.all() if m.role == Membership.Role.ADJOINT), "")} for a in sorted(auds, key=rang)]})


class JournalView(Administration):
    """Actions du coordonnateur et de son équipe. L'adresse IP reste réservée à STEP-Up."""
    team_tasks = {"get": VOIR_JOURNAL}

    def get(self, request):
        self.nom()
        chef = team.org_of(request.user)
        page = Paginator(AuditLog.objects.filter(Q(actor=chef) | Q(actor__team_of=chef)).select_related("actor").order_by("-at", "-pk"), PAR_PAGE).get_page(request.query_params.get("page"))
        return Response({"lignes": [{"id": x.pk, "le": x.at, "par": x.actor.get_full_name() or x.actor.email, "action": x.action, "cible": x.target, "detail": x.detail} for x in page],
                         "page": page.number, "pages": page.paginator.num_pages})
