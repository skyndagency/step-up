"""Données d'essai LOCALES (DEBUG seulement) : stages académiques partagés.
Département des stages, 3 entreprises, demandes, codes, stages, cotations, lot et fils de discussion.
Prérequis : python manage.py demo_elections (étudiants d'essai de l'Université de Kinshasa).
Usage : python manage.py demo_stages   ·   --effacer : retire ces données d'essai."""
from datetime import timedelta

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from accounts.models import Role, Statut, User
from elections.management.commands.demo_elections import PW
from stages import flow as F
from stages.models import StageCode, StageRequest, Thread

DOM = "@stage.essai.example"
UNI = "Université de Kinshasa"


class Command(BaseCommand):
    help = "Stages académiques d'essai locaux (jamais en production)."

    def add_arguments(self, p):
        p.add_argument("--effacer", action="store_true")

    def handle(self, *args, **o):
        if not settings.DEBUG:
            raise CommandError("Réservé au développement local (DEBUG).")
        studs = list(User.objects.filter(email__endswith="@essai.example", role=Role.ETUDIANT).order_by("id"))
        StageCode.objects.filter(student__in=studs).delete()
        StageRequest.objects.filter(student__in=studs).delete()
        User.objects.filter(email__endswith=DOM).delete()
        if o["effacer"]:
            return self.stdout.write("Stages d'essai retirés.")
        if len(studs) < 4:
            raise CommandError("Lancez d'abord : python manage.py demo_elections")
        mk = lambda email, role, org, fn, ln, **kw: User.objects.create_user(email=email + DOM, password=PW, role=role, statut=Statut.ACTIF, first_name=fn, last_name=ln,  # noqa: E731
                                                                            organisation=org, ville="Kinshasa", pays="CD", **kw)
        dept = mk("departement", Role.UNIVERSITE, UNI, "Béatrice", "Kalala", universite=UNI)
        e1 = mk("horizon", Role.ENTREPRISE, "Horizon Finance (essai)", "Patrick", "Ilunga", adresse="12, avenue de la Justice, Gombe")
        e2 = mk("kivu", Role.ENTREPRISE, "Kivu Logistique (essai)", "Aline", "Bahati", adresse="45, boulevard du 30 Juin, Gombe")
        e3 = mk("agro", Role.ENTREPRISE, "Congo Agro Services (essai)", "Joseph", "Mbuyi")
        from stages.models import Availability
        Availability.objects.create(entreprise=e1, open=True, capacity=4, fields=["Économie", "Gestion financière"])
        Availability.objects.create(entreprise=e2, open=True, capacity=2, fields=["Logistique"])
        Availability.objects.create(entreprise=e3, open=True)
        for s, f in zip(studs, ["Économie", "Gestion financière", "Logistique", "Économie", "Gestion financière"]):
            s.filiere = s.filiere or f
            s.save(update_fields=["filiere"])
        today = timezone.localdate()
        d = lambda n: (today + timedelta(days=n)).isoformat()  # noqa: E731
        ids = lambda *es: [e.pk for e in es]  # noqa: E731
        lettre = {"debut": d(-30), "fin": d(30), "duree": "deux mois", "promotion": "L3", "encadreur": "Prof. Kabasele", "faculte": "Sciences économiques", "sigle": "UNIKIN"}
        # 1. stage en cours chez Horizon, cotation en brouillon
        c = F.generate(dept, studs[0], {**lettre, "companies": ids(e1, e2)})
        it1 = F.company_validate(e1, c, {"debut": d(-30), "fin": d(30), "maitre": "Patrick Ilunga", "intitule": "Assistant(e) contrôle de gestion"})
        F.save_cotation(e1, it1, {"scores": {"savoir_etre": 7, "competences": 6.5, "initiative": 3}, "appreciations": {"points_forts": "Rigueur, ponctualité", "commentaire": "Très bon stage."}, "recommandation": "recommande"})
        # 2. stage chez Horizon, cotation transmise dans un lot (à valider par l'établissement)
        c2 = F.generate(dept, studs[1], {**lettre, "companies": ids(e1, e3)})
        it2 = F.company_validate(e1, c2, {"debut": d(-50), "fin": d(-2), "maitre": "Patrick Ilunga", "intitule": "Analyste financier stagiaire"})
        F.save_cotation(e1, it2, {"scores": {"savoir_etre": 8, "competences": 7, "initiative": 3.5}, "appreciations": {"points_forts": "Autonomie, sens de l'analyse", "axes": "Prise de parole", "commentaire": "Excellente stagiaire."}, "recommandation": "embauche"})
        it2.refresh_from_db()
        F.send_batch(e1, [it2])
        # 3. code actif : en attente de réponse de Kivu Logistique et d'Horizon
        F.generate(dept, studs[2], {**lettre, "debut": d(15), "fin": d(75), "companies": ids(e2, e1)})
        # 4. demande d'autorisation en attente du Département
        StageRequest.objects.create(student=studs[3], university=UNI, company1=e2, company2=e3, debut=today + timedelta(days=20), fin=today + timedelta(days=80),
                                    motivation="Je souhaite découvrir la chaîne logistique d'import-export.")
        t = Thread.objects.get(type="groupe", entreprise=e1)
        F.send_thread(dept, t, "Bonjour, merci d'accueillir nos étudiants. Pouvez-vous nous transmettre les cotations avant la fin du mois ?")
        F.send_thread(e1, t, "Bonjour, c'est noté : un premier lot vient de partir, le second suivra.")
        self.stdout.write(self.style.SUCCESS(f"Stages d'essai créés · comptes {dept.email}, {e1.email}, {e2.email}, {e3.email} · étudiants : {', '.join(s.email for s in studs[:4])}"))
