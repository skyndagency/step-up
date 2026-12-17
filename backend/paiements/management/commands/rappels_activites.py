"""Rappels des activités (à lancer chaque heure : tâche planifiée du serveur ou service « rappels » de docker compose)."""
from django.core.management.base import BaseCommand

from paiements.services import remind_all


class Command(BaseCommand):
    help = "Rappels des activités et annonces des élections (24/48/72 h aux personnes visées, veille et 3 h avant aux inscrits)."

    def handle(self, *args, **opts):
        from elections.services import tick
        n = remind_all() + tick()
        self.stdout.write(f"{n} notification(s) de rappel envoyée(s).")
