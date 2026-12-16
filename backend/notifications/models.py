"""Notifications STEP-Up : centre de notifications (cloche) et appareils abonnés au push Firebase (FCM).
Catalogue des événements : docs/notifications.md."""
from django.conf import settings
from django.db import models

# Types d'événements (docs/notifications.md) : sert au filtrage et à l'icône côté client.
KINDS = ("message", "candidature", "offre", "agenda", "cohorte", "stage", "cotation", "actualite", "valve",
         "compte", "securite", "referentiel", "paiement", "systeme")


class Device(models.Model):
    """Appareil (navigateur, téléphone) abonné au push : un jeton FCM, rattaché au dernier compte connecté."""
    PLATFORMS = (("web", "Web"), ("android", "Android"), ("ios", "iPhone / iPad"))
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="devices")
    token = models.CharField(max_length=512, unique=True)
    platform = models.CharField(max_length=10, choices=PLATFORMS, default="web")
    user_agent = models.CharField(max_length=300, blank=True)
    active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    last_seen = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-last_seen"]


class Notification(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="notifications")
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    kind = models.CharField(max_length=20, choices=[(k, k) for k in KINDS], default="systeme")
    title = models.CharField(max_length=140)
    body = models.CharField(max_length=500, blank=True)
    link = models.CharField(max_length=200, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    read_at = models.DateTimeField(null=True, blank=True)
    pushed = models.PositiveSmallIntegerField(default=0)  # appareils atteints par le push

    class Meta:
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["user", "read_at"])]
