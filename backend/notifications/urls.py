from django.urls import path

from . import views

urlpatterns = [
    path("", views.NotificationListView.as_view(), name="notifications"),
    path("read/", views.MarkReadView.as_view(), name="notifications-read"),
    path("devices/", views.DeviceView.as_view(), name="notifications-devices"),
    path("send/", views.SendView.as_view(), name="notifications-send"),
    path("test/", views.TestView.as_view(), name="notifications-test"),
]
