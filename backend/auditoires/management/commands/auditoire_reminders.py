from django.core.management.base import BaseCommand

from auditoires.services import run_reminders


class Command(BaseCommand):
    help = "Rappels des demandes d'auditoire sans réponse (7 jours → chef, 14 jours → Coordination). À planifier chaque jour."

    def handle(self, *args, **opts):
        run_reminders()
        self.stdout.write("Rappels traités.")
