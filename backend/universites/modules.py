"""Modules choisis par université (docs/universites.md, « Modules par université »).

Tous sont ouverts au départ. Un module fermé disparaît des menus des étudiants et des comptes de l'université, et le serveur refuse
ses actions. Rien n'est effacé : on le retrouve tel quel en le rouvrant. La fermeture ne joue que si la fiche est active."""
from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts.models import Role
from accounts.team import org_of
from . import espace
from . import services as S
from .models import Universite

MODULES = {"stage": "Stage académique", "rendezvous": "Rendez-vous", "elections": "Élections", "sondages": "Sondages", "points": "Points"}
# Adresses de l'API d'un module. Vrai : la lecture reste permise (la synchronisation des stages est commune à tous les écrans).
ADRESSES = (("/api/stages/", "stage", True), ("/api/rendez-vous/", "rendezvous", False), ("/api/elections/", "elections", False),
            ("/api/sondages/", "sondages", False), ("/api/points/espace/", "points", False))


def fiche_du_compte(u):
    """Fiche active de l'université dont le compte habite l'espace privé, ou None."""
    u = org_of(u)
    f = S.trouver(S.nom_du_compte(u)) if u.role in (Role.ETUDIANT, Role.UNIVERSITE) and espace.entre(u) else None
    return f if f and f.statut == Universite.Statut.ACTIVE else None


def ferme(u, module):
    f = fiche_du_compte(u)
    return bool(f and module in f.modules_fermes)


def refus(request):
    """Message de refus si cette adresse appartient à un module fermé pour ce compte, ou ""."""
    if request.user.role not in (Role.ETUDIANT, Role.UNIVERSITE):
        return ""
    for debut, module, lecture in ADRESSES:
        if request.path.startswith(debut) and not (lecture and request.method in ("GET", "HEAD", "OPTIONS")):
            return f"Le module « {MODULES[module]} » n’est pas ouvert dans votre université." if ferme(request.user, module) else ""
    return ""


def hors(module):
    """Filtre des étudiants dont l'université a fermé ce module : à exclure des listes de destinataires et d'électeurs."""
    q = Q(pk__in=[])
    for f in Universite.objects.filter(statut=Universite.Statut.ACTIVE).exclude(modules_fermes=[]):
        if module in f.modules_fermes:
            q |= espace.filtre("universite", f.nom)
    return q


def en_cours(fiche, module):
    """Ce que la fermeture couperait en plein milieu, en clair ; "" : rien."""
    ici, jour = espace.filtre("university", fiche.nom), timezone.localdate()
    if module == "stage":
        from stages.models import Internship, StageCode, StageRequest
        stages = sum((i.cotation.get("univ") or {}).get("status") != "validee" for i in Internship.objects.filter(ici).only("cotation"))
        demandes = StageRequest.objects.filter(ici, status="pending_department").count()
        codes = StageCode.objects.filter(ici, status="active").exclude(expires_at__lt=jour).count()
        return ", ".join(t for n, t in ((demandes, f"demandes à traiter : {demandes}"), (codes, f"codes actifs : {codes}"), (stages, f"stages à terminer ou à valider : {stages}")) if n)
    if module == "rendezvous":
        from rendezvous.models import RendezVous
        n = RendezVous.objects.filter(ici, jour__gte=jour, statut__in=("attente", "valide"), entre_le=None).count()
        return f"rendez-vous à venir : {n}" if n else ""
    if module == "elections":
        from elections.models import Election
        n = Election.objects.filter(cand_start__lte=timezone.now(), vote_end__gt=timezone.now()).filter(
            (Q(scope="universite") & espace.filtre("scope_value", fiche.nom)) | Q(voters__user__in=_etudiants(fiche)) | Q(posts__candidates__user__in=_etudiants(fiche))).distinct().count()
        return f"élections en cours avec ses étudiants : {n}" if n else ""
    return ""


def _etudiants(fiche):
    from accounts.models import User
    return User.objects.filter(espace.filtre("universite", fiche.nom), role=Role.ETUDIANT).order_by()


@transaction.atomic
def regler(fiche, module, ouvert):
    """Ouvre ou ferme un module. Renvoie (fiche, changé)."""
    if module not in MODULES:
        raise S.Refus("Ce module n’existe pas.")
    if not isinstance(ouvert, bool):
        raise S.Refus("Choisissez ouvert ou fermé.")
    fiche = Universite.objects.select_for_update().get(pk=fiche.pk)
    if ouvert == (module not in fiche.modules_fermes):
        return fiche, False
    reste = "" if ouvert else en_cours(fiche, module)
    if reste:
        raise S.Refus(f"« {MODULES[module]} » ne peut pas encore être fermé. Il reste : {reste}.")
    fiche.modules_fermes = [m for m in MODULES if (not ouvert if m == module else m in fiche.modules_fermes)]
    fiche.save(update_fields=["modules_fermes", "modifiee_le"])
    return fiche, True


def liste(fiche):
    return [{"cle": k, "nom": n, "ouvert": k not in fiche.modules_fermes} for k, n in MODULES.items()]
