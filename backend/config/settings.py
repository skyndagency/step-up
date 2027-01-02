"""Réglages Django de l'API STEP-Up.

Les valeurs sensibles viennent de l'environnement. En local, une clé secrète est
générée une fois et conservée dans backend/.secret_key (ignoré par git).
"""
import os
import sys
import secrets
from datetime import timedelta
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent


def _load_env():
    """Charge backend/.env (CLE=valeur) sans écraser les variables déjà définies."""
    f = BASE_DIR / ".env"
    if f.exists():
        for line in f.read_text(encoding="utf-8").splitlines():
            if "=" in line and not line.lstrip().startswith("#"):
                k, v = line.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip())


_load_env()


def _secret_key():
    env = os.environ.get("DJANGO_SECRET_KEY")
    if env:
        return env
    f = BASE_DIR / ".secret_key"
    if not f.exists():
        f.write_text(secrets.token_urlsafe(64), encoding="utf-8")
    return f.read_text(encoding="utf-8").strip()


SECRET_KEY = _secret_key()
# Sûr par défaut : DEBUG désactivé (WSGI/production). manage.py l'active pour le développement local.
DEBUG = os.environ.get("DJANGO_DEBUG", "false").lower() == "true"
ALLOWED_HOSTS = [h for h in os.environ.get("DJANGO_ALLOWED_HOSTS", "localhost,127.0.0.1").split(",") if h]

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "rest_framework",
    "rest_framework_simplejwt.token_blacklist",
    "corsheaders",
    "accounts",
    "universites",
    "messaging",
    "jobs",
    "dashboard",
    "notifications",
    "auditoires",
    "campagnes",
    "paiements",
    "elections",
    "points",
    "sondages",
    "news",
    "moderation",
    "stages",
    "cv",
    "valve",
    "cohorte",
    "rendezvous",
]

MIDDLEWARE = [
    "config.proxy.RealIPMiddleware",
    "config.allege.ReponseInchangeeMiddleware",
    "config.saisie.SaisieRefuseeMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "corsheaders.middleware.CorsMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"
TEMPLATES = [{
    "BACKEND": "django.template.backends.django.DjangoTemplates",
    "DIRS": [],
    "APP_DIRS": True,
    "OPTIONS": {"context_processors": [
        "django.template.context_processors.request",
        "django.contrib.auth.context_processors.auth",
        "django.contrib.messages.context_processors.messages",
    ]},
}]
WSGI_APPLICATION = "config.wsgi.application"

# PostgreSQL dès que DJANGO_DB_HOST est renseigné (production) ; sinon SQLite, backend/db.sqlite3 ou DJANGO_DB_PATH.
if os.environ.get("DJANGO_DB_HOST"):
    DATABASES = {"default": {
        "ENGINE": "django.db.backends.postgresql",
        "HOST": os.environ["DJANGO_DB_HOST"], "PORT": os.environ.get("DJANGO_DB_PORT", "5432"),
        "NAME": os.environ.get("DJANGO_DB_NAME", "stepup"), "USER": os.environ.get("DJANGO_DB_USER", "stepup"),
        "PASSWORD": os.environ.get("DJANGO_DB_PASSWORD", ""),
        "CONN_MAX_AGE": 60, "CONN_HEALTH_CHECKS": True, "OPTIONS": {"connect_timeout": 5}}}
else:
    DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": os.environ.get("DJANGO_DB_PATH") or BASE_DIR / "db.sqlite3",
                             "OPTIONS": {"timeout": 20}}}

AUTH_USER_MODEL = "accounts.User"
# Argon2 si installé, sinon PBKDF2 (Django) : jamais de hachage rapide.
PASSWORD_HASHERS = [
    "django.contrib.auth.hashers.Argon2PasswordHasher",
    "django.contrib.auth.hashers.PBKDF2PasswordHasher",
]
AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 8}},
    {"NAME": "accounts.validators.AlphanumericPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
]

