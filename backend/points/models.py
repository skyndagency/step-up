"""Points des étudiants : budgets et barème, grand livre, missions, événements, opportunités, échanges.
Un point n'a pas de valeur en argent : le montant se décide à chaque campagne d'échange ou à chaque événement payant.
Tout ce qui donne ou utilise des points est validé en conseil : STEP-Up et la coordination de l'université (point focal).
Les points viennent d'un budget (de l'université ou de STEP-Up) ; budget épuisé : ils attendent, puis arrivent tout seuls.
Le grand livre (Mouvement) et le journal ne se modifient jamais : une erreur se corrige par une nouvelle ligne.
Documentation : docs/points.md"""
from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.db.models import F, Q

DEVISE = "FC"
NIVEAUX = [("Membre", 0), ("Actif", 50), ("Engagé", 200), ("Élite", 500)]  # selon les points gagnés à vie

# Actions du barème. fixe : les points viennent de la règle ; sinon de la mission, de l'événement…
ACTIONS = {
    "RECOMMANDATION": {"libelle": "Invitation : le camarade invité est actif", "mode": "AUTO", "moment": "un mois après la validation par son CP, s’il est actif", "fixe": True},
    "ADHESION": {"libelle": "Bienvenue au nouveau membre recommandé", "mode": "AUTO", "moment": "à la validation par son CP", "fixe": True},
    "INFORMATION": {"libelle": "Information jugée vraie", "mode": "MANUEL", "moment": "quand l’administrateur la note", "fixe": True,
                    "formule": "base × fiabilité × importance (1, 2, 4 ou 8)"},
    "MISSION": {"libelle": "Mission accomplie", "mode": "MANUEL", "moment": "à la notation de la mission", "formule": "points de la mission × note"},
    "PRESENCE": {"libelle": "Présence à un événement", "mode": "AUTO", "moment": "à l’entrée (scan de la carte ou matricule)", "formule": "points de l’événement"},
    "SONDAGE": {"libelle": "Réponse à un sondage", "mode": "AUTO", "moment": "dès que l’étudiant a répondu", "formule": "points du sondage"},
    "PALIER": {"libelle": "Paliers (règles de récompense)", "mode": "AUTO", "moment": "quand le palier est atteint", "formule": "points de chaque palier"},
    "AJUSTEMENT": {"libelle": "Ajustement de l’administrateur", "mode": "MANUEL", "moment": "quand l’administrateur l’enregistre", "formule": "libre, motif obligatoire"},
}
ACTION_DU_TYPE = {"RECOMPENSE": "PALIER"}  # type de ligne du grand livre → action du barème
DEPENSES = ["OPPORTUNITE", "CONVERSION", "EVENEMENT", "ACHAT"]  # points utilisés : le total gagné à vie ne baisse pas
NOTES = {"ABSENT": 0, "PARTIEL": 0.5, "CONFORME": 1, "EXCELLENT": 1.25}
VENU = ["PARTIEL", "CONFORME", "EXCELLENT"]
FIABILITES = {"FAUSSE": 0, "NON_VERIFIABLE": 0, "PARTIELLE": 0.5, "VRAIE": 1}
IMPORTANCES = (1, 2, 4, 8)
CATEGORIES = ("REUNION", "PRESENCE", "DEBAT", "SORTIE", "CAMPAGNE", "CEREMONIE", "FORMATION", "SPECTACLE", "AUTRE")
TYPES_OPPORTUNITE = ("EMPLOI", "RECRUTEMENT", "STAGE", "AUTRE")

USER = settings.AUTH_USER_MODEL


def choix(*valeurs):
    return [(v, v) for v in valeurs]


def auteur():
    """Compte de la Coordination à l'origine d'une action (gardée même si ce compte est supprimé)."""
    return models.ForeignKey(USER, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")


class LigneFigee(Exception):
    """Une ligne du grand livre ou du journal ne se modifie pas."""

    def __init__(self):
        super().__init__("Cette ligne ne se modifie pas : enregistrez une correction")


class FigeQuerySet(models.QuerySet):
    def update(self, **kw):
        raise LigneFigee()

    def bulk_update(self, *a, **kw):
        raise LigneFigee()


class Fige(models.Model):
    """Lignes écrites une seule fois. La base refuse aussi la modification (déclencheur, voir la migration)."""
    objects = FigeQuerySet.as_manager()

    class Meta:
        abstract = True

    def save(self, *args, **kwargs):
        if not self._state.adding:
            raise LigneFigee()
        super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise LigneFigee()


class PointFocal(models.Model):
    """Coordination d'une université, partenaire de STEP-Up : elle cosigne et suit tout ce qui concerne les points de son université."""
    compte = models.OneToOneField(USER, on_delete=models.CASCADE, related_name="points_focal")
    universite = models.CharField(max_length=160)
    designe_par = auteur()
    designe_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]


