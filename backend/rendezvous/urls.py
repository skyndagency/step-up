from django.urls import path

from . import views as V

urlpatterns = [
    path("", V.MesView.as_view()),
    path("direction/", V.DirectionView.as_view()),
    path("copie/", V.CopieView.as_view()),
    path("gestion/", V.GestionView.as_view()),
    path("controle/", V.ControleView.as_view()),
    path("responsables/", V.ResponsablesView.as_view()),
    path("responsables/<int:pk>/", V.ResponsableView.as_view()),
    path("responsables/<int:pk>/places/", V.PlacesView.as_view()),
    path("responsables/<int:pk>/photo/", V.PhotoView.as_view()),
    path("<int:pk>/annuler/", V.AnnulerView.as_view()),
    path("<int:pk>/jeton/", V.JetonView.as_view()),
    path("<int:pk>/decision/", V.DecisionView.as_view()),
]
