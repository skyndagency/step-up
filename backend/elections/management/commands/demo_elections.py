"""Données d'essai LOCALES (DEBUG seulement) : activités diffusées (affiche, photos, gratuite / payante)
et trois élections à des phases différentes (vote en cours, candidatures, résultats).
Usage : python manage.py demo_elections   ·   --effacer : retire ces données d'essai."""
import math
import struct
import zlib
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.core.files.base import ContentFile
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from accounts.models import Role, Statut, User
from elections import services as S
from elections.models import Access, Candidate, Election, Post, Voter
from paiements.models import Activity, ActivityPhoto

TAG = "[essai]"
PW = "Demo-Essai-2026"
VIDEOS = ["arj7oStGLkU", "H14bBuluwB8", "iG9CE55wbtY"]  # conférences TED publiques, à remplacer par les vrais discours


def png(w, h, c1, c2, seed=0, circle=False):
    """Image PNG générée (dégradé et formes), sans bibliothèque d'images."""
    rows = []
    cx, cy = w * (0.3 + 0.4 * ((seed * 37) % 10) / 10), h * (0.35 + 0.3 * ((seed * 53) % 10) / 10)
    for y in range(h):
        row = bytearray([0])
        for x in range(w):
            t = (x / w * 0.55 + y / h * 0.45)
            r, g, b = (int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
            d = math.hypot(x - cx, y - cy)
            if d < min(w, h) * 0.28:
                k = 0.35 * (1 - d / (min(w, h) * 0.28))
                r, g, b = int(r + (247 - r) * k), int(g + (201 - g) * k), int(b + (24 - b) * k)
            if (x + y + seed * 7) % 97 < 2:
                r, g, b = min(255, r + 25), min(255, g + 25), min(255, b + 40)
            if circle and math.hypot(x - w / 2, y - h / 2) > w / 2:
                r, g, b = 255, 255, 255
            row += bytes((r, g, b))
        rows.append(bytes(row))
    raw = zlib.compress(b"".join(rows), 6)

    def chunk(k, d):
        return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d) & 0xFFFFFFFF)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", raw) + chunk(b"IEND", b"")


PALETTES = [((83, 58, 253), (24, 38, 89)), ((127, 113, 230), (11, 22, 64)), ((115, 137, 255), (83, 58, 253)), ((24, 38, 89), (83, 58, 253)), ((185, 185, 249), (83, 58, 253))]