class Conseil(models.Model):
    """Validation en conseil : rien ne s'ouvre aux étudiants sans la signature de STEP-Up et celle de la coordination."""
    universite = models.CharField("université (vide : tout STEP-Up)", max_length=160, blank=True)
    soumis_le = models.DateTimeField(null=True, blank=True)
    accord_stepup_par = auteur()
    accord_stepup_le = models.DateTimeField(null=True, blank=True)
    accord_coord_par = auteur()
    accord_coord_le = models.DateTimeField(null=True, blank=True)
    refus_motif = models.CharField(max_length=300, blank=True)

    class Meta:
        abstract = True

    @property
    def approuve(self):
        return bool(self.accord_stepup_le and self.accord_coord_le)

    @property
    def etat_conseil(self):
        return "APPROUVE" if self.approuve else "PROPOSE" if self.soumis_le else "REFUSE" if self.refus_motif else "BROUILLON"


class Profil(models.Model):
    """Ce que STEP-Up ne garde pas ailleurs : le lien d'invitation, le parrain et le compte Mobile Money qui reçoit les échanges."""
    user = models.OneToOneField(USER, on_delete=models.CASCADE, related_name="points_profil")
    parrain = models.ForeignKey(USER, null=True, blank=True, on_delete=models.SET_NULL, related_name="points_filleuls")
    parrain_le = models.DateTimeField(null=True, blank=True)
    code = models.CharField("code d'invitation", max_length=12, unique=True, null=True, blank=True)
    mm_numero = models.CharField("numéro Mobile Money", max_length=30, blank=True)
    mm_operateur = models.CharField("opérateur", max_length=30, blank=True)
    verrou = models.PositiveBigIntegerField(default=0)  # incrémenté avant chaque opération : deux dépenses ne se croisent pas

    class Meta:
        ordering = ["pk"]
        constraints = [models.CheckConstraint(name="points_pas_son_parrain", condition=Q(parrain__isnull=True) | ~Q(parrain=F("user")))]


class Parametre(models.Model):
    cle = models.CharField(max_length=40, primary_key=True)
    valeur = models.CharField(max_length=400)

    class Meta:
        ordering = ["pk"]


# ─────────────── Budgets : projet → lignes (services) → barème (règles) ───────────────

class Budget(models.Model):
    """universite vide : budget de STEP-Up. Une université propose le sien (A_CONFIRMER) ou reçoit un forfait du super administrateur."""
    universite = models.CharField(max_length=160, blank=True)
    nom = models.CharField(max_length=120)
    description = models.CharField(max_length=1000, blank=True)
    debut = models.DateField(null=True, blank=True)
    fin = models.DateField(null=True, blank=True)
    total_points = models.PositiveIntegerField(null=True, blank=True)  # vide : sans plafond
    source = models.CharField(max_length=160, blank=True)
    alerte_pct = models.PositiveSmallIntegerField(default=80, validators=[MinValueValidator(1), MaxValueValidator(100)])
    statut = models.CharField(max_length=12, default="BROUILLON", choices=choix("BROUILLON", "A_CONFIRMER", "OUVERT", "CLOS"))
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)
    demande_par = auteur()
    ouvert_par = auteur()
    ouvert_le = models.DateTimeField(null=True, blank=True)
    clos_par = auteur()
    clos_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]

    def __str__(self):
        return self.nom


class Recharge(models.Model):
    """Demande de points supplémentaires d'une université au super administrateur."""
    budget = models.ForeignKey(Budget, on_delete=models.CASCADE, related_name="recharges")
    points = models.PositiveIntegerField()
    motif = models.CharField(max_length=300, blank=True)
    statut = models.CharField(max_length=10, default="EN_ATTENTE", choices=choix("EN_ATTENTE", "ACCORDEE", "REFUSEE"))
    demande_par = auteur()
    demande_le = models.DateTimeField(auto_now_add=True)
    traite_par = auteur()
    traite_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class BudgetLigne(models.Model):
    budget = models.ForeignKey(Budget, on_delete=models.CASCADE, related_name="lignes")
    nom = models.CharField(max_length=120)
    plafond = models.PositiveIntegerField(null=True, blank=True)
    ordre = models.PositiveIntegerField(default=0)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["ordre", "id"]


