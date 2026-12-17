from django.urls import path

from . import views as V

urlpatterns = [
    path("sync/", V.SyncView.as_view()),
    path("", V.PublishView.as_view()),
    path("<int:pk>/", V.ItemView.as_view()),
    path("<int:pk>/fichier/", V.FileView.as_view()),
]
