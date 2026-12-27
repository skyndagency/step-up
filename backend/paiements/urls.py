from django.urls import path

from . import views as V

urlpatterns = [
    path("mine/", V.MineView.as_view()),
    path("a/<str:code>/", V.ActivityView.as_view()),
    path("a/<str:code>/pay/", V.PayView.as_view()),
    path("a/<str:code>/reserve/", V.ReserveView.as_view()),
    path("diffusion/", V.DiffusionView.as_view()),
    path("media/<str:code>/<str:kind>/", V.MediaView.as_view()),
    path("media/<str:code>/<str:kind>/<int:pk>/", V.MediaView.as_view()),
    path("p/<str:ref>/", V.PaymentView.as_view()),
    path("p/<str:ref>/test/", V.TestConfirmView.as_view()),
    path("scan/", V.ScanView.as_view()),
    path("scan/<int:pk>/", V.EntreesView.as_view()),
    path("admin/", V.AdminActivitiesView.as_view()),
    path("admin/<int:pk>/", V.AdminActivityView.as_view()),
    path("admin/<int:pk>/scanners/", V.AdminScannersView.as_view()),
    path("admin/<int:pk>/rappel/", V.AdminRemindView.as_view()),
    path("admin/<int:pk>/cloturer-formation/", V.AdminCloseTrainingView.as_view()),
    path("admin/<int:pk>/<str:kind>/", V.AdminMediaView.as_view()),
    path("admin/<int:pk>/<str:kind>/<int:pid>/", V.AdminMediaView.as_view()),
    path("admin/payments/<int:pk>/<str:action>/", V.AdminPaymentView.as_view()),
]
