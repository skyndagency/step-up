"""API des actualités partagées : articles et sondages, j'aime, commentaires, partages, pages d'aperçu publiques.

GET    /api/news/sync/                       actualités visibles (publiées ; brouillons pour la Coordination)
POST   /api/news/                            créer / modifier (formulaire, image de couverture) — Coordination
POST   /api/news/<id>/  {action: view | like | unlike | feature | vote, options}
DELETE /api/news/<id>/                       supprimer — Coordination
GET    /api/news/<id>/cover/                 image de couverture (comptes connectés)
GET    /api/news/<id>/comments/  · POST {body} · DELETE /api/news/<id>/comments/<cid>/
POST   /api/partages/  {kind: actualite | activite, target, network}   compte un partage
GET    /api/partage/n/<id>/ · /api/partage/a/<code>/ (+ image/)        aperçu public (WhatsApp, Facebook…)
"""
from datetime import date

from django.db import transaction
from django.db.models import Count
from django.http import FileResponse, Http404, HttpResponse
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from django.utils.html import escape
from rest_framework import permissions, status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, Statut, User, audit
from accounts.permissions import IsActive
from notifications.views import notify_users
from paiements.services import image_type
from .models import CATEGORIES, NETWORKS, News, NewsComment, NewsLike, NewsRead, PollOption, PollVote, Share


def refus(msg, code=status.HTTP_400_BAD_REQUEST):
    return Response({"detail": msg}, status=code)


def is_coord(u):
    return u.role == Role.COORDINATION


def can(u, task):
    return is_coord(u) and team.can(u, task)


def shares_of(kind, target, detail=False):
    qs = Share.objects.filter(kind=kind, target=str(target))
    if not detail:
        return {"total": qs.count()}
    by = {r["network"]: r["n"] for r in qs.values("network").annotate(n=Count("id"))}
    return {"total": sum(by.values()), "by_network": {k: by.get(k, 0) for k in NETWORKS}}


def poll_view(n, u):
    if n.category != "sondage":
        return None
    opts = list(n.options.annotate(n=Count("votes")))
    mine = set(PollVote.objects.filter(news=n, user=u).values_list("option_id", flat=True))
    closed = bool(n.poll_closes_at and n.poll_closes_at <= timezone.now())
    voters = PollVote.objects.filter(news=n).order_by().values("user").distinct().count()
    show = bool(mine) or closed or is_coord(u)
    total = sum(o.n for o in opts)
    return {"multiple": n.poll_multiple, "closes_at": n.poll_closes_at, "closed": closed, "voters": voters, "voted": sorted(mine), "show": show,
            "options": [{"id": o.id, "label": o.label, **({"votes": o.n, "pct": round(100 * o.n / total) if total else 0} if show else {})} for o in opts]}


def news_view(n, u, liked=None, read=None):
    coord = is_coord(u)
    return {"id": f"sn-{n.id}", "srv": n.id, "title": n.title, "category": n.category, "category_label": CATEGORIES.get(n.category, ""),
            "excerpt": n.excerpt, "body": n.body, "is_featured": n.is_featured, "status": n.status,
            "cover_file_id": f"srv:{n.id}:{int(n.updated_at.timestamp())}" if n.cover else None,
            "event": {"date": n.event_date.isoformat() if n.event_date else "", "lieu": n.event_lieu} if n.category == "evenements" else None,
            "author": "Coordination STEP-Up", "author_id": None, "created_at": n.created_at, "updated_at": n.updated_at,
            "published_at": n.published_at, "views": n.views if coord else 0, "viewed": bool(read),
            "social": {"likes": n.likes.count(), "liked": bool(liked), "comments": n.comments.filter(removed_at__isnull=True).count(),
                       "shares": shares_of("actualite", n.id, detail=coord)},
            "poll": poll_view(n, u)}


def visible(u):
    qs = News.objects.all()
    return qs if is_coord(u) else qs.filter(status="publie")


