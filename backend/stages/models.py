"""Stages académiques partagés (phase 3b). Documentation : docs/stages-academiques.md

· L'entreprise s'ouvre aux demandes de stage académique (places, filières).
· L'étudiant demande une autorisation à son Département des stages (2 entreprises au choix).
· Le Département valide : code d'autorisation SA-SIGLE-27XXXXXX-C (vaut lettre officielle de stage),
  valable auprès des 2 entreprises, 2 utilisations au plus, verrouillé dès qu'une entreprise admet l'étudiant.
· L'entreprise valide (stage créé) ou décline ; ou bien l'étudiant postule à une offre avec son code.
· Stage : cotation par l'entreprise (20 points), transmission par lot à l'établissement, verrouillage,
  validation académique, rectification encadrée (déverrouillage temporaire), journal de chaque étape.
· Messagerie établissement ↔ entreprise : un fil de groupe par couple, un fil par stagiaire.
L'établissement est identifié par son nom (User.universite), comme dans le reste de STEP-Up.
"""
from django.conf import settings
from django.db import models

U = settings.AUTH_USER_MODEL


class Availability(models.Model):
    entreprise = models.OneToOneField(U, on_delete=models.CASCADE, related_name="stage_availability")
    open = models.BooleanField(default=False)
    capacity = models.PositiveSmallIntegerField(null=True, blank=True)
    fields = models.JSONField(default=list, blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["pk"]


class StageCode(models.Model):
    STATUS = {"active": "Actif", "validated_and_locked": "Validé et verrouillé", "revoked": "Révoqué", "expired": "Expiré"}
    code = models.CharField(max_length=40, unique=True)
    student = models.ForeignKey(U, on_delete=models.CASCADE, related_name="stage_codes")
    university = models.CharField(max_length=160)
    sigle = models.CharField(max_length=12, blank=True)
    created_by = models.ForeignKey(U, null=True, on_delete=models.SET_NULL, related_name="+")
    companies = models.JSONField(default=list)  # ids des 2 entreprises autorisées, dans l'ordre
    responses = models.JSONField(default=dict, blank=True)  # {id: validee | declinee}
    motifs = models.JSONField(default=dict, blank=True)
    expires_at = models.DateField(null=True, blank=True)
    max_uses = models.PositiveSmallIntegerField(default=2)
    uses = models.JSONField(default=list, blank=True)  # [{application, offer, entreprise, at}]
    status = models.CharField(max_length=24, choices=list(STATUS.items()), default="active")
    locked_at = models.DateTimeField(null=True, blank=True)
    locked_by = models.ForeignKey(U, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    locked_application = models.IntegerField(null=True, blank=True)
    revoked_at = models.DateTimeField(null=True, blank=True)
    revoke_motif = models.CharField(max_length=300, blank=True)
    letter = models.JSONField(default=dict)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def current_uses(self):
        return len(self.uses or [])


class StageRequest(models.Model):
    STATUS = {"pending_department": "En attente de validation du Département des stages", "approved": "Validée · code généré", "rejected": "Refusée"}
    student = models.ForeignKey(U, on_delete=models.CASCADE, related_name="stage_requests")
    university = models.CharField(max_length=160)
    company1 = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    company2 = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    academic_year = models.CharField(max_length=9, default="2026-2027")
    debut = models.DateField()
    fin = models.DateField()
    motivation = models.TextField(max_length=3000, blank=True)
    status = models.CharField(max_length=20, choices=list(STATUS.items()), default="pending_department")
    rejection_reason = models.CharField(max_length=500, blank=True)
    code = models.ForeignKey(StageCode, null=True, blank=True, on_delete=models.SET_NULL, related_name="requests")
    validated_by = models.ForeignKey(U, null=True, blank=True, on_delete=models.SET_NULL, related_name="+")
    validated_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]


def blank_cotation():
    return {"status": "a_faire", "scores": {}, "total": None, "mention": "", "appreciations": {"points_forts": "", "axes": "", "commentaire": ""},
            "recommandation": "", "version": 0, "univ": None}


class Internship(models.Model):
    ref = models.CharField(max_length=20, blank=True)
    application = models.OneToOneField("jobs.Application", null=True, blank=True, on_delete=models.SET_NULL, related_name="internship")
    code = models.ForeignKey(StageCode, null=True, blank=True, on_delete=models.SET_NULL, related_name="internships")
    student = models.ForeignKey(U, on_delete=models.CASCADE, related_name="internships")
    entreprise = models.ForeignKey(U, on_delete=models.CASCADE, related_name="hosted_internships")
    university = models.CharField(max_length=160, blank=True)
    intitule = models.CharField(max_length=200)
    type = models.CharField(max_length=12, default="STAGE_ACA")
    debut = models.DateField()
    fin = models.DateField()
    maitre = models.JSONField(default=dict)
    status = models.CharField(max_length=12, default="en_cours")
    cotation = models.JSONField(default=blank_cotation)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["debut"]


class Batch(models.Model):
    ref = models.CharField(max_length=20)
    entreprise = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    university = models.CharField(max_length=160, blank=True)
    sent_at = models.DateTimeField(auto_now_add=True)
    sent_by = models.CharField(max_length=160)
    internships = models.ManyToManyField(Internship, related_name="batches")

    class Meta:
        ordering = ["-sent_at"]


class Rectification(models.Model):
    internship = models.ForeignKey(Internship, on_delete=models.CASCADE, related_name="rectifications")
    requested_by = models.CharField(max_length=160)
    at = models.DateTimeField(auto_now_add=True)
    motif = models.CharField(max_length=20)
    justification = models.TextField(max_length=2000)
    current = models.JSONField()
    proposed = models.JSONField()
    status = models.CharField(max_length=12, default="en_attente")  # en_attente | approuvee | refusee | appliquee | expiree
    decided_by = models.CharField(max_length=160, blank=True)
    decided_at = models.DateTimeField(null=True, blank=True)
    decision_note = models.CharField(max_length=1000, blank=True)
    unlock_until = models.DateTimeField(null=True, blank=True)
    closed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-at"]


class CotationAudit(models.Model):
    internship = models.ForeignKey(Internship, on_delete=models.CASCADE, related_name="audit")
    at = models.DateTimeField(auto_now_add=True)
    actor = models.CharField(max_length=160)
    role = models.CharField(max_length=20)
    action = models.CharField(max_length=200)
    before = models.JSONField(null=True, blank=True)
    after = models.JSONField(null=True, blank=True)
    motif = models.CharField(max_length=1000, blank=True)

    class Meta:
        ordering = ["-at"]


class Thread(models.Model):
    type = models.CharField(max_length=12)  # groupe | individuel
    university = models.CharField(max_length=160)
    entreprise = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    internship = models.OneToOneField(Internship, null=True, blank=True, on_delete=models.CASCADE, related_name="thread")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["pk"]


class ThreadMessage(models.Model):
    thread = models.ForeignKey(Thread, on_delete=models.CASCADE, related_name="messages")
    sender = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    body = models.TextField(max_length=5000)
    at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["at"]


class ThreadRead(models.Model):
    thread = models.ForeignKey(Thread, on_delete=models.CASCADE, related_name="reads")
    user = models.ForeignKey(U, on_delete=models.CASCADE, related_name="+")
    at = models.DateTimeField()

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["thread", "user"], name="une_lecture_par_fil")]
