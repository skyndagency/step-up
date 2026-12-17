from django.conf import settings
from django.db import models


class Offer(models.Model):
    class Contrat(models.TextChoices):
        CDI = "CDI", "CDI"
        CDD = "CDD", "CDD"
        STAGE_ACA = "STAGE_ACA", "Stage académique"
        STAGE_PRO = "STAGE_PRO", "Stage professionnel"
        PREMIER = "PREMIER", "Premier emploi"

    class Statut(models.TextChoices):
        BROUILLON = "brouillon", "Brouillon"
        PUBLIEE = "publiee", "Publiée"
        CLOTUREE = "cloturee", "Clôturée"

    entreprise = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="offers")
    ref = models.CharField(max_length=20, blank=True)  # EMP-2027-0001
    titre = models.CharField(max_length=160)
    contrat = models.CharField(max_length=12, choices=Contrat.choices)
    description = models.TextField(max_length=8000)
    profil = models.TextField("profil recherché", max_length=4000, blank=True)
    niveau_min = models.CharField(max_length=20, blank=True)
    filieres = models.JSONField(default=list, blank=True)
    pays = models.CharField(max_length=2, blank=True)
    ville = models.CharField(max_length=80, blank=True)
    salaire = models.CharField(max_length=120, blank=True)
    date_limite = models.DateField(null=True, blank=True)
    statut = models.CharField(max_length=12, choices=Statut.choices, default=Statut.BROUILLON)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    published_at = models.DateTimeField(null=True, blank=True)
    closed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]


class Application(models.Model):
    class Coord(models.TextChoices):
        A_EXAMINER = "a_examiner", "À examiner"
        COMPLEMENT = "complement", "Complément demandé"
        VALIDEE = "validee", "Transmise à l'entreprise"
        REFUSEE = "refusee", "Non transmise"

    class Ent(models.TextChoices):
        NOUVELLE = "nouvelle", "Nouvelle"
        EXAMEN = "examen", "En examen"
        ENTRETIEN = "entretien", "Entretien"
        RETENUE = "retenue", "Retenu par l'entreprise"
        NON_RETENUE = "non_retenue", "Non retenue"

    offer = models.ForeignKey(Offer, on_delete=models.CASCADE, related_name="applications")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="applications")
    ref = models.CharField(max_length=20, blank=True)  # CAN-027-0001
    letter = models.TextField(max_length=6000)
    stage_code = models.CharField("code de stage académique saisi", max_length=40, blank=True)
    # Code d'autorisation vérifié (stages.StageCode) : vaut lettre de stage, l'étape Coordination est validée d'office.
    stage_code_ref = models.ForeignKey("stages.StageCode", null=True, blank=True, on_delete=models.SET_NULL, related_name="applications")
    withdrawn = models.BooleanField(default=False)
    coord_status = models.CharField(max_length=12, choices=Coord.choices, default=Coord.A_EXAMINER)
    coord_motif = models.CharField(max_length=500, blank=True)
    coord_checklist = models.JSONField(default=dict, blank=True)
    coord_note = models.TextField(max_length=4000, blank=True)  # note interne de la Coordination
    coord_message = models.CharField("mot à l'entreprise", max_length=1000, blank=True)
    reviewed_at = models.DateTimeField(null=True, blank=True)
    reviewed_by = models.CharField(max_length=160, blank=True)
    ent_status = models.CharField(max_length=12, choices=Ent.choices, blank=True)
    ent_note = models.TextField(max_length=4000, blank=True)  # note interne de l'entreprise
    ent_interview = models.JSONField(null=True, blank=True)  # rendez-vous (résumé lisible)
    ent_updated_at = models.DateTimeField(null=True, blank=True)
    history = models.JSONField(default=list, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [models.UniqueConstraint(fields=["offer", "student"], name="unique_application")]


class Appointment(models.Model):
    """Rendez-vous partagé entreprise / candidat (phase 3d) : entretien ou convocation d'une candidature."""
    class Status(models.TextChoices):
        CONFIRME = "confirme", "Confirmé"
        REMPLACE = "remplace", "Remplacé"
        ANNULE = "annule", "Annulé"

    application = models.ForeignKey(Application, on_delete=models.CASCADE, related_name="appointments")
    kind = models.CharField(max_length=12)  # entretien | convocation
    entreprise = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    date = models.DateField()
    start = models.CharField(max_length=5)
    end = models.CharField(max_length=5)
    mode = models.CharField(max_length=5, default="site")  # site | visio
    lieu = models.JSONField(default=dict)
    note = models.TextField(max_length=2000)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.CONFIRME)
    cancel_motif = models.CharField(max_length=500, blank=True)
    created_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["date", "start"]
