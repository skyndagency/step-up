"""API des rendez-vous et de la direction : /api/rendez-vous/… (docs/rendez-vous.md)."""
from django.db import transaction
from django.http import FileResponse
from rest_framework import status
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import Role, audit
from accounts.permissions import Inscrit, IsActive
from auditoires.services import membership_of
from paiements.services import image_type
from stages.flow import uni_of
from . import services as S
from .models import RendezVous, Responsable


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def photo(r):
    return f"/rendez-vous/responsables/{r.pk}/photo/?v={r.photo.name[-12:-4]}" if r.photo else ""


def tete(r):
    return {"id": r.pk, "nom": r.nom, "fonction": r.fonction, "rang": r.rang, "photo": photo(r), "recoit": r.recoit, "bureau": S.bureau(r.university), "stepup": not r.university}


def rdv(v, complet=False):
    r, e = v.responsable, S.etat(v)
    d = {"id": v.pk, "responsable": r.pk, "nom": r.nom, "fonction": r.fonction, "bureau": S.bureau(v.university), "lieu": r.lieu, "motif": v.motif, "jour": v.jour,
         "heure": v.heure, "duree": r.duree, "etat": e, "raison": v.raison, "numero": v.numero, "created_at": v.created_at, "entre_le": v.entre_le}
    if complet:
        u = v.student
        d["etudiant"] = {"nom": u.get_full_name(), "matricule": u.matricule, "telephone": u.telephone, "promotion": " · ".join(x for x in (u.filiere, u.universite) if x)}
    return d


class Base(APIView):
    permission_classes = [IsActive]

    def handle_exception(self, exc):
        return refus(str(exc)) if isinstance(exc, S.Refus) else super().handle_exception(exc)


class DirectionView(Base):
    """En tête de l'e-Valve : président et vice-présidents, coordonnateur et adjoint. Le premier appel dit aussi qui peut les modifier."""

    def get(self, request):
        u = request.user
        vus = [r for r in S.responsables(u) if r.affiche and (not S.coord(u) or not r.university)]
        return Response({"etablissement": [tete(r) for r in vus if r.university], "stepup": [tete(r) for r in vus if not r.university], "gere": S.gere(u)})


class MesView(Base):
    """GET : personnes à rencontrer et mes demandes. POST : demander un rendez-vous {responsable, motif, jour, heure}."""
    throttle_scope = "valve"

    def get_permissions(self):
        return [Inscrit()] if self.request.method == "POST" else super().get_permissions()

    def team_task(self, request):
        return "etu.agenda" if request.user.role == Role.ETUDIANT else None

    def get_throttles(self):
        return [ScopedRateThrottle()] if self.request.method == "POST" else super().get_throttles()

    def get(self, request):
        u = request.user
        if u.role != Role.ETUDIANT:
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        aud = S.copie_cp(u)
        return Response({"responsables": [tete(r) for r in S.responsables(u) if r.recoit], "copie": aud.chef.get_full_name() if aud else "",
                         "mes": [rdv(v) for v in u.rendez_vous.select_related("responsable").order_by("-id")[:30]]})

    def post(self, request):
        if request.user.role != Role.ETUDIANT:
            return refus("Réservé aux étudiants.", status.HTTP_403_FORBIDDEN)
        d = request.data
        v = S.demander(request.user, int(d["responsable"]) if str(d.get("responsable") or "").isdigit() else 0, d.get("motif"), d.get("jour"), d.get("heure"))
        return Response(rdv(v), status=status.HTTP_201_CREATED)


class PlacesView(Base):
    """Jours et heures libres d'un responsable. ?sauf=<id> : sans compter ce rendez-vous (pour le déplacer)."""

    def get(self, request, pk):
        r = next((x for x in S.responsables(request.user) if x.pk == pk), None)
        g = r and S.gere(request.user, r.university)
        if not r or not (r.recoit or g):
            return refus("Cette personne ne reçoit pas sur rendez-vous.", status.HTTP_404_NOT_FOUND)
        sauf = str(request.query_params.get("sauf") or "")
        return Response(S.disponibilites(r, int(sauf) if g and sauf.isdigit() else 0))


class AnnulerView(Base):
    def post(self, request, pk):
        return Response(rdv(S.annuler(request.user, pk)))


class JetonView(Base):
    """Jeton d'un rendez-vous accordé : le numéro du jour et le contenu du QR code, pour l'étudiant seulement."""

    def get(self, request, pk):
        v = RendezVous.objects.select_related("responsable", "student").filter(pk=pk, student=request.user).first()
        if not v or not v.code or S.etat(v) not in ("valide", "venu"):
            return refus("Vous n’avez pas de jeton valable pour ce rendez-vous.", status.HTTP_404_NOT_FOUND)
        return Response({**rdv(v, True), "tolerance": v.responsable.tolerance, "code": f"STEPUP-RDV/{v.code}"})


class CopieView(Base):
    """CP et adjoint : copie des demandes des membres de leur auditoire."""

    def get(self, request):
        m = membership_of(request.user)
        if not m or m.role not in ("chef", "adjoint"):
            return refus("Réservé au chef de promotion et à son adjoint.", status.HTTP_403_FORBIDDEN)
        ids = m.auditoire.memberships.exclude(student=request.user).values("student_id")
        l = RendezVous.objects.filter(student_id__in=ids, created_at__gte=m.auditoire.created_at).select_related("responsable", "student").order_by("-id")[:200]
        return Response({"results": [rdv(v, True) for v in l]})


