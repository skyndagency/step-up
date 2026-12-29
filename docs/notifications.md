# Notifications STEP-Up (Firebase Cloud Messaging)

Chaque action qui concerne quelqu'un d'autre (ou qui confirme une démarche importante) produit une
**notification** : elle s'affiche dans la cloche de l'application (web et mobile) et, si l'appareil est
abonné, en **notification push** via Firebase Cloud Messaging (FCM), même quand STEP-Up est fermé.

- **Web (ordinateur)** : Chrome, Edge, Firefox, Safari 16+.
- **Mobile** : l'application mobile STEP-Up est l'application web (PWA). Android : notifications dans le
  navigateur ou après « Ajouter à l'écran d'accueil ». iPhone (iOS 16.4+) : uniquement après
  « Partager > Sur l'écran d'accueil » (contrainte d'Apple).
- **Activation obligatoire** : après la connexion, l'espace reste bloqué tant que les notifications ne sont
  pas autorisées sur l'appareil. Si le navigateur les bloque, l'écran explique comment les réautoriser.
  Seule exception : un navigateur qui ne prend pas en charge le push (ex. iPhone hors écran d'accueil) ;
  les notifications restent alors visibles dans la cloche.

## Catalogue des événements

Colonne « type » : valeur `kind` envoyée au serveur (`backend/notifications/models.py`, `KINDS`).

### Comptes et sécurité

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Inscription d'une entreprise à valider | inscription (formulaire ou Google) d'une entreprise | Super administrateur | `compte` |
| Compte validé / réactivé / suspendu / mis en attente | Super administrateur, Utilisateurs | l'utilisateur concerné | `compte` |
| Compte créé par l'administration | Super administrateur, « Nouvel utilisateur » | l'utilisateur créé | `compte` |
| Mot de passe réinitialisé | Super administrateur | l'utilisateur | `securite` |
| Établissement proposé (« Autre ») à valider | inscription, complétion Google, demandes | Super administrateur | `referentiel` |

### Messagerie

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Nouveau message reçu | Messagerie, « Nouveau message » | chaque destinataire | `message` |
| Message dans un fil établissement ↔ maître de stage | Messagerie établissements / maîtres de stage | l'autre partie du fil | `message` |

### Offres d'emploi et candidatures

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Nouvelle offre publiée | entreprise, « Publier » | tous les étudiants | `offre` |
| Candidature envoyée (confirmation) | étudiant, « Postuler » | l'étudiant | `candidature` |
| Nouvelle candidature à examiner | étudiant, « Postuler » (offre classique) | Coordination | `candidature` |
| Candidature de stage académique (avec code) | étudiant, « Postuler » avec un code | l'entreprise | `candidature` |
| Complément reçu | étudiant complète sa candidature | Coordination | `candidature` |
| Candidature transmise | Coordination, « Transmettre » | l'étudiant | `candidature` |
| Nouvelle candidature vérifiée | Coordination, « Transmettre » | l'entreprise | `candidature` |
| Complément demandé / candidature non transmise | Coordination | l'étudiant | `candidature` |
| Entretien / convocation / décision de l'entreprise | entreprise, changement de statut | l'étudiant | `candidature` |
| Rendez-vous enregistré (confirmation) | entreprise, entretien planifié | l'entreprise | `agenda` |
| Candidat retenu | entreprise, « Retenir » | Coordination | `candidature` |
| Candidature clôturée (admis ailleurs) | admission en stage académique | les autres entreprises | `candidature` |

### Agenda

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Rendez-vous planifié | entreprise, entretien / convocation | l'étudiant | `agenda` |
| Rendez-vous annulé | entreprise, « Annuler » | l'étudiant | `agenda` |
| Demande de rendez-vous avec la coordination, ou annulation | étudiant | le bureau (établissement ou Coordination) ; copie au CP et à l'adjoint | `agenda` |
| Rendez-vous accordé, déplacé ou refusé | bureau | l'étudiant (messagerie) ; copie au CP et à l'adjoint | `agenda` |
| Rappel la veille et le jour même ; demande restée sans réponse | tâche horaire | l'étudiant ; le bureau | `agenda` |

### Cohorte 1

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Dossier déposé (confirmation) | étudiant, « Déposer mon dossier » | l'étudiant | `cohorte` |
| Nouveau dossier à traiter | étudiant, dépôt | Coordination | `cohorte` |
| Changement d'étape (présélection, entretien, admis, liste d'attente, non retenu…) | Coordination | l'étudiant | `cohorte` |

### Stage académique

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Demande d'autorisation de stage | étudiant, demande | Département des stages (université) | `stage` |
| Demande refusée | université | l'étudiant | `stage` |
| Code d'autorisation délivré (lettre officielle) | université, « Valider & générer le code » | l'étudiant | `stage` |
| Autorisation de stage reçue | université, code généré | les 2 entreprises choisies | `stage` |
| Admission en stage confirmée | entreprise, « Valider le stage » | l'étudiant, son université | `stage` |
| Autorisation clôturée (admis ailleurs) | entreprise, validation | l'autre entreprise | `stage` |
| Stage décliné | entreprise, « Décliner » | l'étudiant, son université | `stage` |
| Code révoqué | université | l'étudiant | `stage` |

### Cotations de stage

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Lot de cotations reçu | entreprise, envoi du lot | université | `cotation` |
| Demande de rectification | entreprise | université | `cotation` |
| Rectification approuvée / refusée | université | l'entreprise | `cotation` |
| Cotation rectifiée | entreprise | université | `cotation` |
| Cotation validée | université | l'étudiant | `cotation` |

### Actualités et e-Valve

| Événement | Déclencheur | Destinataire(s) | type |
|---|---|---|---|
| Actualité publiée | Coordination, « Publier » | tous les utilisateurs | `actualite` |
| Avis publié sur la Public Valve | Coordination | tous les utilisateurs | `valve` |
| Avis publié sur la Student Valve | université | les étudiants de l'établissement | `valve` |
| Communiqué publié dans « Mon auditoire » (PDF, JPEG, post-it) | chef ou adjoint | les membres de l'auditoire | `valve` |
| Nommé ou retiré adjoint, désigné ou retiré du staff | chef | la personne | `valve` |
| Groupe du staff : orientation ; message ordinaire | chef ou adjoint ; staff | tout le staff ; ceux qui avaient tout lu | `valve` |
| Demande d'accès à un auditoire (matricule du chef) | étudiant | le chef et l'adjoint | `valve` |
| Accès accordé / demande refusée (avec motif) | chef ou adjoint | l'étudiant | `valve` |
| Candidature de chef de promotion | étudiant | Coordination | `valve` |
| Vous êtes chef de promotion / candidature refusée / chef adjoint / retiré de l'auditoire | Coordination ou chef | l'étudiant | `valve` |
| Rappel (7 jours) / alerte (14 jours) : demande sans réponse | automatique | chef / Coordination | `valve` |
| Nouvelle année académique : confirmez votre promotion | clôture par la Coordination | tous les étudiants | `valve` |

## Fonctionnement technique

1. **Déclenchement (navigateur)** : `store.js` appelle `notify(destinataires, { kind, title, body, link })`.
   Tous les messages système (`sysMessage`) passent par là, ainsi que les actions listées ci-dessus.
   La notification est d'abord gardée localement (cloche, mode hors ligne).
2. **Diffusion (serveur)** : `api.js` l'envoie à `POST /api/notifications/send/`. Le serveur l'enregistre
   pour chaque destinataire connu et l'envoie en push (FCM HTTP v1) sur tous ses appareils abonnés.
   Contrôles : session active, débit limité, textes bornés, lien interne uniquement, diffusion à tous
   réservée à la Coordination et au Super administrateur.
3. **Réception** : le *service worker* (`/sw.js`) affiche toujours la notification système (Chrome l'exige),
   application ouverte ou fermée ; un clic ouvre la bonne page. Application ouverte : la cloche se met aussi à jour.

Vérifié le 5 décembre 2026 sur un vrai appareil (Chrome, Windows) : action dans l'application → serveur → FCM →
notification système affichée et cloche mise à jour.

Points d'attention : un seul abonnement push à la fois par appareil (`subscribe()` mutualise les appels
concurrents) ; la traduction automatique du navigateur est désactivée sur `app.html` (`translate="no"`),
car elle réécrit le DOM et fait planter React.

Limite connue : les données métier du prototype vivent encore dans le navigateur (`store.js`) ; c'est donc
le navigateur de l'auteur de l'action qui demande l'envoi. Quand ces modules passeront côté serveur,
l'appel à `notify` y sera déplacé (même catalogue, mêmes types).

## Configuration (backend/.env)

```
FIREBASE_PROJECT_ID=...           # projet Firebase (= projet Google Cloud STEP-Up)
FIREBASE_WEB_API_KEY=...          # configuration web (publique)
FIREBASE_APP_ID=...
FIREBASE_SENDER_ID=...
FIREBASE_VAPID_KEY=...            # clé publique « Web Push certificates »
FIREBASE_CREDENTIALS=...          # chemin du fichier JSON du compte de service (secret, hors git)
```
