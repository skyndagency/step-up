"""CV en ligne partagé (phase 3c) : le serveur garde la version de référence du CV de chaque compte.
Contenu au format de l'éditeur (store.js) : modèle, couleur, photo passeport, rubriques, versions (10 au plus).
Les photos sont des fichiers privés, lus par une adresse signée. Documentation : docs/cv-valve.md"""
import uuid

from django.conf import settings
from django.db import models


def photo_path(instance, filename):
    return f"cv/{instance.user_id}/{uuid.uuid4().hex}.jpg"


class CV(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="cv")
    slug = models.SlugField(max_length=48, unique=True)
    is_public = models.BooleanField(default=False)
    data = models.JSONField(default=dict, blank=True)  # contenu + version + versions
    updated_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]


class CVPhoto(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="cv_photos")
    file = models.FileField(upload_to=photo_path)
    content_type = models.CharField(max_length=20, default="image/jpeg")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]

    def delete(self, *args, **kwargs):
        self.file.delete(save=False)
        return super().delete(*args, **kwargs)


class CVProposal(models.Model):
    """Formation, atelier ou séance suivie (badgée) : proposition d'ajout au CV, que l'étudiant accepte ou refuse."""
    STATUS = {"pending": "En attente", "accepted": "Ajoutée au CV", "declined": "Refusée"}
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="cv_proposals")
    activity = models.ForeignKey("paiements.Activity", on_delete=models.CASCADE, related_name="cv_proposals")
    item = models.JSONField()  # entrée d'expérience préparée pour le CV
    status = models.CharField(max_length=10, choices=list(STATUS.items()), default="pending")
    created_at = models.DateTimeField(auto_now_add=True)
    decided_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [models.UniqueConstraint(fields=["user", "activity"], name="une_proposition_cv_par_activite")]
