# Photo de profil

Dès que l'inscription d'un étudiant est validée (Coordination ou campagne), le site et l'application lui demandent sa photo.

- La fenêtre s'ouvre d'elle-même, même si l'étudiant avait déjà la page ouverte. « Plus tard » : elle revient après 24 heures.
- Il l'ajoute, la change ou la retire dans « Profil ». L'application garde aussi un rappel à l'accueil tant qu'elle manque.
- Elle est vue par la Coordination (inscriptions), par le CP (liste des étudiants) et au contrôle des entrées.
  La carte de membre l'utilise si le CV n'a pas de photo.
- Fichier privé (JPEG, PNG ou WebP, 6 Mo au plus), lu par une adresse signée qui change avec la photo. Il est effacé avec le compte.

| Méthode | Route | Effet |
|---|---|---|
| GET | `/api/profil/photo/` | `{photo, demander}` |
| POST | `/api/profil/photo/` | `photo` (fichier), ou `{retirer: true}` |
| GET | `/api/profil/photo/voir/?t=` | l'image |

Code : `backend/accounts/photo.py`, `frontend/src/components/PhotoProfil.jsx`, `mobile/lib/features/profil/photo_profil.dart`.
