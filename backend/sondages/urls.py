from django.urls import path

from . import views as V

urlpatterns = [
    path("", V.ListView.as_view()),
    path("<int:pk>/", V.DetailView.as_view()),
    path("<int:pk>/repondre/", V.RepondreView.as_view()),
    path("admin/", V.AdminListView.as_view()),
    path("admin/<int:pk>/", V.AdminDetailView.as_view()),
    path("admin/<int:pk>/<slug:action>/", V.AdminActionView.as_view()),
]
