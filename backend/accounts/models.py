import re
import uuid
from datetime import timedelta

from django.contrib.auth.models import AbstractUser, BaseUserManager
from django.db import models, transaction
from django.db.models.signals import post_delete
from django.dispatch import receiver
from django.utils import timezone


class Role(models.TextChoices):
    ETUDIANT = "etudiant", "Étudiant"
    ENTREPRISE = "entreprise", "Entreprise"
    UNIVERSITE = "universite", "Université / Institut"
    COORDINATION = "coordination", "Coordination"
    SUPERADMIN = "superadmin", "Super administrateur"


class Statut(models.TextChoices):
    ACTIF = "actif", "Actif"
    EN_ATTENTE = "en_attente", "En attente"
    SUSPENDU = "suspendu", "Suspendu"
    SUPPRIME = "supprime", "Supprimé"  # ligne vidée ou archive de stage (accounts/suppression.py) ; jamais listée


class Inscription(models.TextChoices):
    """Validation de l'inscription d'un étudiant par la Coordination : le matricule n'est attribué qu'une fois validée.
    Exception : un étudiant inscrit par une campagne (Coordination ou CP) est validé aussitôt."""
    ATTENTE = "attente", "En attente de validation"
    VALIDEE = "validee", "Validée"
    REFUSEE = "refusee", "Refusée"


# Rôles qu'un visiteur peut choisir lui-même à l'inscription (jamais coordination ni admin)
SELF_SERVICE_ROLES = (Role.ETUDIANT, Role.ENTREPRISE)


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, email, password=None, **extra):
        if not email:
            raise ValueError("Adresse e-mail obligatoire.")
        user = self.model(email=self.normalize_email(email).lower(), **extra)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra):
        extra.update(is_staff=True, is_superuser=True, role=Role.SUPERADMIN, statut=Statut.ACTIF)
        return self.create_user(email, password, **extra)


# Matricule STEP-Up : identifiant unique et à vie de l'étudiant sur toute la plateforme.
# Format ETU-AA-NNNNNNN-L : année d'attribution, 7 chiffres tirés au hasard (9 millions par année),
# lettre de contrôle (reste modulo 23) qui repère un chiffre changé ou deux chiffres inversés.
MATRICULE_LETTERS = "ABCDEFGHJKLMNPRSTUVWXYZ"  # 23 lettres, sans I, O ni Q (confusion avec 1 et 0)
MATRICULE_RE = r"^ETU-(\d{2})-(\d{7})-([A-Z])$"


def matricule_letter(yy, digits):
    return MATRICULE_LETTERS[int(f"{yy}{digits}") % 23]


def matricule_valid(m):
    import re
    x = re.match(MATRICULE_RE, str(m or "").strip().upper())
    return bool(x) and matricule_letter(x.group(1), x.group(2)) == x.group(3)


def new_matricule():
    """Nouveau matricule unique (jamais réattribué : un matricule existant, même d'un compte archivé, est évité)."""
    import secrets
    yy = timezone.now().strftime("%y")
    while True:
        digits = str(secrets.randbelow(9_000_000) + 1_000_000)
        m = f"ETU-{yy}-{digits}-{matricule_letter(yy, digits)}"
        if not User.objects.filter(matricule=m).exists():
            return m


