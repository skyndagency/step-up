"""Équipes : sous-utilisateurs et tâches attribuées.

Miroir serveur de frontend/public/js/team.js (le test tests_team.CatalogTests vérifie que
les deux catalogues restent identiques). Un membre d'équipe a le rôle de son compte principal
(entreprise, université, coordination, super admin), agit au nom de celui-ci (team_of) et ne
peut faire que les actions de ses tâches. Le compte principal a toutes les tâches de son rôle.
"""
from rest_framework.exceptions import PermissionDenied

TEAM_MANAGE = "team.manage"

CATALOG = {
    "entreprise": [
        "ent.offres.view", "ent.offres.edit", "ent.offres.publish", "ent.offres.delete",
        "ent.cand.view", "ent.cand.triage", "ent.cand.interview", "ent.cand.hire", "ent.cand.note",
        "ent.agenda.view", "ent.agenda.manage",
        "ent.aca.dispo", "ent.aca.decide",
        "ent.stag.view", "ent.stag.cotation", "ent.stag.send", "ent.stag.rectif",
        "ent.etab.threads",
        TEAM_MANAGE,
    ],
    "universite": [
        "uni.etu.view",
        "uni.dem.view", "uni.dem.approve", "uni.dem.reject",
        "uni.codes.generate", "uni.codes.revoke", "uni.codes.letters",
        "uni.cot.view", "uni.cot.validate", "uni.cot.rectif",
        "uni.suivi.view", "uni.suivi.threads",
        "uni.valve.publish", "uni.valve.manage",
        "uni.rdv.manage",
        "uni.fiche.manage", "uni.cp.view", "uni.cp.validate",
        TEAM_MANAGE,
    ],
    "coordination": [
        "coord.cand.view", "coord.cand.note", "coord.cand.validate", "coord.cand.complement", "coord.cand.refuse",
        "coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide",
        "coord.aud.view", "coord.aud.chefs", "coord.aud.close",
        "coord.insc.view", "coord.insc.validate",
        "coord.act.view", "coord.act.resolve",
        "coord.pay.view", "coord.pay.manage", "coord.pay.scan",
        "coord.elec.view", "coord.elec.manage",
        "coord.sond.view", "coord.sond.manage",
        "coord.mod.view", "coord.mod.act",
        "coord.points.view", "coord.points.manage", "coord.points.scan",
        "coord.agenda.view", "coord.agenda.manage",
        "coord.news.write", "coord.news.publish", "coord.news.feature", "coord.news.delete",
        "coord.valve.publish", "coord.valve.manage",
        TEAM_MANAGE,
    ],
    "superadmin": [
        "admin.users.view", "admin.users.status", "admin.users.edit", "admin.users.password", "admin.users.delete",
        "admin.sec.view", "admin.sec.unlock", "admin.sec.revoke",
        "admin.ref.univ", "admin.ref.fields",
        "admin.journal.view",
        "admin.settings",
        "admin.points.budget",
        "coord.cand.view", "coord.cand.note", "coord.cand.validate", "coord.cand.complement", "coord.cand.refuse",
        "coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide",
        "coord.aud.view", "coord.aud.chefs", "coord.aud.close",
        "coord.insc.view", "coord.insc.validate",
        "coord.act.view", "coord.act.resolve",
        "coord.pay.view", "coord.pay.manage", "coord.pay.scan",
        "coord.elec.view", "coord.elec.manage",
        "coord.sond.view", "coord.sond.manage",
        "coord.mod.view", "coord.mod.act",
        "coord.points.view", "coord.points.manage", "coord.points.scan",
        TEAM_MANAGE,
    ],
}

# Rôles sans équipe, mais dont les tâches peuvent être retirées une à une par le super administrateur.
USER_TASKS = {
    "etudiant": [
        "etu.offres.view", "etu.offres.apply",
        "etu.cohorte.apply",
        "etu.cv.edit", "etu.cv.share",
        "etu.stage.request",
        "etu.agenda",
        "etu.aud.join", "etu.aud.chef",
        "etu.msg.send",
    ],
}