LANGUAGE_CODE = "fr"
LANGUAGES = [("fr", "Français"), ("en", "English")]
TIME_ZONE = "Africa/Kinshasa"
USE_I18N = True
USE_TZ = True
STATIC_URL = "static/"
STATIC_ROOT = os.environ.get("DJANGO_STATIC_ROOT") or BASE_DIR / "staticfiles"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

TEST_RUNNER = "config.lanceur.Lanceur"

REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": ["accounts.authentication.ActiveJWTAuthentication"],
    "DEFAULT_PERMISSION_CLASSES": ["rest_framework.permissions.IsAuthenticated"],
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "DEFAULT_THROTTLE_CLASSES": [
        "rest_framework.throttling.AnonRateThrottle",
        "rest_framework.throttling.UserRateThrottle",
    ],
    "DEFAULT_THROTTLE_RATES": {"anon": "60/min", "user": "600/min", "login": "10/min", "password": "10/min", "password_reset": "20/min", "account_delete": "5/min", "register": "60/min", "notify": "120/min", "auditoire": "30/min", "campaign": "60/min", "campaign_match": "20/min", "payment": "20/min", "scan": "120/min", "vote": "10/min", "election": "30/min", "cv": "120/min", "cv_public": "60/min", "valve": "30/min"},
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 50,
    # Derrière nginx : la dernière adresse de X-Forwarded-For (posée par nginx) identifie le client.
    "NUM_PROXIES": 1 if os.environ.get("DJANGO_BEHIND_PROXY", "false").lower() == "true" else None,
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=15),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=1),
    "ROTATE_REFRESH_TOKENS": True,
    "BLACKLIST_AFTER_ROTATION": True,
    "UPDATE_LAST_LOGIN": True,
    "ALGORITHM": "HS256",
    "SIGNING_KEY": SECRET_KEY,
    "AUTH_HEADER_TYPES": ("Bearer",),
    "USER_ID_FIELD": "id",
    "USER_ID_CLAIM": "user_id",
    "LEEWAY": 0,
}
# « Rester connecté » (case cochée par défaut, et inscriptions) : session de 30 jours, pour recevoir les notifications
# (demandes de stage…) sans se reconnecter. Rotation et liste noire inchangées ; déconnexion et révocation restent immédiates.
REMEMBER_LIFETIME = timedelta(days=30)

# Paiements (docs/paiements.md). « test » : aucun argent ne circule, la confirmation est simulée.
# Pour l'argent réel : prestataire de l'agrégateur choisi, clés seulement dans deploy/.env (PAYMENTS_*).
PAYMENTS_PROVIDER = os.environ.get("PAYMENTS_PROVIDER", "test")
PAYMENTS_BANK = {"holder": os.environ.get("PAYMENTS_BANK_HOLDER", ""), "bank": os.environ.get("PAYMENTS_BANK_NAME", ""),
                 "account": os.environ.get("PAYMENTS_BANK_ACCOUNT", "")}
# Jeton de rafraîchissement : cookie HttpOnly (illisible par JavaScript), limité aux routes d'auth.
REFRESH_COOKIE = {
    "key": "su_refresh",
    "path": "/api/auth/",
    "httponly": True,
    "secure": not DEBUG,
    "samesite": "Strict",
}

# Connexion Google : Client ID OAuth « Application Web » (Google Cloud Console). Public, pas un secret.
GOOGLE_CLIENT_ID = os.environ.get("GOOGLE_CLIENT_ID", "")
# Application Android : à mettre à « true » quand son Client ID OAuth « Android » existe dans le même projet Google.
GOOGLE_ANDROID = os.environ.get("GOOGLE_ANDROID", "false").lower() == "true"

# Notifications push : Firebase Cloud Messaging (docs/notifications.md). Configuration web publique + compte de service (secret).
FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "")
FIREBASE_WEB = {"apiKey": os.environ.get("FIREBASE_WEB_API_KEY", ""), "appId": os.environ.get("FIREBASE_APP_ID", ""),
                "messagingSenderId": os.environ.get("FIREBASE_SENDER_ID", ""), "projectId": FIREBASE_PROJECT_ID,
                "vapidKey": os.environ.get("FIREBASE_VAPID_KEY", "")}