class User(AbstractUser):
    """Compte STEP-Up : identifiant = e-mail, rôle métier et statut de validation."""
    username = None
    email = models.EmailField("e-mail", unique=True)
    role = models.CharField(max_length=20, choices=Role.choices, default=Role.ETUDIANT)
    statut = models.CharField(max_length=20, choices=Statut.choices, default=Statut.ACTIF)
    organisation = models.CharField(max_length=160, blank=True)
    telephone = models.CharField(max_length=32, blank=True)
    pays = models.CharField(max_length=2, blank=True)
    ville = models.CharField(max_length=80, blank=True)
    universite = models.CharField(max_length=160, blank=True)
    niveau = models.CharField(max_length=40, blank=True)
    filiere = models.CharField(max_length=120, blank=True)
    adresse = models.CharField("adresse du siège", max_length=200, blank=True)
    # Faux pour un compte créé avec Google : les données de l'inscription classique restent à fournir.
    profile_completed = models.BooleanField("profil complété", default=True)
    # Étudiants : matricule STEP-Up (attribué à la validation de l'inscription, sert à désigner son chef de promotion),
    # promotion exacte (G1, L2, M1…), groupe / vacation, et année académique où la promotion a été confirmée.
    matricule = models.CharField("matricule STEP-Up", max_length=20, unique=True, null=True, blank=True)
    postnom = models.CharField("postnom", max_length=80, blank=True)
    # Double vérification : 1) la Coordination valide l'inscription (matricule attribué) ;
    # 2) le CP accepte l'étudiant dans le groupe de son auditoire : la validation devient définitive.
    cp_validated_at = models.DateTimeField("validation par le CP", null=True, blank=True)
    promotion = models.CharField(max_length=10, blank=True)
    groupe = models.CharField("groupe", max_length=40, blank=True)
    # Vacation jour ou soir : la même filière au même niveau peut exister le jour et le soir (auditoires distincts).
    vacation = models.CharField("vacation", max_length=5, blank=True, choices=[("jour", "Vacation jour"), ("soir", "Vacation soir")])
    promotion_year = models.CharField("promotion confirmée pour", max_length=9, blank=True)
    inscription = models.CharField("inscription", max_length=8, choices=Inscription.choices, default=Inscription.VALIDEE)
    inscription_note = models.CharField("motif du refus", max_length=300, blank=True)
    inscription_source = models.CharField("validée par", max_length=20, blank=True)  # coordination | campagne
    inscription_at = models.DateTimeField("inscription traitée le", null=True, blank=True)
    inscription_by = models.ForeignKey("self", null=True, blank=True, on_delete=models.SET_NULL, related_name="+",
                                       verbose_name="inscription traitée par")
    su_id = models.CharField("identifiant STEP-Up", max_length=20, blank=True)
    failed_logins = models.PositiveSmallIntegerField(default=0)
    # Membre d'équipe : agit au nom du compte principal (même rôle), limité aux tâches cochées (accounts/team.py).
    team_of = models.ForeignKey("self", null=True, blank=True, on_delete=models.CASCADE, related_name="team_members",
                                verbose_name="membre de l'équipe de")
    fonction = models.CharField("fonction", max_length=120, blank=True)
    tasks = models.JSONField("tâches attribuées", default=list, blank=True)
    # Tâches retirées par le super administrateur (tout compte : défaut de paiement, sanction…). Voir accounts/team.py.
    disabled_tasks = models.JSONField("tâches retirées", default=list, blank=True)
    locked_until = models.DateTimeField(null=True, blank=True)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []
    objects = UserManager()

    class Meta:
        ordering = ["-date_joined"]

    def __str__(self):
        if self.team_of_id:  # « Jean Kasongo (Horizon Finance SA) » dans le journal
            return f"{self.get_full_name() or self.email} ({self.team_of})"
        if self.role in (Role.ENTREPRISE, Role.UNIVERSITE) and self.organisation:
            return self.organisation
        return self.get_full_name() or self.email

    def save(self, *args, **kwargs):
        if self.role == Role.ETUDIANT and not self.matricule and self.inscription == Inscription.VALIDEE:
            self.matricule = new_matricule()
        super().save(*args, **kwargs)

    @property
    def is_locked(self):
        return bool(self.locked_until and self.locked_until > timezone.now())


def _invite_token():
    return uuid.uuid4().hex + uuid.uuid4().hex[:16]


def _invite_expiry():
    return timezone.now() + timedelta(days=7)


class TeamInvite(models.Model):
    """Invitation d'un membre d'équipe : lien à usage unique, valable 7 jours."""

    class Status(models.TextChoices):
        PENDING = "pending", "En attente"
        ACCEPTED = "accepted", "Acceptée"
        REVOKED = "revoked", "Annulée"

    owner = models.ForeignKey(User, on_delete=models.CASCADE, related_name="team_invites")
    invited_by = models.ForeignKey(User, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    email = models.EmailField()
    first_name = models.CharField(max_length=150)
    last_name = models.CharField(max_length=150)
    fonction = models.CharField(max_length=120)
    preset = models.CharField(max_length=40, blank=True)
    tasks = models.JSONField(default=list)
    token = models.CharField(max_length=64, unique=True, default=_invite_token)
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.PENDING)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField(default=_invite_expiry)
    accepted_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def expired(self):
        return self.expires_at < timezone.now()


