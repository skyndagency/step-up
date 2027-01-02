# Fiches des universités

Écran `/admin/universites` (super administrateur, tâche `admin.ref.univ`). Serveur : `backend/universites`.

- Une fiche porte l’identité, l’apparence (logo, bannière, trois couleurs, slogan, accueil) et les coordonnées.
- Les comptes gardent l’université écrite en texte. Les **noms reliés** (`Appellation`) disent à quelle fiche mène chaque écriture ; `services.trouver(nom)` donne la fiche.
- Statuts : préparation → active → suspendue ou archivée. Activer demande un sigle, un logo et une couleur principale. Seule une fiche en préparation se supprime.
- Le statut et l’apparence n’ont encore aucun effet sur les écrans des étudiants : c’est l’étape suivante (affichage).

## Espace privé et partie commune

Règle unique : `backend/universites/espace.py`. Toute comparaison d’universités passe par `meme`, `groupe` (listes) ou `filtre` (base de données) ; ne jamais comparer les noms directement. Les noms reliés à une fiche désignent la même université.

| Privé, par université | Commun à STEP-Up |
|---|---|
| Avis de la Student Valve, auditoires et communiqués | Actualités, avis de la Public Valve |
| Étudiants, demandes, codes, suivi et cotes de stage | Offres d’emploi et de stage, entreprises |
| Élections, sondages, activités et points réservés à une université | Ceux ouverts à tous les étudiants |
| Bureau des rendez-vous de l’université | Coordination STEP-Up, Cohorte, CV, messagerie |

- STEP-Up (Coordination et super administrateur) voit tout.
- Un étudiant entre dans l’espace de son université quand son **inscription est validée** (`espace.entre`) ; avant, l’université n’est que déclarée.
- Après validation, un étudiant ne change plus seul d’université (profil, promotion, dossier Cohorte) ; un compte Université, jamais. Le super administrateur le fait (`espace.refus_de_changer`).
- Un compte Université créé par le lien d’une campagne attend l’accord du super administrateur.
- Essais à deux universités : `tests_espace.py`.

## Logo et couleurs sur les écrans

- `GET /api/universites/apparence/` rend la fiche **active** de l’université du compte connecté (étudiant validé, compte Université et son équipe) ; `null` pour les autres, qui gardent l’apparence STEP-Up. Suspendre la fiche retire l’apparence aussitôt lue.
- Site : `frontend/src/lib/apparence.js` (lecture, couleurs) et `components/UniversiteMarque.jsx` (menu, haut d’écran sur téléphone, accueil). La carte de membre prend le logo et les couleurs, à l’écran et en PDF.
- Les couleurs choisies ne sont jamais posées telles quelles sur les boutons et les liens : elles sont éclaircies ou foncées jusqu’à un contraste de 4,5 au moins, séparément pour le jour et la nuit. Une couleur principale trop claire (jaune) laisse les boutons à la secondaire.
- Restent aux couleurs STEP-Up : Actualités, Élections (bandeaux), CV, lettre de stage, pages publiques et connexion.

## Modules par université

Code : `backend/universites/modules.py`, essais `tests_modules.py`. Le super administrateur ouvre ou ferme, sur la fiche : stage académique, rendez-vous, élections, sondages, points. Le coordonnateur voit la liste sans pouvoir la changer.

- Tout est ouvert au départ ; seuls les modules fermés sont enregistrés (`Universite.modules_fermes`). Le choix joue quand la fiche est active.
- Fermé : le menu, l’accueil et la page disparaissent pour les étudiants et les comptes de l’université, et le serveur refuse (403, `accounts/permissions.py`), y compris pour les élections et sondages ouverts à tout STEP-Up. Ses étudiants ne comptent plus parmi les électeurs et ne reçoivent plus les notifications du module. Rien n’est effacé.
- On ne ferme pas en plein milieu : demandes, codes ou stages en cours, rendez-vous à venir, élection ouverte où ses étudiants sont inscrits (`en_cours`).
- Toujours ouverts : e-Valve et auditoires (le chef de promotion confirme les matricules), Actualités, Offres, Cohorte, CV, Activités et paiements (carte de membre), Messages.
- Nouveau module : l’ajouter à `MODULES` et `ADRESSES`, puis à `PAGES` dans `frontend/src/lib/apparence.js`.

