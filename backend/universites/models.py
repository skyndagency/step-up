"""Fiche d'une université sur STEP-Up (docs/universites.md) : identité, apparence et noms sous lesquels les comptes l'écrivent."""
import secrets
import uuid
from datetime import timedelta

from django.conf import settings
from django.core.validators import RegexValidator
from django.db import models
from django.utils import timezone

couleur = RegexValidator(r"^#[0-9A-F]{6}$", "Couleur invalide")


def chemin_image(fiche, nom):
    return f"universites/{fiche.pk}/{uuid.uuid4().hex}"


class Universite(models.Model):
    class Statut(models.TextChoices):
        PREPARATION = "preparation", "En préparation"
        ACTIVE = "active", "Active"
        SUSPENDUE = "suspendue", "Suspendue"
        ARCHIVEE = "archivee", "Archivée"

    nom = models.CharField("nom officiel", max_length=160)
    sigle = models.CharField(max_length=20, blank=True)
    code = models.SlugField("code", max_length=30, unique=True)  # servira à l'adresse propre de l'université
    statut = models.CharField(max_length=12, choices=Statut.choices, default=Statut.PREPARATION)
    annuaire = models.CharField("référence de l'annuaire ESURSI", max_length=40, blank=True)
    # Apparence
    slogan = models.CharField(max_length=160, blank=True)
    accueil = models.CharField("message d'accueil", max_length=400, blank=True)
    couleur_principale = models.CharField(max_length=7, blank=True, validators=[couleur])
    couleur_secondaire = models.CharField(max_length=7, blank=True, validators=[couleur])
    couleur_accent = models.CharField(max_length=7, blank=True, validators=[couleur])
    logo = models.FileField(upload_to=chemin_image, blank=True)
    logo_type = models.CharField(max_length=20, blank=True)
    banniere = models.FileField(upload_to=chemin_image, blank=True)
    banniere_type = models.CharField(max_length=20, blank=True)
    modules_fermes = models.JSONField(default=list, blank=True)  # universites/modules.py ; vide : tout est ouvert
    # Coordonnées
    adresse = models.CharField(max_length=200, blank=True)
    ville = models.CharField(max_length=80, blank=True)
    province = models.CharField(max_length=80, blank=True)
    telephone = models.CharField(max_length=32, blank=True)
    email = models.EmailField(blank=True)
    site_web = models.URLField(max_length=200, blank=True)
    latitude = models.FloatField(null=True, blank=True)
    longitude = models.FloatField(null=True, blank=True)
    creee_le = models.DateTimeField(auto_now_add=True)
    modifiee_le = models.DateTimeField(auto_now=True)
    creee_par = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        ordering = ["nom", "pk"]

    def __str__(self):
        return self.nom


class Appellation(models.Model):
    """Nom sous lequel l'université apparaît dans les comptes. Un nom ne mène qu'à une seule fiche, quels que soient
    les accents, les majuscules et la ponctuation."""
    universite = models.ForeignKey(Universite, on_delete=models.CASCADE, related_name="appellations")
    nom = models.CharField(max_length=160)
    cle = models.CharField(max_length=160, unique=True)

    class Meta:
        ordering = ["pk"]


def chemin_logo(coordination, nom):
    return f"coordinations/{uuid.uuid4().hex}"


