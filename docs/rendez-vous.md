# Rendez-vous avec la coordination, et direction dans l'e-Valve

Un étudiant demande à rencontrer la direction de son établissement ou la Coordination STEP-Up. Après l'accord, il reçoit un **jeton** : un numéro du jour, la date, l'heure et un QR code. Module repris de ProSurci-ID et adapté à STEP-Up (app Django `rendezvous`).

## Déroulement

1. L'établissement (tâche `uni.rdv.manage`) ou la Coordination (`coord.agenda.manage`) crée les fiches de la direction : nom, fonction, rang, photo, « visible dans l'e-Valve », « reçoit sur rendez-vous », jours, heures, pause, durée, nombre d'étudiants à la fois, retard accepté, lieu, jours fermés.
2. L'étudiant validé choisit la personne, un jour et une heure libres, et écrit son motif. **Une seule demande en cours à la fois.** Sa place est gardée tout de suite.
3. Son CP et l'adjoint reçoivent une **copie** (cloche et écran « Rendez-vous des étudiants »). Ils ne décident pas.
4. Le bureau accorde, propose une autre heure, ou refuse avec une raison. L'accord donne le numéro du jour ; l'étudiant est prévenu dans sa messagerie et sur son téléphone.
5. À la porte, le bureau scanne le jeton, ou tape le numéro du jour ou le matricule, puis « Laisser entrer ».

## Temps géré tout seul

- Places calculées à la demande : jours ouverts, pause, fermetures, places prises, entretiens de l'étudiant avec une entreprise. Mois en cours et suivant ; un mois complet mène aux premières places libres.
- Tâche horaire (`rdv_tick`, dans `rappels_activites`) : rappel la veille et le jour même, rappel au bureau pour une demande sans réponse, demande « sans réponse à temps » quand l'heure passe, rendez-vous « manqué » après le retard accepté.
- Changer les horaires ne supprime aucun rendez-vous : le bureau voit combien tombent hors des nouvelles heures.
- Deux demandes simultanées pour la même place : une seule passe (verrou sur la fiche).

États : `attente`, `valide`, `refuse`, `annule`, `expire`, `venu`, `manque`.

## API (`/api/rendez-vous/`)

| Méthode | Chemin | Qui | Rôle |
|---|---|---|---|
| GET / POST | `` | étudiant | personnes à rencontrer et mes demandes ; demander `{responsable, motif, jour, heure}` |
| POST | `<id>/annuler/` | étudiant | annuler |
| GET | `<id>/jeton/` | étudiant concerné | numéro et contenu du QR code |
| GET | `copie/` | CP, adjoint | copie des demandes de l'auditoire |
| GET | `direction/` | tous | personnes visibles en tête de l'e-Valve |
| GET | `gestion/` | bureau | demandes et réglages |
| POST | `<id>/decision/` | bureau | `{accepter, raison?, jour?, heure?}` |
| POST | `controle/` | bureau | `{code}` puis `{entrer: <id>}` |
| POST / DELETE | `responsables/`, `responsables/<id>/` | bureau | fiches |
| GET | `responsables/<id>/places/` | étudiant, bureau | jours et heures libres |
| GET / POST / DELETE | `responsables/<id>/photo/` | lecture : ceux qui voient la fiche ; écriture : bureau | photo |

Une université ne voit et ne règle que sa direction ; un étudiant voit celle de son établissement et celle de STEP-Up. Les photos ne sont jamais publiques.

Tests : `backend/rendezvous/tests.py`, `mobile/test/audiences_test.dart`. Écrans : `frontend/src/pages/RendezVous.jsx`, `mobile/lib/features/rendezvous/`.
