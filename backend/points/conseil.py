"""Validation en conseil et points focaux.
Chaque mission, événement, opportunité, récompense ou campagne d'échange porte deux signatures : STEP-Up (super administrateur)
et la coordination de l'université. Proposer vaut signature de son côté ; la seconde signature met en ligne aussitôt."""
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework.response import Response

from accounts.models import Role, User, audit
from universites import espace
from . import services as S
from .models import Ajustement, Budget, Evenement, Mission, Opportunite, PointFocal, Recharge, RegleRecompense, Seance
from sondages.models import Sondage
from .outils import Champs, Gestion, nombre, trouver
from .services import Refus

TYPES = {"mission": (Mission, "Mission", "missions"), "evenement": (Evenement, "Événement", "evenements"), "opportunite": (Opportunite, "Opportunité", "opportunites"),
         "recompense": (RegleRecompense, "Récompense", "recompenses"), "seance": (Seance, "Campagne d’échange", "paiements"),
         "sondage": (Sondage, "Sondage", "sondages")}


def cote(u):
    return "STEPUP" if u.role == Role.SUPERADMIN else "COORD"


def meme(a, b):
    return espace.meme(a, b) or not ((a or "").strip() or (b or "").strip())


def visibles(u, qs, champ="universite"):
    """Le super administrateur voit tout ; une coordination, ce qui est à son université et ce qui est à tout STEP-Up."""
    return qs if cote(u) == "STEPUP" else qs.filter(Q(**{champ: ""}) | espace.filtre(champ, S.portee(u)))


def peut_gerer(u, universite):
    return cote(u) == "STEPUP" or meme(S.portee(u), universite)


def peut_signer(u, universite):
    return cote(u) == "STEPUP" or not universite or meme(S.portee(u), universite)


def exiger(u, universite):
    if not peut_gerer(u, universite):
        raise Refus("Réservé à STEP-Up et à la coordination de cette université" if universite else "Réservé à STEP-Up : votre coordination suit et cosigne", 403)


def a_gerer(modele, pk, message, u):
    o = trouver(modele, pk, message)
    exiger(u, o.universite)
    return o


def universite_choisie(c, u):
    """Une coordination travaille pour son université ; STEP-Up choisit (vide : tous les étudiants)."""
    return c.texte("universite", 160) if cote(u) == "STEPUP" else S.portee(u)


def etudiant_suivi(u, etudiant):
    """Une coordination n'ouvre que les comptes des étudiants de son université."""
    p = S.portee(u) if cote(u) == "COORD" else ""
    if p and not meme(p, etudiant.universite):
        raise Refus("Cet étudiant n’est pas de votre université", 403, {"matricule": "Autre université"})
    return etudiant


def infos(o, u):
    """État du conseil d'un élément, tel que l'utilisateur u le voit."""
    moi, prop = o.accord_stepup_le if cote(u) == "STEPUP" else o.accord_coord_le, o.etat_conseil
    gere = peut_gerer(u, o.universite)
    return {"universite": o.universite, "conseil": prop, "refus_motif": o.refus_motif, "peut_gerer": gere,
            "accords": {"stepup": o.accord_stepup_le and {"nom": S.nom(o.accord_stepup_par), "le": o.accord_stepup_le},
                        "coordination": o.accord_coord_le and {"nom": S.nom(o.accord_coord_par), "le": o.accord_coord_le}},
            "a_proposer": gere and prop in ("BROUILLON", "REFUSE") and getattr(o, "statut", "") != "ANNULEE",
            "a_signer": prop == "PROPOSE" and not moi and peut_signer(u, o.universite)}


def exiger_accord(o):
    if not o.approuve:
        raise Refus("Validez d’abord en conseil : il faut l’accord de STEP-Up et de la coordination de l’université")


SIGNATURES = ("soumis_le", "accord_stepup_par", "accord_stepup_le", "accord_coord_par", "accord_coord_le")


def effacer_signatures(o):
    for k in SIGNATURES:
        setattr(o, k, None)


def signer(o, u):
    c = "stepup" if cote(u) == "STEPUP" else "coord"
    setattr(o, f"accord_{c}_par", u)
    setattr(o, f"accord_{c}_le", timezone.now())


