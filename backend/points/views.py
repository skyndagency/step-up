"""API des points : espace du membre, administration (missions, événements, informations, récompenses, ajustements), contrôle d'entrée."""
from django.db import transaction
from django.db.models import Count, F, Q, Sum
from django.utils import timezone
from rest_framework import status
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from accounts import team
from accounts.models import Role, User
from accounts.permissions import IsActive, IsEtudiant
from universites import espace
from . import conseil as K
from . import services as S
from .models import (CATEGORIES, DEVISE, FIABILITES, NIVEAUX, NOTES, Ajustement, Attente, Evenement, Information, Mission, MissionParticipant, Mouvement,
                     Parametre, Pointage, Profil, RegleRecompense)
from .outils import Champs, Controle, Gestion, Membre, ids, nombre, trouver
from .services import Refus

CREE = status.HTTP_201_CREATED


def frein(scope):
    return {"throttle_classes": [ScopedRateThrottle], "throttle_scope": scope}


class MoiView(APIView):
    """Droits du compte connecté, monnaie et niveaux : premier appel des écrans."""
    permission_classes = [IsActive]

    def get(self, request):
        u, g = request.user, None
        if u.role in (Role.COORDINATION, Role.SUPERADMIN):
            admin, scan = team.can(u, "coord.points.view"), team.can(u, "coord.points.scan")
            if admin or scan:
                g = {"id": u.id, "nom": S.nom(u), "admin": admin, "super": u.role == Role.SUPERADMIN and team.can(u, "admin.points.budget"), "controle": scan,
                     "gerer": team.can(u, "coord.points.manage"), "cote": K.cote(u), "universite": S.portee(u) if K.cote(u) == "COORD" else ""}
        m = {"nom": S.nom(u), "matricule": S.matricule(u), "statut": S.statut_membre(u)} if u.role == Role.ETUDIANT else None
        return Response({"devise": DEVISE, "niveaux": NIVEAUX, "membre": m, "gestionnaire": g})


# ─────────────── Espace du membre ───────────────

def pour(u):
    """Ce qui concerne un étudiant : son université, ou tout STEP-Up."""
    return Q(universite="") | espace.filtre("universite", u.universite)


def historique(u, avec_auteur=False):
    return [{"id": m.id, "type": m.type, "points": m.points, "motif": m.motif, "cree_le": m.cree_le,
             **({"par_nom": S.nom(m.par), "projet": m.budget.nom if m.budget else None} if avec_auteur else {})}
            for m in Mouvement.objects.filter(membre=u).select_related("budget", "par").order_by("-cree_le", "-id")[:300]]


class PointsView(Membre):
    def get(self, request):
        u = request.user
        p = S.profil(u)
        return Response({**S.compte(u), "detail_score": S.detail_score(u), "niveaux": NIVEAUX, "historique": historique(u),
                         "matricule": S.matricule(u), "parrain": S.nom(p.parrain), "filleuls": u.points_filleuls.count(),
                         "attentes": [{"id": a.id, "points": a.points, "motif": a.motif, "cree_le": a.cree_le} for a in Attente.objects.filter(membre=u, verse_le=None).order_by("cree_le")[:100]]})


class InvitationsView(Membre):
    """Mes camarades invités : points rouges, verts, versés, et mon code d'invitation."""

    def get(self, request):
        return Response(S.invitations(request.user))


class RattacherView(APIView):
    """POST {code} (lien d'invitation) ou {matricule} : qui m'a fait connaître STEP-Up. Ouvert dès l'inscription, avant la validation."""
    permission_classes = [IsEtudiant]
    throttle_classes, throttle_scope = [ScopedRateThrottle], "payment"

    def post(self, request):
        code = str(request.data.get("code") or "").strip().upper()
        p = Profil.objects.filter(code=code).select_related("user").first() if code else None
        S.rattacher(request.user, p.user if p else None if code else S.par_code(request.data.get("matricule")))
        return Response({"parrain": S.nom(S.profil(request.user).parrain)})


class InvitationPubliqueView(APIView):
    """Page d'inscription ouverte par un lien d'invitation : prénom de la personne qui invite, rien d'autre."""
    permission_classes, authentication_classes = [AllowAny], []
    throttle_classes, throttle_scope = [ScopedRateThrottle], "scan"

    def get(self, request, code):
        p = Profil.objects.filter(code=code.upper()).select_related("user").first()
        if not p or not S.est_valide(p.user):
            raise Refus("Cette invitation n’est plus valable", 404)
        return Response({"prenom": S.prenom(p.user)})


