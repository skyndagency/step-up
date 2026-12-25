# Module Élections et activités diffusées

## Activités et événements (payants ou gratuits)
- **Gratuite** : prix 0 → « Réserver ma place » en un clic → QR code d'entrée (même scan que les activités payantes).
- **Diffusion** (cases à cocher) : Actualités, valve publique, valves d'universités, valves d'auditoires.
  La fiche (affiche, date, lieu, prix, places restantes, bouton) s'y affiche ; les personnes visées reçoivent une annonce.
- **Affiche et photos** : JPEG, PNG ou WebP (6 Mo), 40 photos au plus, servies seulement aux comptes connectés.
- **Rappels** : toutes les 24, 48 ou 72 h aux personnes visées non inscrites (« Plus que N places », « Dernières places »),
  arrêt quand c'est complet ; veille et 3 h avant aux inscrits. Bouton « Rappel » pour un envoi immédiat.
- Tâche planifiée : `python manage.py rappels_activites` chaque heure (service `rappels` de docker compose).

## Élections
Phases : préparation → candidatures → campagne → vote → résultats (dates fixées par la Coordination).
- **Accès** : code `ELX-XXXXX` remis par la Coordination, valable pendant la période, pour les étudiants de la portée
  (tous, une université, un auditoire).
- **Enrôlement** : code `ENR-XXXX-XXXX` acheté (à usage unique, imprimable), paiement en ligne (activité liée), ou gratuit.
  Inscription STEP-Up validée exigée. Donne un **jeton de vote** `VOTE-XXXX-XXXX` affiché une fois (seule son empreinte est gardée).
- **Candidature** (électeurs enrôlés) : poste, photo, slogan, programme, lien YouTube du discours ; validée par la Coordination.
  - **Une seule candidature par personne et par élection** : changer de poste remplace la candidature (dépôt ouvert seulement).
  - **Conditions par poste** (facultatives, 1 000 caractères) : saisies par la Coordination, modifiables jusqu'au vote, lues par
    l'étudiant avant de postuler (même avant l'enrôlement). Elles sont affichées, pas contrôlées : la Coordination vérifie.
  - **Retrait** par le candidat jusqu'à l'ouverture du vote ; il peut se représenter tant que le dépôt est ouvert, ensuite c'est définitif.
  - **Correction après refus** : jusqu'à la clôture du dépôt et au moins 48 h après le refus, jamais au-delà de l'ouverture du vote ;
    après la clôture, le poste ne change plus.
- **Campagne** : pages des candidats (ordre tiré au hasard), mur des discours YouTube (lecteur youtube-nocookie), chaîne de l'élection.
- **Vote** : unique (1 choix) ou multiple (N choix), vote blanc permis, récapitulatif puis jeton.
- **Secret** : le bulletin n'a aucun lien avec le compte ni horodatage ; l'émargement ne garde que « a voté » et le jour ;
  aucun journal ni notification au moment du vote.
- **Urne scellée** : `hash = SHA-256(élection|n°|hash précédent|reçu|choix)` ; reçu `R-XXXX-XXXX-XX` à retrouver dans l'urne publique ;
  vérification refaite dans le navigateur. Contenu des bulletins publié à la clôture seulement.
- **Résultats** à la clôture (ou clôture anticipée par la Coordination) ; égalité au dernier siège signalée, jamais tranchée par le système.
- **Observateurs** : participation, émargement et intégrité de l'urne, sans modification.
- Annonces de chaque phase et rappel « Votez ! » toutes les 24 h aux enrôlés qui n'ont pas voté (même tâche planifiée).
- Limite : ce n'est pas un vote chiffré de bout en bout ; toute modification de l'urne reste détectable.

Données d'essai locales : `python manage.py demo_elections` (DEBUG seulement ; `--effacer` pour les retirer).
