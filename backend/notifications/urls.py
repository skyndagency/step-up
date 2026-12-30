from django.urls import path

from . import adresse, views

urlpatterns = [
    path("", views.NotificationListView.as_view(), name="notifications"),
    path("read/", views.MarkReadView.as_view(), name="notifications-read"),
    path("devices/", views.DeviceView.as_view(), name="notifications-devices"),
    path("send/", views.SendView.as_view(), name="notifications-send"),
    path("email/", adresse.AdresseView.as_view(), name="notifications-email"),
    path("email/code/", adresse.CodeView.as_view(), name="notifications-email-code"),
    path("email/stop/<str:jeton>/", adresse.StopView.as_view(), name="notifications-email-stop"),
    path("test/", views.TestView.as_view(), name="notifications-test"),
]
