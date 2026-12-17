"""Cohorte 1 partagée (phase 3d) : formulaire officiel, pièces jointes, grille de sélection sur 100,
étapes (présélection, entretien, délibération) et décisions. Miroir de store.js Cohorte. Documentation : docs/agenda-cohorte.md"""
import uuid

from django.conf import settings
from django.db import models


def piece_path(instance, filename):
    ext = {"application/pdf": "pdf", "image/png": "png"}.get(instance.mime, "jpg")
    return f"cohorte/{instance.dossier_id}/{uuid.uuid4().hex}.{ext}"


class Dossier(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="dossier_cohorte")
    ref = models.CharField(max_length=20, blank=True)
    status = models.CharField(max_length=14, default="brouillon")
    form = models.JSONField(default=dict)
    pieces = models.JSONField(default=dict, blank=True)  # {clé: {name, size, type, srv?, online?}}
    university_name = models.CharField(max_length=200, blank=True)
    elim = models.JSONField(default=dict, blank=True)
    mobilite = models.JSONField(default=dict, blank=True)
    evals = models.JSONField(default=dict, blank=True)  # {juré: {scores, comment, juror, at}}
    decision = models.JSONField(null=True, blank=True)
    history = models.JSONField(default=list, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    submitted_at = models.DateTimeField(null=True, blank=True)


class Piece(models.Model):
    dossier = models.ForeignKey(Dossier, on_delete=models.CASCADE, related_name="files")
    kind = models.CharField(max_length=20)
    file = models.FileField(upload_to=piece_path)
    name = models.CharField(max_length=160)
    mime = models.CharField(max_length=40)
    size = models.PositiveIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    def delete(self, *args, **kwargs):
        self.file.delete(save=False)
        return super().delete(*args, **kwargs)


class MemberCard(models.Model):
    """Carte de membre STEP-Up : générée au dépôt de la candidature à la Cohorte, visible en miniature,
    débloquée une fois payée (paiement de l'activité « Carte de membre », module paiements)."""
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="member_card")
    cohort = models.CharField(max_length=8, default="C1")
    issued_at = models.DateTimeField(auto_now_add=True)
