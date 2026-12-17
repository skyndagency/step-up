# Agenda et Cohorte 1 partagés par le serveur (phase 3d)

Ces deux modules sont reliés aux écrans par `frontend/public/js/remote.js`, actif en ligne, ou en local avec `localStorage["stepup.remote"] = "1"`.
Après cette phase, toutes les données métier sont partagées par le serveur.

## Agenda des rendez-vous (`backend/jobs/agenda.py`, modèle `jobs.Appointment`)

- **Planification** : quand l'entreprise passe une candidature en « Entretien » ou « Retenu », le créneau choisi part au serveur (`appointment`). Le serveur le revérifie :
  - entre 07:00 et 20:00, 15 minutes au moins, dans le futur ;
  - sans chevauchement ni dans l'agenda de l'entreprise ni dans celui du candidat ;
  - avec l'adresse et la personne à contacter, ou un lien de visioconférence, plus une note de convocation de 20 caractères au moins.
  Le rendez-vous précédent du même type est alors remplacé.
- **Messages** : le candidat reçoit le récapitulatif, et l'entreprise une confirmation.
- **Visibilité** :
  - l'étudiant voit ses rendez-vous, l'entreprise les siens, la Coordination tous ;
  - pour planifier, l'entreprise voit les créneaux déjà occupés par ses candidats chez d'autres entreprises, sans aucun détail.
- **Annulation** : `POST /api/jobs/rendez-vous/<id>/annuler/ {motif}`, par l'entreprise (tâche `ent.agenda.manage`) ou la Coordination (`coord.agenda.manage`). Le candidat est prévenu, et l'annulation est inscrite dans l'historique de la candidature.

## Cohorte 1 (`backend/cohorte`)

- **Brouillon** : enregistré automatiquement sur le serveur. Un brouillon commencé sur l'appareil avant la phase 3d est repris une fois ; ses fichiers doivent être rejoints.
- **Pièces jointes** :
  - de vrais fichiers PDF, JPG ou PNG (le CV en PDF seulement), 5 Mo au plus, contrôlés par leur signature binaire ;
  - ils sont lisibles par le candidat, et par la Coordination une fois le dossier déposé ;
  - le CV en ligne peut être joint à la place d'un fichier.
- **Dépôt** : même liste de contrôle que le formulaire. Il donne la référence `C1-027-xxxx` et met à jour le profil (université, filière, niveau, ville), avec un accusé de réception au candidat et un message à la Coordination.
- **Jury** :
  - critères éliminatoires, grille sur 100 (une grille par juré, moyenne du jury) et critères de mobilité internationale (seuil de 80) ;
  - étapes : présélection, entretien, délibération, puis admis, liste d'attente, non retenu ou éliminé, avec un seuil d'admission de 65 ;
  - tâches `coord.coh.*`.
- **Admission** : elle attribue l'identifiant `SU-C1-027-xxxx` au candidat, qui est prévenu à chaque étape. Il ne voit jamais les notes ni les commentaires du jury.

| Route | Rôle |
| --- | --- |
| `GET /api/cohorte/sync/` | mon dossier (étudiant) ou liste des dossiers déposés (Coordination) |
| `POST /api/cohorte/brouillon/` | `{form, pieces}` |
| `POST /api/cohorte/piece/` | envoi d'une pièce (multipart `kind`, `file`) |
| `GET /api/cohorte/piece/<id>/` | lecture d'une pièce |
| `POST /api/cohorte/deposer/` | `{university_name}` |
| `POST /api/cohorte/<id>/` | `{action: eval \| checks \| advance, …}` |

## Parcours académique (section B) : cohérence statut, promotion, niveau, année

| Statut | Promotion | Niveau d'étude | Année académique |
| --- | --- | --- | --- |
| En cours de cursus | toutes, sauf « diplômé » | au plus celui de la promotion (en L3 : Bac+3 au plus) | année en cours |
| Finaliste | fin de cycle seulement : L2 / G2 sortant, L3 / G3, Master 2, doctorat | au plus celui de la promotion | année en cours |
| Jeune diplômé (moins de 12 mois) | sans objet (grisée) | diplôme obtenu (Bac+1 et plus) | sans objet (grisée) |

- Changer de statut efface ce qui ne concorde plus (promotion ou niveau), et un message invite à le choisir à nouveau.
- Les mêmes règles sont appliquées à l'écran (`store.js`, `Cohorte.parcours`) et au dépôt sur le serveur (`backend/cohorte/flow.py`, `parcours_issues`).

## Plusieurs cohortes (Cohorte 1, Cohorte 2…)

Une cohorte dure **12 mois de parcours**, calés sur l'année académique (`cohorte.models.Cohort`) :

| Période | Étape | État |
| --- | --- | --- |
| Octobre – janvier | Candidatures | `candidatures` |
| Janvier – mars | Sélection | `selection` |
| Avril | Lancement | `parcours` |
| Avril – décembre | Parcours (Training, mentorat, stages, projets) | `parcours` |
| Janvier – mars suivants | Bilan, clôture | `cloturee` |

- **Une seule cohorte** accepte les dépôts à la fois. À la date de clôture des candidatures, la tâche horaire « rappels » la fait passer en sélection.
- **Préparer la cohorte suivante** (Coordination, tâche `coord.coh.decide`) : son calendrier et ses seuils sont repris de la précédente, un an plus tard, et restent modifiables.
- **Ouvrir les candidatures** d'une nouvelle cohorte invite les non retenus, les éliminés et la liste d'attente des cohortes précédentes à repostuler. Leur formulaire est recopié, sans les pièces ni la déclaration sur l'honneur.
- **Les admis** ne repostulent pas. Ils gardent leur mention (« C1-A »).
- **Références** : `C1-027-0001`, `C2-028-0001`. La mention du matricule suit le dernier dossier déposé.
- **La Coordination** passe d'une cohorte à l'autre en haut de l'écran Sélection. Les dossiers des cohortes clôturées restent consultables.

Routes : `GET /api/cohorte/sync/?cohorte=N`, `POST /api/cohorte/cohortes/` (cohorte suivante), `PATCH /api/cohorte/cohortes/<id>/` (dates, seuils, places, état).
