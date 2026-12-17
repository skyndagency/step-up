from django.urls import path
from rest_framework.routers import DefaultRouter

from . import remote_views as R
from .views import ApplicationViewSet, OfferViewSet

router = DefaultRouter()
router.register("offers", OfferViewSet, basename="offers")
router.register("applications", ApplicationViewSet, basename="applications")
# Phase 3a : offres et candidatures partagées, au format de l'interface (frontend/public/js/remote.js).
urlpatterns = router.urls + [
    path("jobs/sync/", R.SyncView.as_view()),
    path("jobs/offres/", R.OfferSaveView.as_view()),
    path("jobs/offres/<int:pk>/", R.OfferActionView.as_view()),
    path("jobs/candidatures/", R.ApplyView.as_view()),
    path("jobs/candidatures/<int:pk>/", R.AppActionView.as_view()),
    path("jobs/rendez-vous/<int:pk>/annuler/", R.AppointmentCancelView.as_view()),
]
