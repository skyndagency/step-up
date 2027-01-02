"""Cohorte 1 partagée (phase 3d) : formulaire officiel, pièces jointes, grille de sélection sur 100,
étapes (présélection, entretien, délibération) et décisions. Miroir de store.js Cohorte. Documentation : docs/agenda-cohorte.md"""
import uuid

from django.conf import settings
from django.db import models


def piece_path(instance, filename):
    ext = {"application/pdf": "pdf", "image/png": "png"}.get(instance.mime, "jpg")
    return f"cohorte/{instance.dossier_id}/{uuid.uuid4().hex}.{ext}"


class Cohort(models.Model):
    """Une cohorte du STEP-Up Program : 12 mois de parcours pour les admis, calée sur l'année académique.
    Calendrier type : candidatures (octobre-janvier), sélection (janvier-mars), lancement (avril),
    parcours (avril-décembre), bilan et clôture (janvier-mars). Une seule cohorte accepte les dépôts à la fois."""
    STATES = {"preparation": "En préparation", "candidatures": "Candidatures ouvertes", "selection": "Sélection",
              "parcours": "Parcours", "cloturee": "Clôturée"}
    number = models.PositiveSmallIntegerField(unique=True)
    year = models.CharField("année académique", max_length=9)
    state = models.CharField(max_length=12, choices=list(STATES.items()), default="preparation")
    apply_open = models.DateField("ouverture des candidatures", null=True, blank=True)
    apply_close = models.DateField("clôture des candidatures", null=True, blank=True)
    selection_end = models.DateField("fin de la sélection", null=True, blank=True)
    launch = models.DateField("lancement", null=True, blank=True)
    journey_end = models.DateField("fin du parcours", null=True, blank=True)
    closing = models.DateField("clôture de la cohorte", null=True, blank=True)
    seuil = models.PositiveSmallIntegerField("seuil d'admission", default=65)
    seuil_etranger = models.PositiveSmallIntegerField("seuil (stage à l'étranger)", default=80)
    places = models.PositiveIntegerField("nombre de places", null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["number"]

    @property
    def code(self):
        return f"C{self.number}"

    @property
    def name(self):
        return f"Cohorte {self.number}"


class Dossier(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="dossiers_cohorte")
    cohort = models.ForeignKey(Cohort, null=True, on_delete=models.PROTECT, related_name="dossiers")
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

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["user", "cohort"], name="un_dossier_par_cohorte")]


class Piece(models.Model):
    dossier = models.ForeignKey(Dossier, on_delete=models.CASCADE, related_name="files")
    kind = models.CharField(max_length=20)
    file = models.FileField(upload_to=piece_path)
    name = models.CharField(max_length=160)
    mime = models.CharField(max_length=40)
    size = models.PositiveIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]

    def delete(self, *args, **kwargs):
        self.file.delete(save=False)
        return super().delete(*args, **kwargs)


class MemberCard(models.Model):
    """Carte de membre STEP-Up : générée au dépôt de la candidature à la Cohorte, visible en miniature,
    débloquée une fois payée (paiement de l'activité « Carte de membre », module paiements)."""
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="member_card")
    cohort = models.CharField(max_length=8, default="C1")
    issued_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]


class Compteur(models.Model):
    """Dernier numéro attribué, quand le compte qui le portait est supprimé."""
    nom = models.CharField(max_length=20, unique=True)
    valeur = models.PositiveIntegerField(default=0)

    class Meta:
        ordering = ["pk"]