def publier(o, par):
    """Seconde signature posée : l'élément est mis en ligne et les étudiants concernés sont prévenus."""
    from .echanges import offre
    now = timezone.now()
    if isinstance(o, Sondage):  # prévient lui-même les étudiants de sa portée
        from sondages.services import mettre_en_ligne
        return mettre_en_ligne(o, par)
    if isinstance(o, Mission):
        o.statut, o.publiee_le = "OUVERTE", now
        annonce = f"Nouvelle mission : {o.titre}", f"{o.points_base} points à gagner. Inscrivez-vous.", "missions"
    elif isinstance(o, Opportunite):
        o.statut, o.publiee_le = "OUVERTE", now
        annonce = f"Nouvelle opportunité : {o.titre}", o.partenaire or "Consultez les conditions pour postuler.", "opportunites"
    elif isinstance(o, Evenement):
        o.ouvert = True
        annonce = ((f"Événement : {o.titre}", "Voir les tarifs : avec ou sans points.", "payants") if o.type == "PAYANT" else
                   (f"Événement : {o.titre}", f"Présentez votre carte ou votre matricule à l’entrée : +{o.points} point(s).", "points"))
    elif isinstance(o, Seance):
        o.ouverte = True
        annonce = (f"Échange de points : {o.titre}", offre(o), "echanger") if o.beneficiaires == "TOUS" else None
        if o.beneficiaires != "TOUS":
            from .echanges import presents
            S.prevenir(presents(o), f"Échange de points : {o.titre}", offre(o), "#/points?tab=echanger", par)
    else:
        o.statut, o.activee_le, o.arretee_le = "ACTIVE", now, None
        annonce = None
    if annonce:
        S.prevenir_tous(*annonce, par, o.universite)


@transaction.atomic
def agir(request, type, pk, action, motif=""):
    if type not in TYPES:
        raise Refus("Élément inconnu", 404)
    modele, libelle, onglet = TYPES[type]
    o, u = modele.objects.select_for_update().filter(pk=pk).first(), request.user
    if not o or not peut_signer(u, o.universite):
        raise Refus("Élément introuvable", 404)
    autre = "COORD" if cote(u) == "STEPUP" else "STEPUP"
    lien = "#/coord/points?tab=conseil"
    if not getattr(o, "proposable", True):
        raise Refus("Seul un sondage en brouillon, avec des points, passe en conseil")
    if action == "proposer":
        exiger(u, o.universite)
        if o.etat_conseil not in ("BROUILLON", "REFUSE") or getattr(o, "statut", "") == "ANNULEE":
            raise Refus("Déjà proposé au conseil")
        cible = S.responsables(o.universite, autre)
        if not cible:
            raise Refus(f"Désignez d’abord la coordination de « {o.universite} » (onglet Conseil) : elle doit cosigner" if o.universite and autre == "COORD"
                        else "Aucun compte ne peut cosigner pour l’instant")
        effacer_signatures(o)
        o.soumis_le, o.refus_motif = timezone.now(), ""
        signer(o, u)
        S.prevenir(cible, f"À valider en conseil : {o.titre}", f"{libelle} · {o.universite or 'tout STEP-Up'}. Votre accord est attendu.", lien, u)
    elif action == "accorder":
        if not infos(o, u)["a_signer"]:
            raise Refus("Rien à signer : votre côté a déjà donné son accord, ou l’élément n’est pas proposé")
        signer(o, u)
        if o.approuve:
            publier(o, u)
            S.prevenir(S.responsables(o.universite, autre), f"Validé en conseil : {o.titre}", "Les deux accords sont donnés : c’est en ligne.", lien, u)
    elif action == "refuser":
        if o.etat_conseil != "PROPOSE":
            raise Refus("Cet élément n’attend pas de décision")
        if len(motif) < 5:
            raise Refus("Donnez la raison : l’autre côté la recevra", 422, {"motif": "Donnez la raison"})
        effacer_signatures(o)
        o.refus_motif = motif[:300]
        S.prevenir(S.responsables(o.universite, autre), f"À revoir : {o.titre}", motif, lien, u)
    else:
        raise Refus("Action inconnue", 422)
    o.save()
    audit(request, f"Points · conseil : {action}", f"{libelle} « {o.titre} »", " · ".join(x for x in (o.universite, motif) if x))
    if modele is RegleRecompense and action == "accorder" and o.approuve:
        S.appliquer_regles(regle=o)
    return o


