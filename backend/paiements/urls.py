from django.urls import path

from . import views as V

urlpatterns = [
    path("mine/", V.MineView.as_view()),
    path("a/<str:code>/", V.ActivityView.as_view()),
    path("a/<str:code>/pay/", V.PayView.as_view()),
    path("p/<str:ref>/", V.PaymentView.as_view()),
    path("p/<str:ref>/test/", V.TestConfirmView.as_view()),
    path("scan/", V.ScanView.as_view()),
    path("admin/", V.AdminActivitiesView.as_view()),
    path("admin/<int:pk>/", V.AdminActivityView.as_view()),
    path("admin/<int:pk>/scanners/", V.AdminScannersView.as_view()),
    path("admin/payments/<int:pk>/<str:action>/", V.AdminPaymentView.as_view()),
]