class Command(BaseCommand):
    help = "Données d'essai locales : activités diffusées et élections (jamais en production)."

    def add_arguments(self, p):
        p.add_argument("--effacer", action="store_true")

    def handle(self, *args, **o):
        if not settings.DEBUG:
            raise CommandError("Réservé au développement local (DEBUG).")
        Election.objects.filter(title__endswith=TAG).delete()
        for a in Activity.objects.filter(title__endswith=TAG):
            a.payments.all().delete() if not a.tickets.exists() else None
        from paiements.models import Payment, Ticket
        Ticket.objects.filter(activity__title__endswith=TAG).delete()
        Payment.objects.filter(activity__title__endswith=TAG).delete()
        Activity.objects.filter(title__endswith=TAG).delete()
        User.objects.filter(email__endswith="@essai.example").delete()
        if o["effacer"]:
            return self.stdout.write("Données d'essai retirées.")
        now = timezone.now()
        coord = User.objects.filter(role=Role.COORDINATION, team_of__isnull=True).first()
        uni = "Université de Kinshasa"
        names = [("Merveille", "Tshala"), ("Joël", "Mukendi"), ("Ruth", "Nsimba"), ("Christian", "Lukusa"), ("Sarah", "Kapinga"),
                 ("David", "Mbala"), ("Esther", "Ngalula"), ("Prince", "Kabeya"), ("Nadia", "Mwamba"), ("Samuel", "Ilunga")]
        studs = []
        for i, (f, l) in enumerate(names):
            u = User.objects.create_user(email=f"{f.lower()}.{l.lower()}@essai.example", password=PW, role=Role.ETUDIANT, statut=Statut.ACTIF,
                                         first_name=f, last_name=l, universite=uni, promotion=["l2", "l3", "m1"][i % 3])
            studs.append(u)
        demo = list(User.objects.filter(email__in=["grace.mbuyi@example.com", "patrick.kabongo@example.com"]))

        # ── Activités ──
        acts = [
            dict(title="Journée carrière & stages", description="Rencontres avec 12 entreprises partenaires, ateliers CV et simulations d'entretien.", price=Decimal("0"),
                 capacity=40, place="Centre Wallonie-Bruxelles, Kinshasa", starts_at=now + timedelta(days=6, hours=3),
                 diffusion={"actualites": True, "publique": True, "universites": [], "auditoires": []}, reminder_hours=48, photos=6),
            dict(title="Masterclass « Réussir son premier emploi »", description="Deux heures avec des DRH : attentes des recruteurs, période d'essai, négociation.", price=Decimal("5000"),
                 capacity=25, place="Auditoire 2, UNIKIN", starts_at=now + timedelta(days=3, hours=1),
                 diffusion={"actualites": False, "publique": False, "universites": [uni], "auditoires": []}, reminder_hours=24, photos=3),
            dict(title="Gala de fin d'année STEP-Up", description="Remise des prix de la Cohorte, concert et dîner.", price=Decimal("15"), currency="USD",
                 capacity=None, place="Hôtel du Fleuve", starts_at=now + timedelta(days=20),
                 diffusion={"actualites": True, "publique": False, "universites": [], "auditoires": []}, reminder_hours=72, photos=0),
        ]
        for i, d in enumerate(acts):
            nph = d.pop("photos")
            a = Activity.objects.create(title=f"{d.pop('title')} {TAG}", created_by=coord, **d)
            a.poster.save("affiche", ContentFile(png(360, 480, *PALETTES[i], seed=i)), save=False)
            a.poster_type = "image/png"
            a.last_reminder_at = now
            a.save()
            for k in range(nph):
                ph = ActivityPhoto(activity=a, content_type="image/png", caption=["Accueil des participants", "Atelier CV", "Les entreprises", "Échanges", "Simulation d'entretien", "Photo de groupe"][k % 6])
                ph.file.save("photo", ContentFile(png(320, 220, *PALETTES[(k + i) % 5], seed=k + 3)), save=True)
        from paiements.services import reserve
        free = Activity.objects.get(title__startswith="Journée carrière")
        for u in studs[:31 if len(studs) > 31 else len(studs)]:
            reserve(free, u)

        # ── Élections ──
        def election(title, phase, scope="tous", scope_value="", price=0, posts=(("Président(e)", 1), ("Délégués", 2))):
            if phase == "vote":
                d = dict(cand_start=now - timedelta(days=6), cand_end=now - timedelta(days=3), vote_start=now - timedelta(hours=2), vote_end=now + timedelta(days=2))
            elif phase == "candidatures":
                d = dict(cand_start=now - timedelta(days=1), cand_end=now + timedelta(days=4), vote_start=now + timedelta(days=6), vote_end=now + timedelta(days=7))
            else:
                d = dict(cand_start=now - timedelta(days=20), cand_end=now - timedelta(days=14), vote_start=now - timedelta(days=10), vote_end=now - timedelta(days=9))
            e = Election.objects.create(title=f"{title} {TAG}", description="Élection d'essai pour découvrir le module.", scope=scope, scope_value=scope_value,
                                        enrol_price=Decimal(price), created_by=coord, youtube_channel="https://www.youtube.com/@TED",
                                        announced=["candidatures", "campagne", "vote", "resultats"][: ["candidatures", "campagne", "vote", "resultats"].index(phase if phase != "resultats" else "resultats") + 1], **d)
            from elections.views import sync_activity
            sync_activity(e)
            return e, [Post.objects.create(election=e, title=t, seats=s, order=i) for i, (t, s) in enumerate(posts)]

        def add_cand(e, post, u, k, slogan, status="approved"):
            c = Candidate(post=post, user=u, slogan=slogan, status=status, youtube_id=VIDEOS[k % len(VIDEOS)],
                          programme="1. Des stages pour chaque promotion, négociés avec les entreprises partenaires.\n"
                                    "2. Une e-Valve tenue à jour chaque semaine, avec les horaires et les résultats.\n"
                                    "3. Un fonds de solidarité pour les frais académiques des étudiants en difficulté.\n"
                                    "4. Des rencontres mensuelles entre délégués et Coordination, avec compte rendu publié.")
            c.photo.save("photo", ContentFile(png(220, 220, *PALETTES[k % 5], seed=k + 11, circle=True)), save=False)
            c.photo_type = "image/png"
            c.save()
            return c

        def enrol_all(e, users):
            out = {}
            for u in users:
                Access.objects.get_or_create(election=e, user=u)
                v = Voter(election=e, user=u, via="gratuit")
                out[u.pk] = S.set_token(v)
                v.save()
            return out

        everyone = studs + demo
        # 1. Vote en cours
        e1, (pres, dele) = election("Bureau des étudiants STEP-Up 2027", "vote")
        toks = enrol_all(e1, everyone)
        cp = [add_cand(e1, pres, studs[i], i, s) for i, s in enumerate(["Ensemble, plus loin", "La voix de chaque promotion", "Des stages pour tous"])]
        cd = [add_cand(e1, dele, studs[3 + i], 3 + i, s) for i, s in enumerate(["Écouter, agir, rendre compte", "Une valve vivante", "Solidarité d'abord", "Le campus connecté"])]
        for j, u in enumerate(studs[:7]):
            S.cast(e1, u, toks[u.pk], {str(pres.id): [cp[j % 3].id], str(dele.id): [cd[j % 4].id, cd[(j + 1) % 4].id] if j % 3 else []})
        for u in demo:  # jeton visible pour la démonstration
            Voter.objects.filter(election=e1, user=u).update(token_reveal=toks[u.pk])
        # 2. Candidatures ouvertes (université, enrôlement payant)
        e2, (p2, _d2) = election("Délégués de promotion · UNIKIN", "candidatures", scope="universite", scope_value=uni, price=1000,
                                 posts=(("Délégué(e) principal(e)", 1), ("Délégués adjoints", 3)))
        S.make_codes(e2, 20)
        p2.conditions = "Être inscrit à l'UNIKIN cette année.\nÊtre en L2 ou plus.\nNe pas être déjà chef de promotion."
        p2.save()
        add_cand(e2, p2, studs[8], 8, "Proches de vous", status="pending")
        for u in demo:
            Access.objects.get_or_create(election=e2, user=u)
        # 3. Résultats publiés
        e3, (p3, d3) = election("Comité des fêtes 2026", "resultats", posts=(("Président(e) du comité", 1), ("Membres", 3)))
        t3 = enrol_all(e3, everyone)
        c3 = [add_cand(e3, p3, studs[i], i, s) for i, s in enumerate(["La fête pour tous", "Des soirées inoubliables"])]
        m3 = [add_cand(e3, d3, studs[2 + i], 2 + i, s) for i, s in enumerate(["Culture", "Sport", "Musique", "Cinéma", "Solidarité"])]
        e3.vote_end = now + timedelta(hours=1)
        e3.vote_start = now - timedelta(hours=1)
        e3.save()
        for j, u in enumerate(everyone):
            S.cast(e3, u, t3[u.pk], {str(p3.id): [c3[0].id if j % 3 else c3[1].id], str(d3.id): [m3[j % 5].id, m3[(j + 2) % 5].id, m3[0].id] if j % 4 else [m3[(j + 1) % 5].id]})
        e3.vote_start, e3.vote_end = now - timedelta(days=10), now - timedelta(days=9)
        e3.save()
        self.stdout.write(f"Prêt : 3 activités, 3 élections. Codes d'accès : {e1.access_code} (vote), {e2.access_code} (candidatures), {e3.access_code} (résultats).")
