"""e-Valve partagée (phase 3c) : avis officiels PDF ou JPEG.
· Public Valve : publiée par la Coordination STEP-Up, visible par tous les comptes connectés.
· Student Valve : publiée par le Département des stages d'un établissement, visible par ses seuls étudiants.
Fichiers privés, servis après contrôle d'accès à chaque lecture. Documentation : docs/cv-valve.md"""
import uuid

from django.conf import settings
from django.db import models

CATEGORIES = {"public": "Public Valve", "student": "Student Valve"}


def notice_path(instance, filename):
    return f"valve/{uuid.uuid4().hex}.{'pdf' if instance.kind == 'pdf' else 'jpg'}"


class Notice(models.Model):
    category = models.CharField(max_length=8, choices=list(CATEGORIES.items()))
    university = models.CharField(max_length=160, blank=True)  # Student Valve : établissement émetteur
    title = models.CharField(max_length=120)
    description = models.CharField(max_length=400, blank=True)
    pinned = models.BooleanField(default=False)
    file = models.FileField(upload_to=notice_path)
    name = models.CharField(max_length=160)
    kind = models.CharField(max_length=4)  # pdf | jpeg
    mime = models.CharField(max_length=20)
    size = models.PositiveIntegerField()
    author = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    published_at = models.DateTimeField(auto_now_add=True)
    downloads = models.PositiveIntegerField(default=0)

    class Meta:
        ordering = ["-pinned", "-published_at"]

    def delete(self, *args, **kwargs):
        self.file.delete(save=False)
        return super().delete(*args, **kwargs)


class NoticeSeen(models.Model):
    notice = models.ForeignKey(Notice, on_delete=models.CASCADE, related_name="seen")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")

    class Meta:
        ordering = ["pk"]
        constraints = [models.UniqueConstraint(fields=["notice", "user"], name="avis_vu_une_fois")]
