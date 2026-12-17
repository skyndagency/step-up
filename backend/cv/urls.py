from django.urls import path

from . import views as V

urlpatterns = [
    path("me/", V.MeView.as_view()),
    path("me/photo/", V.PhotoUploadView.as_view()),
    path("me/visibilite/", V.VisibilityView.as_view()),
    path("me/adresse/", V.SlugView.as_view()),
    path("photo/", V.PhotoView.as_view()),
    path("propositions/", V.ProposalsView.as_view()),
    path("propositions/<int:pk>/", V.ProposalsView.as_view()),
    path("public/<slug:slug>/", V.PublicView.as_view()),
]