def mission_membre(m, p):
    return {"id": m.id, "titre": m.titre, "description": m.description, "lieu": m.lieu, "date_debut": m.date_debut, "date_fin": m.date_fin, "places": m.places,
            "points_base": m.points_base, "statut": m.statut, "mon_statut": p.statut if p else None, "ma_note": (p.note or None) if p else None,
            "mes_points": p.points if p else None}


class MissionsMembreView(Membre):
    def get(self, request):
        miennes = {p.mission_id: p for p in MissionParticipant.objects.filter(membre=request.user)}
        qs = Mission.objects.filter((Q(statut__in=["OUVERTE", "FERMEE"]) & pour(request.user)) | Q(pk__in=miennes)).exclude(statut="BROUILLON")
        L = sorted(qs.order_by(F("date_debut").asc(nulls_last=True), "-id")[:100], key=lambda m: m.statut != "OUVERTE")
        return Response([mission_membre(m, miennes.get(m.id)) for m in L])


class ParticiperView(Membre):
    def post(self, request, pk):
        m = trouver(Mission, pk, "Mission introuvable")
        if not S.concerne(m, request.user):
            raise Refus("Mission introuvable", 404)
        if m.statut != "OUVERTE":
            raise Refus("Les inscriptions à cette mission sont fermées")
        p, cree = MissionParticipant.objects.get_or_create(mission=m, membre=request.user)
        if not cree and p.statut == "RETIRE":
            p.statut, p.inscrit_le = "INSCRIT", timezone.now()
            p.save(update_fields=["statut", "inscrit_le"])
            cree = True
        if cree:
            S.prevenir(S.responsables(m.universite), f"Mission : {m.titre}", f"{S.nom(request.user)} s’est inscrit(e).", "#/coord/points?tab=missions", request.user)
        return Response(mission_membre(m, p), status=CREE)

    def delete(self, request, pk):
        if not MissionParticipant.objects.filter(mission=pk, membre=request.user, statut="INSCRIT").update(statut="RETIRE"):
            raise Refus("Vous ne pouvez plus vous retirer : l’administration a déjà décidé")
        return Response({"ok": True})


class EvenementsPayantsView(Membre):
    def get(self, request):
        u, solde = request.user, S.compte(request.user)["solde"]
        miens = set(Pointage.objects.filter(membre=u).values_list("evenement_id", flat=True))
        qs = Evenement.objects.filter(type="PAYANT").filter((Q(ouvert=True) & pour(u)) | Q(pk__in=miens)).annotate(n=Count("pointages"))
        return Response({"solde": solde, "evenements": [
            {"id": e.id, "titre": e.titre, "lieu": e.lieu, "date_evt": e.date_evt, "heure": e.heure, "categorie": e.categorie,
             "description": e.description, "places": e.places, "ouvert": e.ouvert, "inscrits": e.n, "participe": e.id in miens, "tarifs": S.tarifs(e, solde)}
            for e in qs.order_by("-ouvert", F("date_evt").asc(nulls_last=True), "-id")[:100]]})


# ─────────────── Missions (administration) ───────────────

def champs_mission(data, u, m=None):
    c = Champs(data, **({k: getattr(m, k) for k in ("titre", "description", "lieu", "date_debut", "date_fin", "places", "points_base", "universite")} if m else {}))
    f = {"titre": c.texte("titre", 150, 3, "Titre trop court"), "description": c.texte("description", 4000), "lieu": c.texte("lieu", 200),
         "points_base": c.entier("points_base", 1, 10000, "Entre 1 et 10 000 points", requis=True),
         "places": c.entier("places", 1, msg="Nombre de places invalide"), "universite": K.universite_choisie(c, u)}
    f["date_debut"], f["date_fin"] = c.periode("date_debut", "date_fin")
    c.fin()
    return f


def mission(m, u):
    a = m.participants.aggregate(i=Count("id", filter=~Q(statut="RETIRE")), r=Count("id", filter=Q(statut="RETENU")), n=Count("id", filter=~Q(note="")))
    return {**{k: getattr(m, k) for k in ("id", "titre", "description", "lieu", "date_debut", "date_fin", "places", "points_base", "statut", "cree_le")},
            **K.infos(m, u), "inscrits": a["i"], "retenus": a["r"], "notes": a["n"], "points_verses": m.mouvements.aggregate(s=Sum("points"))["s"] or 0}