class ConseilView(Gestion):
    """Tout ce qui attend une signature, des deux côtés, budgets et demandes de points compris."""

    def get(self, request):
        u, out = request.user, []
        for type, (modele, libelle, onglet) in TYPES.items():
            for o in visibles(u, modele.objects.filter(soumis_le__isnull=False)).filter(Q(accord_stepup_le=None) | Q(accord_coord_le=None)):
                out.append({"type": type, "libelle": libelle, "id": o.pk, "titre": o.titre, "detail": detail(o), "le": o.soumis_le, **infos(o, u)})
        ici = cote(u) == "STEPUP"
        for b in visibles(u, Budget.objects.filter(statut="A_CONFIRMER")):
            out.append({"type": "budget", "libelle": "Budget de points", "id": b.pk, "titre": b.nom, "detail": f"{b.total_points or 'Sans plafond'} points", "le": b.cree_le,
                        "universite": b.universite, "a_signer": ici, "par": S.nom(b.demande_par)})
        for r in visibles(u, Recharge.objects.filter(statut="EN_ATTENTE").select_related("budget"), "budget__universite"):
            out.append({"type": "recharge", "libelle": "Demande de points", "id": r.pk, "budget": r.budget_id, "titre": r.budget.nom, "detail": f"+{r.points} points. {r.motif}",
                        "le": r.demande_le, "universite": r.budget.universite, "a_signer": ici, "par": S.nom(r.demande_par)})
        for j in Ajustement.objects.filter(statut="EN_ATTENTE").select_related("membre", "demande_par"):
            if peut_signer(u, j.membre.universite):
                out.append({"type": "ajustement", "libelle": "Ajustement", "id": j.pk, "titre": S.nom(j.membre), "detail": f"{j.points:+d} points. {j.motif}", "le": j.demande_le,
                            "universite": j.membre.universite, "a_signer": bool(j.demande_par) and cote(j.demande_par) != cote(u), "par": S.nom(j.demande_par)})
        return Response(sorted(out, key=lambda x: (not x["a_signer"], x["le"])))


def detail(o):
    from .echanges import fc, offre
    if isinstance(o, Mission):
        return f"{o.points_base} points · {o.places or 'places libres'}{' places' if o.places else ''}"
    if isinstance(o, Evenement):
        return f"Entrée : {o.points} points + {fc(o.reste_argent)}" + (f", ou {fc(o.prix_argent)}" if o.prix_argent is not None else "") if o.type == "PAYANT" else f"+{o.points} points par présent"
    if isinstance(o, Seance):
        source = o.mission or o.evenement
        return f"{offre(o)} · enveloppe {fc(o.budget or 0)}" + (f" · présents : {source.titre}" if source else "")
    if isinstance(o, Sondage):
        from sondages.services import scope_label
        return f"{o.points} points par réponse · {o.questions.count()} question(s) · {scope_label(o)}"
    if isinstance(o, Opportunite):
        return f"{o.mise} points en réserve · minimum {o.seuil}"
    return f"{o.seuil} {S.CONDITIONS[o.condition]} = {o.points} points"


class ActionConseilView(Gestion):
    def post(self, request, type, pk):
        o = agir(request, type, pk, str(request.data.get("action") or ""), str(request.data.get("motif") or "").strip())
        return Response(infos(o, request.user))


class FocauxView(Gestion):
    """Coordination de chaque université (point focal). Désignée par le super administrateur."""

    def get(self, request):
        u = request.user
        noms = {}
        for n in list(User.objects.filter(role=Role.ETUDIANT).exclude(universite="").values_list("universite", flat=True).distinct()) + list(
                PointFocal.objects.values_list("universite", flat=True)):
            noms.setdefault(n.strip().casefold(), n.strip())
        focaux = [{"id": f.pk, "compte": f.compte_id, "nom": S.nom(f.compte), "universite": f.universite, "le": f.designe_le} for f in PointFocal.objects.select_related("compte")]
        if cote(u) == "COORD":
            return Response({"universites": [S.portee(u)] if S.portee(u) else [], "focaux": [f for f in focaux if meme(f["universite"], S.portee(u))], "comptes": []})
        comptes = User.objects.filter(role=Role.COORDINATION, team_of=None)
        return Response({"universites": sorted(noms.values()), "focaux": focaux, "comptes": [{"id": x.pk, "nom": S.nom(x), "email": x.email} for x in comptes]})

    def post(self, request):
        reserve_stepup(request.user)
        c = Champs(request.data)
        universite = c.texte("universite", 160, 3, "Choisissez l’université")
        compte = User.objects.filter(pk=nombre(c.d.get("compte")) or 0, role=Role.COORDINATION, team_of=None).first()
        if not compte:
            c.erreur("compte", "Choisissez un compte de coordination")
        c.fin()
        PointFocal.objects.update_or_create(compte=compte, defaults={"universite": universite, "designe_par": request.user, "designe_le": timezone.now()})
        audit(request, "Points · coordination désignée", compte, universite)
        S.prevenir([compte], "Vous êtes le point focal de STEP-Up", f"{universite} : vous proposez, cosignez et suivez les points.", "#/coord/points?tab=conseil", request.user)
        return self.get(request)

    def delete(self, request):
        reserve_stepup(request.user)
        f = trouver(PointFocal, nombre(request.query_params.get("id")) or 0, "Coordination introuvable")
        audit(request, "Points · coordination retirée", f.compte, f.universite)
        f.delete()
        return self.get(request)


def reserve_stepup(u):
    if cote(u) != "STEPUP":
        raise Refus("Réservé au super administrateur de STEP-Up", 403)
