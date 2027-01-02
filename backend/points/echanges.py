"""API des échanges : opportunités (points en réserve) et séances d'échange contre de l'argent (en ligne ou au siège)."""
import re
import secrets

from django.db import IntegrityError, transaction
from django.db.models import Count, F, Q, Sum
from django.utils import timezone
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle

from accounts.models import Role, User
from universites import espace
from . import conseil as K
from . import services as S
from .models import (DEVISE, TYPES_OPPORTUNITE, VENU, Candidature, Conversion, Evenement, Mission, MissionParticipant, Mouvement, Opportunite, Pointage, Seance, SeanceBeneficiaire)
from .outils import Champs, Gestion, Membre, ids, nombre, trouver
from .services import Refus
from .views import CREE, fiche, membre_du_matricule, pour, reviser

ENGAGE = ["EN_ATTENTE", "PAYEE"]


def fc(n):
    return f"{int(n):,} {DEVISE}".replace(",", " ")


# ─────────────── Opportunités : membre ───────────────

def opp_membre(o, c, solde):
    besoin = max(o.seuil, o.mise)
    return {**{k: getattr(o, k) for k in ("id", "titre", "partenaire", "type", "lieu", "description", "date_limite", "places", "seuil", "mise", "statut")},
            "ma_candidature": c.statut if c else None, "ma_mise": c.mise if c else None, "accessible": solde >= besoin, "manque": max(0, besoin - solde)}


class OpportunitesMembreView(Membre):
    def get(self, request):
        solde = S.compte(request.user)["solde"]
        miennes = {c.opportunite_id: c for c in Candidature.objects.filter(membre=request.user)}
        qs = Opportunite.objects.filter((Q(statut__in=["OUVERTE", "FERMEE"]) & pour(request.user)) | Q(pk__in=miennes)).exclude(statut="BROUILLON")
        L = sorted(qs.order_by(F("date_limite").asc(nulls_last=True), "-id")[:100], key=lambda o: o.statut != "OUVERTE")
        return Response({"solde": solde, "opportunites": [opp_membre(o, miennes.get(o.id), solde) for o in L]})


class PostulerView(Membre):
    def post(self, request, pk):
        u = request.user
        with transaction.atomic():
            S.verrouiller(u)
            o = trouver(Opportunite, pk, "Opportunité introuvable")
            if not S.concerne(o, u):
                raise Refus("Opportunité introuvable", 404)
            if o.statut != "OUVERTE":
                raise Refus("Les candidatures sont fermées")
            if o.date_limite and o.date_limite < timezone.localdate():
                raise Refus("La date limite est passée")
            c = Candidature.objects.filter(opportunite=o, membre=u).first()
            if c and c.statut != "RETIREE":
                raise Refus("Vous avez déjà postulé")
            manque = max(o.seuil, o.mise) - S.compte(u)["solde"]
            if manque > 0:
                raise Refus(f"Il vous manque {manque} point(s) pour postuler")
            c = c or Candidature(opportunite=o, membre=u)
            c.statut, c.mise, c.cree_le, c.decide_le, c.decide_par = "EN_COURS", o.mise, timezone.now(), None, None
            c.save()
            S.prevenir(S.responsables(o.universite), f"Opportunité : {o.titre}", f"{S.nom(u)} a postulé.", "#/coord/points?tab=opportunites", u)
        x = S.compte(u)
        return Response({**opp_membre(o, c, x["solde"]), "solde": x["solde"], "reserve": x["reserve"]}, status=CREE)

    def delete(self, request, pk):
        if not Candidature.objects.filter(opportunite=pk, membre=request.user, statut="EN_COURS").update(statut="RETIREE", decide_le=timezone.now()):
            raise Refus("Aucune candidature en cours à retirer")
        return Response({"ok": True})


# ─────────────── Opportunités : administration ───────────────

CHAMPS_OPP = ("titre", "partenaire", "type", "lieu", "description", "date_limite", "places", "seuil", "mise", "universite")