class MissionsView(Gestion):
    def get(self, request):
        L = sorted(K.visibles(request.user, Mission.objects).order_by("-cree_le")[:300], key=lambda m: m.statut not in ("OUVERTE", "FERMEE"))
        return Response([mission(m, request.user) for m in L])

    def post(self, request):
        return Response(mission(Mission.objects.create(cree_par=request.user, **champs_mission(request.data, request.user)), request.user), status=CREE)


def reviser(o, f, figes):
    """Modifie un élément. Validé en conseil : ses points et ses conditions ne changent plus. Encore en discussion : à proposer de nouveau."""
    if o.approuve:
        if any(f[k] != getattr(o, k) for k in figes):
            raise Refus("Validé en conseil : les points et les conditions ne changent plus. Annulez, puis proposez un nouvel élément.")
    else:
        K.effacer_signatures(o)
    for k, v in f.items():
        setattr(o, k, v)
    o.save()


TRANSITIONS = {"BROUILLON": ["OUVERTE", "ANNULEE"], "OUVERTE": ["FERMEE", "ANNULEE"], "FERMEE": ["OUVERTE", "TERMINEE", "ANNULEE"]}


class MissionView(Gestion):
    def patch(self, request, pk):
        m = K.a_gerer(Mission, pk, "Mission introuvable", request.user)
        s = request.data.get("statut")
        if s and s != m.statut:
            if s not in TRANSITIONS.get(m.statut, []):
                raise Refus(f"Passage impossible de {m.statut} à {s}")
            if s == "OUVERTE":
                K.exiger_accord(m)
            m.statut = s
            if s == "TERMINEE":
                m.terminee_le = timezone.now()
            m.save()
            return Response(mission(m, request.user))
        if m.statut in ("TERMINEE", "ANNULEE"):
            raise Refus("Mission terminée ou annulée : elle ne se modifie plus")
        f = champs_mission(request.data, request.user, m)
        reviser(m, f, ("points_base", "places", "universite"))
        return Response(mission(m, request.user))


class ParticipantsView(Gestion):
    def get(self, request, pk):
        K.a_gerer(Mission, pk, "Mission introuvable", request.user)
        soldes = dict(Mouvement.objects.filter(membre__points_missions__mission=pk).values_list("membre").annotate(Sum("points")))
        return Response([{"membre_id": p.membre_id, "matricule": S.matricule(p.membre), "nom": S.nom(p.membre), "telephone": p.membre.telephone,
                          "statut": p.statut, "note": p.note or None, "points": p.points, "solde": soldes.get(p.membre_id, 0), "inscrit_le": p.inscrit_le}
                         for p in MissionParticipant.objects.filter(mission=pk).exclude(statut="RETIRE").select_related("membre").order_by("statut", "inscrit_le")])


class DecisionMissionView(Gestion):
    """Choix des participants : RETENU ou NON_RETENU (avant la fin de la mission)."""

    def post(self, request, pk):
        s, choisis = request.data.get("statut"), ids(request.data.get("membres"))
        if s not in ("RETENU", "NON_RETENU") or not choisis:
            raise Refus("Choisissez des participants et une décision", 400)
        with transaction.atomic():
            m = Mission.objects.select_for_update().filter(pk=pk).first()
            if not m:
                raise Refus("Mission introuvable", 404)
            K.exiger(request.user, m.universite)
            if m.statut not in ("OUVERTE", "FERMEE"):
                raise Refus("Mission terminée, annulée ou pas encore publiée")
            # Un participant qui s'est retiré ou qui est déjà noté ne change plus : il ne compte pas dans la demande.
            qs = m.participants.filter(membre__in=choisis, note="").exclude(statut="RETIRE")
            faits = [p.membre for p in qs.select_related("membre")]
            if s == "RETENU" and m.places:
                deja = m.participants.filter(statut="RETENU").exclude(membre__in=faits).count()
                if deja + len(faits) > m.places:
                    raise Refus(f"Trop de participants retenus : {m.places} place(s), {deja} déjà retenu(s)")
            m.participants.filter(membre__in=faits).update(statut=s, decide_le=timezone.now())
            S.prevenir(faits, f"Mission : {m.titre}", "Vous êtes retenu(e) pour cette mission." if s == "RETENU" else "Vous n’êtes pas retenu(e) cette fois.",
                       "#/points?tab=missions", request.user)
        return Response({"faits": len(faits)})