class BaremeRegle(models.Model):
    budget = models.ForeignKey(Budget, on_delete=models.CASCADE, related_name="regles")
    ligne = models.ForeignKey(BudgetLigne, on_delete=models.PROTECT, related_name="regles")
    action = models.CharField(max_length=20)
    points = models.PositiveIntegerField(null=True, blank=True)
    plafond_jour = models.PositiveIntegerField(null=True, blank=True)  # par membre
    plafond_mois = models.PositiveIntegerField(null=True, blank=True)
    plafond_total = models.PositiveIntegerField(null=True, blank=True)
    debut = models.DateField(null=True, blank=True)
    fin = models.DateField(null=True, blank=True)
    statut = models.CharField(max_length=8, default="ACTIVE", choices=choix("ACTIVE", "ARRETEE"))
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        indexes = [models.Index(fields=["action", "statut"])]


# ─────────────── Gagner : missions, événements, informations, récompenses, ajustements ───────────────

class Mission(Conseil):
    titre = models.CharField(max_length=150)
    description = models.CharField(max_length=4000, blank=True)
    lieu = models.CharField(max_length=200, blank=True)
    date_debut = models.DateField(null=True, blank=True)
    date_fin = models.DateField(null=True, blank=True)
    places = models.PositiveIntegerField(null=True, blank=True)
    points_base = models.PositiveIntegerField()
    statut = models.CharField(max_length=10, default="BROUILLON", choices=choix("BROUILLON", "OUVERTE", "FERMEE", "TERMINEE", "ANNULEE"))
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)
    publiee_le = models.DateTimeField(null=True, blank=True)
    terminee_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class MissionParticipant(models.Model):
    mission = models.ForeignKey(Mission, on_delete=models.CASCADE, related_name="participants")
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_missions")
    statut = models.CharField(max_length=10, default="INSCRIT", choices=choix("INSCRIT", "RETENU", "NON_RETENU", "RETIRE"))
    note = models.CharField(max_length=10, blank=True, choices=choix(*NOTES))
    points = models.IntegerField(null=True, blank=True)
    inscrit_le = models.DateTimeField(auto_now_add=True)
    decide_le = models.DateTimeField(null=True, blank=True)
    note_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["mission", "membre"], name="points_mission_membre")]


class Evenement(Conseil):
    """PRESENCE : points ajoutés à l'entrée.
    PAYANT : tarif avec points (« points » + « reste_argent » en francs) et, si prévu, tarif plein sans points (« prix_argent »)."""
    titre = models.CharField(max_length=150)
    type = models.CharField(max_length=10, default="PRESENCE", choices=choix("PRESENCE", "PAYANT"))
    categorie = models.CharField(max_length=10, default="AUTRE", choices=choix(*CATEGORIES))
    lieu = models.CharField(max_length=200, blank=True)
    date_evt = models.DateField(null=True, blank=True)
    heure = models.TimeField(null=True, blank=True)
    description = models.CharField(max_length=2000, blank=True)
    points = models.PositiveIntegerField()
    prix_argent = models.PositiveBigIntegerField(null=True, blank=True)
    reste_argent = models.PositiveBigIntegerField(default=0)
    places = models.PositiveIntegerField(null=True, blank=True)
    ouvert = models.BooleanField(default=False)
    # Activité STEP-Up liée : quand son billet est scanné à l'entrée, la présence est comptée toute seule.
    activite = models.ForeignKey("paiements.Activity", null=True, blank=True, on_delete=models.SET_NULL, related_name="points_evenements")
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]


class Pointage(models.Model):
    evenement = models.ForeignKey(Evenement, on_delete=models.CASCADE, related_name="pointages")
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_pointages")
    points = models.IntegerField()
    montant = models.PositiveBigIntegerField("argent reçu à l'entrée", default=0)
    par = auteur()
    moyen = models.CharField(max_length=10, default="MATRICULE", choices=choix("CARTE", "MATRICULE", "BILLET"))
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["evenement", "membre"], name="points_pointage_unique")]