def champs_opportunite(data, u, o=None):
    c = Champs(data, **({k: getattr(o, k) for k in CHAMPS_OPP} if o else {}))
    f = {"titre": c.texte("titre", 150, 3, "Titre trop court"), "partenaire": c.texte("partenaire", 150), "type": c.choix("type", TYPES_OPPORTUNITE, "EMPLOI"),
         "lieu": c.texte("lieu", 200), "description": c.texte("description", 4000), "date_limite": c.date("date_limite"),
         "places": c.entier("places", 1, msg="Nombre de places invalide"), "seuil": c.entier("seuil", 0, 1_000_000, "Minimum invalide", defaut=0),
         "mise": c.entier("mise", 0, 1_000_000, "Points à mettre en réserve invalides", defaut=0),
         "universite": K.universite_choisie(c, u)}
    c.fin()
    return f


def opportunite(o, u):
    a = o.candidatures.aggregate(n=Count("id", filter=Q(statut__in=["EN_COURS", "RETENU", "NON_RETENU"])), e=Count("id", filter=Q(statut="EN_COURS")),
                                 r=Count("id", filter=Q(statut="RETENU")))
    return {"id": o.id, "statut": o.statut, **{k: getattr(o, k) for k in CHAMPS_OPP}, **K.infos(o, u), "candidats": a["n"], "en_cours": a["e"], "retenus": a["r"]}


class OpportunitesView(Gestion):
    def get(self, request):
        L = K.visibles(request.user, Opportunite.objects).order_by("-cree_le")[:300]
        return Response([opportunite(o, request.user) for o in sorted(L, key=lambda o: o.statut not in ("OUVERTE", "FERMEE"))])

    def post(self, request):
        return Response(opportunite(Opportunite.objects.create(cree_par=request.user, **champs_opportunite(request.data, request.user)), request.user), status=CREE)


TRANSITIONS = {"BROUILLON": ["OUVERTE", "ANNULEE"], "OUVERTE": ["FERMEE", "ANNULEE"], "FERMEE": ["OUVERTE", "CLOTUREE", "ANNULEE"]}


class OpportuniteView(Gestion):
    @transaction.atomic
    def patch(self, request, pk):
        o = Opportunite.objects.select_for_update().filter(pk=pk).first()
        if not o:
            raise Refus("Opportunité introuvable", 404)
        K.exiger(request.user, o.universite)
        s = request.data.get("statut")
        if s and s != o.statut:
            if s not in TRANSITIONS.get(o.statut, []):
                raise Refus(f"Passage impossible de {o.statut} à {s}")
            if s == "OUVERTE":
                K.exiger_accord(o)
            if s in ("CLOTUREE", "ANNULEE"):  # les points encore en réserve sont rendus
                o.cloturee_le = timezone.now()
                qs = o.candidatures.filter(statut="EN_COURS")
                touches = [c.membre for c in qs.select_related("membre")]
                qs.update(statut="NON_RETENU" if s == "CLOTUREE" else "ANNULEE", decide_le=timezone.now(), decide_par=request.user)
                S.prevenir(touches, f"Opportunité : {o.titre}", "Vous n’êtes pas retenu(e) : vos points vous sont rendus." if s == "CLOTUREE"
                           else "Opportunité annulée : vos points vous sont rendus.", "#/points?tab=opportunites", request.user)
            o.statut = s
            o.save()
            return Response(opportunite(o, request.user))
        if o.statut in ("CLOTUREE", "ANNULEE"):
            raise Refus("Opportunité clôturée ou annulée : elle ne se modifie plus")
        reviser(o, champs_opportunite(request.data, request.user, o), ("mise", "seuil", "places", "universite"))
        return Response(opportunite(o, request.user))


class CandidatsView(Gestion):
    """Classement : score de performance, puis total gagné."""

    def get(self, request, pk):
        K.a_gerer(Opportunite, pk, "Opportunité introuvable", request.user)
        out = []
        for c in Candidature.objects.filter(opportunite=pk).exclude(statut="RETIREE").select_related("membre"):
            x = S.compte(c.membre)
            out.append({"id": c.id, "membre_id": c.membre_id, "matricule": S.matricule(c.membre), "nom": S.nom(c.membre), "telephone": c.membre.telephone,
                        "statut": c.statut, "mise": c.mise, "cree_le": c.cree_le, "cumul": x["cumul"], "score": x["score"]})
        return Response(sorted(out, key=lambda c: (c["statut"] != "EN_COURS", -c["score"], -c["cumul"], c["cree_le"])))