class NotesMissionView(Gestion):
    """Points = base × note. Une note se corrige : la différence est écrite au grand livre."""

    def post(self, request, pk):
        L = request.data.get("notes")
        notes = {nombre(n.get("membre")): n["note"] for n in (L if isinstance(L, list) else [])[:2000]
                 if isinstance(n, dict) and isinstance(n.get("note"), str) and n["note"] in NOTES and nombre(n.get("membre"))}
        if not notes:
            raise Refus("Aucune note valable", 400)
        m = K.a_gerer(Mission, pk, "Mission introuvable", request.user)
        if m.statut not in ("OUVERTE", "FERMEE", "TERMINEE"):
            raise Refus("Mission pas encore publiée ou annulée")
        faits, refus = [], []
        for uid, note in notes.items():
            try:
                faits.append(self.noter(m, uid, note, request.user))
            except Refus as x:
                refus.append({"membre": uid, "motif": x.message})
        for u in faits:
            S.apres_activite(u)
        return Response({"faits": len(faits), "refus": refus})

    @transaction.atomic
    def noter(self, m, uid, note, par):
        p = MissionParticipant.objects.filter(mission=m, membre=uid).select_related("membre").first()
        if not p or p.statut != "RETENU":
            raise Refus("Pas retenu(e) pour cette mission")
        S.verrouiller(p.membre)
        p.refresh_from_db(fields=["note", "points"])
        pts, ancienne = S.arrondi(m.points_base * NOTES[note]), p.note
        # Des points encore en attente de budget sont remplacés par la nouvelle note.
        Attente.objects.filter(membre=p.membre, verse_le=None, type="MISSION", details__mission_id=m.pk).delete()
        deja = m.mouvements.filter(membre=p.membre, type="MISSION").aggregate(s=Sum("points"))["s"] or 0
        motif = (f"Mission « {m.titre} » : note corrigée ({ancienne.lower()} → {note.lower()})" if ancienne
                 else f"Mission « {m.titre} » : {note.lower()} ({m.points_base} × {str(NOTES[note]).replace('.', ',')})")
        l = S.ecrire(p.membre, "MISSION", pts - deja, motif, universite=m.universite, mission=m, par=par)
        # Points réellement donnés : un plafond du membre peut les réduire.
        p.note, p.points, p.note_le = note, deja + (l.points if l else 0), timezone.now()
        p.save(update_fields=["note", "points", "note_le"])
        return p.membre


# ─────────────── Informations, événements ───────────────

def membre_du_matricule(v, par):
    u = S.par_code(v)
    if not u:
        raise Refus("Aucun membre avec ce matricule", 404, {"matricule": "Matricule inconnu"})
    return K.etudiant_suivi(par, u)


class InformationsView(Gestion):
    def get(self, request):
        qs = Information.objects.select_related("membre", "evalue_par").annotate(p=Sum("mouvements__points"))
        if S.portee(request.user) and K.cote(request.user) == "COORD":
            qs = qs.filter(espace.filtre("membre__universite", S.portee(request.user)))
        return Response([{"id": i.id, "reference": i.reference, "matricule": S.matricule(i.membre), "nom": S.nom(i.membre), "fiabilite": i.fiabilite,
                          "importance": i.importance, "par_nom": S.nom(i.evalue_par), "evalue_le": i.evalue_le, "points": i.p or 0}
                         for i in qs.order_by(F("evalue_le").desc(nulls_last=True))[:300]])

    def post(self, request):
        d = request.data
        u = membre_du_matricule(d.get("matricule"), request.user)
        if not S.est_valide(u):
            raise Refus("Compte pas validé (ou suspendu)")
        fiab = d.get("fiabilite")
        return Response(S.evaluer_information(u, d.get("reference"), fiab if isinstance(fiab, str) and fiab in FIABILITES else "", nombre(d.get("importance") or 1), request.user,
                                              S.portee(request.user) if K.cote(request.user) == "COORD" else ""))


