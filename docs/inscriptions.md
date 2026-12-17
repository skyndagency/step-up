# Validation des inscriptions étudiantes

## Règle

- **Inscription en ligne** (formulaire ou Google) : le compte est créé, l'étudiant peut se connecter, mais son
  inscription est **en attente** et il n'a **pas encore de matricule STEP-Up**. Un bandeau l'en informe.
- **Validation** : la Coordination, le super administrateur ou un membre d'équipe ayant la tâche
  « Valider ou refuser une inscription étudiante » clique sur **Accepter** (`#/coord/inscriptions`).
  Le matricule `ETU-AA-NNNNN` est attribué automatiquement et l'étudiant est notifié.
- **Refus** : un motif est obligatoire ; l'étudiant le reçoit, corrige son profil et clique
  « Demander un nouvel examen » (retour en attente).
- **Exception des campagnes** : un étudiant qui s'inscrit (ou se rattache) par une campagne ouverte, de la
  Coordination ou d'un CP (72 h), est validé aussitôt et reçoit son matricule sans attendre.
- Comptes créés par le super administrateur et comptes déjà existants : validés.

## Ce que l'attente bloque

Tout ce qui demande un matricule : rejoindre son auditoire (par le matricule ou le téléphone du CP) et
se porter candidat chef de promotion. Le reste de l'espace étudiant reste ouvert.

## Notifications

À chaque nouvelle inscription en attente, chaque validateur reçoit **une seule** notification non lue,
mise à jour avec le nombre d'inscriptions à valider (pas d'avalanche pendant une rentrée).

## API

| Méthode | Chemin | Rôle |
|---|---|---|
| GET | `/api/auth/inscriptions/?statut=attente\|refusee\|validee&q=` | Coordination (`coord.insc.view`) |
| POST | `/api/auth/inscriptions/<id>/` `{action: accepter\|refuser, note}` | Coordination (`coord.insc.validate`) |
| POST | `/api/auth/inscriptions/lot/` `{ids: [...]}` | Coordination (`coord.insc.validate`) |
| POST | `/api/auth/inscription/reexamen/` | Étudiant refusé |

Champs du compte : `inscription` (attente / validee / refusee), `inscription_note`, `inscription_source`
(coordination / campagne), `inscription_at`, `inscription_by`. Code : `backend/accounts/inscriptions.py`,
tests : `backend/accounts/tests_inscriptions.py`, interface : `frontend/src/pages/Inscriptions.jsx`.
