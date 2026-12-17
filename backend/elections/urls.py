from django.urls import path

from . import views as V

urlpatterns = [
    path("", V.ListView.as_view()),
    path("acces/", V.AccessView.as_view()),
    path("<int:pk>/", V.DetailView.as_view()),
    path("<int:pk>/enrolement/", V.EnrolView.as_view()),
    path("<int:pk>/jeton/", V.TokenSeenView.as_view()),
    path("<int:pk>/candidature/", V.CandidatureView.as_view()),
    path("<int:pk>/candidats/<int:cid>/photo/", V.PhotoView.as_view()),
    path("<int:pk>/vote/", V.VoteView.as_view()),
    path("<int:pk>/urne/", V.UrneView.as_view()),
    path("<int:pk>/observation/", V.ObservationView.as_view()),
    path("admin/", V.AdminListView.as_view()),
    path("admin/<int:pk>/", V.AdminDetailView.as_view()),
    path("admin/<int:pk>/postes/", V.AdminPostView.as_view()),
    path("admin/<int:pk>/postes/<int:pid>/", V.AdminPostView.as_view()),
    path("admin/<int:pk>/candidats/<int:cid>/", V.AdminCandidateView.as_view()),
    path("admin/<int:pk>/codes/", V.AdminCodesView.as_view()),
    path("admin/<int:pk>/observateurs/", V.AdminObserverView.as_view()),
    path("admin/<int:pk>/votants/<int:vid>/jeton/", V.AdminTokenView.as_view()),
]
