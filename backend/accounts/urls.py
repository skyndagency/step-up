from django.urls import include, path
from rest_framework.routers import DefaultRouter

from . import inscriptions, mot_de_passe, suppression, team_views, views

router = DefaultRouter()
router.register("users", views.AdminUserViewSet, basename="admin-users")

urlpatterns = [
    path("register/", views.RegisterView.as_view(), name="register"),
    path("login/", views.LoginView.as_view(), name="login"),
    path("google/", views.GoogleLoginView.as_view(), name="google"),
    path("config/", views.ConfigView.as_view(), name="config"),
    path("refresh/", views.RefreshView.as_view(), name="refresh"),
    path("logout/", views.LogoutView.as_view(), name="logout"),
    path("me/", views.MeView.as_view(), name="me"),
    path("complete-profile/", views.CompleteProfileView.as_view(), name="complete-profile"),
    path("password/", views.ChangePasswordView.as_view(), name="password"),
    path("password/forgot/", mot_de_passe.ForgotView.as_view(), name="password-forgot"),
    path("password/reset/", mot_de_passe.ResetView.as_view(), name="password-reset"),
    path("account/delete/", suppression.AccountDeleteView.as_view(), name="account-delete"),
    path("audit/", views.AuditLogView.as_view(), name="audit"),
    path("admin/security/", views.SecurityView.as_view(), name="admin-security"),
    path("admin/sessions/<uuid:sid>/revoke/", views.SessionRevokeView.as_view(), name="admin-session-revoke"),
    path("admin/", include(router.urls)),
    path("inscriptions/", inscriptions.InscriptionListView.as_view(), name="inscriptions"),
    path("inscriptions/lot/", inscriptions.InscriptionBatchView.as_view(), name="inscriptions-lot"),
    path("inscriptions/<int:pk>/", inscriptions.InscriptionDecideView.as_view(), name="inscription-decide"),
    path("inscription/reexamen/", inscriptions.ReexamenView.as_view(), name="inscription-reexamen"),
    path("team/", team_views.TeamView.as_view(), name="team"),
    path("team/<int:pk>/", team_views.TeamMemberView.as_view(), name="team-member"),
    path("team/invites/<int:pk>/", team_views.TeamInviteView.as_view(), name="team-invite"),
    path("invitation/<str:token>/", team_views.InvitationView.as_view(), name="invitation"),
]
