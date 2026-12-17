"""CV : lecture au format de l'éditeur, enregistrement, photos signées."""
import json
import re
import unicodedata
from urllib.parse import parse_qs, urlparse

from django.core import signing

from .models import CV, CVPhoto

KEYS = ["experience", "education", "skills", "languages", "projects", "references"]
CONTENT = ["template", "color", "photo_frame", "passport_photo_url", "passport_crop_data", "show_passport_photo", "personal", "sections"]
SALT = "cv-photo"
MAX_JSON = 400_000


def slugify(s):
    s = unicodedata.normalize("NFD", str(s or "")).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", s).strip("-")[:48] or "cv"


def unique_slug(base, user_id):
    s, i, root = slugify(base), 2, slugify(base)
    while CV.objects.filter(slug=s).exclude(user_id=user_id).exists():
        s, i = f"{root}-{i}", i + 1
    return s


def blank(u):
    return {"template": "moderne", "color": "#533afd", "photo_frame": "rect", "passport_photo_url": None, "passport_crop_data": None, "show_passport_photo": True,
            "personal": {"full_name": u.get_full_name(), "title": "", "summary": "", "phone": u.telephone, "email": u.email, "city": u.ville or "Kinshasa",
                         "country": "RDC", "linkedin": "", "github": "", "portfolio": ""},
            "sections": [{"key": k, "visible": True, "items": []} for k in KEYS], "version": 0, "versions": []}


def get_or_create(u):
    cv = CV.objects.filter(user=u).first()
    if not cv:
        cv = CV.objects.create(user=u, slug=unique_slug(u.get_full_name() or u.email.split("@")[0], u.pk), data=blank(u))
    return cv


def sign(pid):
    return signing.Signer(salt=SALT).sign(str(pid))


def unsign(t):
    """Jeton → id de photo, ou None (signature stable : l'adresse ne change pas d'une lecture à l'autre)."""
    try:
        raw = signing.Signer(salt=SALT).unsign(str(t or ""))
    except signing.BadSignature:
        return None
    return int(raw) if raw.isdigit() else None


def photo_url(pid):
    return "/api/cv/photo/?t=" + sign(pid)


def photo_id(url, user):
    """Adresse signée renvoyée par l'éditeur → id de photo du compte, sinon None."""
    if not isinstance(url, str):
        return None
    if url.startswith("srvphoto:"):
        raw = url[9:]
        pid = int(raw) if raw.isdigit() else None
    else:
        pid = unsign((parse_qs(urlparse(url).query).get("t") or [""])[0])
    return pid if pid and CVPhoto.objects.filter(pk=pid, user=user).exists() else None


def out_photos(d):
    """Remplace les références internes « srvphoto:<id> » par des adresses signées (y compris dans les versions)."""
    def conv(x):
        u = x.get("passport_photo_url")
        if isinstance(u, str) and u.startswith("srvphoto:") and u[9:].isdigit():
            x["passport_photo_url"] = photo_url(int(u[9:]))
    conv(d)
    for v in d.get("versions") or []:
        conv(v)
    return d


def view(cv, owner=False):
    d = out_photos(json.loads(json.dumps(cv.data or {})))
    d.update({"slug": cv.slug, "is_public": cv.is_public, "updated_at": cv.updated_at.isoformat() if cv.updated_at else None,
              "created_at": cv.created_at.isoformat(), "srv": True})
    d.setdefault("version", 0)
    d.setdefault("versions", [])
    if not owner:
        d.pop("versions", None)
    return d


def clean(d, user):
    """Contenu envoyé par l'éditeur : champs connus seulement, photos ramenées aux photos du compte."""
    if not isinstance(d, dict):
        raise ValueError("CV invalide.")
    out = {k: d.get(k) for k in CONTENT}
    out["passport_photo_url"] = f"srvphoto:{photo_id(out['passport_photo_url'], user)}" if photo_id(out["passport_photo_url"], user) else None
    if not isinstance(out.get("personal"), dict) or not isinstance(out.get("sections"), list):
        raise ValueError("CV invalide.")
    vers = []
    for v in (d.get("versions") or [])[:10]:
        if isinstance(v, dict):
            x = {k: v.get(k) for k in CONTENT + ["version", "saved_at"]}
            pid = photo_id(x.get("passport_photo_url"), user)
            x["passport_photo_url"] = f"srvphoto:{pid}" if pid else None
            vers.append(x)
    out["versions"] = vers
    try:
        out["version"] = max(0, int(d.get("version") or 0))
    except (TypeError, ValueError):
        out["version"] = 0
    if len(json.dumps(out)) > MAX_JSON:
        raise ValueError("CV trop volumineux.")
    return out


def gc_photos(cv):
    used = set()
    for x in [cv.data] + list(cv.data.get("versions") or []):
        u = x.get("passport_photo_url")
        if isinstance(u, str) and u.startswith("srvphoto:") and u[9:].isdigit():
            used.add(int(u[9:]))
    for p in CVPhoto.objects.filter(user=cv.user_id).exclude(pk__in=used):
        if (cv.updated_at and p.created_at < cv.updated_at):
            p.delete()


def for_application(student):
    """CV joint à une candidature (lecture seule, sans les versions) ou None s'il n'a jamais été rempli."""
    cv = CV.objects.filter(user=student).first()
    return view(cv) if cv and cv.updated_at else None
