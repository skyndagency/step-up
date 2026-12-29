# Valve « Mon auditoire » (valve du chef de promotion)

Troisième valve de l'e-Valve : elle rassemble **les seuls étudiants d'une même promotion** et ne montre que les
**communiqués de leur chef de promotion** (PDF, JPEG ou post-it). Données côté serveur (Django, app `auditoires`).

## Règles (validées avec le client)

| Point | Règle |
|---|---|
| Identifiant | Chaque étudiant reçoit un **matricule STEP-Up** à l'inscription (`ETU-AA-NNNNN`), distinct de l'identifiant Cohorte. Visible dans « Profil ». |
| Promotion | Clé exacte : **établissement + filière + promotion (G1, L2, M1…) + groupe/vacation + année académique**. Un groupe jour/soir ou A/B = un auditoire distinct. Comparaison insensible aux accents et à la casse. |
| Confirmation annuelle | Avant toute demande, l'étudiant confirme sa promotion de l'année : « Je passe en … », « Je redouble », « J'ai terminé », ou correction du profil. La promotion ne se modifie pas librement ailleurs. |
| Chef de promotion | L'étudiant **se porte candidat** ; la **Coordination STEP-Up valide** (ou refuse avec motif). Si la promotion a déjà un chef, le candidat est redirigé vers lui. |
| Accès | L'étudiant saisit le **matricule de son chef** (ou de l'adjoint). L'application **corrobore automatiquement** la promotion ; si elle diffère, la demande est refusée avec ce message : « Vous ne pouvez demander à rejoindre que l'auditoire de votre promotion. Ce chef de promotion est en … ; votre profil indique … ». |
| Validation | Le chef (ou l'adjoint) accepte, ou refuse **avec un motif**. Après un refus, **une seule** nouvelle demande est possible. |
| Rappels | Demande sans réponse : rappel au chef après **7 jours**, alerte à la Coordination après **14 jours** (`manage.py auditoire_reminders`, à planifier chaque jour ; aussi déclenché à l'ouverture des écrans). |
| Communiqués | Chef et adjoint seulement. Fichier **PDF ou JPEG** (10 Mo maximum, signature du fichier vérifiée) ou **post-it** (500 caractères, couleur, épinglage), avec un classement et une durée d'affichage. Accusés de lecture visibles du chef. Fichiers jamais publics : servis par une vue qui revérifie l'appartenance. |
| Adjoint | Le chef peut nommer un **chef adjoint** (valide et publie). |
| Remplacement | La Coordination peut remplacer un chef **à tout moment** (matricule d'un étudiant de la promotion) ; l'ancien redevient membre. |
| Clôture annuelle | Écran Coordination « Auditoires » : confirmation en deux étapes (saisir le libellé de l'année). **Suppression définitive** des communiqués et fichiers, des membres et des chefs ; seul un bilan chiffré est gardé au journal. L'année suivante s'ouvre ; chaque étudiant doit reconfirmer sa promotion. |

## API (`/api/auditoires/`)

| Méthode | Chemin | Qui | Rôle |
|---|---|---|---|
| GET | `me/` | étudiant | profil d'auditoire, adhésion, demande en cours, candidature |
| POST | `profile/` | étudiant | confirmation annuelle de la promotion |
| POST | `candidature/` | étudiant | candidature de chef |
| POST | `requests/` | étudiant | demande d'accès `{matricule}` |
| GET | `manage/` | chef, adjoint | demandes en attente et membres |
| POST | `requests/<id>/decide/` | chef, adjoint | `{accept, motif}` |
| POST | `members/<id>/remove/`, `members/<id>/adjoint/` | chef | retirer un membre, nommer/retirer l'adjoint |
| POST | `members/<id>/staff/` | chef | `{role}` : donner une fonction du staff ; vide : la retirer |
| GET | `staff/` | membres | CP, adjoint et responsables |
| GET / POST | `staff/messages/` | staff | groupe : 50 derniers (`?avant=<id>`) ; `{text, orientation, cle}` |
| DELETE | `staff/messages/<id>/` | auteur, chef | supprimer un message |
| GET | `communiques/<id>/lecteurs/` | chef, adjoint | qui a lu, qui n'a pas lu, avec les signes |
| POST | `leave/` | membre | quitter l'auditoire (pas le chef) |
| GET / POST | `communiques/` | membres / chef, adjoint | liste ; publication (JSON post-it ou multipart fichier) |
| GET / POST / DELETE | `communiques/<id>/` | membres / chef, adjoint | fichier protégé ; accusé de lecture ou épinglage ; suppression |
| GET | `admin/` | Coordination | candidatures, auditoires, demandes en souffrance, aperçu de clôture |
| POST | `admin/candidatures/<id>/` | Coordination | `{approve, note, replace}` |
| POST | `admin/auditoires/<id>/chef/` | Coordination | remplacer le chef `{matricule}` |
| POST | `admin/closure/` | Coordination | clôture `{confirm: "2026-2027"}` |

Tests : `backend/auditoires/tests.py` (19 scénarios). Écrans : `frontend/src/pages/Auditoire.jsx` (étudiant, chef)
et `frontend/src/pages/AuditoiresAdmin.jsx` (Coordination, menu « Auditoires »).

## Vacation, recherche du CP et campagne de 72 heures

- **Vacation jour / soir** : choisie à l'inscription (formulaire classique, fin d'inscription Google, campagnes) et dans « Mon auditoire ». Elle fait partie de la clé de la promotion : une même filière au même niveau donne deux auditoires distincts, l'un de jour, l'autre de soir. Le champ « groupe » reste facultatif.
- **Rejoindre son CP** : l'étudiant saisit le matricule STEP-Up de son CP **ou son numéro de téléphone** (comparé sur les 9 derniers chiffres). L'écran affiche « Le CP que vous avez demandé s'appelle X, de la promotion… Voulez-vous confirmer ? », avec les corrections que recevra son profil (filière, niveau, vacation, groupe). S'il confirme, son profil prend l'écriture de l'auditoire, la demande part au CP qui **valide toujours** l'entrée, et l'étudiant reçoit un message de confirmation. Un CP d'un autre établissement est refusé. API : `POST /api/auditoires/lookup/ {q}`, puis `POST /api/auditoires/requests/ {q, confirm: true}`.
- **Campagne du CP** : dans « Mon auditoire », le chef (ou l'adjoint) lance une campagne de **72 heures** (une seule à la fois) : lien court, QR code et affiche à imprimer. L'étudiant qui scanne s'inscrit avec l'université, le niveau, la filière et la vacation de l'auditoire déjà remplis (seuls nom, date de naissance, ville, contact et mot de passe sont demandés) ; un membre existant est reconnu (« Est-ce vous ? »). Dans tous les cas, une demande d'entrée part au CP, qui la valide. API : `GET/POST /api/auditoires/campagne/`.
- **Le CP est la référence** : dès la demande (QR code, matricule ou téléphone), puis à l'acceptation, le profil de l'étudiant prend l'établissement, la filière, la promotion, le niveau d'étude, la vacation et le groupe de l'auditoire (`align_profile`). Son brouillon de dossier Cohorte suit, avec la faculté écrite par le CP dans son propre dossier ; un dossier déposé ne change pas. Un CP d'un autre établissement est refusé. Un membre ne modifie plus seul ces champs dans son profil.
- **Validation** : le CP ne valide que par sa campagne (inscription validée au scan). Une inscription en attente ne peut pas utiliser son matricule ou son numéro : elle attend la Coordination, ou scanne le QR code de la campagne.
- **Avant la validation** : candidatures, dossier Cohorte, réservations, paiements et envoi de messages sont refusés par le serveur (`accounts/permissions.py`, `Inscrit`) ; le site et l'application montrent ces menus avec un cadenas.

## Adjoint et staff du CP

- **Un seul adjoint** par auditoire, nommé et retiré par le CP. Il valide les demandes et publie, mais ne compose pas le staff.
- **Staff** : l'adjoint et les responsables, **dix personnes au plus, sans compter le CP** (`STAFF_MAX`). Fonctions (`STAFF_ROLES`) : communication, cours et horaires, suivi des TP, assainissement et environnement, secrétariat, trésorerie, affaires sociales, sport et culture, stages et emploi. Plusieurs personnes peuvent partager une fonction ; une personne n'en a qu'une. Le CP seul désigne, change et retire, parmi les membres de son auditoire ; la personne est prévenue.
- **Groupe du staff** : réservé au CP, à son adjoint et aux responsables. Il se ferme dès qu'une personne est retirée, et il est vidé avec l'auditoire à la clôture de l'année. Une « orientation » (CP ou adjoint) reste affichée en tête et prévient tout le staff ; un message ordinaire prévient seulement ceux qui avaient tout lu et n'ont pas le groupe ouvert. Le CP et l'adjoint voient qui a lu. Un message peut être signalé (type `staff`, docs/moderation.md) ; les messages d'une personne bloquée sont cachés.
- **Nouveau CP** : la personne quitte sa fonction du staff ; l'ancien CP redevient membre et n'a plus accès au groupe.

## Durée d'affichage, archives et classement

- Le CP choisit combien de temps un communiqué reste à l'affiche : 1 h, 1 h 30, 3 h, 24 h, 2 jours, 1 semaine, une autre durée (15 minutes à un an) ou sans limite. API : `duree` en minutes ; 0 ou absent : sans limite.
- À la fin, il passe tout seul aux **archives** : rien n'est supprimé, les membres le lisent toujours (`GET communiques/?archives=1`). Le CP peut aussi archiver tout de suite ou remettre à l'affiche (`{action: "archive"}`, `{action: "restore", duree}`).
- Classements (`category`) : annonces, horaires, cours, travaux pratiques, examens, frais, vie de la promotion. À l'écran : à lire, épinglés, puis les autres ; archives rangées par date ; filtre et recherche.

## Visages, contact et liste des étudiants

- En tête de l'auditoire : photo ronde du CP et de l'adjoint, nom, matricule. Chacun choisit sa photo et décide de montrer ou non son numéro (`POST contact/`). Photo servie seulement aux membres (`GET members/<id>/photo/`).
- Tout membre peut écrire au CP ou à l'adjoint (`POST ecrire/ {subject, text, a?: "adjoint"}`) : le message part dans la messagerie STEP-Up avec son nom et son matricule.
- Le CP et l'adjoint ouvrent la liste complète : nom, matricule, en ligne ou non. « En ligne » : a utilisé STEP-Up il y a moins de cinq minutes.
- Rendez-vous des étudiants avec la coordination : docs/rendez-vous.md.

## Qui a lu, et signes

- Un post-it est lu quand il s'affiche, un fichier quand il est ouvert. Le CP et son adjoint voient « Qui a lu » : les noms de ceux qui n'ont pas lu, puis de ceux qui ont lu, avec l'heure et le signe. L'auteur ne se compte pas ; une personne partie de l'auditoire non plus.
- Chaque étudiant laisse un seul signe : J'aime, Merci ou Bien reçu (`{action: "react", reaction}`). Tous les membres voient les totaux, pas les noms. Poser un signe vaut lecture.

## Accueil : devenir CP

`GET me/` renvoie `cp_open` : l'étudiant est validé, sans auditoire, sans demande ni candidature en cours, et aucun CP n'est connu pour sa promotion. L'accueil du site et de l'application lui propose alors de se porter candidat.

## Alertes à la Coordination

Trois boutons, avec un message rédigé au nom de l'étudiant (« Bonjour, je vous informe que je suis X, étudiant(e) en … à …, inscrit(e) sur STEP-Up… ») et une précision facultative, affichés avant l'envoi :
- « Mon université n'est pas sur STEP-Up » et « Pas de représentant des stages » (page Stage académique) ;
- « Notre CP n'est pas encore enregistré » (page e-Valve).

Chaque message arrive à la Coordination et au super administrateur (cloche + push) et dans « Activations », avec les raccourcis « Créer le compte du Département des stages » (formulaire Utilisateurs prérempli) et « Désigner le CP ». API : `POST /api/campagnes/activation/ {kind: universite | stage | auditoire, detail, preview?}`.
