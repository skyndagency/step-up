# Signaler et bloquer

Exigé par Google Play pour une application avec messages et commentaires.

| Qui | Peut |
|---|---|
| Tout compte | Signaler un message reçu, un commentaire, un communiqué de son auditoire ou un message du groupe du staff du CP ; bloquer son auteur ; débloquer depuis son profil |
| Coordination, super administrateur | Voir les signalements (`coord.mod.view`), retirer le contenu ou classer sans suite (`coord.mod.act`) |
| Super administrateur | Suspendre en plus le compte (`admin.users.status`) |

**Effet d'un blocage.** La personne bloquée ne peut plus écrire à celle qui l'a bloquée, et ses commentaires disparaissent pour elle. Les anciens messages restent. La personne bloquée n'est pas prévenue. Les comptes de l'administration ne se bloquent pas.

**Règles.**
- L'équipe ne lit que l'extrait signalé, jamais le reste de la messagerie.
- Une décision ferme tous les signalements ouverts du même contenu ; leurs auteurs sont prévenus.
- Une personne visée ne traite pas son propre signalement.
- Suppression d'un compte : ses blocages sont effacés, l'extrait et les précisions aussi.

Code : `backend/moderation/`. Adresses : en tête de `views.py`.
