import os

from django.conf import settings
from django.contrib import admin
from django.urls import include, path

from accounts.photo import PhotoProfilView, VoirView

urlpatterns = [
    path("api/auth/", include("accounts.urls")),
    path("api/profil/photo/", PhotoProfilView.as_view()),
    path("api/profil/photo/voir/", VoirView.as_view()),
    path("api/messages/", include("messaging.urls")),
    path("api/", include("jobs.urls")),
    path("api/dashboard/", include("dashboard.urls")),
    path("api/notifications/", include("notifications.urls")),
    path("api/auditoires/", include("auditoires.urls")),
    path("api/campagnes/", include("campagnes.urls")),
    path("api/paiements/", include("paiements.urls")),
    path("api/elections/", include("elections.urls")),
    path("api/points/", include("points.urls")),
    path("api/sondages/", include("sondages.urls")),
    path("api/", include("news.urls")),
    path("api/moderation/", include("moderation.urls")),
    path("api/stages/", include("stages.urls")),
    path("api/cv/", include("cv.urls")),
    path("api/valve/", include("valve.urls")),
    path("api/cohorte/", include("cohorte.urls")),
    path("api/rendez-vous/", include("rendezvous.urls")),
    path("api/universites/", include("universites.urls")),
]

# Interface /admin de Django : active en développement ; en production, désactivée sauf si
# DJANGO_ADMIN_URL définit un chemin non devinable (à protéger en plus par VPN / liste d'IP).
ADMIN_URL = os.environ.get("DJANGO_ADMIN_URL", "admin/" if settings.DEBUG else "")
if ADMIN_URL:
    urlpatterns.insert(0, path(ADMIN_URL.strip("/") + "/", admin.site.urls))
