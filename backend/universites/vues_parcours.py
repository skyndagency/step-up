"""API du parcours du coordonnateur d'université : inscription, saisie, équipe, chefs de promotion, validation."""
from django.conf import settings
from django.utils import timezone
from rest_framework import permissions, status
from rest_framework.parsers import JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, TeamInvite, audit
from accounts.permissions import HasRole, IsSuperAdmin
from auditoires import services as A
from auditoires.models import PROMOTIONS, VACATIONS
from . import parcours as P
from . import services as S
from .models import Coordination, Membre
from .views import fiche_dict

C = Coordination.Statut


def refus(e, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": str(e), "champs": getattr(e, "champs", {})}, status=code)


class Base(APIView):
    def handle_exception(self, exc):
        if isinstance(exc, S.Refus):
            return refus(exc)
        if isinstance(exc, A.Refus):
            return Response({"detail": str(exc), "conflit": exc.conflit}, status=status.HTTP_409_CONFLICT if exc.conflit else status.HTTP_400_BAD_REQUEST)
        return super().handle_exception(exc)


# ── Vues de données ──
def membre_dict(c, m, prive=True):
    d = {"id": m.pk, "poste": m.poste, "intitule": P.intitule(m), "nom": f"{m.prenom} {m.nom}", "email": m.email, "telephone": m.telephone, "forme_le": m.forme_le, "accord": m.accord}
    if c.statut != C.VALIDEE:
        etat = "prevu"
    elif m.accord != "accepte":
        etat = "poste_" + m.accord
    elif P.compte_du_membre(c, m):
        etat = "actif"
    elif m.invitation and m.invitation.status == TeamInvite.Status.PENDING:
        etat = "expire" if m.invitation.expired else "invite"
        if prive and etat == "invite":
            d["lien"] = f"{settings.SITE_URL}/i/{m.invitation.token}"
    else:
        etat = "sans_acces"
    return {**d, "etat": etat}


def etudiant_dict(u, complet=True):
    """complet faux : coordonnateur pas encore validé, le nom de famille reste caché."""
    nom = u.get_full_name() if complet else f"{u.first_name} {u.last_name[:1]}."
    return {"matricule": u.matricule, "nom": nom, "promotion": " · ".join(
        v for v in (PROMOTIONS.get(u.promotion, u.promotion), u.filiere, VACATIONS.get(u.vacation, ""), u.groupe) if v)}


def chef_dict(c, x, complet=True):
    return {"id": x.pk, **etudiant_dict(x.etudiant, complet), "probleme": x.probleme, "etat": "probleme" if c.statut == C.VALIDEE else "prevu"}


def coordination_dict(c, prive=True):
    return {"id": c.pk, "titre": c.titre, "titre_label": c.get_titre_display(), "statut": c.statut, "statut_label": c.get_statut_display(), "numero1": c.numero1,
            "sans_universite": c.sans_universite, "responsable": c.compte.get_full_name(), "email": c.compte.email, "telephone": c.compte.telephone,
            **{k: getattr(c, k) for k in P.BROUILLON}, "logo": S.adresse_image(c, "logo", "c"), "motif": c.motif, "envoyee_le": c.envoyee_le,
            "decidee_le": c.decidee_le, "decidee_par": c.decidee_par.get_full_name() if c.decidee_par else "", "forme_le": c.forme_le, "manque": P.manque(c),
            "membres": [membre_dict(c, m, prive) for m in c.membres.select_related("invitation")], "chefs": [chef_dict(c, x, c.statut == C.VALIDEE or not prive) for x in c.chefs.select_related("etudiant")]}


# ── Le coordonnateur ──
class InscriptionView(Base):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "register"

    def get(self, request):
        """Page d'inscription : elle ne s'ouvre qu'avec une invitation valable."""
        i = P.lire_invitation(request.query_params.get("code"))
        return Response({"nom": i.nom, "telephone": i.telephone, "numero1": i.numero1, "par": "STEP-Up" if i.par.role == Role.SUPERADMIN else i.par.get_full_name(), "expire_le": i.expire_le})

    def post(self, request):
        d = request.data
        if not d.get("conditions"):
            raise S.Refus("Acceptez les conditions d’utilisation.")
        pw = d.get("mot_de_passe")
        if not isinstance(pw, str) or len(pw) > 128:
            raise S.Refus(champs={"mot_de_passe": "Choisissez un mot de passe."})
        c = P.inscrire(d, pw)
        audit(request, "Inscription d’un coordonnateur", c.compte, c.get_titre_display(), actor=c.compte)
        return Response({"ok": True}, status=status.HTTP_201_CREATED)


class DuCoordonnateur(Base):
    """Compte de l'université, ou membre de son équipe qui en a la tâche. responsable : réservé au coordonnateur lui-même."""
    responsable = False

    class permission(HasRole):
        roles = (Role.UNIVERSITE,)

    permission_classes = [permission]
    team_tasks = {m: "uni.fiche.manage" for m in ("get", "post", "patch", "delete")}

    def mienne(self, creer=False):
        u = self.request.user
        c = P.de(u) or (P.commencer(u) if creer else None)
        if not c:
            raise S.Refus("Ouvrez d’abord la fiche de votre université.")
        if self.responsable and team.is_member(u):
            raise S.Refus("Seul le coordonnateur nomme son équipe.")
        return c

    def rendre(self, c, code=status.HTTP_200_OK):
        u = self.request.user
        c = P.de(u)
        if not c:
            return Response({"coordination": None, "responsable": not team.is_member(u), "valideur": False}, status=code)
        cp = team.can(u, "uni.cp.view")
        cands = P.candidatures(c) if cp else []
        return Response({
            "coordination": coordination_dict(c, prive=not team.is_member(u)), "responsable": not team.is_member(u), "valideur": P.est_numero1(u), "staff_max": P.STAFF_MAX,
            "postes": [{"id": k, "nom": p["nom"], "unique": bool(p.get("unique")), "obligatoire": bool(p.get("obligatoire"))} for k, p in P.POSTES.items()],
            "promotions": [{"id": k, "nom": v} for k, v in PROMOTIONS.items()],
            "fiche": fiche_dict(c.fiche, S.recensement()[0].get(c.fiche_id)) if c.fiche and c.statut == C.VALIDEE else None,
            "peut_cp": team.can(u, "uni.cp.validate"),
            "candidatures": [{"id": x.pk, "nom": x.student.get_full_name(), "matricule": x.student.matricule, "motivation": x.motivation,
                              "promotion": A.describe_user(x.student).split(" — ")[0], "le": x.created_at} for x in cands],
            "auditoires": [{"id": a.pk, "nom": a.name, "chef": a.chef.get_full_name() if a.chef else ""} for a in P.auditoires(c)] if cp else [],
        }, status=code)


class MienneView(DuCoordonnateur):
    def get(self, request):
        return self.rendre(None)

    def patch(self, request):
        c, change = P.enregistrer(self.mienne(creer=True), request.data)
        if change and c.statut == C.VALIDEE:
            audit(request, "Fiche université modifiée", c.fiche.nom, ", ".join(change))
        return self.rendre(c)


class ImageView(DuCoordonnateur):
    parser_classes = [MultiPartParser, JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def post(self, request, quoi):
        from paiements.services import image_type
        c, fichier = self.mienne(), request.FILES.get("fichier")
        retirer = not fichier and request.data.get("retirer")
        type_ = None if retirer else image_type(fichier)
        if not retirer and not type_:
            raise S.Refus("Image refusée : JPEG, PNG ou WebP de 6 Mo au plus.")
        if c.statut == C.VALIDEE and c.fiche:
            S.poser_image(c.fiche, quoi, None if retirer else fichier, type_)
            audit(request, "Image d’une université changée", c.fiche.nom, quoi)
        elif quoi == "logo":
            P.poser_logo(c, None if retirer else fichier, type_)
        else:
            raise S.Refus("La bannière s’ajoute après votre validation.")
        return self.rendre(c)


class EnvoyerView(DuCoordonnateur):
    responsable = True

    def post(self, request):
        c = P.envoyer(self.mienne(), request.user)
        audit(request, "Demande de coordonnateur envoyée", c.compte, c.nom)
        return self.rendre(c)


class MembresView(DuCoordonnateur):
    responsable = True

    def post(self, request, mid=None):
        c = self.mienne()
        if mid:  # nouveau lien
            m = c.membres.filter(pk=mid).first()
            if not m or not P.inviter(c, m, request.user):
                raise S.Refus("Aucun lien à renouveler pour cette personne.")
        else:
            m = P.nommer(c, request.data, request.user)
            audit(request, "Membre nommé par le coordonnateur", f"{m.prenom} {m.nom}", P.intitule(m))
        return self.rendre(c, status.HTTP_201_CREATED)

    def delete(self, request, mid):
        c = self.mienne()
        audit(request, "Membre retiré par le coordonnateur", P.retirer_membre(c, mid), c.nom)
        return self.rendre(c)


class ChefsView(DuCoordonnateur):
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "auditoire"  # un matricule ne se devine pas par essais

    def get(self, request, xid=None):
        d = request.query_params
        return Response({"etudiants": [etudiant_dict(u) for u in P.chercher(self.mienne(), d.get("q", ""), d.get("promotion", ""))]})

    def post(self, request):
        c = self.mienne()
        u = P.nommer_cp(c, request.data.get("matricule"), request.user, bool(request.data.get("remplacer")))
        audit(request, "Chef de promotion nommé", u, c.nom)
        return self.rendre(c, status.HTTP_201_CREATED)

    def delete(self, request, xid):
        c = self.mienne()
        P.retirer_cp(c, xid)
        return self.rendre(c)

    def team_task(self, request):
        """Avant sa validation, le coordonnateur n'a pas encore la tâche « valider un CP » : il prépare seulement sa liste."""
        c = P.de(request.user)
        return "uni.fiche.manage" if c and c.ferme and c.statut != C.VALIDEE else "uni.cp.validate"


class CandidatureView(DuCoordonnateur):
    team_tasks = {"post": "uni.cp.validate"}

    def post(self, request, cid):
        c, d = self.mienne(), request.data
        if c.statut != C.VALIDEE:
            raise S.Refus("Vous validerez les chefs de promotion dès que vous serez validé vous-même.")
        x = A.traiter_candidature(cid, request.user, bool(d.get("valider")), d.get("motif", ""), bool(d.get("remplacer")), concerne=P.concerne(c))
        audit(request, f"Candidature chef {'validée' if x.status == 'approved' else 'refusée'}", x.student, c.nom)
        return self.rendre(c)


# ── Validation ──
class Valideur(HasRole):
    """Super administrateur, ou numéro 1 (jamais un membre de son équipe)."""
    roles = (Role.SUPERADMIN, Role.UNIVERSITE)
    message = "Réservé au numéro 1 des coordonnateurs et au super administrateur."

    def has_permission(self, request, view):
        return super().has_permission(request, view) and (request.user.role == Role.SUPERADMIN or P.est_numero1(request.user))


class CoordonnateursView(Base):
    permission_classes = [Valideur]

    def team_task(self, request):
        return "admin.ref.univ" if request.user.role == Role.SUPERADMIN else None

    def _invitation(self, i):
        return {"id": i.pk, "nom": i.nom, "telephone": i.telephone, "numero1": i.numero1, "code": i.code, "lien": P.adresse_invitation(i), "whatsapp": P.adresse_whatsapp(i),
                "expire_le": i.expire_le, "expiree": i.expire_le < timezone.now(), "par": i.par.get_full_name()}

    def _liste(self, u, code=status.HTTP_200_OK, **plus):
        admin = P.est_admin(u)
        qs = Coordination.objects.select_related("compte", "decidee_par", "fiche").order_by("-envoyee_le", "-pk")
        if not admin:  # le numéro 1 voit les demandes envoyées, pas les brouillons
            qs = qs.exclude(compte=u).exclude(statut=C.BROUILLON).exclude(sans_universite=True)
        return Response({"admin": admin, "invitations": [self._invitation(i) for i in P.invitations(u)], "coordonnateurs": [
            {**coordination_dict(c, prive=False), "peut_decider": P.peut_decider(u, c) and c.statut == C.ENVOYEE, "actif": c.compte.statut == "actif",
             "autres": [x.get_full_name() for x in P.autres(c)] if c.statut == C.ENVOYEE else []} for c in qs], **plus}, status=code)

    def get(self, request):
        return self._liste(request.user)


class InvitationsView(CoordonnateursView):
    """Créer ou annuler une invitation. L'envoi se fait depuis le WhatsApp de la personne qui invite."""
    http_method_names = ["post", "delete", "options"]

    def post(self, request):
        i = P.creer_invitation(request.data, request.user)
        audit(request, "Numéro 1 invité" if i.numero1 else "Coordonnateur invité", i.nom, i.telephone)
        return self._liste(request.user, status.HTTP_201_CREATED, invitation=self._invitation(i))

    def delete(self, request, pk):
        P.annuler_invitation(request.user, pk)
        audit(request, "Invitation de coordonnateur annulée", str(pk))
        return self._liste(request.user)


class DecisionView(CoordonnateursView):
    def get(self, request, cid):
        return Response(status=status.HTTP_405_METHOD_NOT_ALLOWED)

    def post(self, request, cid):
        c = P.decider(cid, request.user, bool(request.data.get("valider")), request.data.get("motif", ""))
        audit(request, "Coordonnateur validé" if c.statut == C.VALIDEE else "Coordonnateur refusé", c.compte, c.nom)
        return self._liste(request.user)


class ReserveAdmin(CoordonnateursView):
    permission_classes = [IsSuperAdmin]
    http_method_names = ["post", "options"]


class Numero1View(ReserveAdmin):
    def post(self, request, cid):
        c = P.donner_numero1(cid)
        audit(request, "Rôle de numéro 1 donné", c.compte, c.nom)
        return self._liste(request.user)


class PosteView(ReserveAdmin):
    def post(self, request, mid):
        m = P.accorder_poste(mid, bool(request.data.get("accepter")), request.user)
        audit(request, f"Poste {'accepté' if m.accord == 'accepte' else 'refusé'}", m.titre, m.coordination.nom)
        return self._liste(request.user)


class FormationView(ReserveAdmin):
    def post(self, request):
        d = request.data
        modele = {"coordonnateur": Coordination, "membre": Membre}.get(d.get("genre"))
        try:
            n = modele.objects.filter(pk=int(d.get("id"))).update(forme_le=timezone.now() if d.get("fait") else None) if modele else 0
        except (TypeError, ValueError):
            n = 0
        if not n:
            raise S.Refus("Personne introuvable.")
        audit(request, "Formation " + ("suivie" if d.get("fait") else "à suivre"), f"{d['genre']} {d['id']}")
        return self._liste(request.user)
