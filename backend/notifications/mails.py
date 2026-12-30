"""Notifications par e-mail, vers l'adresse que la personne a reliée et confirmée par un code (docs/emails.md).

Tout de suite : ce qui concerne la personne (message, compte, rendez-vous, paiement, réponse…).
Une fois par jour, le soir : ce qui part à beaucoup de monde et n'a pas encore été lu dans STEP-Up.
Le fournisseur gratuit limite les envois par jour : le compteur EnvoisDuJour empêche de dépasser, et le reste attend le résumé.
"""
import logging
import re
from datetime import timedelta

from django.conf import settings
from django.core.mail import EmailMultiAlternatives, get_connection
from django.db.models import F
from django.utils import timezone
from django.utils.html import escape

from accounts.models import Statut

from .models import AdresseMail, EnvoisDuJour, Notification

log = logging.getLogger(__name__)
TOUJOURS = {"message", "compte", "securite", "agenda", "paiement"}  # même envoyées à beaucoup de monde, si le quota le permet
SOIR = {"offre", "actualite"}  # jamais tout de suite
GROUPE = 20  # au-delà, c'est une diffusion : elle attend le résumé
RESERVE = 50  # envois gardés chaque jour pour les e-mails personnels
HEURE_RESUME = 18
MAX_LIGNES = 12
SECRET = re.compile(r"\bcodes?\b|\bjetons?\b|mot de passe", re.I)


def reserver(n=1, garder=0):
    """Prend n envois sur le quota du jour, sans jamais le dépasser (mise à jour en une seule requête)."""
    jour = timezone.localdate()
    EnvoisDuJour.objects.get_or_create(jour=jour)
    return bool(EnvoisDuJour.objects.filter(jour=jour, nombre__lte=settings.EMAIL_MAX_JOUR - garder - n).update(nombre=F("nombre") + n))


def rendre():
    EnvoisDuJour.objects.filter(jour=timezone.localdate(), nombre__gt=0).update(nombre=F("nombre") - 1)


def lien(chemin="#/"):
    return f"{settings.SITE_URL}/app.html{chemin if chemin.startswith('#') else '#/'}"


def ecrire(adresse, sujet, titre, lignes, bouton=None, liste=(), connexion=None):
    """E-mail simple, en texte et en HTML. bouton = (texte, adresse). liste = [(titre, lien)].
    adresse : AdresseMail reliée, ou simple texte (code de confirmation : pas encore reliée, donc aucun lien d'arrêt)."""
    reliee = isinstance(adresse, AdresseMail)
    stop = f"{settings.SITE_URL}/api/notifications/email/stop/{adresse.jeton}/" if reliee else ""
    pied = ("Vous recevez cet e-mail parce que vous avez relié cette adresse à votre compte STEP-Up. " if reliee else "") + "Cette boîte n’est pas lue" + (" : répondez depuis STEP-Up." if reliee else ".")
    texte = "\n\n".join([titre, *lignes, *(f"- {t}" for t, _ in liste), *([f"{bouton[0]} : {bouton[1]}"] if bouton else []), pied, *([f"Ne plus recevoir ces e-mails : {stop}"] if stop else [])])
    p = lambda x: f'<p style="margin:0 0 12px">{escape(x)}</p>'
    html = (
        '<div style="background:#f5f7fc;padding:24px 12px;font-family:Arial,sans-serif;font-size:16px;line-height:1.5;color:#061b31">'
        '<div style="max-width:520px;margin:auto;background:#ffffff;border:1px solid #e5edf5;border-radius:12px;padding:24px">'
        '<p style="margin:0 0 20px;color:#533afd;font-size:15px">STEP-Up</p>'
        f'<h1 style="margin:0 0 12px;font-size:22px;line-height:1.25;font-weight:normal">{escape(titre)}</h1>{"".join(map(p, lignes))}'
        + "".join(f'<p style="margin:0;padding:12px 0;border-top:1px solid #e5edf5"><a href="{escape(u)}" style="color:#061b31;text-decoration:none">{escape(t)}</a></p>' for t, u in liste)
        + (f'<p style="margin:20px 0 4px"><a href="{escape(bouton[1])}" style="display:inline-block;background:#533afd;color:#ffffff;padding:13px 24px;border-radius:24px;text-decoration:none">{escape(bouton[0])}</a></p>' if bouton else "")
        + f'</div><p style="max-width:520px;margin:16px auto 0;font-size:13px;color:#50617a">{escape(pied)}' + (f' <a href="{escape(stop)}" style="color:#50617a">Ne plus recevoir ces e-mails</a>' if stop else "") + "</p></div>")
    m = EmailMultiAlternatives(" ".join(sujet.split())[:180], texte, None, [adresse.email if reliee else adresse], connection=connexion, headers={
        "Auto-Submitted": "auto-generated", **({"List-Unsubscribe": f"<{stop}>", "List-Unsubscribe-Post": "List-Unsubscribe=One-Click"} if stop else {})})
    m.attach_alternative(html, "text/html")
    m.send()