class AuditLog(models.Model):
    at = models.DateTimeField(auto_now_add=True)
    actor = models.ForeignKey(User, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    action = models.CharField(max_length=120)
    target = models.CharField(max_length=200, blank=True)
    detail = models.CharField(max_length=400, blank=True)
    ip = models.GenericIPAddressField(null=True, blank=True)

    class Meta:
        ordering = ["-at"]


def client_info(request):
    """Appareil, navigateur et système déduits du User-Agent, plus l'adresse IP."""
    ua = request.META.get("HTTP_USER_AGENT", "")[:400]
    browser = ("Edge" if "Edg/" in ua else "Opera" if ("OPR/" in ua or "Opera" in ua) else "Samsung Internet" if "SamsungBrowser" in ua
               else "Firefox" if "Firefox/" in ua else "Chrome" if "Chrome/" in ua else "Safari" if "Safari/" in ua else "Autre")
    os_ = ("Windows" if "Windows" in ua else "Android" if "Android" in ua else "iOS" if re.search(r"iPhone|iPad|iPod", ua)
           else "macOS" if "Mac OS X" in ua else "Linux" if "Linux" in ua else "Autre")
    device = "Tablette" if re.search(r"iPad|Tablet", ua) else "Mobile" if re.search(r"Mobi|Android|iPhone", ua) else "Ordinateur"
    return {"ip": request.META.get("REMOTE_ADDR"), "user_agent": ua, "browser": browser, "os": os_, "device": device}


class AuthEvent(models.Model):
    """Tentative refusée (connexion ou inscription). Le mot de passe saisi n'est jamais enregistré."""

    class Kind(models.TextChoices):
        LOGIN_FAILED = "login_failed", "Connexion échouée"
        SIGNUP_FAILED = "signup_failed", "Inscription échouée"

    at = models.DateTimeField(auto_now_add=True, db_index=True)
    kind = models.CharField(max_length=16, choices=Kind.choices)
    email = models.CharField("identifiant saisi", max_length=254, blank=True)
    reason = models.CharField(max_length=200, blank=True)
    user = models.ForeignKey(User, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    ip = models.GenericIPAddressField(null=True, blank=True)
    user_agent = models.CharField(max_length=400, blank=True)
    browser = models.CharField(max_length=40, blank=True)
    os = models.CharField(max_length=40, blank=True)
    device = models.CharField(max_length=20, blank=True)

    class Meta:
        ordering = ["-at"]

    @classmethod
    def record(cls, request, kind, email, reason, user=None):
        info = client_info(request)
        return cls.objects.create(kind=kind, email=str(email or "").strip().lower()[:254], reason=str(reason)[:200], user=user, **info)


class UserSession(models.Model):
    """Session de connexion : liée aux JWT par la revendication « sid », révocable par l'administrateur."""
    ONLINE_WINDOW = timedelta(minutes=2)

    sid = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="sessions")
    started_at = models.DateTimeField(auto_now_add=True)
    last_seen = models.DateTimeField(default=timezone.now)
    ended_at = models.DateTimeField(null=True, blank=True)
    end_reason = models.CharField(max_length=120, blank=True)
    ip = models.GenericIPAddressField(null=True, blank=True)
    user_agent = models.CharField(max_length=400, blank=True)
    browser = models.CharField(max_length=40, blank=True)
    os = models.CharField(max_length=40, blank=True)
    device = models.CharField(max_length=20, blank=True)
    # Application mobile : dernier jeton remplacé, et celui qui le remplace. Tant que le nouveau n'a jamais servi (réponse
    # perdue en route), l'ancien le redonne ; dès qu'il sert, jti_precedent est vidé. Toujours vides pour le site.
    jti_precedent = models.CharField(max_length=64, blank=True, default="", db_default="")
    jti_courant = models.CharField(max_length=64, blank=True, default="", db_default="")

    class Meta:
        ordering = ["-last_seen"]

    @property
    def online(self):
        return self.ended_at is None and timezone.now() - self.last_seen < self.ONLINE_WINDOW

    @property
    def duration_minutes(self):
        end = self.ended_at or self.last_seen
        return max(0, int((end - self.started_at).total_seconds() // 60))

    def end(self, reason):
        if self.ended_at is None:
            self.ended_at = timezone.now()
            self.end_reason = reason[:120]
            self.save(update_fields=["ended_at", "end_reason"])


def audit(request, action, target="", detail="", actor=None):
    if actor is None and getattr(request, "user", None) is not None and request.user.is_authenticated:
        actor = request.user
    AuditLog.objects.create(actor=actor, action=action, target=str(target)[:200], detail=str(detail)[:400],
                            ip=request.META.get("REMOTE_ADDR"))


def photo_profil_path(instance, filename):
    return f"profils/{instance.user_id}/{uuid.uuid4().hex}.jpg"


class PhotoProfil(models.Model):
    """Photo de profil d'un étudiant, demandée dès la validation de son inscription (accounts/photo.py)."""
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="photo_profil")
    fichier = models.FileField(upload_to=photo_profil_path)
    type = models.CharField(max_length=20, default="image/jpeg")
    ajoutee_le = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["pk"]


@receiver(post_delete, sender=PhotoProfil)
def _effacer_photo_profil(sender, instance, **kw):
    if instance.fichier:
        transaction.on_commit(lambda: instance.fichier.storage.delete(instance.fichier.name))
