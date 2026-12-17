from django.urls import path

from . import views as V

urlpatterns = [
    path("sync/", V.SyncView.as_view()),
    path("brouillon/", V.DraftView.as_view()),
    path("piece/", V.PieceView.as_view()),
    path("piece/<int:pk>/", V.PieceFileView.as_view()),
    path("deposer/", V.SubmitView.as_view()),
    path("carte/", V.CardView.as_view()),
    path("cohortes/", V.CohortsView.as_view()),
    path("cohortes/<int:pk>/", V.CohortsView.as_view()),
    path("<int:pk>/", V.ActionView.as_view()),
]
