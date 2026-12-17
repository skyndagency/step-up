"""À lancer une fois au déploiement du nouveau format de matricule (ETU-AA-NNNNNNN-L).
· convertit chaque ancien matricule (ETU-AA-NNNNN) et prévient l'étudiant (notification et message) ;
· génère la carte de membre des étudiants qui ont déjà déposé leur candidature à la Cohorte.
Sans effet la deuxième fois. Option --essai : affiche ce qui serait fait, sans rien modifier."""
from django.core.management.base import BaseCommand
from django.db import transaction

from accounts.models import Role, User, matricule_valid, new_matricule


class Command(BaseCommand):
    help = "Convertit les anciens matricules au format ETU-AA-NNNNNNN-L et génère les cartes de membre manquantes."

    def add_arguments(self, p):
        p.add_argument("--essai", action="store_true")

    @transaction.atomic
    def handle(self, *args, **o):
        from cohorte.models import Dossier, MemberCard
        from messaging.services import system_message
        from notifications.views import notify_users
        n = 0
        for u in User.objects.filter(role=Role.ETUDIANT).exclude(matricule__isnull=True).exclude(matricule=""):
            if matricule_valid(u.matricule):
                continue
            old, new = u.matricule, new_matricule()
            self.stdout.write(f"{u.email} : {old} -> {new}")
            n += 1
            if o["essai"]:
                continue
            u.matricule = new
            u.save(update_fields=["matricule"])
            notify_users([u], "compte", "Votre nouveau matricule STEP-Up", f"Votre matricule devient {new} (ancien : {old}). Il est unique et valable à vie.", "#/tableau")
            system_message([u], "Votre nouveau matricule STEP-Up",
                           f"Bonjour {u.first_name},\n\nPour accueillir des centaines de milliers d’étudiants, le format du matricule STEP-Up évolue.\n"
                           f"Votre nouveau matricule : {new}\nAncien matricule : {old}\n\nIl est unique et valable à vie sur toute la plateforme "
                           "(CV, Cohorte, carte de membre, entrées aux activités).\n\nL’équipe STEP-Up", "#/tableau")
        c = 0
        for d in Dossier.objects.exclude(status="brouillon").select_related("user"):
            if not MemberCard.objects.filter(user=d.user).exists():
                c += 1
                if not o["essai"]:
                    MemberCard.objects.create(user=d.user)
        if o["essai"]:
            transaction.set_rollback(True)
        self.stdout.write(self.style.SUCCESS(f"{n} matricule(s) converti(s), {c} carte(s) de membre générée(s){' (essai, rien modifié)' if o['essai'] else ''}."))
