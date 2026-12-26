"""Données d'essai LOCALES du module Points (DEBUG seulement) : un budget par côté (STEP-Up et une université), des missions,
des événements, des échanges, des éléments à valider en conseil et des points. Aucune notification n'est envoyée.
Usage : python manage.py demo_points   ·   --effacer : vide TOUT le module Points (y compris vos propres essais)."""
from collections import Counter
from datetime import timedelta
from unittest.mock import patch

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from accounts.models import Role, User
from points import budgets, echanges, services as S
from points import models as M


class Command(BaseCommand):
    help = "Données d'essai locales du module Points (jamais en production)."

    def add_arguments(self, p):
        p.add_argument("--effacer", action="store_true")

    @transaction.atomic
    def handle(self, *args, **o):
        if not settings.DEBUG:
            raise CommandError("Commande réservée au poste de développement (DEBUG).")
        if o["effacer"]:
            return self.effacer()
        if M.Budget.objects.exists():
            raise CommandError("Le module Points a déjà des données : lancez d'abord avec --effacer pour repartir de zéro.")
        sup = User.objects.filter(role=Role.SUPERADMIN, team_of=None).first()
        adm = User.objects.filter(role=Role.COORDINATION, team_of=None).first() or sup
        etus = list(S.membres().order_by("id"))
        if not sup or not etus:
            raise CommandError("Il faut un super administrateur et des étudiants validés.")
        with patch.object(S, "prevenir"), patch.object(S, "prevenir_tous"):
            self.creer(sup, adm, etus)

    def effacer(self):
        for m in (M.Mouvement, M.Journal):  # lignes figées : suppression directe, réservée à cet essai local
            m.objects.all()._raw_delete("default")
        for m in (M.Conversion, M.SeanceBeneficiaire, M.Seance, M.Candidature, M.Opportunite, M.Pointage, M.Evenement, M.MissionParticipant, M.Mission,
                  M.Information, M.Ajustement, M.RegleRecompense, M.Attente, M.BaremeRegle, M.BudgetLigne, M.Recharge, M.Budget, M.PointFocal, M.Profil, M.Parametre):
            m.objects.all().delete()
        self.stdout.write("Module Points vidé.")

    def creer(self, sup, adm, etus):
        j, n = timezone.localdate(), timezone.now()
        uni = Counter(u.universite for u in etus if u.universite).most_common(1)[0][0]
        etus = [u for u in etus if u.universite == uni]
        M.PointFocal.objects.create(compte=adm, universite=uni, designe_par=sup)
        accord = {"universite": uni, "soumis_le": n, "accord_stepup_par": sup, "accord_stepup_le": n, "accord_coord_par": adm, "accord_coord_le": n}
        propose = {"universite": uni, "soumis_le": n, "accord_coord_par": adm, "accord_coord_le": n}  # attend STEP-Up
        for nom, u, total in (("Activités de STEP-Up", "", 1000), (f"Points des étudiants · {uni}", uni, 1000)):
            b = M.Budget.objects.create(nom=nom, universite=u, debut=j, fin=j + timedelta(days=180), total_points=total, cree_par=sup, demande_par=adm if u else None)
            budgets.bareme_de_base(b, sup)
            budgets.ouvrir(b, sup)
            M.Journal.objects.create(par=sup, budget=b, action="BUDGET_OUVERT", detail="Données d’essai")

        ouverte = M.Mission.objects.create(titre="Accueil de la journée portes ouvertes", description="Orienter les visiteurs et distribuer les programmes, de 8 h à 13 h.", lieu="Gombe",
                                           date_debut=j + timedelta(days=7), date_fin=j + timedelta(days=7), places=5, points_base=10, statut="OUVERTE", publiee_le=n, cree_par=adm, **accord)
        for u in etus[1:4]:
            M.MissionParticipant.objects.create(mission=ouverte, membre=u)
        faite = M.Mission.objects.create(titre="Rangement de la bibliothèque", lieu="Lemba", date_debut=j - timedelta(days=5), date_fin=j - timedelta(days=4), points_base=10,
                                         statut="TERMINEE", publiee_le=n, terminee_le=n, cree_par=adm, **accord)
        for i, u in enumerate(etus[:-2]):
            note, pts = (("EXCELLENT", 13), ("CONFORME", 10), ("PARTIEL", 5))[i % 3]
            M.MissionParticipant.objects.create(mission=faite, membre=u, statut="RETENU", note=note, points=pts, note_le=n, decide_le=n)
            S.ecrire(u, "MISSION", pts, f"Mission « {faite.titre} » : {note.lower()}", universite=uni, mission=faite, par=adm)
        conf = M.Evenement.objects.create(titre="Conférence sur l’emploi des jeunes", categorie="DEBAT", lieu="Campus", date_evt=j, points=3, ouvert=True, cree_par=adm, **accord)
        M.Evenement.objects.create(titre="Concert de fin d’année", type="PAYANT", categorie="SPECTACLE", lieu="Siège", date_evt=j + timedelta(days=10), points=10, prix_argent=50000,
                                   reste_argent=20000, places=100, description="Avec 10 points, vous payez moins.", ouvert=True, cree_par=adm, **accord)
        opp = M.Opportunite.objects.create(titre="Stage en communication", type="STAGE", partenaire="Média partenaire", lieu="Kinshasa", date_limite=j + timedelta(days=20), places=2,
                                           seuil=8, mise=5, statut="OUVERTE", publiee_le=n, cree_par=adm, **accord)
        s = M.Seance.objects.create(titre="Campagne de Noël", mode_echange="PAQUET", paquet_points=2, paquet_montant=20000, paquets_max=1, budget=400000, lieu="Siège", ouverte=True,
                                    date_debut=j, date_fin=j + timedelta(days=30), cree_par=adm, **accord)
        M.Seance.objects.create(titre="La bibliothèque paye", mode_echange="TAUX", taux=800, budget=200000, beneficiaires="MISSION", mission=faite, lieu="Siège", ouverte=True, cree_par=adm, **accord)
        # En attente de l'accord de STEP-Up, puis en brouillon côté coordination.
        M.Mission.objects.create(titre="Sensibilisation au campus", lieu="Campus", date_debut=j + timedelta(days=14), points_base=8, places=10, cree_par=adm, **propose)
        M.Evenement.objects.create(titre="Réunion des délégués", categorie="REUNION", lieu="Campus", date_evt=j + timedelta(days=3), points=2, cree_par=adm, **propose)
        M.RegleRecompense.objects.create(titre="Premiers pas", condition="PRESENCES", seuil=3, points=5, cree_par=adm, universite=uni)
        for u in etus[::2]:
            S.pointer(conf.pk, u, adm, "CARTE")
        for i, (u, f) in enumerate(((etus[0], "VRAIE"), (etus[1], "PARTIELLE"), (etus[2], "FAUSSE")), 1):
            S.evaluer_information(u, f"INFO-{i:03d}", f, 1, adm, uni)
        for u in etus[:3]:
            M.Candidature.objects.create(opportunite=opp, membre=u, mise=opp.mise, cree_le=n)
        for u in etus[4:6]:
            echanges.creer_conversion(s, u, 2, mode="EN_LIGNE", numero_mm="+243 800 000 000", operateur="M-Pesa")
        M.Ajustement.objects.create(membre=etus[3], points=80, motif="Animation de l’atelier CV pendant deux jours", demande_par=adm, universite=uni)
        # Parrainages, dans les comptes d'essai existants : l'état (rouge ou vert) suit la validation par le CP.
        for u in etus[5:8]:
            M.Profil.objects.update_or_create(user=u, defaults={"parrain": etus[0], "parrain_le": n})
        self.stdout.write(f"{len(etus)} étudiants de « {uni} » ; coordination : {S.nom(adm)}.")