class DecisionOpportuniteView(Gestion):
    """RETENU : points utilisés. NON_RETENU : points rendus."""

    @transaction.atomic
    def post(self, request, pk):
        s, choisis = request.data.get("statut"), ids(request.data.get("membres"))
        if s not in ("RETENU", "NON_RETENU") or not choisis:
            raise Refus("Choisissez des candidats et une décision", 400)
        o = Opportunite.objects.select_for_update().filter(pk=pk).first()
        if not o:
            raise Refus("Opportunité introuvable", 404)
        K.exiger(request.user, o.universite)
        if o.statut not in ("OUVERTE", "FERMEE"):
            raise Refus("Opportunité pas publiée, clôturée ou annulée")
        L = list(o.candidatures.filter(membre__in=choisis, statut="EN_COURS").select_related("membre"))
        if s == "RETENU" and o.places:
            deja = o.candidatures.filter(statut="RETENU").count()
            if deja + len(L) > o.places:
                raise Refus(f"Trop de candidats retenus : {o.places} place(s), {deja} déjà retenu(s)")
        faits = []
        for c in L:
            S.verrouiller(c.membre)
            if not Candidature.objects.filter(pk=c.pk, statut="EN_COURS").update(statut=s, decide_le=timezone.now(), decide_par=request.user):
                continue
            if s == "RETENU":
                S.ecrire(c.membre, "OPPORTUNITE", -c.mise, f"Retenu(e) : {o.titre}" + (f" ({o.partenaire})" if o.partenaire else ""),
                         cle=f"OPP:{o.pk}:{c.membre_id}", avertir=False, opportunite=o, par=request.user)
            faits.append(c.membre)
        S.prevenir(faits, f"Opportunité : {o.titre}", "Félicitations, vous êtes retenu(e) !" if s == "RETENU" else "Vous n’êtes pas retenu(e) : vos points vous sont rendus.",
                   "#/points?tab=opportunites", request.user)
        return Response({"faits": len(faits)})


# ─────────────── Séances d'échange ───────────────

CHAMPS_SEANCE = ("id", "titre", "mode_echange", "taux", "paquet_points", "paquet_montant", "paquets_max", "min_points", "max_points", "budget", "beneficiaires",
                 "motif_designation", "au_siege", "en_ligne", "lieu", "date_debut", "date_fin", "ouverte")


def seance(s):
    source = s.mission or s.evenement
    return {**{k: getattr(s, k) for k in CHAMPS_SEANCE}, "mission": s.mission_id, "evenement": s.evenement_id, "source": source.titre if source else None, "offre": offre(s)}


def offre(s):
    return f"{s.paquet_points} point(s) contre {fc(s.paquet_montant)}" if s.mode_echange == "PAQUET" else f"1 point contre {fc(s.taux)}"


def presents(s):
    """Personnes à qui la campagne s'adresse (sauf « tous ») : présents de la mission ou de l'événement, ou personnes désignées."""
    if s.beneficiaires == "MISSION":
        q = Q(points_missions__mission=s.mission_id, points_missions__note__in=VENU)
    elif s.beneficiaires == "EVENEMENT":
        q = Q(points_pointages__evenement=s.evenement_id)
    else:
        q = Q(pk__in=s.designes.values("membre"))
    return User.objects.filter(S.VALIDE).filter(q).distinct()


def montant(s, points):
    return points // s.paquet_points * s.paquet_montant if s.mode_echange == "PAQUET" else points * s.taux


def engage(s):
    return s.conversions.filter(statut__in=ENGAGE).aggregate(m=Sum("montant"))["m"] or 0


def en_cours(s):
    j = timezone.localdate()
    return s.ouverte and (not s.date_debut or s.date_debut <= j) and (not s.date_fin or s.date_fin >= j)


def ouverte_pour(s, u):
    return S.concerne(s, u) and (s.beneficiaires == "TOUS" or presents(s).filter(pk=u.pk).exists())


