"""Rendez-vous des étudiants avec la coordination de leur établissement, ou avec la Coordination STEP-Up.
Règles reprises du module « rendez-vous au siège » de ProSurci-ID. Documentation : docs/rendez-vous.md

· Responsable : une personne de la direction (président, vice-président, coordonnateur, son équipe). Sa photo peut être
  affichée dans l'e-Valve de l'établissement ; s'il reçoit, ses jours et ses heures donnent les places libres.
· RendezVous : demande d'un étudiant. La place est gardée dès la demande ; l'accord donne un jeton (numéro du jour et QR code)."""
import secrets
import uuid

from django.conf import settings
from django.db import models, transaction
from django.db.models.signals import post_delete
from django.dispatch import receiver


def photo_path(instance, filename):
    return f"rendezvous/responsables/{uuid.uuid4().hex}.jpg"


def semaine():
    return [1, 2, 3, 4, 5]


class Responsable(models.Model):
    university = models.CharField(max_length=160, blank=True)  # vide : Coordination STEP-Up
    nom = models.CharField(max_length=80)
    fonction = models.CharField(max_length=80)
    rang = models.PositiveSmallIntegerField(default=1)  # 1 : président ou coordonnateur ; 2 : vice-président ou adjoint ; 3 : équipe
    affiche = models.BooleanField(default=True)  # visible en tête de l'e-Valve de l'établissement
    photo = models.FileField(upload_to=photo_path, blank=True)
    photo_type = models.CharField(max_length=20, blank=True)
    recoit = models.BooleanField(default=False)
    jours = models.JSONField(default=semaine)  # 1 = lundi … 7 = dimanche
    debut = models.CharField(max_length=5, default="09:00")
    fin = models.CharField(max_length=5, default="15:00")
    pause_debut = models.CharField(max_length=5, blank=True, default="12:00")
    pause_fin = models.CharField(max_length=5, blank=True, default="13:00")
    duree = models.PositiveSmallIntegerField(default=30)  # minutes
    par_creneau = models.PositiveSmallIntegerField(default=1)
    tolerance = models.PositiveSmallIntegerField(default=15)  # retard accepté à l'entrée, en minutes
    lieu = models.CharField(max_length=200, blank=True)
    fermetures = models.JSONField(default=list, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["rang", "id"]


def nouveau_code():
    return secrets.token_urlsafe(16)


class RendezVous(models.Model):
    class Statut(models.TextChoices):
        EN_ATTENTE = "attente", "En attente"
        VALIDE = "valide", "Validé"
        REFUSE = "refuse", "Pas accepté"
        ANNULE = "annule", "Annulé"

    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="rendez_vous")
    responsable = models.ForeignKey(Responsable, on_delete=models.CASCADE, related_name="rendez_vous")
    university = models.CharField(max_length=160, blank=True)  # celle du responsable : le numéro du jour est unique par bureau
    motif = models.CharField(max_length=500)
    jour = models.DateField()
    heure = models.CharField(max_length=5)
    statut = models.CharField(max_length=8, choices=Statut.choices, default=Statut.EN_ATTENTE)
    raison = models.CharField(max_length=300, blank=True)  # refus ou annulation par le bureau
    numero = models.PositiveSmallIntegerField(null=True, blank=True)  # numéro du jour, donné à l'accord
    code = models.CharField(max_length=32, unique=True, null=True, blank=True)  # secret du QR code
    created_at = models.DateTimeField(auto_now_add=True)
    decided_at = models.DateTimeField(null=True, blank=True)
    decided_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    entre_le = models.DateTimeField(null=True, blank=True)
    entre_par = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    rappels = models.JSONField(default=list, blank=True)  # rappels déjà envoyés : veille, jour

    class Meta:
        ordering = ["jour", "heure", "id"]
        constraints = [models.UniqueConstraint(fields=["university", "jour", "numero"], name="numero_du_jour_unique")]
        indexes = [models.Index(fields=["responsable", "jour"])]


@receiver(post_delete, sender=Responsable)
def _effacer_photo(sender, instance, **kw):
    if instance.photo:
        transaction.on_commit(lambda: instance.photo.storage.delete(instance.photo.name))