def _envoyer(connexion, *args, **kw):
    """Un échec est noté sans l'adresse ni le contenu. La notification reste dans STEP-Up et dans le prochain résumé."""
    try:
        ecrire(*args, connexion=connexion, **kw)
        return True
    except Exception as e:
        log.error("E-mail de notification non envoyé : %s", f"{type(e).__name__} {getattr(e, 'smtp_code', '')}")
        rendre()
        return False


def corps(n):
    """Texte joint au titre. Les codes, jetons et mots de passe ne quittent jamais STEP-Up : titre seul dans ces cas."""
    return [n.body] if n.body and n.kind != "systeme" and not SECRET.search(f"{n.title} {n.body}") else []


def reliees():
    return AdresseMail.objects.filter(verifiee_at__isnull=False).exclude(user__statut=Statut.SUSPENDU)


def concerne(ids):
    return settings.EMAIL_ACTIF and reliees().filter(user__notifications__id__in=ids).exists()


def poster(ids):
    """E-mails immédiats d'un même envoi de notifications."""
    if not settings.EMAIL_ACTIF:
        return 0
    notifs = list(Notification.objects.filter(id__in=ids).select_related("user"))
    if not notifs:
        return 0
    kind, large = notifs[0].kind, len(notifs) > GROUPE
    if kind in SOIR or (large and kind not in TOUJOURS):
        return 0
    adresses = {a.user_id: a for a in reliees().filter(user_id__in=[n.user_id for n in notifs])}
    n_ok, cx = 0, get_connection()
    try:
        for n in notifs:
            a = adresses.get(n.user_id)
            if a is None or not reserver(garder=RESERVE if large else 0):
                continue
            if _envoyer(cx, a, n.title, n.title, corps(n), ("Ouvrir dans STEP-Up", lien(n.link))):
                Notification.objects.filter(pk=n.pk).update(mail_at=timezone.now())
                n_ok += 1
    finally:
        cx.close()
    return n_ok


def resumes(force=False):
    """Résumé du soir (lancé chaque heure) : un seul e-mail par personne et par jour, seulement s'il y a du nouveau non lu."""
    local = timezone.localtime()
    if not settings.EMAIL_ACTIF or (local.hour < HEURE_RESUME and not force):
        return 0
    debut = local.replace(hour=0, minute=0, second=0, microsecond=0)
    n_ok, cx = 0, get_connection()
    try:
        # Les plus anciens résumés d'abord : si le quota s'arrête en route, ce ne sont pas toujours les mêmes qui attendent.
        for a in reliees().filter(resume=True).exclude(resume_at__gte=debut).order_by(F("resume_at").asc(nulls_first=True), "id").iterator():
            depuis = max(a.verifiee_at, timezone.now() - timedelta(days=7))
            if a.resume_at:
                depuis = max(depuis, a.resume_at)
            qs = Notification.objects.filter(user_id=a.user_id, read_at__isnull=True, mail_at__isnull=True, created_at__gt=depuis)
            total, l = qs.count(), list(qs.order_by("-created_at")[:MAX_LIGNES])
            if not l:
                continue
            if not reserver(garder=RESERVE):
                break
            titre = f"{total} nouveautés dans STEP-Up" if total > 1 else l[0].title
            if _envoyer(cx, a, titre, titre, [f"Voici les {MAX_LIGNES} plus récentes."] if total > MAX_LIGNES else [], ("Ouvrir STEP-Up", lien()),
                        liste=[(n.title, lien(n.link)) for n in l] if total > 1 else ()):
                AdresseMail.objects.filter(pk=a.pk).update(resume_at=timezone.now())
                n_ok += 1
    finally:
        cx.close()
    return n_ok
