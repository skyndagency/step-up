from django.urls import path

from . import views as V

urlpatterns = [
    path("activation/", V.ActivationView.as_view()),
    path("activation/admin/", V.ActivationAdminView.as_view()),
    path("admin/", V.AdminListView.as_view()),
    path("admin/<int:pk>/", V.AdminDetailView.as_view()),
    path("c/<str:code>/", V.PublicView.as_view()),
    path("c/<str:code>/join/", V.JoinView.as_view()),
    path("c/<str:code>/match/", V.MatchView.as_view()),
    path("c/<str:code>/claim/", V.ClaimView.as_view()),
    path("c/<str:code>/orgs/", V.OrgSearchView.as_view()),
    path("c/<str:code>/org-signup/", V.OrgSignupView.as_view()),
]
