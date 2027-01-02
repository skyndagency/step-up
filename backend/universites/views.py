"""Fiches Université : super administrateur, avec la tâche « admin.ref.univ »."""
from django.http import FileResponse
from rest_framework import permissions, status
from rest_framework.parsers import JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts.models import audit
from accounts.permissions import IsSuperAdmin
from . import modules as M
from . import services as S
from .models import Appellation, Universite

CHAMPS = ("id", "nom", "sigle", "code", "statut", "annuaire", "slogan", "accueil", "couleur_principale", "couleur_secondaire", "couleur_accent",
          "adresse", "ville", "province", "telephone", "email", "site_web", "latitude", "longitude", "creee_le", "modifiee_le")

VISIBLES = ("nom", "sigle", "slogan", "accueil", "couleur_principale", "couleur_secondaire", "couleur_accent", "adresse", "ville", "telephone", "email", "site_web")


def fiche_dict(f, comptes=None):
    return {**{k: getattr(f, k) for k in CHAMPS}, "statut_label": f.get_statut_display(), "logo": S.adresse_image(f, "logo"),
            "banniere": S.adresse_image(f, "banniere"), "manque": S.manque(f), "suites": sorted(S.SUITES[f.statut]),
            "modules": M.liste(f), "appellations": [{"id": a.id, "nom": a.nom, "officiel": a.cle == S.fold(f.nom)} for a in f.appellations.all()],
            **(comptes or {"etudiants": 0, "comptes": 0, "auditoires": 0})}


class Gestion(APIView):
    permission_classes = [IsSuperAdmin]
    team_tasks = {m: "admin.ref.univ" for m in ("get", "post", "patch", "delete")}

    def handle_exception(self, exc):
        if isinstance(exc, S.Refus):
            return Response({"detail": str(exc), "champs": exc.champs}, status=status.HTTP_400_BAD_REQUEST)
        if isinstance(exc, Universite.DoesNotExist):
            return Response({"detail": "Université introuvable."}, status=status.HTTP_404_NOT_FOUND)
        return super().handle_exception(exc)

    def rendre(self, fiche, code=status.HTTP_200_OK):
        fiche = Universite.objects.prefetch_related("appellations").get(pk=fiche.pk)
        return Response(fiche_dict(fiche, S.recensement()[0].get(fiche.pk)), status=code)


class ListeView(Gestion):
    def get(self, request):
        par_fiche, sans = S.recensement()
        return Response({"fiches": [fiche_dict(f, par_fiche.get(f.pk)) for f in Universite.objects.prefetch_related("appellations")], "sans_fiche": sans})

    def post(self, request):
        f = S.creer(request.data, request.user)
        audit(request, "Fiche université créée", f.nom, f.code)
        return self.rendre(f, status.HTTP_201_CREATED)


class FicheView(Gestion):
    def get(self, request, pk):
        return self.rendre(Universite.objects.get(pk=pk))

    def patch(self, request, pk):
        f, change = S.modifier(Universite.objects.get(pk=pk), request.data)
        if change:
            audit(request, "Fiche université modifiée", f.nom, ", ".join(change))
        return self.rendre(f)

    def delete(self, request, pk):
        f = Universite.objects.get(pk=pk)
        S.supprimer(f)
        audit(request, "Fiche université supprimée", f.nom)
        return Response(status=status.HTTP_204_NO_CONTENT)


class StatutView(Gestion):
    def post(self, request, pk):
        f = S.changer_statut(Universite.objects.get(pk=pk), str(request.data.get("statut") or ""))
        audit(request, "Statut d’une université changé", f.nom, f.get_statut_display())
        return self.rendre(f)


class ModulesView(Gestion):
    """Ouvre ou ferme un module pour cette université : { module, ouvert }."""

    def post(self, request, pk):
        module, ouvert = str(request.data.get("module") or ""), request.data.get("ouvert")
        f, change = M.regler(Universite.objects.get(pk=pk), module, ouvert)
        if change:
            audit(request, "Module d’une université " + ("ouvert" if ouvert else "fermé"), f.nom, M.MODULES[module])
        return self.rendre(f)


class AppellationsView(Gestion):
    """Noms écrits dans les comptes qui mènent à cette fiche."""

    def post(self, request, pk):
        f, nom = Universite.objects.get(pk=pk), S.propre(request.data.get("nom"))
        if S.relier(f, nom):
            audit(request, "Nom relié à une université", f.nom, nom)
        return self.rendre(f)

    def delete(self, request, pk, aid):
        f = Universite.objects.get(pk=pk)
        a = Appellation.objects.filter(pk=aid, universite=f).first()
        if a and a.cle == S.fold(f.nom):
            raise S.Refus("Le nom officiel reste toujours relié à sa fiche.")
        if a:
            a.delete()
            audit(request, "Nom détaché d’une université", f.nom, a.nom)
        return self.rendre(f)


class ImagesView(Gestion):
    parser_classes = [MultiPartParser, JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "cv"

    def post(self, request, pk, quoi):
        from paiements.services import image_type
        f, fichier = Universite.objects.get(pk=pk), request.FILES.get("fichier")
        retirer = not fichier and request.data.get("retirer")
        type_ = None if retirer else image_type(fichier)
        if not retirer and not type_:
            raise S.Refus("Image refusée : JPEG, PNG ou WebP de 6 Mo au plus.")
        f = S.poser_image(f, quoi, None if retirer else fichier, type_)
        audit(request, f"{'Logo' if quoi == 'logo' else 'Bannière'} d’une université {'retiré' if retirer else 'changé'}{'' if quoi == 'logo' else 'e'}", f.nom)
        return self.rendre(f)


class ApparenceView(APIView):
    """Logo, couleurs et coordonnées de l'université du compte connecté ; « fiche » vide : l'apparence de STEP-Up reste."""
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        f = M.fiche_du_compte(request.user)
        if not f:
            return Response({"fiche": None})
        return Response({"fiche": {**{k: getattr(f, k) for k in VISIBLES}, "modules_fermes": f.modules_fermes, "logo": S.adresse_image(f, "logo"), "banniere": S.adresse_image(f, "banniere")}})


class VoirView(APIView):
    """Logo ou bannière : adresse signée, remise avec la fiche."""
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request):
        x = S.image_de(request.GET.get("t", ""))
        try:
            fichier = x and x[0].open("rb")
        except FileNotFoundError:
            fichier = None
        if not fichier:
            return Response({"detail": "Image introuvable."}, status=status.HTTP_404_NOT_FOUND)
        r = FileResponse(fichier, content_type=x[1])
        r["X-Content-Type-Options"] = "nosniff"
        r["Cache-Control"] = "private, max-age=86400"
        return r