class SyncView(APIView):
    permission_classes = [IsActive]

    def get(self, request):
        u = request.user
        qs = visible(u).prefetch_related("options")
        # Les brouillons n'ont pas de date : comptés à part, ils ne sortent jamais de la liste, même après 200 publications.
        items = list(qs.filter(status="publie")[:200]) + list(qs.exclude(status="publie")[:200])
        liked = set(NewsLike.objects.filter(user=u, news__in=items).values_list("news_id", flat=True))
        read = set(NewsRead.objects.filter(user=u, news__in=items).values_list("news_id", flat=True))
        return Response({"news": [news_view(n, u, n.id in liked, n.id in read) for n in items], "can_publish": can(u, "coord.news.write")})


def notify_all(n, by):
    users = User.objects.filter(statut=Statut.ACTIF).exclude(pk=by.pk)
    title = ("Sondage · " if n.category == "sondage" else "Actualité · ") + n.title
    notify_users(list(users), "actualite", title, n.excerpt, "#/actualites", actor=by)


class SaveView(APIView):
    """Créer ou modifier une actualité (formulaire) : Coordination, tâches « rédiger » et « publier »."""
    permission_classes = [IsActive]
    parser_classes = [MultiPartParser, FormParser, JSONParser]

    @transaction.atomic
    def post(self, request):
        u, d = request.user, request.data
        if not can(u, "coord.news.write"):
            return refus("Publication réservée à la Coordination STEP-Up.", status.HTTP_403_FORBIDDEN)
        srv = str(d.get("id") or "").removeprefix("sn-")
        n = News.objects.select_for_update().filter(pk=srv).first() if srv.isdigit() else None
        if srv and srv.isdigit() and not n:
            return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        if n and n.status == "publie" and not team.can(u, "coord.news.publish"):
            return refus("Cette actualité est déjà publiée : seul un membre chargé de publier peut la modifier.", status.HTTP_403_FORBIDDEN)
        title, body, cat = str(d.get("title") or "").strip(), str(d.get("body") or "").strip(), str(d.get("category") or "")
        if len(title) < 6:
            return refus("Titre trop court (6 caractères minimum).")
        if cat not in CATEGORIES:
            return refus("Choisissez un type d’actualité.")
        if cat != "sondage" and len(body) < 40:
            return refus("Le contenu de l’article est trop court.")
        want = "brouillon" if d.get("status") == "brouillon" else "publie"
        if want == "publie" and not team.can(u, "coord.news.publish"):
            return refus("Tâche non attribuée : publier une actualité.", status.HTTP_403_FORBIDDEN)
        options = []
        if cat == "sondage":
            import json
            raw = d.get("options")
            try:
                raw = json.loads(raw) if isinstance(raw, str) else (raw or [])
            except ValueError:
                raw = []
            options = [str(x).strip()[:160] for x in raw if str(x).strip()]
            if not 2 <= len(options) <= 6:
                return refus("Sondage : de 2 à 6 réponses.")
            if n and n.votes.exists() and [o.label for o in n.options.all()] != options:
                return refus("Des personnes ont déjà répondu : les réponses du sondage ne peuvent plus changer.")
        n = n or News(author=u)
        first = want == "publie" and not n.published_at
        n.title, n.category, n.body = title[:160], cat, body[:20000]
        n.excerpt = (str(d.get("excerpt") or "").strip() or (body.split("\n")[0] if body else title))[:240]
        if team.can(u, "coord.news.feature"):  # sans cette tâche, l'état « à la une » reste celui d'avant
            n.is_featured = str(d.get("is_featured")).lower() in ("1", "true", "on")
        n.status = want
        if cat == "evenements":
            try:
                n.event_date = date.fromisoformat(str(d.get("event_date"))) if d.get("event_date") else None
            except ValueError:
                n.event_date = None
            n.event_lieu = str(d.get("event_lieu") or "").strip()[:200]
        n.poll_multiple = cat == "sondage" and str(d.get("poll_multiple")).lower() in ("1", "true", "on")
        n.poll_closes_at = parse_datetime(str(d.get("poll_closes_at") or "")) if cat == "sondage" and d.get("poll_closes_at") else None
        if first:
            n.published_at = timezone.now()
        f = request.FILES.get("cover")
        if f:
            ct = image_type(f)
            if not ct or f.size > 4 * 1024 * 1024:
                return refus("Image de couverture : JPEG, PNG ou WebP, 4 Mo maximum.")
            if n.cover:
                n.cover.delete(save=False)
            n.cover.save("couverture", f, save=False)
            n.cover_type = ct
        elif str(d.get("remove_cover")).lower() in ("1", "true") and n.cover:
            n.cover.delete(save=False)
            n.cover, n.cover_type = "", ""
        n.save()
        if cat == "sondage" and not n.votes.exists():
            n.options.all().delete()
            PollOption.objects.bulk_create([PollOption(news=n, label=o, order=i) for i, o in enumerate(options)])
        audit(request, "Actualité publiée" if want == "publie" else "Actualité enregistrée en brouillon", title, CATEGORIES[cat])
        if first:
            notify_all(n, u)
        return Response({"news": news_view(n, u)})