def evenement(e, u):
    a = e.pointages.aggregate(n=Count("id"), p=Sum("points"), m=Sum("montant"))
    return {**{k: getattr(e, k) for k in ("id", "titre", "type", "categorie", "lieu", "date_evt", "heure", "description", "points", "prix_argent", "reste_argent", "places", "ouvert")},
            **K.infos(e, u), "argent_recu": a["m"] or 0,
            "activite": e.activite_id, "activite_titre": e.activite.title if e.activite else None, "presents": a["n"], "points_total": a["p"] or 0}


class EvenementsView(Gestion):
    def get(self, request):
        return Response([evenement(e, request.user) for e in K.visibles(request.user, Evenement.objects).select_related("activite").order_by("-ouvert", F("date_evt").desc(nulls_last=True), "-id")[:300]])

    def post(self, request):
        from paiements.models import Activity
        c = Champs(request.data)
        payant = c.d.get("type") == "PAYANT"
        maxi = 100000 if payant else 1000
        f = {"type": "PAYANT" if payant else "PRESENCE", "titre": c.texte("titre", 150, 3, "Titre trop court"),
             "points": c.entier("points", 1, maxi, f"Entre 1 et {maxi:,} points".replace(",", " "), requis=True),
             "places": c.entier("places", 1, msg="Nombre de places invalide"), "categorie": c.choix("categorie", CATEGORIES, "AUTRE"),
             "lieu": c.texte("lieu", 200), "description": c.texte("description", 2000), "date_evt": c.date("date_evt"), "heure": c.heure("heure"), "universite": K.universite_choisie(c, request.user)}
        if payant:
            f["reste_argent"] = c.entier("reste_argent", 0, msg="Montant invalide", defaut=0)
            f["prix_argent"] = c.entier("prix_argent", 1, msg="Montant invalide")
            if f["prix_argent"] is not None and f["reste_argent"] >= f["prix_argent"]:
                c.erreur("reste_argent", "Avec des points, l’étudiant doit payer moins que le plein tarif")
        a = c.entier("activite", 1, msg="Activité inconnue")
        if a and not payant:
            f["activite"] = Activity.objects.filter(pk=a).exclude(kind="carte").first()
            if not f["activite"]:
                c.erreur("activite", "Activité inconnue")
        c.fin()
        e = Evenement.objects.create(cree_par=request.user, **f)
        return Response(evenement(e, request.user), status=CREE)


class EvenementView(Gestion):
    def patch(self, request, pk):
        e = K.a_gerer(Evenement, pk, "Événement introuvable", request.user)
        if request.data.get("ouvert") is True:
            K.exiger_accord(e)
        e.ouvert = request.data.get("ouvert") is True
        e.save(update_fields=["ouvert"])
        return Response(evenement(e, request.user))


class ActivitesView(Gestion):
    """Activités STEP-Up qu'un événement peut suivre (présence comptée au scan du billet)."""

    def get(self, request):
        from paiements.models import Activity
        qs = Activity.objects.exclude(state="cancelled").exclude(kind="carte").order_by("-id")[:200]
        return Response([{"id": a.id, "titre": a.title, "date": a.starts_at} for a in qs])


# ─────────────── Compte d'un membre, ajustements, réglages ───────────────

def fiche(u):
    return {"id": u.id, "matricule": S.matricule(u), "nom": S.nom(u), "statut": S.statut_membre(u), "photo_url": photo(u)}


def photo(u):
    """Photo de la carte de membre, sinon photo de profil, pour vérifier la personne à l'entrée ou au guichet."""
    from accounts.photo import adresse
    profil = adresse(u, api=True) or None
    if not hasattr(u, "member_card"):
        return profil
    from cv.services import for_application
    cv = for_application(u) or {}
    return cv.get("passport_photo_url") if cv.get("passport_photo_url") and cv.get("show_passport_photo", True) else profil


class CompteMembreView(Gestion):
    def get(self, request):
        u = membre_du_matricule(request.query_params.get("matricule"), request.user)
        return Response({"fiche": fiche(u), **S.compte(u), "detail_score": S.detail_score(u), "historique": historique(u, True)})


def ajustement(j, u):
    return {"a_signer": j.statut == "EN_ATTENTE" and bool(j.demande_par) and K.cote(j.demande_par) != K.cote(u), "id": j.id, "matricule": S.matricule(j.membre), "nom": S.nom(j.membre), "points": j.points, "motif": j.motif, "statut": j.statut,
            "demande_par": j.demande_par_id, "demande_par_nom": S.nom(j.demande_par), "demande_le": j.demande_le, "traite_par_nom": S.nom(j.traite_par), "traite_le": j.traite_le}


