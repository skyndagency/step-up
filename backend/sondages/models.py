"""Sondages STEP-Up : plusieurs questions, réponses anonymes, points facultatifs. Documentation : docs/sondages.md

Repris du module Scrutins de ProSurci et adapté : portée par université ou auditoire, points validés en conseil.
· Anonymat : on note qui a participé (une seule fois par personne), jamais ce qu'il a répondu. Les réponses sont de
  simples compteurs, et les textes « Autre » portent un numéro tiré au hasard : rien ne permet de les rapprocher.
· Un sondage qui rapporte des points suit la règle du module Points : deux signatures avant sa mise en ligne.
Le petit sondage à une question des Actualités (news) reste à part."""
import uuid

from django.conf import settings
from django.core.validators import MaxValueValidator
from django.db import models
from django.db.models import F, Q
from django.utils import timezone

from points.models import Conseil

SCOPES = {"tous": "Tous les étudiants STEP-Up", "universite": "Une université ou un institut", "auditoire": "Un auditoire (promotion)"}
STATUTS = {"BROUILLON": "Brouillon", "PUBLIE": "Publié", "CLOS": "Clos", "ANNULEE": "Annulé"}
MAX_QUESTIONS, MAX_CHOIX, MAX_POINTS = 30, 20, 1000


class Sondage(Conseil):
    """universite (hérité de Conseil) : université dont le budget donne les points ; vide : STEP-Up."""
    titre = models.CharField(max_length=150)
    description = models.CharField(max_length=2000, blank=True)
    scope = models.CharField(max_length=12, choices=list(SCOPES.items()), default="tous")
    scope_value = models.CharField(max_length=160, blank=True)  # nom de l'université ou id de l'auditoire
    debut = models.DateTimeField(null=True, blank=True)  # vide : dès la publication
    fin = models.DateTimeField(null=True, blank=True)  # vide : jusqu'à la clôture par la Coordination
    points = models.PositiveIntegerField(default=0, validators=[MaxValueValidator(MAX_POINTS)])
    resultats_direct = models.BooleanField(default=False)  # visibles par ceux qui ont déjà répondu
    statut = models.CharField(max_length=10, choices=list(STATUTS.items()), default="BROUILLON")
    cree_par = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    cree_le = models.DateTimeField(auto_now_add=True)
    publie_le = models.DateTimeField(null=True, blank=True)
    clos_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-cree_le", "-id"]
        constraints = [models.CheckConstraint(name="sondage_fin_apres_debut", condition=Q(debut__isnull=True) | Q(fin__isnull=True) | Q(fin__gt=F("debut")))]

    def __str__(self):
        return self.titre

    def etat(self, now=None):
        """brouillon, a_venir, ouvert, clos ou annule. La date de fin clôt d'elle-même."""
        now = now or timezone.now()
        if self.statut in ("BROUILLON", "ANNULEE"):
            return "brouillon" if self.statut == "BROUILLON" else "annule"
        if self.statut == "CLOS" or (self.fin and self.fin <= now):
            return "clos"
        return "a_venir" if self.debut and self.debut > now else "ouvert"

    @property
    def proposable(self):
        """Seul un brouillon qui rapporte des points passe en conseil."""
        return self.statut == "BROUILLON" and self.points > 0


class Question(models.Model):
    sondage = models.ForeignKey(Sondage, on_delete=models.CASCADE, related_name="questions")
    ordre = models.PositiveSmallIntegerField(default=0)
    texte = models.CharField(max_length=400)
    multiple = models.BooleanField(default=False)
    autre = models.BooleanField(default=False)  # réponse libre « Autre »
    voix_autre = models.PositiveIntegerField(default=0)

    class Meta:
        ordering = ["ordre", "id"]


class Choix(models.Model):
    question = models.ForeignKey(Question, on_delete=models.CASCADE, related_name="choix")
    ordre = models.PositiveSmallIntegerField(default=0)
    texte = models.CharField(max_length=200)
    voix = models.PositiveIntegerField(default=0)

    class Meta:
        ordering = ["ordre", "id"]


class TexteAutre(models.Model):
    """Réponse libre, sans auteur ni date. Numéro au hasard : l'ordre d'arrivée ne se lit pas."""
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    question = models.ForeignKey(Question, on_delete=models.CASCADE, related_name="textes")
    texte = models.CharField(max_length=300)

    class Meta:
        ordering = ["id"]


class Participation(models.Model):
    """« A répondu », et le jour. Jamais les réponses."""
    sondage = models.ForeignKey(Sondage, on_delete=models.CASCADE, related_name="participations")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="sondages_participations")
    jour = models.DateField(default=timezone.localdate)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["sondage", "user"], name="une_participation_par_sondage")]
