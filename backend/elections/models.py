"""Module Élections STEP-Up : de la candidature au vote, sécurisé et transparent. Documentation : docs/elections.md

Phases (dates fixées par la Coordination) : préparation → candidatures → campagne → vote → résultats.
· Le module s'ouvre avec le code d'accès de l'élection, remis par la Coordination pour la période.
· Enrôlement des électeurs : code d'enrôlement acheté auprès de la Coordination, paiement en ligne,
  ou gratuit. L'enrôlement donne un jeton de vote personnel (VOTE-XXXX-XXXX), à usage unique.
· Vote secret : la liste d'émargement indique seulement « a voté » ; le bulletin est enregistré à part,
  sans lien avec le compte, et reçoit un code de reçu. Les bulletins sont enchaînés par empreinte (SHA-256) :
  toute modification ou suppression se verrait dans l'urne publique.
· Résultats publiés à la clôture du vote, avec la participation, vérifiables par chacun.
"""
import secrets

from django.conf import settings
from django.db import models
from django.utils import timezone

ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def code(n):
    return "".join(secrets.choice(ALPHABET) for _ in range(n))


def new_access_code():
    return "ELX-" + code(5)


SCOPES = {"tous": "Tous les étudiants STEP-Up", "universite": "Une université ou un institut", "auditoire": "Un auditoire (promotion)"}
PHASES = {"preparation": "En préparation", "candidatures": "Dépôt des candidatures", "campagne": "Campagne électorale",
          "vote": "Vote en cours", "resultats": "Résultats"}


class Election(models.Model):
    title = models.CharField(max_length=160)
    description = models.CharField(max_length=1200, blank=True)
    scope = models.CharField(max_length=12, choices=list(SCOPES.items()), default="tous")
    scope_value = models.CharField(max_length=160, blank=True)  # nom de l'université ou id de l'auditoire
    access_code = models.CharField(max_length=12, unique=True, default=new_access_code)
    cand_start = models.DateTimeField()
    cand_end = models.DateTimeField()
    vote_start = models.DateTimeField()
    vote_end = models.DateTimeField()
    enrol_price = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    currency = models.CharField(max_length=3, default="CDF")
    # Paiement en ligne de l'enrôlement : activité de paiement créée automatiquement (paiements.Activity).
    enrol_activity = models.OneToOneField("paiements.Activity", null=True, blank=True, on_delete=models.SET_NULL, related_name="election")
    youtube_channel = models.URLField(blank=True)
    # Annonces de changement de phase déjà envoyées, et dernier rappel « Votez ! » (toutes les 24 h pendant le vote).
    announced = models.JSONField(default=list, blank=True)
    last_vote_reminder = models.DateTimeField(null=True, blank=True)
    observers = models.ManyToManyField(settings.AUTH_USER_MODEL, blank=True, related_name="observed_elections")
    created_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-vote_start"]

    def __str__(self):
        return self.title

    def phase(self, now=None):
        now = now or timezone.now()
        if now < self.cand_start:
            return "preparation"
        if now < self.cand_end:
            return "candidatures"
        if now < self.vote_start:
            return "campagne"
        if now < self.vote_end:
            return "vote"
        return "resultats"


class Post(models.Model):
    """Poste à pourvoir : vote unique (seats = 1) ou multiple (jusqu'à seats candidats)."""
    election = models.ForeignKey(Election, on_delete=models.CASCADE, related_name="posts")
    title = models.CharField(max_length=120)
    seats = models.PositiveSmallIntegerField(default=1)
    allow_blank = models.BooleanField(default=True)
    conditions = models.CharField(max_length=1000, blank=True)  # conditions pour se porter candidat, affichées aux étudiants
    order = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ["order", "id"]


class Candidate(models.Model):
    STATUS = {"pending": "En attente de validation", "approved": "Candidature validée", "rejected": "Candidature refusée",
              "withdrawn": "Candidature retirée"}
    post = models.ForeignKey(Post, on_delete=models.CASCADE, related_name="candidates")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="candidatures_election")
    photo = models.FileField(upload_to="elections/candidats/", blank=True)
    photo_type = models.CharField(max_length=20, blank=True)
    slogan = models.CharField(max_length=140, blank=True)
    programme = models.TextField(max_length=4000, blank=True)
    youtube_id = models.CharField(max_length=11, blank=True)
    status = models.CharField(max_length=10, choices=list(STATUS.items()), default="pending")
    note = models.CharField(max_length=300, blank=True)
    rejected_at = models.DateTimeField(null=True, blank=True)  # départ du délai de correction (services.correct_until)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["post__order", "id"]
        constraints = [models.UniqueConstraint(fields=["post", "user"], name="une_candidature_par_poste")]


class Access(models.Model):
    """Module ouvert pour ce compte avec le code d'accès remis par la Coordination."""
    election = models.ForeignKey(Election, on_delete=models.CASCADE, related_name="accesses")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["election", "user"], name="un_acces_par_election")]


class EnrolCode(models.Model):
    """Code d'enrôlement vendu par la Coordination (à usage unique)."""
    election = models.ForeignKey(Election, on_delete=models.CASCADE, related_name="enrol_codes")
    code = models.CharField(max_length=16, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    used_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    used_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["id"]


class Voter(models.Model):
    """Liste d'émargement : enrôlé, et « a voté » (oui / non) — jamais le contenu du vote."""
    VIA = {"code": "Code d'enrôlement", "paiement": "Paiement en ligne", "gratuit": "Enrôlement gratuit"}
    election = models.ForeignKey(Election, on_delete=models.CASCADE, related_name="voters")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="election_voters")
    via = models.CharField(max_length=10, choices=list(VIA.items()))
    enrolled_at = models.DateTimeField(auto_now_add=True)
    token_hash = models.CharField(max_length=64)
    token_reveal = models.CharField(max_length=16, blank=True)  # affiché une fois au votant, puis effacé
    has_voted = models.BooleanField(default=False)
    voted_on = models.DateField(null=True, blank=True)  # jour seulement : pas d'heure à rapprocher des bulletins

    class Meta:
        ordering = ["user__last_name", "user__first_name"]
        constraints = [models.UniqueConstraint(fields=["election", "user"], name="un_electeur_par_election")]


class Ballot(models.Model):
    """Bulletin anonyme : aucun lien avec le compte. Chaîne d'empreintes : hash = SHA-256(élection|n°|précédent|reçu|choix)."""
    election = models.ForeignKey(Election, on_delete=models.PROTECT, related_name="ballots")
    seq = models.PositiveIntegerField()
    receipt = models.CharField(max_length=20, unique=True)
    choices = models.JSONField()  # {"<id du poste>": [id des candidats]} ; liste vide : vote blanc
    prev_hash = models.CharField(max_length=64)
    hash = models.CharField(max_length=64)

    class Meta:
        ordering = ["seq"]
        constraints = [models.UniqueConstraint(fields=["election", "seq"], name="numero_de_bulletin_unique")]
