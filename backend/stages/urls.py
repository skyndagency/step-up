from django.urls import path

from . import views as V

urlpatterns = [
    path("sync/", V.SyncView.as_view()),
    path("<str:action>/", V.ActionView.as_view()),
]