def echangeables(s, u):
    """Points utilisables dans cette campagne : le total du membre ; pour une mission ou un événement, au plus les points gagnés là."""
    solde = S.compte(u)["solde"]
    if s.beneficiaires not in ("MISSION", "EVENEMENT"):
        return solde
    source = {"mission": s.mission_id} if s.beneficiaires == "MISSION" else {"evenement": s.evenement_id}
    gagnes = Mouvement.objects.filter(membre=u, type__in=["MISSION", "PRESENCE"], **source).aggregate(s=Sum("points"))["s"] or 0
    pris = Conversion.objects.filter(membre=u, statut__in=ENGAGE, **{f"seance__{k}": v for k, v in source.items()}).aggregate(s=Sum("points"))["s"] or 0
    return max(0, min(solde, gagnes - pris))


def deja_pris(s, u):
    a = s.conversions.filter(membre=u, statut__in=ENGAGE).aggregate(p=Sum("points"), n=Sum("paquets"))
    return a["p"] or 0, a["n"] or 0


def points_demandes(s, data):
    n = nombre(data.get("paquets" if s.mode_echange == "PAQUET" else "points"))
    if not n or n < 1 or n > 1_000_000:
        raise Refus("Nombre d’échanges invalide" if s.mode_echange == "PAQUET" else f"Minimum : {s.min_points} point(s)")
    return n * s.paquet_points if s.mode_echange == "PAQUET" else n


def controler(s, u, points, mode):
    if not en_cours(s):
        raise Refus("Cette campagne d’échange n’est pas en cours")
    if mode == "EN_LIGNE" and not s.en_ligne:
        raise Refus("Cette campagne se paie seulement au siège")
    if mode == "SIEGE" and not s.au_siege:
        raise Refus("Cette campagne se paie seulement en ligne")
    if not ouverte_pour(s, u):
        raise Refus("Cette campagne est réservée : " + (f"aux présents de « {(s.mission or s.evenement).titre} »" if s.mission or s.evenement else "aux personnes désignées"))
    pts, paquets = deja_pris(s, u)
    if s.mode_echange == "PAQUET":
        if s.paquets_max and paquets + points // s.paquet_points > s.paquets_max:
            raise Refus(f"Maximum pour cette campagne : {s.paquets_max} échange(s) par personne" + (f" (déjà {paquets})" if paquets else ""))
    else:
        if points < s.min_points:
            raise Refus(f"Minimum : {s.min_points} point(s)")
        if pts:
            raise Refus("Une seule fois par personne : vous avez déjà utilisé cette campagne")
        if s.max_points and points > s.max_points:
            raise Refus(f"Maximum pour cette campagne : {s.max_points} point(s) par personne")
    dispo = echangeables(s, u)
    if points > dispo:
        raise Refus(f"Points insuffisants : {dispo} point(s) utilisables dans cette campagne")
    if s.budget and engage(s) + montant(s, points) > s.budget:
        raise Refus("Le budget de cette campagne est épuisé")


