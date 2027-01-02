"""Actualités partagées (publication : Coordination STEP-Up), sondages, j'aime, commentaires et partages.
Documentation : docs/actualites-social.md"""
from django.conf import settings
from django.db import models

CATEGORIES = {"officielle": "Annonce officielle", "opportunites": "Opportunités", "partenariats": "Partenariats",
              "evenements": "Événements", "success": "Success Story", "sondage": "Sondage"}
NETWORKS = {"whatsapp": "WhatsApp", "facebook": "Facebook", "x": "X", "instagram": "Instagram", "lien": "Lien copié", "autre": "Autre application"}


class News(models.Model):
    title = models.CharField(max_length=160)
    category = models.CharField(max_length=14, choices=list(CATEGORIES.items()))
    excerpt = models.CharField(max_length=240, blank=True)
    body = models.TextField(max_length=20000, blank=True)
    is_featured = models.BooleanField(default=False)
    status = models.CharField(max_length=10, choices=[("brouillon", "Brouillon"), ("publie", "Publié")], default="brouillon")
    cover = models.FileField(upload_to="actualites/", blank=True)
    cover_type = models.CharField(max_length=20, blank=True)
    event_date = models.DateField(null=True, blank=True)
    event_lieu = models.CharField(max_length=200, blank=True)
    # Sondage : réponses (PollOption), choix unique ou multiple, clôture.
    poll_multiple = models.BooleanField(default=False)
    poll_closes_at = models.DateTimeField(null=True, blank=True)
    author = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    views = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    published_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = [models.F("published_at").desc(nulls_last=True), "-updated_at"]


class NewsRead(models.Model):
    news = models.ForeignKey(News, on_delete=models.CASCADE, related_name="reads")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["news", "user"], name="une_lecture_par_compte")]


class NewsLike(models.Model):
    news = models.ForeignKey(News, on_delete=models.CASCADE, related_name="likes")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["news", "user"], name="un_jaime_par_compte")]


class NewsComment(models.Model):
    news = models.ForeignKey(News, on_delete=models.CASCADE, related_name="comments")
    author = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    body = models.CharField(max_length=1000)
    created_at = models.DateTimeField(auto_now_add=True)
    removed_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    removed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["created_at"]


class PollOption(models.Model):
    news = models.ForeignKey(News, on_delete=models.CASCADE, related_name="options")
    label = models.CharField(max_length=160)
    order = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ["order", "id"]


class PollVote(models.Model):
    news = models.ForeignKey(News, on_delete=models.CASCADE, related_name="votes")
    option = models.ForeignKey(PollOption, on_delete=models.CASCADE, related_name="votes")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["option", "user"], name="un_vote_par_reponse")]


class Share(models.Model):
    """Clic sur un bouton de partage (les réseaux ne confirment pas la publication)."""
    KINDS = {"actualite": "Actualité", "activite": "Activité"}
    kind = models.CharField(max_length=10, choices=list(KINDS.items()))
    target = models.CharField(max_length=40)  # id de l'actualité ou code de l'activité
    network = models.CharField(max_length=10, choices=list(NETWORKS.items()))
    user = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        indexes = [models.Index(fields=["kind", "target"])]
