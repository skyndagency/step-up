"""PostgreSQL refuse un texte trop long ou un caractère illisible, là où SQLite l'enregistrait : réponse 400 claire, jamais une panne."""
import logging

from django.db import DataError
from django.http import JsonResponse

journal = logging.getLogger("django.request")


class SaisieRefuseeMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        return self.get_response(request)

    def process_exception(self, request, exception):
        if isinstance(exception, DataError):
            journal.warning("Saisie refusée par la base : %s %s (%s)", request.method, request.path, str(exception).splitlines()[0][:200])
            return JsonResponse({"detail": "Une information saisie est trop longue ou illisible. Raccourcissez-la, puis réessayez."}, status=400)
        return None
