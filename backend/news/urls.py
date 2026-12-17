from django.urls import path

from . import views as V

urlpatterns = [
    path("news/sync/", V.SyncView.as_view()),
    path("news/", V.SaveView.as_view()),
    path("news/<int:pk>/", V.ItemView.as_view()),
    path("news/<int:pk>/cover/", V.CoverView.as_view()),
    path("news/<int:pk>/comments/", V.CommentsView.as_view()),
    path("news/<int:pk>/comments/<int:cid>/", V.CommentsView.as_view()),
    path("partages/", V.ShareView.as_view()),
    path("partage/n/<int:pk>/", V.PublicNewsView.as_view()),
    path("partage/a/<str:code>/", V.PublicActivityView.as_view()),
    path("partage/<str:kind>/<str:key>/image/", V.PublicImageView.as_view()),
]
