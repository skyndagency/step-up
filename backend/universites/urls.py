from django.urls import path, register_converter

from . import administration as A
from . import views as V
from . import vues_parcours as P


class Image:
    regex = "logo|banniere"

    def to_python(self, v):
        return v

    def to_url(self, v):
        return v


register_converter(Image, "image_universite")

urlpatterns = [
    path("", V.ListeView.as_view()),
    path("image/", V.VoirView.as_view()),
    path("apparence/", V.ApparenceView.as_view()),
    # Espace administrateur de l'université
    path("administration/", A.VueView.as_view()),
    path("administration/etudiants/", A.EtudiantsView.as_view()),
    path("administration/auditoires/", A.AuditoiresView.as_view()),
    path("administration/journal/", A.JournalView.as_view()),
    # Parcours du coordonnateur
    path("inscription/", P.InscriptionView.as_view()),
    path("mienne/", P.MienneView.as_view()),
    path("mienne/envoyer/", P.EnvoyerView.as_view()),
    path("mienne/membres/", P.MembresView.as_view()),
    path("mienne/membres/<int:mid>/", P.MembresView.as_view()),
    path("mienne/cp/", P.ChefsView.as_view()),
    path("mienne/cp/<int:xid>/", P.ChefsView.as_view()),
    path("mienne/candidatures/<int:cid>/", P.CandidatureView.as_view()),
    path("mienne/<image_universite:quoi>/", P.ImageView.as_view()),
    # Validation : numéro 1 ou super administrateur
    path("coordonnateurs/", P.CoordonnateursView.as_view()),
    path("coordonnateurs/<int:cid>/decision/", P.DecisionView.as_view()),
    path("coordonnateurs/<int:cid>/numero1/", P.Numero1View.as_view()),
    path("coordonnateurs/invitations/", P.InvitationsView.as_view()),
    path("coordonnateurs/invitations/<int:pk>/", P.InvitationsView.as_view()),
    path("coordonnateurs/postes/<int:mid>/", P.PosteView.as_view()),
    path("coordonnateurs/formation/", P.FormationView.as_view()),
    path("<int:pk>/", V.FicheView.as_view()),
    path("<int:pk>/statut/", V.StatutView.as_view()),
    path("<int:pk>/modules/", V.ModulesView.as_view()),
    path("<int:pk>/appellations/", V.AppellationsView.as_view()),
    path("<int:pk>/appellations/<int:aid>/", V.AppellationsView.as_view()),
    path("<int:pk>/<image_universite:quoi>/", V.ImagesView.as_view()),
]