class AjustementsView(Gestion):
    def get(self, request):
        L = Ajustement.objects.select_related("membre", "demande_par", "traite_par").order_by("-demande_le")[:300]
        L = [j for j in L if K.peut_signer(request.user, j.membre.universite)]
        return Response([ajustement(j, request.user) for j in sorted(L, key=lambda j: j.statut != "EN_ATTENTE")])

    def post(self, request):
        c = Champs(request.data)
        u, moi = membre_du_matricule(c.d.get("matricule"), request.user), K.cote(request.user)
        universite = S.portee(request.user) if moi == "COORD" else ""
        points = c.entier("points", -100000, 100000, "Nombre de points invalide", requis=True)
        if points == 0:
            c.erreur("points", "Nombre de points invalide")
        motif = c.texte("motif", 300, 5, "Donnez le motif")
        c.fin()
        seuil = S.param("seuil_double_validation")
        if abs(points) > seuil:
            j = Ajustement.objects.create(membre=u, universite=universite, points=points, motif=motif, demande_par=request.user)
            S.prevenir(S.responsables(u.universite, "COORD" if moi == "STEPUP" else "STEPUP"), "Ajustement de points à valider",
                       f"{'+' if points > 0 else ''}{points} points pour {S.nom(u)}", "#/coord/points?tab=ajustements", request.user)
            return Response({**ajustement(j, request.user), "attente": True, "message": f"Plus de {seuil} points : " + ("la coordination de l’université" if moi == "STEPUP" else "STEP-Up") + " doit valider."}, status=202)
        with transaction.atomic():
            pts = S.retrait_plafonne(u, points) if points < 0 else points
            j = Ajustement.objects.create(membre=u, universite=universite, points=pts or points, motif=motif, statut="VALIDE", demande_par=request.user,
                                          traite_par=request.user, traite_le=timezone.now())
            S.ecrire(u, "AJUSTEMENT", pts, motif, universite=universite, par=request.user, valide_par=request.user)
        return Response(ajustement(j, request.user), status=CREE)


class DecisionAjustementView(Gestion):
    def post(self, request, pk):
        valider = request.data.get("valider") is True
        with transaction.atomic():
            j = Ajustement.objects.select_for_update().filter(pk=pk).first()
            if not j:
                raise Refus("Ajustement introuvable", 404)
            if not j.demande_par or K.cote(j.demande_par) == K.cote(request.user) or not K.peut_signer(request.user, j.membre.universite):
                raise Refus("L’autre côté (STEP-Up ou la coordination de l’université) doit valider cette demande", 403)
            if not Ajustement.objects.filter(pk=pk, statut="EN_ATTENTE").update(statut="VALIDE" if valider else "REFUSE", traite_par=request.user, traite_le=timezone.now()):
                raise Refus("Déjà traité")
            if valider:
                pts = S.retrait_plafonne(j.membre, j.points) if j.points < 0 else j.points
                S.ecrire(j.membre, "AJUSTEMENT", pts, j.motif, universite=j.universite, par=j.demande_par, valide_par=request.user)
        return Response({"ok": True})


class ParametresView(Gestion):
    def get(self, request):
        return Response({k: S.param(k) for k in S.PARAMS})

    def put(self, request):
        K.reserve_stepup(request.user)
        c = Champs(request.data)
        v = {k: c.entier(k, 0, 100000, "Valeur invalide", requis=True) for k in S.PARAMS if k in c.d}
        c.fin()
        for k, n in v.items():
            Parametre.objects.update_or_create(pk=k, defaults={"valeur": str(n)})
        return self.get(request)


# ─────────────── Récompenses ───────────────

def recompense(r, u):
    a = r.mouvements.aggregate(n=Count("id"), p=Sum("points"))
    return {**{k: getattr(r, k) for k in ("id", "titre", "condition", "seuil", "points", "statut")}, **K.infos(r, u), "beneficiaires": a["n"], "points_verses": a["p"] or 0}