## Espace administrateur

Code : `backend/universites/administration.py`, essais `tests_administration.py` ; écran `#/universite/administration` (`frontend/src/pages/Administration.jsx`). Pour le coordonnateur validé et son équipe, en lecture : les décisions restent dans « Mon université », les codes de stage et les rendez-vous.

| Onglet | Contenu | Tâche |
|---|---|---|
| Vue d'ensemble | ce qui attend une décision, chiffres, étudiants validés par promotion | selon les tâches |
| Étudiants | liste avec recherche, promotion, filière ; validés ou en attente | `uni.etu.view` |
| Auditoires | chef, adjoint, nombre de membres, demandes en attente | `uni.cp.view` |
| Journal | actions du compte et de son équipe, sans adresse IP | `team.manage` |

- Chaque lecture passe par `espace.filtre` : une université ne voit que la sienne. Un compte sans université validée est refusé.
- La validation des inscriptions reste à STEP-Up. L'université voit seulement le nom, la promotion et la filière des étudiants en attente ; jamais l'e-mail ni le téléphone dans ces listes.

## Parcours du coordonnateur

Code : `backend/universites/parcours.py` (règles), `vues_parcours.py` (API), `tests_parcours.py` ; écran `frontend/src/pages/Coordonnateur.jsx`.

0. **Invitation, seule porte d'entrée** (`InvitationCoordination`) : le super administrateur invite le numéro 1 et les coordonnateurs ; le numéro 1 invite les coordonnateurs. STEP-Up prépare le message et ouvre WhatsApp (`wa.me`) ; c'est la personne qui invite qui appuie sur Envoyer, aucun service payant. Le code est personnel, lié au numéro WhatsApp invité, sert une fois et expire après 7 jours. Une nouvelle invitation au même numéro annule la précédente. Si celui qui a invité perd son droit, ses liens en attente tombent.
1. **Inscription** (`#/coordonnateur?code=…`) : sans code valable, la page ne montre que la case du code. Le compte « université » créé a ses tâches fermées (`User.disabled_tasks`), sauf la tenue de sa fiche, et aucun nom d'université avant la validation, pour ne recevoir aucune demande de stage.
2. **Saisie, en plusieurs fois** (`#/universite/fiche`) : université de la liste, logo, adresse, position ; adjoint ; staff de 10 personnes au plus (adjoint non compté) ; chefs de promotion. Tout reste dans `Coordination` : la fiche `Universite` n'est pas touchée.
3. **Envoi** : obligatoires, le responsable des stages et au moins un chef de promotion.
4. **Validation** par le numéro 1 (RENEC) ou le super administrateur, un seul suffit. Un seul coordonnateur validé par université. La fiche est créée, ou seuls ses vides sont remplis. Les tâches s'ouvrent, l'équipe reçoit ses liens, les chefs entrent en fonction.

### Chefs de promotion
Un chef est toujours un **étudiant déjà inscrit et validé**, choisi par son **matricule** :
- avant sa validation, le coordonnateur saisit le matricule exact que l'étudiant lui donne, et ne voit que le prénom et l'initiale. La liste n'est pas ouverte : l'université qu'il a choisie n'est pas encore vérifiée ;
- après, il déroule la liste des étudiants inscrits de son université et nomme. Une promotion déjà pourvue demande une confirmation.
Il valide aussi les candidatures de son université (`auditoires.services.traiter_candidature`, partagé avec la Coordination).

### Numéro 1
C'est un rôle ajouté à un coordonnateur (`Coordination.numero1`, un seul à la fois), pas un type de compte. STEP-Up le donne à un coordonnateur validé, ou l'envoie dans une invitation (avec ou sans université) : il prend effet à l'inscription. Il ne se valide jamais lui-même et ne voit pas les brouillons. S'il change, ses validations restent valables.

### Équipe
Adjoint et staff sont nommés par le coordonnateur, sans autre validation. Un poste hors liste (« Autre poste ») attend l'accord de STEP-Up. « Formation suivie » est une mention, elle ne bloque rien.