class Information(models.Model):
    reference = models.CharField(max_length=60, unique=True)
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_informations")
    fiabilite = models.CharField(max_length=14, blank=True, choices=choix(*FIABILITES))
    importance = models.PositiveSmallIntegerField(default=1)
    evalue_par = auteur()
    evalue_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class RegleRecompense(Conseil):
    """« 5 présences = 5 points », une seule fois par membre et par règle."""
    titre = models.CharField(max_length=150)
    condition = models.CharField(max_length=12, choices=choix("PRESENCES", "CAMPAGNES", "MISSIONS", "PAYANTS", "ACTIVITES"))
    seuil = models.PositiveIntegerField()
    points = models.PositiveIntegerField()
    statut = models.CharField(max_length=10, default="BROUILLON", choices=choix("BROUILLON", "ACTIVE", "ARRETEE"))
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)
    activee_le = models.DateTimeField(null=True, blank=True)
    arretee_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class Ajustement(models.Model):
    universite = models.CharField(max_length=160, blank=True)  # budget qui donne les points
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_ajustements")
    points = models.IntegerField()
    motif = models.CharField(max_length=300)
    statut = models.CharField(max_length=10, default="EN_ATTENTE", choices=choix("EN_ATTENTE", "VALIDE", "REFUSE"))
    demande_par = auteur()
    demande_le = models.DateTimeField(auto_now_add=True)
    traite_par = auteur()
    traite_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


# ─────────────── Échanger : opportunités (points en réserve) et séances d'échange contre de l'argent ───────────────

class Opportunite(Conseil):
    titre = models.CharField(max_length=150)
    partenaire = models.CharField(max_length=150, blank=True)
    type = models.CharField(max_length=12, default="EMPLOI", choices=choix(*TYPES_OPPORTUNITE))
    lieu = models.CharField(max_length=200, blank=True)
    description = models.CharField(max_length=4000, blank=True)
    date_limite = models.DateField(null=True, blank=True)
    places = models.PositiveIntegerField(null=True, blank=True)
    seuil = models.PositiveIntegerField(default=0)
    mise = models.PositiveIntegerField(default=0)
    statut = models.CharField(max_length=10, default="BROUILLON", choices=choix("BROUILLON", "OUVERTE", "FERMEE", "CLOTUREE", "ANNULEE"))
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)
    publiee_le = models.DateTimeField(null=True, blank=True)
    cloturee_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class Candidature(models.Model):
    opportunite = models.ForeignKey(Opportunite, on_delete=models.CASCADE, related_name="candidatures")
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_candidatures")
    mise = models.PositiveIntegerField(default=0)
    statut = models.CharField(max_length=10, default="EN_COURS", choices=choix("EN_COURS", "RETENU", "NON_RETENU", "RETIREE", "ANNULEE"))
    cree_le = models.DateTimeField()
    decide_le = models.DateTimeField(null=True, blank=True)
    decide_par = auteur()

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["opportunite", "membre"], name="points_candidature_unique")]


class Seance(Conseil):
    """Campagne d'échange : par paquet (« 2 points contre 20 000 FC, une seule fois ») ou au taux (« 1 point = 800 FC »).
    MISSION, EVENEMENT : « la mission X paye », seuls ses présents peuvent échanger, dans la limite des points gagnés là."""
    titre = models.CharField(max_length=150)
    mode_echange = models.CharField(max_length=6, default="TAUX", choices=choix("TAUX", "PAQUET"))
    taux = models.PositiveIntegerField(null=True, blank=True)
    paquet_points = models.PositiveIntegerField(null=True, blank=True)
    paquet_montant = models.PositiveBigIntegerField(null=True, blank=True)
    paquets_max = models.PositiveIntegerField(null=True, blank=True, default=1)
    min_points = models.PositiveIntegerField(default=1)
    max_points = models.PositiveIntegerField(null=True, blank=True)
    budget = models.PositiveBigIntegerField("enveloppe en argent", null=True, blank=True)
    beneficiaires = models.CharField(max_length=9, default="TOUS", choices=choix("TOUS", "MISSION", "EVENEMENT", "DESIGNES"))
    mission = models.ForeignKey(Mission, null=True, blank=True, on_delete=models.PROTECT, related_name="seances")
    evenement = models.ForeignKey(Evenement, null=True, blank=True, on_delete=models.PROTECT, related_name="seances")
    motif_designation = models.CharField(max_length=300, blank=True)
    au_siege = models.BooleanField(default=True)
    en_ligne = models.BooleanField(default=True)
    lieu = models.CharField(max_length=200, blank=True)
    date_debut = models.DateField(null=True, blank=True)
    date_fin = models.DateField(null=True, blank=True)
    ouverte = models.BooleanField(default=False)
    cree_par = auteur()
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.CheckConstraint(name="points_seance_offre", condition=(
            Q(mode_echange="TAUX", taux__isnull=False) | Q(mode_echange="PAQUET", paquet_points__isnull=False, paquet_montant__isnull=False)))]


