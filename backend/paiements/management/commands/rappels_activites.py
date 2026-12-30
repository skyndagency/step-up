"""Rappels des activités (à lancer chaque heure : tâche planifiée du serveur ou service « rappels » de docker compose)."""
from django.core.management.base import BaseCommand

from paiements.services import remind_all


class Command(BaseCommand):
    help = "Rappels des activités, annonces des élections, clôture des formations terminées (24/48/72 h aux personnes visées, veille et 3 h avant aux inscrits)."

    def handle(self, *args, **opts):
        from cohorte.flow import auto_close_applications
        from cv.services import close_finished_trainings
        from elections.services import tick
        from notifications.mails import resumes
        from points.services import tick as points_tick
        from rendezvous.services import tick as rdv_tick
        n = remind_all() + tick() + close_finished_trainings() + points_tick() + rdv_tick()
        auto_close_applications()  # date de clôture des candidatures atteinte : la cohorte passe en sélection  # formations terminées : ajout au CV proposé aux participants badgés
        self.stdout.write(f"{n} notification(s) de rappel envoyée(s), {resumes()} résumé(s) par e-mail.")
