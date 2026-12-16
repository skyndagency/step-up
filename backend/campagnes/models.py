"""Campagnes d'inscription : l'administrateur crée une campagne (lien + QR code) ; l'étudiant qui scanne
s'identifie (ou crée son compte) et est rattaché à la campagne. Documentation : docs/campagnes.md"""
import secrets

from django.conf import settings
from django.db import models
from django.utils import timezone

ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # sans 0/O ni 1/I : lisible à la main


def new_code():
    return "".join(secrets.choice(ALPHABET) for _ in range(8))


AUDIENCES = {"etudiant": "Étudiants", "entreprise": "Entreprises (maîtres et contacts de stage)", "universite": "Administrations (départements de stage)"}


class Campaign(models.Model):
    name = models.CharField(max_length=120)
    audience = models.CharField(max_length=12, choices=list(AUDIENCES.items()), default="etudiant")
    description = models.CharField(max_length=400, blank=True)
    code = models.CharField(max_length=12, unique=True, default=new_code, editable=False)
    starts_at = models.DateTimeField(null=True, blank=True)
    ends_at = models.DateTimeField(null=True, blank=True)
    active = models.BooleanField(default=True)
    max_signups = models.PositiveIntegerField(null=True, blank=True)
    # Campagne d'un chef de promotion (72 heures) : l'étudiant qui scanne demande à rejoindre cet auditoire.
    auditoire = models.ForeignKey("auditoires.Auditoire", null=True, blank=True, on_delete=models.CASCADE, related_name="campaigns")
    created_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]

    def state(self, now=None):
        """open | paused | upcoming | ended | full"""
        now = now or timezone.now()
        if not self.active:
            return "paused"
        if self.starts_at and now < self.starts_at:
            return "upcoming"
        if self.ends_at and now >= self.ends_at:
            return "ended"
        if self.max_signups and self.signups.count() >= self.max_signups:
            return "full"
        return "open"

    def __str__(self):
        return f"{self.name} ({self.code})"


class CampaignSignup(models.Model):
    """Un étudiant identifié par une campagne (nouveau compte ou compte existant)."""
    campaign = models.ForeignKey(Campaign, on_delete=models.CASCADE, related_name="signups")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="campaign_signups")
    new_account = models.BooleanField(default=False)
    university = models.CharField(max_length=200, blank=True)
    niveau = models.CharField(max_length=40, blank=True)
    filiere = models.CharField(max_length=160, blank=True)
    birth_date = models.DateField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [models.UniqueConstraint(fields=["campaign", "user"], name="unique_campaign_signup")]


class ActivationRequest(models.Model):
    """Demande d'un étudiant à la Coordination : activer le Département des stages de son établissement
    (pas encore sur STEP-Up) ou l'e-Valve d'auditoire de sa promotion (pas encore créée)."""
    KINDS = {"universite": "Université pas encore sur STEP-Up", "stage": "Pas encore de représentant des stages",
             "auditoire": "CP pas encore enregistré"}
    kind = models.CharField(max_length=12, choices=list(KINDS.items()))
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="activation_requests")
    key = models.CharField(max_length=400)  # établissement (stage) ou promotion complète (auditoire), forme comparable
    label = models.CharField(max_length=300)  # libellé lisible : « Université de Kinshasa » ou « L2 Droit · UNIKIN »
    university = models.CharField(max_length=160, blank=True)
    status = models.CharField(max_length=10, default="open", choices=[("open", "Ouverte"), ("done", "Traitée")])
    note = models.CharField(max_length=400, blank=True)
    # Message générique rédigé au nom de l'étudiant (« Je vous informe que je suis… »), avec sa précision facultative.
    message = models.TextField(blank=True)
    detail = models.CharField(max_length=400, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    done_at = models.DateTimeField(null=True, blank=True)
    done_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        ordering = ["-created_at"]
