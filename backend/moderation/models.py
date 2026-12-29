"""Signaler un contenu ou une personne, bloquer une personne. Documentation : docs/moderation.md"""
from django.conf import settings
from django.db import models

TYPES = {"message": "Message", "commentaire": "Commentaire", "communique": "Communiqué d’auditoire", "staff": "Message du staff d’un CP"}
MOTIFS = {"harcelement": "Harcèlement ou menace", "haine": "Propos haineux ou insultes", "sexuel": "Contenu sexuel", "arnaque": "Arnaque ou demande d’argent",
          "usurpation": "Usurpation d’identité", "danger": "Personne en danger", "autre": "Autre raison"}
STATUTS = {"ouvert": "À traiter", "retire": "Contenu retiré", "suspendu": "Compte suspendu", "classe": "Sans suite"}


class Blocage(models.Model):
    """[personne] ne reçoit plus les messages de [cible] et ne voit plus ses commentaires."""
    personne = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="blocages")
    cible = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="bloque_par")
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-cree_le"]
        constraints = [models.UniqueConstraint(fields=["personne", "cible"], name="un_blocage_par_personne")]


class Signalement(models.Model):
    auteur = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="signalements")
    cible = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="signalements_recus")
    type = models.CharField(max_length=12, choices=list(TYPES.items()))
    objet = models.PositiveBigIntegerField()
    extrait = models.CharField(max_length=600, blank=True)  # ce que la personne a vu : reste lisible si le contenu disparaît
    motif = models.CharField(max_length=12, choices=list(MOTIFS.items()))
    detail = models.CharField(max_length=500, blank=True)
    statut = models.CharField(max_length=10, choices=list(STATUTS.items()), default="ouvert")
    note = models.CharField(max_length=500, blank=True)
    traite_par = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    traite_le = models.DateTimeField(null=True, blank=True)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-cree_le"]
        indexes = [models.Index(fields=["statut", "type", "objet"])]
        constraints = [models.UniqueConstraint(fields=["auteur", "type", "objet"], condition=models.Q(statut="ouvert"), name="un_signalement_ouvert")]
