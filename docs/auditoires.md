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
