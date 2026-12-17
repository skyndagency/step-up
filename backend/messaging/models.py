from django.conf import settings
from django.db import models


class Message(models.Model):
    # Sans expéditeur : message automatique de STEP-Up (candidatures, convocations…).
    sender = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.CASCADE, related_name="sent_messages")
    recipients = models.ManyToManyField(settings.AUTH_USER_MODEL, related_name="received_messages")
    subject = models.CharField(max_length=200)
    body = models.TextField(max_length=20000)
    created_at = models.DateTimeField(auto_now_add=True)
    read_by = models.ManyToManyField(settings.AUTH_USER_MODEL, related_name="+", blank=True)
    trashed_by = models.ManyToManyField(settings.AUTH_USER_MODEL, related_name="+", blank=True)  # corbeille de chacun
    deleted_by = models.ManyToManyField(settings.AUTH_USER_MODEL, related_name="+", blank=True)  # supprimé de sa boîte

    class Meta:
        ordering = ["-created_at"]