class ItemView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    def post(self, request, pk):
        u, act = request.user, request.data.get("action")
        n = visible(u).filter(pk=pk).first()
        if not n:
            return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        if act == "view":
            _, new = NewsRead.objects.get_or_create(news=n, user=u)
            News.objects.filter(pk=n.pk).update(views=n.views + 1)
            n.refresh_from_db()
        elif act == "like":
            NewsLike.objects.get_or_create(news=n, user=u)
        elif act == "unlike":
            NewsLike.objects.filter(news=n, user=u).delete()
        elif act == "feature":
            if not can(u, "coord.news.feature"):
                return refus("Action réservée à la Coordination STEP-Up.", status.HTTP_403_FORBIDDEN)
            v = request.data.get("value")  # état voulu ; sans lui, l'état s'inverse
            n.is_featured = v if isinstance(v, bool) else not n.is_featured
            n.save(update_fields=["is_featured", "updated_at"])
        elif act == "vote":
            if n.category != "sondage" or n.status != "publie":
                return refus("Ce n’est pas un sondage ouvert.")
            if n.poll_closes_at and n.poll_closes_at <= timezone.now():
                return refus("Ce sondage est clos.", status.HTTP_409_CONFLICT)
            if PollVote.objects.filter(news=n, user=u).exists():
                return refus("Vous avez déjà répondu à ce sondage.", status.HTTP_409_CONFLICT)
            ids = [int(i) for i in (request.data.get("options") or []) if str(i).isdigit()]
            opts = list(n.options.filter(pk__in=ids))
            if not opts or len(opts) != len(set(ids)):
                return refus("Choisissez une réponse.")
            if len(opts) > 1 and not n.poll_multiple:
                return refus("Une seule réponse pour ce sondage.")
            PollVote.objects.bulk_create([PollVote(news=n, option=o, user=u) for o in opts])
        else:
            return refus("Action inconnue.")
        return Response({"news": news_view(n, u, NewsLike.objects.filter(news=n, user=u).exists(), NewsRead.objects.filter(news=n, user=u).exists())})

    def delete(self, request, pk):
        u = request.user
        if not can(u, "coord.news.delete"):
            return refus("Action réservée à la Coordination STEP-Up.", status.HTTP_403_FORBIDDEN)
        n = News.objects.filter(pk=pk).first()
        if not n:
            return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        if n.cover:
            n.cover.delete(save=False)
        audit(request, "Actualité supprimée", n.title)
        n.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


def image_response(f, ct, private=True):
    resp = FileResponse(f.open("rb"), content_type=ct or "image/jpeg")
    resp["X-Content-Type-Options"] = "nosniff"
    resp["Cache-Control"] = ("private" if private else "public") + ", max-age=3600"
    return resp


class CoverView(APIView):
    permission_classes = [IsActive]

    def get(self, request, pk):
        n = visible(request.user).filter(pk=pk).first()
        if not n or not n.cover:
            return refus("Image introuvable.", status.HTTP_404_NOT_FOUND)
        return image_response(n.cover, n.cover_type)