class ReglesView(Gestion):
    def get(self, request):
        return Response([recompense(r, request.user) for r in sorted(K.visibles(request.user, RegleRecompense.objects).order_by("-cree_le"), key=lambda r: r.statut != "ACTIVE")])

    def post(self, request):
        c = Champs(request.data)
        f = {"titre": c.texte("titre", 150, 3, "Titre trop court"), "condition": c.choix("condition", S.CONDITIONS, ""),
             "seuil": c.entier("seuil", 1, 10000, requis=True), "points": c.entier("points", 1, 100000, "Points invalides", requis=True), "universite": K.universite_choisie(c, request.user)}
        if not f["condition"]:
            c.erreur("condition", "Condition inconnue")
        c.fin()
        return Response(recompense(RegleRecompense.objects.create(cree_par=request.user, **f), request.user), status=CREE)


class ApercuRegleView(Gestion):
    """Avant d'activer : combien de membres remplissent déjà la condition, combien de points seront versés."""

    def get(self, request, pk):
        r = trouver(RegleRecompense, pk, "Règle introuvable")
        n = S.a_recompenser(r).count()
        return Response({"membres": n, "points": n * r.points})


class ActionRegleView(Gestion):
    def post(self, request, pk, action):
        r = K.a_gerer(RegleRecompense, pk, "Règle introuvable", request.user)
        if action == "activer":
            K.exiger_accord(r)
            if r.statut == "ACTIVE":
                raise Refus("Règle déjà active")
            r.statut, r.arretee_le = "ACTIVE", None
        else:
            if r.statut != "ACTIVE":
                raise Refus("Cette règle n’est pas active")
            r.statut, r.arretee_le = "ARRETEE", timezone.now()
        r.save()
        verses = S.appliquer_regles(regle=r) if action == "activer" else 0
        return Response({**recompense(r, request.user), "verses": verses})


class PaliersView(Gestion):
    def get(self, request):
        return Response({"paliers": S.paliers()})

    def put(self, request):
        K.reserve_stepup(request.user)
        p = S.lire_paliers(request.data.get("paliers"))[:50]
        if not p:
            raise Refus("Donnez au moins un palier (ex. 5, 10, 25, 50, 100)", 422)
        Parametre.objects.update_or_create(pk="paliers", defaults={"valeur": ",".join(map(str, p))})
        return Response({"paliers": p})


# ─────────────── Contrôle d'entrée ───────────────

class ControleEvenementsView(Controle):
    def get(self, request):
        qs = K.visibles(request.user, Evenement.objects.filter(ouvert=True)).select_related("activite").order_by(F("date_evt").desc(nulls_last=True), "-id")
        return Response([evenement(e, request.user) for e in qs])


class ChercherView(Controle):
    """Carte scannée ou matricule tapé → photo, nom, solde ; rien n'est encore enregistré."""
    throttle_classes, throttle_scope = [ScopedRateThrottle], "scan"

    def post(self, request):
        d = request.data
        if not str(d.get("code") or "").strip():
            raise Refus("Scannez une carte ou tapez un matricule", 400)
        u = S.par_code(d.get("code"))
        if not u:
            raise Refus("Aucun membre avec cette carte ou ce matricule", 404)
        e = Evenement.objects.filter(pk=nombre(d.get("evenement")) or 0).first()
        x = S.compte(u)
        payant = {"tarifs": S.tarifs(e, x["solde"])} if e and e.type == "PAYANT" else None
        return Response({**fiche(u), "solde": x["solde"], "niveau": x["niveau"], "deja": bool(e and e.pointages.filter(membre=u).exists()),
                         "moyen": "CARTE" if d.get("moyen") == "CARTE" else "MATRICULE", "payant": payant})


class PointerView(Controle):
    throttle_classes, throttle_scope = [ScopedRateThrottle], "scan"

    def post(self, request):
        d = request.data
        u = User.objects.filter(pk=nombre(d.get("membre")) or 0, role=Role.ETUDIANT).first()
        if not u:
            raise Refus("Membre introuvable", 404)
        e = K.visibles(request.user, Evenement.objects.filter(pk=nombre(d.get("evenement")) or 0)).first()
        if not e:
            raise Refus("Événement introuvable", 404)
        r = S.pointer(e.pk, u, request.user, "CARTE" if d.get("moyen") == "CARTE" else "MATRICULE", "ARGENT" if d.get("tarif") == "ARGENT" else "POINTS")
        return Response({**r, **S.compte(u)}, status=CREE)