# ── Bureau : établissement ou Coordination STEP-Up ──
class Bureau(Base):
    def team_task(self, request):
        return "uni.rdv.manage" if request.user.role == Role.UNIVERSITE else "coord.agenda.manage" if S.coord(request.user) else None

    def initial(self, request, *a, **k):
        super().initial(request, *a, **k)
        if not S.gere(request.user):
            self.permission_denied(request, message="Réservé à la coordination.")


class GestionView(Bureau):
    def get(self, request):
        u = request.user
        l = [r for r in S.responsables(u) if S.gere(u, r.university)]
        v = RendezVous.objects.filter(responsable__in=l).select_related("responsable", "student").order_by("-jour", "-heure", "-id")[:1000]
        return Response({"demandes": [rdv(x, True) for x in v], "university": "" if S.coord(u) else uni_of(u), "coordination": S.coord(u), "responsables": [reglages(r) for r in l]})


def reglages(r):
    d = S.disponibilites(r) if r.recoit else {"mois": [], "jours": [], "complets": [], "premier": None}
    return {**tete(r), "university": r.university, "affiche": r.affiche, "libres": sum(x["libres"] for x in d["jours"]), "mois": d["mois"], "premier": d["premier"], "par_jour": len(S.heures(r)) * r.par_creneau,
            **{k: getattr(r, k) for k in ("jours", "debut", "fin", "pause_debut", "pause_fin", "duree", "par_creneau", "tolerance", "lieu", "fermetures")}}


class ResponsablesView(Bureau):
    def post(self, request):
        u = request.user
        r = S.lire_responsable(request.data, Responsable(university=str(request.data.get("university") or "").strip()[:160] if S.coord(u) else uni_of(u)))
        r.save()
        audit(request, "Responsable ajouté", r.nom, f"{r.fonction} · {S.bureau(r.university)}")
        return Response(reglages(r), status=status.HTTP_201_CREATED)


class ResponsableView(Bureau):
    def _r(self, request, pk):
        r = Responsable.objects.filter(pk=pk).first()
        if not r or not S.gere(request.user, r.university):
            raise S.Refus("Responsable introuvable.")
        return r

    def post(self, request, pk):
        r = S.lire_responsable(request.data, self._r(request, pk))
        r.save()
        audit(request, "Responsable modifié", r.nom, S.bureau(r.university))
        return Response({**reglages(r), "hors": S.hors_horaires(r)})

    def delete(self, request, pk):
        r = self._r(request, pk)
        if any(S.etat(v) in S.OUVERTS for v in r.rendez_vous.select_related("responsable")):
            return refus("Des rendez-vous sont en cours avec cette personne : traitez-les d’abord, ou fermez seulement ses rendez-vous.")
        if r.rendez_vous.exists():
            return refus("Des étudiants ont déjà rencontré cette personne. Pour garder leur historique, retirez-la de l’e-Valve et fermez ses rendez-vous.")
        audit(request, "Responsable retiré", r.nom, S.bureau(r.university))
        r.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class PhotoView(Base):
    """GET : tout compte qui voit ce responsable. POST {photo} ou DELETE : son bureau."""
    parser_classes = [MultiPartParser]

    def _r(self, request, pk, ecrire=False):
        r = next((x for x in S.responsables(request.user) if x.pk == pk), None)
        return r if r and (not ecrire or S.gere(request.user, r.university)) else None

    def get(self, request, pk):
        r = self._r(request, pk)
        if not r or not r.photo:
            return refus("Photo introuvable.", status.HTTP_404_NOT_FOUND)
        x = FileResponse(r.photo.open("rb"), content_type=r.photo_type or "image/jpeg")
        x["X-Content-Type-Options"] = "nosniff"
        x["Cache-Control"] = "private, max-age=86400"
        return x

    def _changer(self, request, pk, f=None, ct=""):
        r = self._r(request, pk, True)
        if not r:
            return refus("Responsable introuvable.", status.HTTP_404_NOT_FOUND)
        ancien = r.photo.name if r.photo else ""
        if f:
            r.photo.save("photo", f, save=False)
        else:
            r.photo = ""
        r.photo_type = ct
        r.save(update_fields=["photo", "photo_type"])
        if ancien:
            transaction.on_commit(lambda: r.photo.storage.delete(ancien))
        return Response({"photo": photo(r)})

    def post(self, request, pk):
        f = request.FILES.get("photo")
        ct = image_type(f)
        return self._changer(request, pk, f, ct) if ct else refus("Photo refusée : image JPEG, PNG ou WebP de 6 Mo au plus.")

    def delete(self, request, pk):
        return self._changer(request, pk)


class DecisionView(Bureau):
    """{accepter, raison?, jour?, heure?}"""

    def post(self, request, pk):
        d = request.data
        v = S.decider(request.user, pk, d.get("accepter") is True, d.get("raison"), d.get("jour"), d.get("heure"))
        audit(request, "Rendez-vous accordé" if v.statut == "valide" else "Rendez-vous refusé", v.student.get_full_name(), f"{v.responsable.nom} · {v.jour} {v.heure}")
        return Response(rdv(v, True))


class ControleView(Bureau):
    """À la porte. {code} : jeton scanné, numéro du jour ou matricule ; {entrer: <id>} : la personne entre."""
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "scan"

    def post(self, request):
        e = request.data.get("entrer")
        v = S.entrer(request.user, e) if isinstance(e, int) else S.chercher(request.user, request.data.get("code"))
        non, note = ("", "") if isinstance(e, int) else S.examiner(v)
        return Response({**rdv(v, True), "refus": non, "remarque": note})