def comment_out(c, u):
    return {"id": c.id, "author": c.author.get_full_name() or str(c.author), "initials": "".join(x[0] for x in (c.author.get_full_name() or "?").split()[:2]).upper(),
            "role": c.author.role, "body": c.body, "created_at": c.created_at,
            "mine": c.author_id == u.pk, "can_delete": c.author_id == u.pk or can(u, "coord.news.delete")}


class CommentsView(APIView):
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "election"

    def get(self, request, pk):
        n = visible(request.user).filter(pk=pk).first()
        if not n:
            return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        from moderation.services import bloques_par
        qs = n.comments.filter(removed_at__isnull=True).exclude(author__in=bloques_par(request.user)).select_related("author")
        return Response({"comments": [comment_out(c, request.user) for c in qs[:300]]})

    def post(self, request, pk):
        u = request.user
        n = visible(u).filter(pk=pk, status="publie").first()
        if not n:
            return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        body = " ".join(str(request.data.get("body") or "").split())[:1000]
        if len(body) < 2:
            return refus("Écrivez votre commentaire.")
        c = NewsComment.objects.create(news=n, author=u, body=body)
        if n.author_id and n.author_id != u.pk:
            notify_users([n.author], "actualite", f"Nouveau commentaire · {n.title}", f"{u.get_full_name()} : {body[:120]}", "#/actualites", actor=u)
        return Response(comment_out(c, u), status=status.HTTP_201_CREATED)

    def delete(self, request, pk, cid):
        u = request.user
        c = NewsComment.objects.filter(pk=cid, news_id=pk, removed_at__isnull=True).first()
        if not c:
            return refus("Commentaire introuvable.", status.HTTP_404_NOT_FOUND)
        if c.author_id != u.pk and not can(u, "coord.news.delete"):
            return refus("Vous ne pouvez retirer que vos propres commentaires.", status.HTTP_403_FORBIDDEN)
        c.removed_by, c.removed_at = u, timezone.now()
        c.save(update_fields=["removed_by", "removed_at"])
        if c.author_id != u.pk:
            audit(request, "Commentaire retiré", c.news.title, c.body[:120])
        return Response(status=status.HTTP_204_NO_CONTENT)


class ShareView(APIView):
    """Compte un clic sur un bouton de partage (actualité publiée ou activité ouverte)."""
    permission_classes = [IsActive]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "campaign"

    def post(self, request):
        kind, target, net = str(request.data.get("kind") or ""), str(request.data.get("target") or "").strip(), str(request.data.get("network") or "")
        if net not in NETWORKS:
            return refus("Réseau inconnu.")
        if kind == "actualite":
            target = target.removeprefix("sn-")
            if not News.objects.filter(pk=target if target.isdigit() else 0, status="publie").exists():
                return refus("Actualité introuvable.", status.HTTP_404_NOT_FOUND)
        elif kind == "activite":
            from paiements.models import Activity
            target = target.upper()
            if not Activity.objects.filter(code=target).exclude(state="cancelled").exists():
                return refus("Activité introuvable.", status.HTTP_404_NOT_FOUND)
        else:
            return refus("Type inconnu.")
        Share.objects.create(kind=kind, target=target, network=net, user=request.user)
        return Response(shares_of(kind, target, detail=is_coord(request.user)), status=status.HTTP_201_CREATED)


# ── Aperçu public d'un lien partagé (cartes WhatsApp, Facebook, X) ──

