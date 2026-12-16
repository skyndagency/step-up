# Rôles, tâches et comptes créés par l'administrateur

## Rôles

Chaque compte a **un rôle principal**, qui décide de l'interface affichée : Étudiant, Entreprise,
Département de stage (université / institut), Coordination, Super administrateur.
Le super administrateur peut changer le rôle de n'importe quel compte (« Utilisateurs » → « Gérer » → « Rôle »).
Un membre d'équipe (maître de stage, contact de stage…) suit le rôle de son organisation.

## Tâches

Chaque rôle est découpé en tâches (actions précises). Catalogue : `backend/accounts/team.py`
(`CATALOG` pour les rôles à équipe, `USER_TASKS` pour l'étudiant), miroir dans `frontend/public/js/team.js`
(le test `CatalogTests` vérifie qu'ils restent identiques).

Dans « Utilisateurs » → « Gérer », le super administrateur **retire ou réactive** chaque tâche d'un compte
(ex. défaut de paiement) — champ `disabled_tasks` :

- la tâche disparaît des menus de la personne (page masquée si toutes ses tâches sont retirées) ;
- le serveur refuse l'action : « Action suspendue par l'administration STEP-Up : « … ». Contactez l'administration. » ;
- « Tout réactiver » remet toutes les tâches ; un changement de rôle remet aussi toutes les tâches du nouveau rôle ;
- la personne ne peut pas se rendre elle-même ses tâches.

Tâches de l'étudiant : consulter les offres, candidater, candidater à la Cohorte, rédiger et publier son CV,
demander un stage académique, rendez-vous, rejoindre une e-Valve d'auditoire, se porter chef de promotion,
envoyer des messages. Limite actuelle : les actions encore gérées dans le navigateur (stage académique, Cohorte,
CV, rendez-vous) sont bloquées dans l'application ; le serveur les bloquera quand elles y seront déplacées.

## Création directe de comptes

« Utilisateurs » → « Créer un compte » : entreprise, département de stage, Coordination ou super administrateur.
Compte actif tout de suite ; mot de passe provisoire affiché **une seule fois**, à transmettre à la personne,
qui le change dans « Profil ».

## Rester connecté

Case « Rester connecté » (cochée par défaut) et inscriptions : session de **30 jours**, renouvelée à chaque
utilisation, pour recevoir les notifications sans se reconnecter. Sans la case : 1 jour. Déconnexion et
révocation (« Sécurité ») restent immédiates.

## Installation à la première connexion

À la première connexion d'un compte sur un appareil, une fenêtre recommande d'installer l'application
(après l'activation des notifications). Sur iPhone : mode d'emploi « Sur l'écran d'accueil ».

## Demandes d'activation (étudiant → Coordination)

- **Stage académique** : si le Département des stages de son établissement n'est pas encore sur STEP-Up,
  l'étudiant touche « Demander l'activation du Département des stages ».
- **e-Valve « Mon auditoire »** : si l'e-Valve de sa promotion n'existe pas, « Demander l'activation de l'e-Valve ».

La Coordination (menu « Activations ») voit les demandes regroupées par établissement ou promotion, avec le nombre
d'étudiants ; elle crée ou propose (compte du département, campagne, chef de promotion), puis « Marquer comme traitée »
avec un message : chaque étudiant reçoit une notification. Une seule alerte à la Coordination par établissement / promotion.
