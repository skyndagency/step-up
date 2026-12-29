from django.urls import path

from . import views as V

urlpatterns = [
    path("me/", V.MeView.as_view()),
    path("profile/", V.ProfileView.as_view()),
    path("candidature/", V.CandidatureView.as_view()),
    path("requests/", V.RequestView.as_view()),
    path("lookup/", V.LookupView.as_view()),
    path("campagne/", V.ChefCampaignView.as_view()),
    path("requests/<int:pk>/decide/", V.DecideView.as_view()),
    path("manage/", V.ManageView.as_view()),
    path("members/<int:pk>/photo/", V.PortraitView.as_view()),
    path("contact/", V.ContactView.as_view()),
    path("ecrire/", V.EcrireView.as_view()),
    path("members/<int:pk>/<str:action>/", V.MemberView.as_view()),
    path("staff/", V.StaffView.as_view()),
    path("staff/messages/", V.StaffMessagesView.as_view()),
    path("staff/messages/<int:pk>/", V.StaffMessageView.as_view()),
    path("leave/", V.LeaveView.as_view()),
    path("communiques/", V.CommuniqueListView.as_view()),
    path("communiques/<int:pk>/", V.CommuniqueView.as_view()),
    path("communiques/<int:pk>/lecteurs/", V.LecteursView.as_view()),
    path("admin/", V.AdminView.as_view()),
    path("admin/candidatures/<int:pk>/", V.AdminCandidatureView.as_view()),
    path("admin/auditoires/<int:pk>/chef/", V.AdminChefView.as_view()),
    path("admin/closure/", V.AdminClosureView.as_view()),
]
