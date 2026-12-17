"""Données d'essai LOCALES (DEBUG seulement) : actualités partagées, sondage, j'aime, commentaires et partages.
Usage : python manage.py demo_actualites   ·   --effacer : retire ces données d'essai."""
from datetime import timedelta

from django.conf import settings
from django.core.files.base import ContentFile
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from accounts.models import Role, User
from elections.management.commands.demo_elections import PALETTES, png
from news.models import News, NewsComment, NewsLike, PollOption, PollVote, Share

TAG = " [essai]"


class Command(BaseCommand):
    help = "Actualités d'essai locales (jamais en production)."

    def add_arguments(self, p):
        p.add_argument("--effacer", action="store_true")

    def handle(self, *args, **o):
        if not settings.DEBUG:
            raise CommandError("Réservé au développement local (DEBUG).")
        ids = list(News.objects.filter(title__endswith=TAG).values_list("id", flat=True))
        Share.objects.filter(kind="actualite", target__in=[str(i) for i in ids]).delete()
        News.objects.filter(id__in=ids).delete()
        if o["effacer"]:
            return self.stdout.write("Actualités d'essai retirées.")
        coord = User.objects.filter(role=Role.COORDINATION, team_of__isnull=True).first()
        studs = list(User.objects.filter(role=Role.ETUDIANT).order_by("id")[:12])
        now = timezone.now()
        a = News.objects.create(title="Les candidatures à la Cohorte 1 sont ouvertes" + TAG, category="officielle", status="publie", is_featured=True, author=coord,
                                excerpt="Étudiants et jeunes diplômés : déposez votre dossier en ligne jusqu’au 15 janvier.", published_at=now - timedelta(hours=5),
                                body="La Coordination STEP-Up ouvre les candidatures à la Cohorte 1.\nLe dossier se dépose entièrement en ligne : formulaire, CV et pièces jointes.\nLes candidats retenus seront convoqués à un entretien en février.")
        a.cover.save("couverture", ContentFile(png(480, 270, *PALETTES[0], seed=2)), save=False)
        a.cover_type = "image/png"
        a.save()
        p = News.objects.create(title="Quel atelier voulez-vous en janvier ?" + TAG, category="sondage", status="publie", author=coord,
                                excerpt="Votez : l’atelier le plus demandé sera programmé en premier.", body="Un seul choix par personne. Résultats visibles après votre réponse.",
                                poll_closes_at=now + timedelta(days=4), published_at=now - timedelta(hours=2))
        opts = [PollOption.objects.create(news=p, label=l, order=i) for i, l in enumerate(["Rédiger un CV qui se démarque", "Réussir un entretien d’embauche", "Excel pour l’entreprise"])]
        e = News.objects.create(title="Journée carrière au Centre Wallonie-Bruxelles" + TAG, category="evenements", status="publie", author=coord,
                                excerpt="Douze entreprises partenaires rencontrent les étudiants le 23 décembre.", event_date=(now + timedelta(days=6)).date(), event_lieu="Centre Wallonie-Bruxelles, Gombe",
                                body="Rencontres avec les recruteurs, ateliers CV et simulations d’entretien toute la journée.\nEntrée libre sur réservation dans « Activités et paiements ».", published_at=now - timedelta(days=1))
        e.cover.save("couverture", ContentFile(png(480, 270, *PALETTES[2], seed=5)), save=False)
        e.cover_type = "image/png"
        e.save()
        for i, u in enumerate(studs):
            if i % 3 != 2:
                NewsLike.objects.create(news=a, user=u)
            if i % 2 == 0:
                NewsLike.objects.create(news=e, user=u)
            if i < 9:
                PollVote.objects.create(news=p, option=opts[[0, 1, 1, 2, 1, 0, 1, 2, 1][i]], user=u)
        for u, t in zip(studs[:3], ["Est-ce ouvert aux étudiants de L2 ?", "Merci ! Le formulaire est très clair.", "Faut-il une lettre de recommandation ?"]):
            NewsComment.objects.create(news=a, author=u, body=t)
        NewsComment.objects.create(news=a, author=coord, body="Oui, dès la L2. La lettre de recommandation est facultative.")
        for net, k in (("whatsapp", 9), ("facebook", 4), ("x", 1), ("instagram", 1)):
            for _ in range(k):
                Share.objects.create(kind="actualite", target=str(a.id), network=net, user=studs[0] if studs else None)
        self.stdout.write("Prêt : 3 actualités d'essai (article, sondage, événement).")
