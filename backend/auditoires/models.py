"""Valve « Mon auditoire » : la valve d'une promotion, animée par son chef de promotion, pour une année académique.

Une promotion (auditoire) = établissement + filière + promotion (G1, L2, M1…) + groupe/vacation + année académique.
- Un étudiant se porte candidat chef ; la Coordination STEP-Up valide (ou remplace un chef à tout moment).
- Les autres étudiants demandent l'accès avec le matricule de leur chef ; l'application vérifie automatiquement
  qu'ils sont de la même promotion ; le chef (ou son adjoint) accepte ou refuse avec un motif.
- Le chef publie des communiqués : PDF, JPEG ou post-it. Seuls les membres les voient.
- À la clôture de l'année (Coordination), tout est vidé définitivement ; chaque étudiant confirme ensuite sa nouvelle promotion.
Documentation : docs/auditoires.md"""
import re
import unicodedata

from django.conf import settings
from django.db import models
from django.utils import timezone

PROMOTIONS = {"g0": "Préparatoire / G0", "l1": "L1 / G1", "l2": "L2 / G2", "l3": "L3 / G3", "m1": "Master 1", "m2": "Master 2", "doc": "Doctorat"}
NEXT_PROMOTION = {"g0": "l1", "l1": "l2", "l2": "l3", "l3": "m1", "m1": "m2", "m2": "doc"}


def fold(s):
    """Forme comparable d'un libellé : sans accents ni casse ni ponctuation (« Sciences Économiques » = « sciences economiques »)."""
    s = unicodedata.normalize("NFD", str(s or "")).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", " ", s).strip()


VACATIONS = {"jour": "Vacation jour", "soir": "Vacation soir"}


def promotion_key(university, filiere, promotion, groupe="", vacation=""):
    """Clé d'une promotion : sert à corroborer automatiquement le demandeur et le chef.
    La vacation (jour / soir) sépare deux auditoires de même filière et de même niveau."""
    return "|".join([fold(university), fold(filiere), (promotion or "").lower(), (vacation or "").lower(), fold(groupe)])


def academic_label(d=None):
    d = d or timezone.localdate()
    start = d.year if d.month >= 10 else d.year - 1  # l'année académique commence le 1er octobre
    return f"{start}-{start + 1}"


class AcademicYear(models.Model):
    label = models.CharField(max_length=9, unique=True)  # « 2026-2027 »
    is_open = models.BooleanField(default=True)
    opened_at = models.DateTimeField(auto_now_add=True)
    closed_at = models.DateTimeField(null=True, blank=True)
    closed_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    summary = models.JSONField(default=dict, blank=True)  # bilan de clôture (journal, sans données personnelles)

    class Meta:
        ordering = ["-label"]

    @classmethod
    def current(cls):
        """Année ouverte ; la première est créée d'après la date (1er octobre → 30 septembre)."""
        y = cls.objects.filter(is_open=True).order_by("-label").first()
        return y or cls.objects.get_or_create(label=academic_label())[0]

    def next_label(self):
        a = int(self.label[:4]) + 1
        return f"{a}-{a + 1}"


class Auditoire(models.Model):
    year = models.ForeignKey(AcademicYear, on_delete=models.CASCADE, related_name="auditoires")
    key = models.CharField(max_length=400)
    university = models.CharField(max_length=160)
    filiere = models.CharField(max_length=120)
    promotion = models.CharField(max_length=10)
    groupe = models.CharField(max_length=40, blank=True)
    vacation = models.CharField(max_length=5, blank=True)
    chef = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = [("year", "key")]

    @property
    def name(self):
        g = f" · {self.groupe}" if self.groupe else ""
        v = f" · {VACATIONS[self.vacation]}" if self.vacation in VACATIONS else ""
        return f"{PROMOTIONS.get(self.promotion, self.promotion)} {self.filiere}{v}{g}"


class ChefCandidature(models.Model):
    class Status(models.TextChoices):
        PENDING = "pending", "En attente"
        APPROVED = "approved", "Validée"
        REJECTED = "rejected", "Refusée"
    year = models.ForeignKey(AcademicYear, on_delete=models.CASCADE, related_name="candidatures")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    key = models.CharField(max_length=400)
    motivation = models.CharField(max_length=500, blank=True)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.PENDING)
    note = models.CharField(max_length=300, blank=True)
    decided_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)
    decided_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]


class Membership(models.Model):
    class Role(models.TextChoices):
        CHEF = "chef", "Chef de promotion"
        ADJOINT = "adjoint", "Chef adjoint"
        MEMBRE = "membre", "Membre"
    auditoire = models.ForeignKey(Auditoire, on_delete=models.CASCADE, related_name="memberships")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="auditoire_memberships")
    role = models.CharField(max_length=10, choices=Role.choices, default=Role.MEMBRE)
    joined_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = [("auditoire", "student")]


class JoinRequest(models.Model):
    class Status(models.TextChoices):
        PENDING = "pending", "En attente"
        ACCEPTED = "accepted", "Acceptée"
        DECLINED = "declined", "Refusée"
    auditoire = models.ForeignKey(Auditoire, on_delete=models.CASCADE, related_name="requests")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.PENDING)
    motif = models.CharField(max_length=300, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    decided_at = models.DateTimeField(null=True, blank=True)
    decided_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    reminded_at = models.DateTimeField(null=True, blank=True)   # rappel au chef (7 jours)
    escalated_at = models.DateTimeField(null=True, blank=True)  # alerte à la Coordination (14 jours)

    class Meta:
        ordering = ["created_at"]


def communique_path(instance, filename):
    return f"auditoires/{instance.auditoire_id}/{timezone.now():%Y%m%d%H%M%S}-{instance.file_kind}.{'pdf' if instance.file_kind == 'pdf' else 'jpg'}"


class Communique(models.Model):
    class Kind(models.TextChoices):
        FILE = "file", "Fichier"
        POSTIT = "postit", "Post-it"
    COLORS = ("jaune", "rose", "vert", "bleu", "lilas")
    auditoire = models.ForeignKey(Auditoire, on_delete=models.CASCADE, related_name="communiques")
    author = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    kind = models.CharField(max_length=10, choices=Kind.choices)
    title = models.CharField(max_length=120, blank=True)
    text = models.CharField(max_length=500, blank=True)
    color = models.CharField(max_length=10, default="jaune")
    pinned = models.BooleanField(default=False)
    expires_at = models.DateTimeField(null=True, blank=True)  # post-it : date d'expiration facultative
    file = models.FileField(upload_to=communique_path, blank=True)
    file_kind = models.CharField(max_length=5, blank=True)    # pdf | jpeg
    file_name = models.CharField(max_length=160, blank=True)
    file_size = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-pinned", "-created_at"]

    def delete(self, *args, **kwargs):
        if self.file:
            self.file.delete(save=False)  # suppression définitive du fichier sur le disque
        super().delete(*args, **kwargs)


class CommuniqueRead(models.Model):
    """Accusé de lecture : le chef voit combien de membres ont lu chaque communiqué."""
    communique = models.ForeignKey(Communique, on_delete=models.CASCADE, related_name="reads")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    read_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = [("communique", "student")]