class SeanceBeneficiaire(models.Model):
    seance = models.ForeignKey(Seance, on_delete=models.CASCADE, related_name="designes")
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="+")
    origine = models.CharField(max_length=10, default="MANUEL", choices=choix("MANUEL", "MISSION", "ACTIVITE"))
    ajoute_par = auteur()
    ajoute_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["seance", "membre"], name="points_beneficiaire_unique")]


class Conversion(models.Model):
    """Demande d'échange de points contre de l'argent (en ligne) ou paiement au siège."""
    reference = models.CharField(max_length=24, unique=True)
    seance = models.ForeignKey(Seance, on_delete=models.PROTECT, related_name="conversions")
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_conversions")
    points = models.PositiveIntegerField()
    taux = models.PositiveIntegerField()
    paquets = models.PositiveIntegerField(null=True, blank=True)
    montant = models.PositiveBigIntegerField()
    mode = models.CharField(max_length=9, choices=choix("EN_LIGNE", "SIEGE"))
    statut = models.CharField(max_length=10, default="EN_ATTENTE", choices=choix("EN_ATTENTE", "PAYEE", "REFUSEE", "ANNULEE"))
    numero_mm = models.CharField(max_length=30, blank=True)
    operateur = models.CharField(max_length=30, blank=True)
    transaction_ref = models.CharField(max_length=60, blank=True)
    motif = models.CharField(max_length=300, blank=True)
    demande_le = models.DateTimeField(auto_now_add=True)
    traite_par = auteur()
    traite_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["seance", "membre"], condition=Q(statut="EN_ATTENTE"), name="points_conversion_attente")]


# ─────────────── Grand livre, points en attente, journal ───────────────

class Mouvement(Fige):
    """Une ligne par gain ou dépense. La clé empêche de compter deux fois le même fait."""
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_mouvements")
    type = models.CharField(max_length=20)
    points = models.IntegerField()
    motif = models.CharField(max_length=300)
    cle = models.CharField(max_length=140, unique=True, null=True, blank=True)
    mission = models.ForeignKey(Mission, null=True, on_delete=models.PROTECT, related_name="mouvements")
    information = models.ForeignKey(Information, null=True, on_delete=models.CASCADE, related_name="mouvements")
    evenement = models.ForeignKey(Evenement, null=True, on_delete=models.PROTECT, related_name="mouvements")
    opportunite = models.ForeignKey(Opportunite, null=True, on_delete=models.PROTECT, related_name="mouvements")
    conversion = models.ForeignKey(Conversion, null=True, on_delete=models.CASCADE, related_name="mouvements")
    recompense = models.ForeignKey(RegleRecompense, null=True, on_delete=models.PROTECT, related_name="mouvements")
    par = auteur()
    valide_par = auteur()
    budget = models.ForeignKey(Budget, null=True, on_delete=models.PROTECT, related_name="mouvements")
    ligne = models.ForeignKey(BudgetLigne, null=True, on_delete=models.PROTECT, related_name="mouvements")
    bareme = models.ForeignKey(BaremeRegle, null=True, on_delete=models.PROTECT, related_name="mouvements")
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]
        constraints = [models.CheckConstraint(name="points_mouvement_non_nul", condition=~Q(points=0))]
        indexes = [models.Index(fields=["membre", "-cree_le"]), models.Index(fields=["budget", "ligne"]), models.Index(fields=["bareme", "membre", "cree_le"])]


class Attente(models.Model):
    """Pas de budget, ou budget épuisé : le gain attend, puis il est versé tout seul dès que le budget est approvisionné."""
    membre = models.ForeignKey(USER, on_delete=models.CASCADE, related_name="points_attente")
    universite = models.CharField(max_length=160, blank=True)
    type = models.CharField(max_length=20)
    points = models.PositiveIntegerField()
    motif = models.CharField(max_length=300)
    cle = models.CharField(max_length=140, unique=True, null=True, blank=True)
    details = models.JSONField(default=dict)
    cree_le = models.DateTimeField(auto_now_add=True)
    verse_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["pk"]


class Journal(Fige):
    """Journal des budgets : création, ouverture, plafonds, règles, versements."""
    budget = models.ForeignKey(Budget, null=True, on_delete=models.PROTECT, related_name="journal")
    action = models.CharField(max_length=40)
    detail = models.CharField(max_length=1000, blank=True)
    par = auteur()
    le = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-le", "-id"]
