"""Adresse IP réelle du visiteur derrière le proxy nginx de production.

Actif seulement si DJANGO_BEHIND_PROXY=true : gunicorn n'est alors joignable que par le nginx
du conteneur web, qui remplace X-Forwarded-For par l'adresse du client (une seule valeur, non
falsifiable). Les journaux de connexion et les limites de débit voient ainsi la vraie adresse.
"""
import os

ENABLED = os.environ.get("DJANGO_BEHIND_PROXY", "false").lower() == "true"


class RealIPMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if ENABLED:
            xff = request.META.get("HTTP_X_FORWARDED_FOR", "")
            ip = xff.split(",")[-1].strip()
            if ip:
                request.META["REMOTE_ADDR"] = ip
        return self.get_response(request)
