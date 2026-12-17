"""Paiements STEP-Up : activités payantes, paiements et codes Keyer d'entrée. Documentation : docs/paiements.md

· La Coordination crée une activité payante : elle reçoit un code de paiement (lien, QR code ou saisie).
· L'étudiant paie (Mobile Money ou virement) : le paiement reste « en attente » tant que le prestataire
  (ou, pour un virement, la Coordination) ne l'a pas confirmé au serveur. Le navigateur ne confirme jamais.
· Paiement confirmé : l'étudiant reçoit un code Keyer d'entrée ; s'il a une carte membre (identifiant
  STEP-Up), sa carte sert aussi de code Keyer pour l'activité. Le code est scanné une seule fois à l'entrée.
"""
import secrets

from django.conf import settings
from django.db import models

ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # sans 0/O ni 1/I : lisible et dictable


def _code(n):
    return "".join(secrets.choice(ALPHABET) for _ in range(n))


def new_activity_code():
    return "PAY-" + _code(5)


def new_reference():
    return "SUP-" + _code(10)


def new_keyer():
    return "K-" + _code(4) + "-" + _code(4)


CURRENCIES = {"CDF": "Francs congolais", "USD": "Dollars américains"}
METHODS = {"mobile_money": "Mobile Money", "virement": "Virement bancaire"}
# Activité gratuite : la place est réservée en un clic, avec le même QR code d'entrée (aucun moyen de paiement).
FREE_METHOD = ("gratuit", "Inscription gratuite")
REMINDER_CHOICES = (0, 24, 48, 72)  # rappel aux personnes visées pas encore inscrites (0 : aucun)
# Nature de l'activité : les activités académiques (formation, atelier, séance de travail…) sont proposées
# au CV des participants badgés à leur clôture (cv.CVProposal).
KINDS = {"evenement": "Événement", "formation": "Formation", "atelier": "Atelier", "seance": "Séance de travail", "autre_aca": "Autre activité académique",
         "carte": "Carte de membre"}  # « carte » : paiement de la carte de membre STEP-Up (une seule activité, jamais diffusée)
ACADEMIC_KINDS = ("formation", "atelier", "seance", "autre_aca")
OPERATORS = {"mpesa": "M-Pesa (Vodacom)", "orange": "Orange Money", "airtel": "Airtel Money", "afrimoney": "Afrimoney (Africell)"}


class Activity(models.Model):
    STATES = {"open": "Ouverte", "closed": "Paiements clôturés", "cancelled": "Annulée"}

    title = models.CharField(max_length=140)
    description = models.CharField(max_length=600, blank=True)
    starts_at = models.DateTimeField(null=True, blank=True)
    place = models.CharField(max_length=160, blank=True)
    price = models.DecimalField(max_digits=12, decimal_places=2)
    currency = models.CharField(max_length=3, choices=list(CURRENCIES.items()), default="CDF")
    capacity = models.PositiveIntegerField(null=True, blank=True)
    code = models.CharField(max_length=12, unique=True, default=new_activity_code, editable=False)
    state = models.CharField(max_length=10, choices=list(STATES.items()), default="open")
    # Tâches retirées (accounts.User.disabled_tasks) que le paiement confirmé rétablit (ex. frais d'inscription).
    unlock_tasks = models.JSONField(default=list, blank=True)
    # Comptes autorisés à scanner les entrées (en plus de la Coordination et du super administrateur).
    scanners = models.ManyToManyField(settings.AUTH_USER_MODEL, blank=True, related_name="scan_activities")
    # Diffusion : où la fiche de l'activité s'affiche (cases cochées à la création).
    # {"actualites": bool, "publique": bool, "universites": [nom d'établissement], "auditoires": [id d'auditoire]}
    diffusion = models.JSONField(default=dict, blank=True)
    poster = models.FileField(upload_to="activites/affiches/", blank=True)
    poster_type = models.CharField(max_length=20, blank=True)
    # Rappels : toutes les 24, 48 ou 72 h aux personnes visées pas encore inscrites ; veille et 3 h avant aux inscrits.
    reminder_hours = models.PositiveSmallIntegerField(default=48)
    last_reminder_at = models.DateTimeField(null=True, blank=True)
    reminders_done = models.JSONField(default=list, blank=True)  # « veille », « h3 »
    created_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    kind = models.CharField(max_length=10, choices=list(KINDS.items()), default="evenement")
    ends_at = models.DateTimeField(null=True, blank=True)
    hours = models.DecimalField(max_digits=5, decimal_places=1, null=True, blank=True)  # durée de la formation
    modules = models.JSONField(default=list, blank=True)  # modules abordés (lignes)
    cv_closed_at = models.DateTimeField(null=True, blank=True)  # clôture : ajout au CV proposé aux participants badgés
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        verbose_name = "activité"

    @property
    def free(self):
        return self.price == 0

    def __str__(self):
        return f"{self.title} ({self.code})"


class ActivityPhoto(models.Model):
    """Photos qui illustrent l'activité (avant ou après), visibles sur sa fiche et dans les valves cochées."""
    activity = models.ForeignKey(Activity, on_delete=models.CASCADE, related_name="photos")
    file = models.FileField(upload_to="activites/photos/")
    content_type = models.CharField(max_length=20)
    caption = models.CharField(max_length=160, blank=True)
    created_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]


class Payment(models.Model):
    STATUS = {"pending": "En attente de confirmation", "confirmed": "Confirmé", "failed": "Échoué", "cancelled": "Abandonné", "refunded": "Annulé par la Coordination"}

    activity = models.ForeignKey(Activity, on_delete=models.PROTECT, related_name="payments")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="payments")
    amount = models.DecimalField(max_digits=12, decimal_places=2)
    currency = models.CharField(max_length=3)
    method = models.CharField(max_length=14, choices=list(METHODS.items()) + [FREE_METHOD])
    operator = models.CharField(max_length=12, blank=True)
    phone = models.CharField(max_length=20, blank=True)
    reference = models.CharField(max_length=20, unique=True, default=new_reference, editable=False)
    provider = models.CharField(max_length=20, default="test")
    provider_ref = models.CharField(max_length=80, blank=True)
    status = models.CharField(max_length=10, choices=list(STATUS.items()), default="pending")
    note = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    confirmed_at = models.DateTimeField(null=True, blank=True)
    confirmed_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        ordering = ["-created_at"]


class Ticket(models.Model):
    """Participation confirmée : code Keyer d'entrée (et carte membre, si l'étudiant en a une)."""
    activity = models.ForeignKey(Activity, on_delete=models.PROTECT, related_name="tickets")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="tickets")
    payment = models.OneToOneField(Payment, on_delete=models.PROTECT, related_name="ticket")
    code = models.CharField(max_length=12, unique=True, default=new_keyer, editable=False)
    valid = models.BooleanField(default=True)
    scanned_at = models.DateTimeField(null=True, blank=True)
    scanned_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [models.UniqueConstraint(fields=["activity", "user"], condition=models.Q(valid=True), name="un_billet_valide_par_activite")]