class Coordination(models.Model):
    """Représentant des étudiants qui ouvre son université sur STEP-Up (docs/universites.md, « Parcours du coordonnateur »).
    Ce qu'il saisit reste ici jusqu'à sa validation ; la fiche de l'université n'est touchée qu'ensuite."""
    class Statut(models.TextChoices):
        BROUILLON = "brouillon", "À compléter"
        ENVOYEE = "envoyee", "En attente de validation"
        VALIDEE = "validee", "Validé"
        REFUSEE = "refusee", "Refusé"
    TITRES = [("president", "Président des étudiants"), ("coordonnateur", "Coordonnateur des étudiants")]

    compte = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="coordination")
    titre = models.CharField(max_length=14, choices=TITRES, default="coordonnateur")
    statut = models.CharField(max_length=10, choices=Statut.choices, default=Statut.BROUILLON)
    ferme = models.BooleanField("tâches fermées jusqu'à la validation", default=True)
    numero1 = models.BooleanField("numéro 1 (RENEC)", default=False)
    sans_universite = models.BooleanField(default=False)
    fiche = models.ForeignKey(Universite, null=True, blank=True, on_delete=models.SET_NULL, related_name="coordinations")
    # Saisie du représentant
    nom = models.CharField(max_length=160, blank=True)
    sigle = models.CharField(max_length=20, blank=True)
    annuaire = models.CharField(max_length=40, blank=True)
    adresse = models.CharField(max_length=200, blank=True)
    ville = models.CharField(max_length=80, blank=True)
    province = models.CharField(max_length=80, blank=True)
    latitude = models.FloatField(null=True, blank=True)
    longitude = models.FloatField(null=True, blank=True)
    logo = models.FileField(upload_to=chemin_logo, blank=True)
    logo_type = models.CharField(max_length=20, blank=True)
    # Décision : numéro 1, ou super administrateur
    motif = models.CharField("motif du refus", max_length=300, blank=True)
    envoyee_le = models.DateTimeField(null=True, blank=True)
    decidee_le = models.DateTimeField(null=True, blank=True)
    decidee_par = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    forme_le = models.DateTimeField("formation suivie le", null=True, blank=True)
    creee_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["numero1"], condition=models.Q(numero1=True), name="un_seul_numero1")]


def code_invitation():
    """Code court à recopier (sans I, O, 0 ni 1) : 32^12 possibilités."""
    s = "".join(secrets.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(12))
    return f"{s[:4]}-{s[4:8]}-{s[8:]}"


def fin_invitation():
    return timezone.now() + timedelta(days=7)


class InvitationCoordination(models.Model):
    """Seule porte d'entrée d'un coordonnateur : lien personnel envoyé par WhatsApp, utilisable une fois."""
    code = models.CharField(max_length=14, unique=True, default=code_invitation)
    nom = models.CharField(max_length=120)
    telephone = models.CharField("numéro WhatsApp", max_length=32)
    numero1 = models.BooleanField(default=False)
    sans_universite = models.BooleanField(default=False)
    par = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="invitations_coordination")
    creee_le = models.DateTimeField(auto_now_add=True)
    expire_le = models.DateTimeField(default=fin_invitation)
    utilisee_le = models.DateTimeField(null=True, blank=True)
    annulee = models.BooleanField(default=False)
    compte = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")

    class Meta:
        ordering = ["-pk"]


class Membre(models.Model):
    """Adjoint ou membre du staff, nommé par le coordonnateur. Son accès (invitation d'équipe) part à la validation."""
    class Accord(models.TextChoices):
        ATTENTE = "attente", "Poste à valider par STEP-Up"
        ACCEPTE = "accepte", "Poste accepté"
        REFUSE = "refuse", "Poste refusé"
    coordination = models.ForeignKey(Coordination, on_delete=models.CASCADE, related_name="membres")
    poste = models.CharField(max_length=20)
    titre = models.CharField("intitulé d'un poste proposé", max_length=80, blank=True)
    accord = models.CharField(max_length=8, choices=Accord.choices, default=Accord.ACCEPTE)
    prenom = models.CharField(max_length=80)
    nom = models.CharField(max_length=80)
    email = models.EmailField(max_length=150)
    telephone = models.CharField(max_length=32, blank=True)
    invitation = models.ForeignKey("accounts.TeamInvite", null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    forme_le = models.DateTimeField("formation suivie le", null=True, blank=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["coordination", "email"], name="un_poste_par_personne")]


class ChefNomme(models.Model):
    """Étudiant choisi comme chef de promotion, par son matricule, avant la validation du coordonnateur.
    Il doit déjà être inscrit comme étudiant ; il devient chef quand le coordonnateur est validé."""
    coordination = models.ForeignKey(Coordination, on_delete=models.CASCADE, related_name="chefs")
    etudiant = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    probleme = models.CharField(max_length=300, blank=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["coordination", "etudiant"], name="un_cp_par_etudiant")]