# Application Android du même projet Firebase (docs/mobile/google-et-notifications.md). Publique aussi.
FIREBASE_ANDROID = {"apiKey": os.environ.get("FIREBASE_ANDROID_API_KEY", ""), "appId": os.environ.get("FIREBASE_ANDROID_APP_ID", ""),
                    "messagingSenderId": FIREBASE_WEB["messagingSenderId"], "projectId": FIREBASE_PROJECT_ID}
_cred = os.environ.get("FIREBASE_CREDENTIALS", "")
FIREBASE_CREDENTIALS = str((BASE_DIR / _cred) if _cred and not os.path.isabs(_cred) else _cred)
if "test" in sys.argv[1:2]:
    # Les tests n'envoient jamais de vrai push (les tests du push simulent Firebase avec override_settings).
    FIREBASE_CREDENTIALS = ""

# Verrouillage du compte après échecs de connexion
LOGIN_MAX_FAILURES = 5
LOGIN_LOCK_MINUTES = 5

CORS_ALLOWED_ORIGINS = [o for o in os.environ.get(
    "DJANGO_CORS_ORIGINS", "http://localhost:5173,http://127.0.0.1:5173").split(",") if o]
CORS_ALLOW_CREDENTIALS = True

# E-mails (mot de passe oublié). Sans EMAIL_HOST : fichiers dans backend/emails-essai/ en local, fonction annoncée indisponible en ligne.
SITE_URL = (os.environ.get("STEPUP_SITE_URL") or next(iter(CORS_ALLOWED_ORIGINS), "")).rstrip("/")
EMAIL_HOST = os.environ.get("EMAIL_HOST", "")
EMAIL_PORT = int(os.environ.get("EMAIL_PORT") or 465)
EMAIL_USE_SSL = EMAIL_PORT == 465
EMAIL_USE_TLS = not EMAIL_USE_SSL
EMAIL_HOST_USER = os.environ.get("EMAIL_HOST_USER", "")
EMAIL_HOST_PASSWORD = os.environ.get("EMAIL_HOST_PASSWORD", "")
EMAIL_TIMEOUT = 20
DEFAULT_FROM_EMAIL = os.environ.get("EMAIL_FROM") or f"STEP-Up <{EMAIL_HOST_USER or 'stepup@localhost'}>"
if not EMAIL_HOST:
    EMAIL_BACKEND = "django.core.mail.backends.filebased.EmailBackend"
    EMAIL_FILE_PATH = BASE_DIR / "emails-essai"
EMAIL_ACTIF = bool(EMAIL_HOST) or DEBUG
EMAIL_MAX_JOUR = int(os.environ.get("EMAIL_MAX_JOUR") or 270)  # notifications par e-mail ; le reste du quota sert aux mots de passe
PASSWORD_RESET_TIMEOUT = 3600

SECURE_CONTENT_TYPE_NOSNIFF = True
SECURE_REFERRER_POLICY = "no-referrer"
X_FRAME_OPTIONS = "DENY"
if not DEBUG:
    SECURE_SSL_REDIRECT = True
    SECURE_HSTS_SECONDS = 31536000
    SECURE_HSTS_INCLUDE_SUBDOMAINS = True
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True
    # Derrière le proxy nginx (HTTPS terminé par nginx, qui transmet X-Forwarded-Proto).
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
CSRF_TRUSTED_ORIGINS = [o for o in os.environ.get("DJANGO_CSRF_TRUSTED_ORIGINS", "").split(",") if o]


# Fichiers envoyés (communiqués des auditoires) : jamais servis publiquement, seulement via des vues qui vérifient l'accès.
MEDIA_ROOT = os.environ.get("DJANGO_MEDIA_ROOT") or BASE_DIR / "media"
AUDITOIRE_FILE_MAX = 10 * 1024 * 1024  # 10 Mo, comme l'e-Valve
DATA_UPLOAD_MAX_MEMORY_SIZE = 11 * 1024 * 1024
