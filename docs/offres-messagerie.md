# Offres, candidatures et messagerie partagées (phase 3a)

En ligne, le serveur fait foi : une offre publiée par une entreprise est vue par tous les étudiants,
une candidature passe réellement de l'étudiant à la Coordination puis à l'entreprise, un message arrive
dans la boîte de son destinataire.

## Fonctionnement
- `frontend/public/js/remote.js` remplit `db.offres`, `db.applications`, `db.messages` depuis le serveur
  (au chargement, toutes les 30 s, au retour sur l'onglet, après chaque action) et envoie les actions
  `SU.Jobs.*` / `SU.Msg.*` au serveur. Les écrans du prototype restent inchangés.
- Actif quand `SU.LIVE` (site en ligne), ou en local avec `localStorage["stepup.remote"] = "1"`.
  Sans ce réglage, le prototype local (et les tests de bout en bout) fonctionne comme avant.
- Changement de compte sur le même appareil : les données partagées du compte précédent sont retirées.

## API (backend/jobs/flow.py, remote_views.py ; messaging)
| Méthode | Chemin | Rôle |
|---|---|---|
| GET | `/api/jobs/sync/` | offres publiées, les siennes (entreprise), candidatures visibles, compteur |
| POST | `/api/jobs/offres/` | créer / modifier / publier une offre (`publish`) |
| POST / DELETE | `/api/jobs/offres/<id>/` | `{statut: publiee \| cloturee \| brouillon}` · supprimer un brouillon |
| POST | `/api/jobs/candidatures/` | postuler `{offer, letter, code?}` |
| POST | `/api/jobs/candidatures/<id>/` | `{action: resubmit \| withdraw \| review \| note \| ent, …}` |
| GET | `/api/messages/sync/` | sa boîte (reçus, envoyés, corbeille) |
| POST | `/api/messages/` · `/api/messages/<id>/etat/` | envoyer · `{read}` `{trash}` `{delete}` |

## Règles
- L'entreprise ne voit que les candidatures transmises par la Coordination, sur ses propres offres.
- Notes internes : celle de la Coordination n'est jamais montrée à l'entreprise ni à l'étudiant ; celle de l'entreprise
  n'est jamais montrée à l'étudiant.
- Chaque étape est tracée (historique) et prévient les personnes concernées (message automatique « STEP-Up » + notification).
- Entretien ou convocation : rendez-vous obligatoire ; son résumé est envoyé au candidat et affiché dans sa candidature.
- Tâches des membres d'équipe vérifiées par le serveur (publier, convoquer, retenir, noter…).

## Encore sur l'appareil (phases suivantes)
- Codes de stage académique : le code saisi est transmis, la Coordination le vérifie (3b : vérification automatique).
- Stagiaires et cotations (3b), CV joint aux candidatures (3c), agenda partagé des rendez-vous (3d).
