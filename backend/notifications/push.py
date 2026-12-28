"""Envoi push via Firebase Cloud Messaging, API HTTP v1, authentifiée par le compte de service du projet.

Sans configuration (FIREBASE_PROJECT_ID / FIREBASE_CREDENTIALS), rien n'est envoyé : les notifications
restent visibles dans la cloche de l'application."""
import logging
import os
import threading

import requests
from django.conf import settings

log = logging.getLogger(__name__)
SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
_creds, _lock = None, threading.Lock()


def configured():
    """Push actif seulement si le projet et le fichier de clé du compte de service sont présents."""
    return bool(settings.FIREBASE_PROJECT_ID and settings.FIREBASE_CREDENTIALS and os.path.isfile(settings.FIREBASE_CREDENTIALS))


def _token():
    """Jeton OAuth du compte de service (mis en cache et renouvelé automatiquement)."""
    global _creds
    from google.auth.transport.requests import Request
    from google.oauth2 import service_account
    with _lock:
        if _creds is None:
            _creds = service_account.Credentials.from_service_account_file(settings.FIREBASE_CREDENTIALS, scopes=[SCOPE])
        if not _creds.valid:
            _creds.refresh(Request())
        return _creds.token


def send(token, title, body, link="", kind="systeme"):
    """Envoie une notification à un appareil. Retourne "ok", "gone" (jeton à désactiver) ou "error"."""
    url = f"https://fcm.googleapis.com/v1/projects/{settings.FIREBASE_PROJECT_ID}/messages:send"
    # Message « data » : le service worker (/sw.js) l'affiche lui-même, application ouverte ou fermée.
    data = {"title": title, "body": body, "link": link or "#/", "kind": kind}
    message = {"token": token, "data": data,
               "webpush": {"headers": {"Urgency": "high", "TTL": "86400"}, "fcm_options": {"link": "/app.html" + (link or "#/")}},
               # Application Android : le système affiche lui-même la notification quand l'application est fermée. Ignoré par les navigateurs.
               "android": {"priority": "high", "ttl": "86400s", "notification": {"title": title, "body": body, "channel_id": "nouvelles"}}}
    try:
        r = requests.post(url, json={"message": message}, headers={"Authorization": "Bearer " + _token()}, timeout=8)
    except Exception as exc:  # réseau, identifiants illisibles…
        log.warning("FCM : envoi impossible (%s)", exc)
        return "error"
    if r.ok:
        return "ok"
    status = (r.json().get("error", {}).get("details") or [{}])[0].get("errorCode", "") if r.headers.get("content-type", "").startswith("application/json") else ""
    if r.status_code in (400, 404) and status in ("UNREGISTERED", "INVALID_ARGUMENT"):
        return "gone"
    log.warning("FCM : refus %s %s", r.status_code, r.text[:300])
    return "error"


def push_to_user(user, notification):
    """Envoie la notification sur tous les appareils actifs du compte ; désactive les jetons expirés."""
    if not configured():
        return 0
    sent = 0
    for d in user.devices.filter(active=True):
        res = send(d.token, notification.title, notification.body, notification.link, notification.kind)
        if res == "ok":
            sent += 1
        elif res == "gone":
            d.active = False
            d.save(update_fields=["active"])
    return sent
