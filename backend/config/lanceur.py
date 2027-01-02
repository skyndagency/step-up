"""Lanceur de tests. Chaque test vit dans une transaction ; fermer une réponse (image, PDF) envoie « requête finie », et Django
fermerait alors la connexion du test. SQLite en mémoire l'ignore, PostgreSQL non : on ne ferme donc rien pendant une transaction."""
from django.db.backends.base.base import BaseDatabaseWrapper
from django.test.runner import DiscoverRunner


class Lanceur(DiscoverRunner):
    def run_tests(self, *args, **kwargs):
        fermer = BaseDatabaseWrapper.close_if_unusable_or_obsolete
        BaseDatabaseWrapper.close_if_unusable_or_obsolete = lambda cx: None if cx.in_atomic_block else fermer(cx)
        try:
            return super().run_tests(*args, **kwargs)
        finally:
            BaseDatabaseWrapper.close_if_unusable_or_obsolete = fermer