LABELS = {
    TEAM_MANAGE: "Inviter et gérer les membres de l'équipe",
    "ent.offres.view": "Consulter les offres", "ent.offres.edit": "Créer et modifier une offre",
    "ent.offres.publish": "Publier, suspendre ou clôturer une offre", "ent.offres.delete": "Supprimer une offre",
    "ent.cand.view": "Consulter les candidatures", "ent.cand.triage": "Mettre en examen ou ne pas retenir",
    "ent.cand.interview": "Convoquer à un entretien", "ent.cand.hire": "Retenir un candidat",
    "coord.cand.view": "Consulter les candidatures", "coord.cand.validate": "Valider et transmettre à l'entreprise",
    "coord.cand.complement": "Demander un complément", "coord.cand.refuse": "Refuser une candidature",
    "coord.aud.view": "Consulter les auditoires", "coord.aud.chefs": "Valider ou remplacer un chef de promotion",
    "coord.aud.close": "Clôturer l'année académique",
    "admin.users.view": "Consulter les comptes", "admin.users.status": "Valider, réactiver ou suspendre un compte",
    "admin.users.edit": "Modifier un compte", "admin.users.delete": "Supprimer un compte",
    "admin.sec.view": "Consulter le tableau de sécurité", "admin.sec.unlock": "Débloquer un compte",
    "admin.sec.revoke": "Révoquer une session", "admin.journal.view": "Consulter le journal d'audit",
    "etu.offres.view": "Consulter les offres d'emploi", "etu.offres.apply": "Candidater à une offre",
    "etu.cohorte.apply": "Candidater à la Cohorte", "etu.cv.edit": "Rédiger son CV", "etu.cv.share": "Publier et partager son CV",
    "etu.stage.request": "Demander un stage académique", "etu.agenda": "Prendre et gérer ses rendez-vous",
    "etu.aud.join": "Rejoindre une e-Valve d'auditoire", "etu.aud.chef": "Se porter candidat chef de promotion",
    "etu.msg.send": "Envoyer des messages",
    "coord.insc.view": "Consulter les inscriptions étudiantes", "coord.insc.validate": "Valider ou refuser une inscription étudiante (attribue le matricule)",
    "coord.act.view": "Consulter les demandes d'activation", "coord.act.resolve": "Traiter une demande d'activation",
    "coord.pay.view": "Consulter les activités payantes et les paiements",
    "coord.pay.manage": "Créer une activité payante, confirmer un virement, annuler une participation",
    "coord.pay.scan": "Scanner les entrées des activités",
    "coord.points.view": "Consulter les points des étudiants", "coord.points.manage": "Gérer les points (missions, événements, ajustements, échanges)",
    "coord.points.scan": "Contrôler les entrées des événements à points", "admin.points.budget": "Fixer et valider les budgets de points et leur barème",
    "coord.mod.view": "Consulter les signalements", "coord.mod.act": "Traiter un signalement (retirer un contenu, classer)",
    "coord.elec.view": "Consulter les élections", "coord.elec.manage": "Organiser une élection (postes, candidatures, codes, clôture)",
    "uni.rdv.manage": "Accorder les rendez-vous des étudiants, régler les horaires et présenter la direction",
    "uni.fiche.manage": "Tenir la fiche de l'université (logo, adresse, couleurs)",
    "uni.cp.view": "Consulter les chefs de promotion de l'université", "uni.cp.validate": "Valider ou refuser un chef de promotion",
    "coord.sond.view": "Consulter les sondages et leurs résultats", "coord.sond.manage": "Créer, publier et clore un sondage",
}


class Any(tuple):
    """Au moins une des tâches (une liste simple exige toutes les tâches)."""

    def __new__(cls, *tasks):
        return super().__new__(cls, tasks)


def role_tasks(role):
    return list(CATALOG.get(role) or USER_TASKS.get(role) or [])


def disabled(user):
    return set(getattr(user, "disabled_tasks", None) or [])


def is_member(user):
    return bool(getattr(user, "team_of_id", None))


def org_of(user):
    """Compte au nom duquel l'utilisateur agit : son compte principal s'il est membre d'une équipe."""
    return user.team_of if is_member(user) else user


def tasks_of(user):
    allowed, off = role_tasks(user.role), disabled(user)
    if not is_member(user):
        return [t for t in allowed if t not in off]
    return [t for t in (user.tasks or []) if t in allowed and t not in off]


def can(user, need):
    """need : tâche, liste (toutes requises) ou Any(...) (au moins une).
    Compte principal : tout, sauf les tâches retirées par le super administrateur. Membre : ses tâches seulement."""
    if not need:
        return True
    if not is_member(user):
        off = disabled(user)
        if not off:
            return True
        if isinstance(need, str):
            return need not in off
        if isinstance(need, Any):
            return any(t not in off for t in need)
        return all(t not in off for t in need)
    mine = set(tasks_of(user))
    if isinstance(need, str):
        return need in mine
    if isinstance(need, Any):
        return any(t in mine for t in need)
    return all(t in mine for t in need)


def deny_message(user, need):
    names = [need] if isinstance(need, str) else list(need)
    if not isinstance(need, Any):
        names = [t for t in names if not can(user, t)]
    if any(t in disabled(user) for t in names):
        return "Action suspendue par l'administration STEP-Up : « " + " » ou « ".join(LABELS.get(t, t) for t in names) + " ». Contactez l'administration."
    return "Tâche non attribuée : « " + " » ou « ".join(LABELS.get(t, t) for t in names) + " ». Demandez-la au responsable de votre équipe."


def check(user, need):
    if not can(user, need):
        raise PermissionDenied(deny_message(user, need))


def required(view, request):
    """Tâche exigée par une vue : méthode team_task(request) ou dictionnaire team_tasks (action ou méthode HTTP)."""
    fn = getattr(view, "team_task", None)
    if callable(fn):
        return fn(request)
    table = getattr(view, "team_tasks", None) or {}
    key = getattr(view, "action", None) or request.method.lower()
    return table.get(key) or table.get(request.method.lower())


def clean_disabled(user, tasks):
    """Tâches retirées par le super administrateur : seulement des tâches du rôle du compte, sans doublon."""
    allowed, out = set(role_tasks(user.role)), []
    for t in tasks or []:
        if t not in allowed:
            raise ValueError(f"Tâche inconnue pour ce rôle : {t}.")
        if t not in out:
            out.append(t)
    return out


def clean_tasks(manager, tasks):
    """Tâches demandées, sans doublon, limitées au rôle ; refus si l'une dépasse celles de l'inviteur."""
    allowed, mine = set(role_tasks(manager.role)), set(tasks_of(manager))
    out = []
    for t in tasks or []:
        if t in allowed and t not in out:
            out.append(t)
    over = [t for t in out if t not in mine]
    if over:
        raise ValueError("Vous ne pouvez pas attribuer une tâche que vous n'avez pas : " + ", ".join(LABELS.get(t, t) for t in over) + ".")
    if not out:
        raise ValueError("Cochez au moins une tâche.")
    return out


def can_manage_member(manager, member):
    """Un membre ne gère un autre membre que si toutes les tâches de celui-ci sont incluses dans les siennes."""
    if not is_member(manager):
        return True
    if manager.pk == member.pk:
        return False
    mine = set(tasks_of(manager))
    return all(t in mine for t in member.tasks or [])
