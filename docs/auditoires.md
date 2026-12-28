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
| Communiqués | Chef et adjoint seulement. Fichier **PDF ou JPEG** (10 Mo maximum, signature du fichier vérifiée) ou **post-it** (500 caractères, couleur, épinglage, date d'expiration facultative). Accusés de lecture visibles du chef. Fichiers jamais publics : servis par une vue qui revérifie l'appartenance. |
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

## Alertes à la Coordination

Trois boutons, avec un message rédigé au nom de l'étudiant (« Bonjour, je vous informe que je suis X, étudiant(e) en … à …, inscrit(e) sur STEP-Up… ») et une précision facultative, affichés avant l'envoi :
- « Mon université n'est pas sur STEP-Up » et « Pas de représentant des stages » (page Stage académique) ;
- « Notre CP n'est pas encore enregistré » (page e-Valve).

Chaque message arrive à la Coordination et au super administrateur (cloche + push) et dans « Activations », avec les raccourcis « Créer le compte du Département des stages » (formulaire Utilisateurs prérempli) et « Désigner le CP ». API : `POST /api/campagnes/activation/ {kind: universite | stage | auditoire, detail, preview?}`.
