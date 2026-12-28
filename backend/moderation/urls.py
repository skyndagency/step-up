from django.urls import path

from . import views as V

urlpatterns = [
    path("signaler/", V.SignalerView.as_view()),
    path("blocages/", V.BlocagesView.as_view()),
    path("blocages/<int:pk>/", V.BlocagesView.as_view()),
    path("signalements/", V.SignalementsView.as_view()),
    path("signalements/<int:pk>/", V.SignalementsView.as_view()),
]
