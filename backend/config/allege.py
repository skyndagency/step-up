"""Réponses « inchangées » pour l'application mobile : une liste ou une image déjà reçue n'est pas renvoyée.

L'application envoie X-Stepup-Memoire: 1 et, si elle garde déjà une réponse, son empreinte dans If-None-Match.
Même contenu : réponse 304, sans corps. Le site n'envoie pas cet en-tête : rien ne change pour lui.
"""
import hashlib
import os

from django.http import HttpResponse


class ReponseInchangeeMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        r = self.get_response(request)
        if request.method != "GET" or "HTTP_X_STEPUP_MEMOIRE" not in request.META:
            return r
        genre = r.get("Content-Type", "")
        if r.status_code != 200:
            return r
        if r.streaming:
            # Image : son fichier suffit, sans le lire. Un remplacement change toujours le nom, la date ou le poids.
            chemin = getattr(getattr(r, "file_to_stream", None), "path", None)
            if not genre.startswith("image/") or not chemin:
                return r
            try:
                s = os.stat(chemin)
            except OSError:
                return r
            contenu = f"{chemin}|{s.st_mtime_ns}|{s.st_size}".encode()
        elif genre.startswith("application/json"):
            contenu = r.content
        else:
            return r
        etag = '"%s"' % hashlib.sha256(contenu).hexdigest()[:32]
        # nginx marque l'empreinte « W/ » quand il compresse la réponse.
        if request.META.get("HTTP_IF_NONE_MATCH", "").strip().removeprefix("W/") == etag:
            r.close()
            r = HttpResponse(status=304)
        r["ETag"] = etag
        r["Cache-Control"] = "private, no-store"
        return r