PAGE = """<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title} · STEP-Up</title><meta name="description" content="{desc}">
<meta property="og:type" content="article"><meta property="og:site_name" content="STEP-Up">
<meta property="og:title" content="{title}"><meta property="og:description" content="{desc}"><meta property="og:url" content="{url}">
{img_meta}<meta name="twitter:card" content="{card}"><meta name="twitter:title" content="{title}"><meta name="twitter:description" content="{desc}">
<style>body{{margin:0;font-family:"Inter Tight",system-ui,sans-serif;font-weight:300;color:#061b31;background:#f8fafd;display:grid;place-items:center;min-height:100vh;padding:24px;box-sizing:border-box}}
.c{{max-width:560px;width:100%;background:#fff;border:1px solid #e5edf5;border-radius:6px;overflow:hidden}}.a{{aspect-ratio:16/9;background:linear-gradient(135deg,#533afd,#182659);display:block;width:100%;object-fit:cover}}
.b{{padding:24px}}.e{{color:#533afd;font-size:12px;letter-spacing:.08em;text-transform:uppercase}}h1{{font-weight:300;font-size:28px;line-height:1.15;margin:8px 0}}p{{color:#50617a;line-height:1.5}}
.m{{color:#64748d;font-size:14px}}a.btn{{display:inline-block;margin-top:12px;background:#533afd;color:#fff;text-decoration:none;padding:12px 18px;border-radius:4px}}
.f{{margin-top:18px;font-size:12px;color:#839bc8}}</style></head><body><div class="c">{img_tag}<div class="b"><span class="e">{eyebrow}</span><h1>{title}</h1>
<p class="m">{meta}</p><p>{desc}</p><a class="btn" href="{open}">{cta}</a><div class="f">STEP-Up · Coordination des étudiants — connexion requise pour participer.</div></div></div></body></html>"""


def render_page(request, *, title, desc, eyebrow, meta, open_url, cta, image_url):
    url = request.build_absolute_uri()
    img_meta = f'<meta property="og:image" content="{escape(image_url)}">' if image_url else ""
    img_tag = f'<img class="a" src="{escape(image_url)}" alt="">' if image_url else '<span class="a"></span>'
    html = PAGE.format(title=escape(title), desc=escape(desc), eyebrow=escape(eyebrow), meta=escape(meta), url=escape(url), open=escape(open_url),
                       cta=escape(cta), img_meta=img_meta, img_tag=img_tag, card="summary_large_image" if image_url else "summary")
    resp = HttpResponse(html, content_type="text/html; charset=utf-8")
    resp["Cache-Control"] = "public, max-age=300"
    resp["X-Content-Type-Options"] = "nosniff"
    resp["Content-Security-Policy"] = "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    return resp


def public_news(pk):
    n = News.objects.filter(pk=pk, status="publie").first()
    if not n:
        raise Http404
    return n


def public_activity(code):
    from paiements.models import Activity
    a = Activity.objects.filter(code=str(code).upper()).exclude(state="cancelled").first()
    if not a:
        raise Http404
    return a


class PublicNewsView(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request, pk):
        n = public_news(pk)
        img = request.build_absolute_uri(f"/api/partage/n/{n.id}/image/") if n.cover else ""
        return render_page(request, title=n.title, desc=n.excerpt, eyebrow=CATEGORIES.get(n.category, "Actualité"),
                           meta=f"Publié le {timezone.localtime(n.published_at):%d/%m/%Y}" if n.published_at else "",
                           open_url=f"/app.html#/actualites?id=sn-{n.id}", cta="Répondre au sondage" if n.category == "sondage" else "Lire sur STEP-Up", image_url=img)


class PublicActivityView(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request, code):
        a = public_activity(code)
        img = request.build_absolute_uri(f"/api/partage/a/{a.code}/image/") if a.poster else ""
        when = timezone.localtime(a.starts_at).strftime("%d/%m/%Y à %Hh%M") if a.starts_at else ""
        price = "Gratuit" if a.price == 0 else f"{a.price:.0f} {a.currency}"
        return render_page(request, title=a.title, desc=a.description or "Activité de la Coordination STEP-Up.", eyebrow="Activité STEP-Up",
                           meta=" · ".join(x for x in (when, a.place, price) if x), open_url=f"/app.html#/payer/{a.code}",
                           cta="Réserver ma place" if a.price == 0 else "Participer", image_url=img)


class PublicImageView(APIView):
    permission_classes = [permissions.AllowAny]
    authentication_classes = []

    def get(self, request, kind, key):
        if kind == "n":
            n = public_news(key)
            if not n.cover:
                raise Http404
            return image_response(n.cover, n.cover_type, private=False)
        a = public_activity(key)
        if not a.poster:
            raise Http404
        return image_response(a.poster, a.poster_type, private=False)