def creer_conversion(s, u, points, **extra):
    """Enregistre l'échange ; les points sont mis en réserve."""
    return Conversion.objects.create(
        reference=f"CONV-{timezone.localdate():%y%m%d}-{secrets.token_hex(3).upper()}", seance=s, membre=u, points=points, montant=montant(s, points),
        taux=S.arrondi(s.paquet_montant / s.paquet_points) if s.mode_echange == "PAQUET" else s.taux,
        paquets=points // s.paquet_points if s.mode_echange == "PAQUET" else None, **extra)


def conversion(v):
    return {k: getattr(v, k) for k in ("reference", "points", "taux", "paquets", "montant", "mode", "statut", "numero_mm", "operateur", "transaction_ref",
                                       "motif", "demande_le", "traite_le")}


class EchangesMembreView(Membre):
    def get_throttles(self):
        if self.request.method == "POST":
            self.throttle_scope = "payment"
            return [ScopedRateThrottle()]
        return super().get_throttles()

    def get(self, request):
        u, seances = request.user, []
        for s in Seance.objects.filter(ouverte=True).order_by(F("date_fin").asc(nulls_last=True), "-id"):
            if not en_cours(s) or not ouverte_pour(s, u):
                continue
            pts, paquets = deja_pris(s, u)
            dispo = echangeables(s, u)
            x = {**seance(s), "deja": pts, "attente": s.conversions.filter(membre=u, statut="EN_ATTENTE").exists(), "echangeables": dispo}
            if s.mode_echange != "PAQUET":
                x["possible"] = not pts and dispo >= s.min_points
            else:
                lim = [dispo // s.paquet_points]
                if s.paquets_max:
                    lim.append(s.paquets_max - paquets)
                if s.budget:
                    lim.append((s.budget - engage(s)) // s.paquet_montant)
                x["paquets_possibles"] = max(0, min(lim))
            x.pop("budget")  # l'enveloppe en argent reste interne
            seances.append(x)
        p = S.profil(u)
        return Response({**S.compte(u), "seances": seances, "mobile_money": {"numero": p.mm_numero or u.telephone, "operateur": p.mm_operateur},
                         "conversions": [conversion(v) for v in u.points_conversions.order_by("-demande_le")[:100]]})

    def post(self, request):
        u = request.user
        c = Champs(request.data)
        numero, operateur = re.sub(r"[^\d+ ]", "", c.texte("numero", 30)), c.texte("operateur", 30)
        if len(re.sub(r"\D", "", numero)) < 9:
            c.erreur("numero", "Donnez le numéro Mobile Money qui recevra l’argent")
        c.fin()
        with transaction.atomic():
            S.verrouiller(u)
            s = Seance.objects.select_for_update().filter(pk=nombre(request.data.get("seance")) or 0).first()
            if not s:
                raise Refus("Campagne introuvable", 404)
            if s.conversions.filter(membre=u, statut="EN_ATTENTE").exists():
                raise Refus("Vous avez déjà une demande en attente pour cette campagne")
            points = points_demandes(s, request.data)
            controler(s, u, points, "EN_LIGNE")
            p = S.profil(u)
            p.mm_numero, p.mm_operateur = numero, operateur
            p.save(update_fields=["mm_numero", "mm_operateur"])
            try:
                with transaction.atomic():
                    v = creer_conversion(s, u, points, mode="EN_LIGNE", numero_mm=numero, operateur=operateur)
            except IntegrityError:
                raise Refus("Vous avez déjà une demande en attente pour cette campagne")
            S.prevenir(S.responsables(s.universite), "Échange de points à payer", f"{S.nom(u)} : {v.points} point(s) contre {fc(v.montant)}", "#/coord/points?tab=paiements", u)
        return Response(conversion(v), status=CREE)


class AnnulerEchangeView(Membre):
    def delete(self, request, ref):
        if not Conversion.objects.filter(reference=ref, membre=request.user, statut="EN_ATTENTE").update(statut="ANNULEE", traite_le=timezone.now()):
            raise Refus("Aucune demande en attente à annuler")
        return Response({"ok": True})


# ─────────────── Séances : administration ───────────────

def seance_admin(s, u):
    a = s.conversions.aggregate(paye=Sum("montant", filter=Q(statut="PAYEE")), en_attente=Sum("montant", filter=Q(statut="EN_ATTENTE")),
                                demandes=Count("id", filter=Q(statut="EN_ATTENTE")), points_payes=Sum("points", filter=Q(statut="PAYEE")))
    return {**seance(s), **{k: v or 0 for k, v in a.items()}, **K.infos(s, u), "nb_designes": None if s.beneficiaires == "TOUS" else presents(s).count()}


class SeancesView(Gestion):
    def get(self, request):
        return Response([seance_admin(s, request.user) for s in K.visibles(request.user, Seance.objects).order_by("-ouverte", "-cree_le")[:200]])

    @transaction.atomic
    def post(self, request):
        c = Champs(request.data)
        paquet = c.d.get("mode_echange") == "PAQUET"
        f = {"titre": c.texte("titre", 150, 3, "Titre trop court"), "mode_echange": "PAQUET" if paquet else "TAUX", "lieu": c.texte("lieu", 200),
             "budget": c.entier("budget", 1, 10_000_000_000, "Fixez l’enveloppe en argent", requis=True), "au_siege": c.d.get("au_siege") is not False, "en_ligne": c.d.get("en_ligne") is not False,
             "beneficiaires": c.choix("beneficiaires", ["MISSION", "EVENEMENT", "DESIGNES"], "TOUS"), "motif_designation": c.texte("motif_designation", 300),
             "universite": K.universite_choisie(c, request.user)}
        if paquet:
            f |= {"paquet_points": c.entier("paquet_points", 1, 100000, "Nombre de points du paquet invalide", requis=True),
                  "paquet_montant": c.entier("paquet_montant", 1, 10_000_000_000, "Montant du paquet invalide", requis=True),
                  "paquets_max": c.entier("paquets_max", 1, msg="Nombre d’échanges invalide", defaut=1)}
        else:
            f |= {"taux": c.entier("taux", 1, 100_000_000, "Taux invalide", requis=True), "min_points": c.entier("min_points", 1, msg="Minimum invalide", defaut=1),
                  "max_points": c.entier("max_points", 1, msg="Maximum invalide")}
            if f["max_points"] and f["max_points"] < f["min_points"]:
                c.erreur("max_points", "Le maximum doit dépasser le minimum")
        if not f["au_siege"] and not f["en_ligne"]:
            c.erreur("au_siege", "Choisissez au siège, en ligne, ou les deux")
        f["date_debut"], f["date_fin"] = c.periode("date_debut", "date_fin")
        for b, k, modele in (("MISSION", "mission", Mission), ("EVENEMENT", "evenement", Evenement)):
            if f["beneficiaires"] == b:  # la mission ou l'événement qui paye, même longtemps après
                f[k] = K.visibles(request.user, modele.objects.filter(pk=nombre(c.d.get(k)) or 0)).first()
                if not f[k]:
                    c.erreur(k, "Choisissez la mission ou l’événement qui paye")
                elif f[k].universite:
                    f["universite"] = f[k].universite
        c.fin()
        s = Seance.objects.create(cree_par=request.user, **f)
        return Response(seance_admin(s, request.user), status=CREE)


class SeanceView(Gestion):
    def patch(self, request, pk):
        s = K.a_gerer(Seance, pk, "Campagne introuvable", request.user)
        if request.data.get("ouverte") is True:
            K.exiger_accord(s)
        s.ouverte = request.data.get("ouverte") is True
        s.save(update_fields=["ouverte"])
        return Response(seance_admin(s, request.user))


class BeneficiairesView(Gestion):
    """Personnes désignées : matricules, retenus d'une mission, présents à un événement. À remplir avant la validation en conseil."""

    def get(self, request, pk):
        K.a_gerer(Seance, pk, "Campagne introuvable", request.user)
        return Response([{"membre_id": x.membre_id, "origine": x.origine, "ajoute_le": x.ajoute_le, "matricule": S.matricule(x.membre), "nom": S.nom(x.membre)}
                         for x in SeanceBeneficiaire.objects.filter(seance=pk).select_related("membre").order_by("membre__first_name", "membre__last_name")])

    def post(self, request, pk):
        s, d, inconnus = K.a_gerer(Seance, pk, "Campagne introuvable", request.user), request.data, []
        if s.beneficiaires != "DESIGNES":
            raise Refus("Cette campagne n’a pas de liste de personnes désignées")
        if s.approuve:
            raise Refus("Validée en conseil : la liste ne change plus")
        if isinstance(d.get("matricules"), list) and d["matricules"]:
            origine, trouves = "MANUEL", []
            for m in sorted({str(x).strip().upper() for x in d["matricules"] if str(x).strip()})[:500]:
                u = S.par_code(m)
                trouves.append(u.pk) if u and S.est_valide(u) else inconnus.append(m)
        elif nombre(d.get("mission")):
            origine = "MISSION"
            trouves = MissionParticipant.objects.filter(mission=nombre(d["mission"]), statut="RETENU").exclude(note="ABSENT").values_list("membre", flat=True)
        elif nombre(d.get("evenement")):
            origine, trouves = "ACTIVITE", Pointage.objects.filter(evenement=nombre(d["evenement"])).values_list("membre", flat=True)
        else:
            raise Refus("Donnez des matricules, une mission ou un événement", 422)
        deja = set(s.designes.values_list("membre_id", flat=True))
        nouveaux = sorted(set(trouves) - deja)
        with transaction.atomic():
            SeanceBeneficiaire.objects.bulk_create([SeanceBeneficiaire(seance=s, membre_id=i, origine=origine, ajoute_par=request.user) for i in nouveaux], ignore_conflicts=True)
            K.effacer_signatures(s)  # la liste a changé : à proposer de nouveau
            s.save()
        return Response({"ajoutes": len(nouveaux), "trouves": len(set(trouves)), "inconnus": inconnus})


class BeneficiaireView(Gestion):
    def delete(self, request, pk, uid):
        if K.a_gerer(Seance, pk, "Campagne introuvable", request.user).approuve:
            raise Refus("Validée en conseil : la liste ne change plus")
        return Response({"retire": SeanceBeneficiaire.objects.filter(seance=pk, membre=uid).delete()[0]})


class ConversionsView(Gestion):
    def get(self, request):
        qs = Conversion.objects.select_related("seance", "membre", "traite_par").order_by("demande_le")
        if request.query_params.get("statut") in ("EN_ATTENTE", "PAYEE", "REFUSEE", "ANNULEE"):
            qs = qs.filter(statut=request.query_params["statut"])
        if K.cote(request.user) == "COORD":
            qs = qs.filter(espace.filtre("seance__universite", S.portee(request.user)))
        return Response([{**conversion(v), "seance": v.seance.titre, "matricule": S.matricule(v.membre), "nom": S.nom(v.membre), "telephone": v.membre.telephone,
                          "traite_par_nom": S.nom(v.traite_par)} for v in qs[:1000]])


class DecisionConversionView(Gestion):
    """Payée (après l'envoi Mobile Money, avec la référence de la transaction) ou refusée (points rendus)."""

    def post(self, request, ref):
        payer = request.data.get("payer") is True
        c = Champs(request.data)
        tr = c.texte("transaction_ref", 60, 4, "Tapez la référence de la transaction Mobile Money") if payer else ""
        motif = "" if payer else c.texte("motif", 300, 5, "Donnez la raison du refus")
        c.fin()
        v = Conversion.objects.filter(reference=ref).select_related("membre", "seance").first()
        if not v:
            raise Refus("Demande introuvable", 404)
        K.exiger(request.user, v.seance.universite)
        with transaction.atomic():
            S.verrouiller(v.membre)
            if not Conversion.objects.filter(pk=v.pk, statut="EN_ATTENTE").update(statut="PAYEE" if payer else "REFUSEE", transaction_ref=tr, motif=motif,
                                                                                 traite_par=request.user, traite_le=timezone.now()):
                raise Refus("Demande déjà traitée ou annulée")
            if payer:
                S.ecrire(v.membre, "CONVERSION", -v.points, f"Paiement {v.reference} : {v.points} point(s) contre {fc(v.montant)} (Mobile Money)",
                         cle=f"CONV:{v.pk}", avertir=False, conversion=v, par=request.user)
            S.prevenir([v.membre], "Échange payé" if payer else "Échange refusé", f"{v.reference} : {fc(v.montant)} envoyés par Mobile Money (transaction {tr})." if payer
                       else f"{v.reference} : {motif} Vos points vous sont rendus.", "#/points?tab=echanger", request.user)
        return Response({"ok": True})


class GuichetView(Gestion):
    """Guichet du siège : le membre se présente, l'administrateur vérifie sa photo et le paie tout de suite."""
    team_tasks = {"get": "coord.points.manage", "post": "coord.points.manage"}

    def get(self, request):
        u = membre_du_matricule(request.query_params.get("matricule"), request.user)
        return Response({**fiche(u), **S.compte(u)})

    def post(self, request):
        d = request.data
        u = User.objects.filter(pk=nombre(d.get("membre")) or 0, role=Role.ETUDIANT).first()
        if not u:
            raise Refus("Membre introuvable", 404)
        if not S.est_valide(u):
            raise Refus("Compte non validé ou suspendu")
        with transaction.atomic():
            S.verrouiller(u)
            s = Seance.objects.select_for_update().filter(pk=nombre(d.get("seance")) or 0).first()
            if not s:
                raise Refus("Campagne introuvable", 404)
            K.exiger(request.user, s.universite)
            points = points_demandes(s, d)
            controler(s, u, points, "SIEGE")
            v = creer_conversion(s, u, points, mode="SIEGE", statut="PAYEE", traite_par=request.user, traite_le=timezone.now())
            S.ecrire(u, "CONVERSION", -points, f"Paiement {v.reference} au siège : {points} point(s) contre {fc(v.montant)}", cle=f"CONV:{v.pk}",
                     conversion=v, par=request.user)
        return Response({**conversion(v), **S.compte(u), "statut": v.statut}, status=CREE)
