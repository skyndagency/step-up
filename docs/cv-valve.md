# CV en ligne et e-Valve partagés par le serveur (phase 3c)

Applications Django `backend/cv` et `backend/valve`. Elles sont reliées aux écrans par `frontend/public/js/remote.js`, actif en ligne, ou en local avec `localStorage["stepup.remote"] = "1"`.

## CV en ligne

- **Enregistrement** : le serveur garde le CV de référence de chaque étudiant (modèle, couleur, photo passeport, rubriques et 10 versions au plus).
  L'éditeur enregistre d'abord sur l'appareil, ce qui le garde instantané, puis envoie au serveur 1,2 s après la dernière frappe. Une version manuelle part tout de suite.
- **Reprise des CV de l'appareil** : un CV rempli sur l'appareil avant la phase 3c, ou plus récent que celui du serveur, est envoyé au serveur à la connexion, photos comprises.
- **Photo** : fichier privé (JPEG, PNG ou WebP, contrôlé par signature binaire, 6 Mo au plus). Elle est lue par une adresse signée, remise seulement à qui peut voir le CV.
  Une photo d'un autre compte ne peut pas être reprise.
- **Visibilité et adresse personnalisée** (`/cv/<adresse>`) : c'est le serveur qui contrôle que l'adresse est unique. La page publique lit `GET /api/cv/public/<adresse>/` et donne la même réponse pour un CV introuvable ou privé.
- **CV joint aux candidatures** : le CV à jour est joint à chaque candidature. Il est visible de l'étudiant, de la Coordination et de l'entreprise une fois la candidature transmise. L'historique des versions n'est jamais joint.

| Route | Rôle |
| --- | --- |
| `GET`, `PUT /api/cv/me/` | mon CV : `{cv, manual}` |
| `POST /api/cv/me/photo/` | envoi d'une photo (multipart `photo`) |
| `POST /api/cv/me/visibilite/` | `{is_public}` |
| `POST /api/cv/me/adresse/` | `{slug}` |
| `GET /api/cv/photo/?t=` | photo (adresse signée) |
| `GET /api/cv/public/<adresse>/` | CV public, sans compte |

## e-Valve

- **Public Valve** : publiée par la Coordination STEP-Up (tâche `coord.valve.publish`), visible par tous les comptes connectés, qui reçoivent une notification.
- **Student Valve** : publiée par le Département des stages d'un établissement (tâche `uni.valve.publish`). Elle n'est visible que des étudiants de cet établissement (reconnu par son nom), qui sont notifiés.
- **Fichiers** : .jpeg, .jpg et .pdf de 10 Mo au plus. Ils sont contrôlés par l'extension et la signature binaire, puis servis après contrôle d'accès à chaque lecture.
  Un accès refusé est journalisé. Les téléchargements sont comptés, et chaque compte voit ses avis « Nouveau » tant qu'il ne les a pas ouverts.
- **Gestion** : épingler ou retirer un avis demande la tâche `coord.valve.manage` (Public Valve) ou `uni.valve.manage` (Student Valve).

| Route | Rôle |
| --- | --- |
| `GET /api/valve/sync/` | avis visibles, droits de publication |
| `POST /api/valve/` | publication (multipart `category`, `title`, `description`, `pinned`, `file`) |
| `DELETE /api/valve/<id>/` | retrait |
| `POST /api/valve/<id>/` | épingler ou désépingler |
| `GET /api/valve/<id>/fichier/?download=1` ou `?thumb=1` | fichier |

« Mon auditoire » (valve de promotion) passait déjà par le serveur (`backend/auditoires`).

## Formations suivies ajoutées au CV

- **Création** : la Coordination indique la nature de l'activité (Événement, Formation, Atelier, Séance de travail, Autre activité académique). Pour une activité académique, elle précise aussi la fin, la durée en heures et les modules abordés.
- **Clôture** : elle est automatique (tâche horaire « rappels », à la fin prévue ou au début + durée), ou manuelle depuis la fiche de l'activité, avec le bouton « Clôturer et proposer l'ajout au CV »).
  Chaque participant **badgé à l'entrée** reçoit alors une notification, un message et, dans son espace, la question « Ajouter cette formation à votre CV ? ». Les personnes non badgées n'en reçoivent pas.
- **Réponse** :
  - « Oui » ajoute en tête de la rubrique Expériences une entrée déjà remplie : nature et intitulé, « STEP-Up Program · Coordination », lieu, mois, durée, modules et description ;
  - « Non » n'ajoute rien ;
  - « Plus tard » repose la question à la prochaine visite.
- **Une seule fois** : chaque formation n'est proposée qu'une fois par étudiant.

Routes : `POST /api/paiements/admin/<id>/cloturer-formation/` (Coordination), `GET /api/cv/propositions/`, `POST /api/cv/propositions/<id>/ {accept}` (étudiant).
