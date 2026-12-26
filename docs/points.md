# Points des étudiants (backend/points)

Étudiant : `#/points`. Coordination des universités et super administrateur : `#/coord/points`.

## Principe
- **Un point n'a pas de valeur en argent.** Le montant (en francs) se décide à chaque échange ou événement payant.
- **Validation en conseil** (`conseil.py`) : mission, événement, opportunité, récompense et échange portent deux signatures, STEP-Up (super administrateur) et la coordination de l'université. Proposer vaut signature de son côté ; la seconde met en ligne aussitôt. Modifier un élément pas encore validé efface les signatures ; une fois validé, ses points et conditions ne changent plus.
- **Point focal** (`PointFocal`) : compte de coordination désigné pour une université par le super administrateur. Il ne gère que son université. Sans point focal, rien ne peut être validé pour cette université.
- **Budgets** : STEP-Up fixe seul le sien (invitations, activités de tout STEP-Up). Une université propose le sien, STEP-Up le valide ; sinon STEP-Up attribue un forfait. L'université peut demander des points supplémentaires.
- **Budget absent ou épuisé** : l'application continue, le gain attend (`Attente`), puis `verser_attentes` le verse tout seul à l'approvisionnement (et chaque heure).
- Grand livre (`Mouvement`) et `Journal` figés : une erreur se corrige par une nouvelle ligne (modèle et déclencheur en base).

## Utiliser ses points
- Tous les points forment **un seul total**.
- **Échange** (`Seance`) : par paquet (« 2 points contre 20 000 FC », une fois par personne) ou montant par point, avec une enveloppe obligatoire.
- **La mission X paye** : échange réservé aux présents d'une mission ou d'un événement, même longtemps après, au plus les points gagnés là, une seule fois.
- **Événement payant** : plein tarif sans points, ou moins d'argent + des points ; choisi à l'entrée. L'argent est reçu à l'entrée (pas encore lié au paiement en ligne des activités).
- STEP-Up n'envoie pas l'argent : on paie par Mobile Money ou au guichet, puis on saisit la référence.

## Inviter un camarade
Lien `app.html#/inscription?invite=CODE` (WhatsApp). Rouge : inscrit. Vert : confirmé par son CP, point bloqué. Versé : 30 jours après la confirmation, si le camarade est actif (connecté au moins 3 semaines sur les 4 dernières, et une participation ou une invitation à son tour). Inactif : le point reste vert et bloqué jusqu'à ce qu'il devienne actif. Budget : celui de STEP-Up, règle `RECOMMANDATION`.

## Liens avec STEP-Up
`accounts/inscriptions.confirm_cp` → point vert · `paiements/services.scan` → présence d'un événement lié · `rappels_activites` (chaque heure) → `points.services.tick`. Une erreur des points ne bloque jamais l'entrée ni la validation.

## Droits
`coord.points.view` lire · `coord.points.manage` gérer et signer · `coord.points.scan` contrôler les entrées · `admin.points.budget` fixer les budgets (super administrateur).

## Essai local
`python manage.py demo_points` (DEBUG) ; `--effacer` vide tout le module. Tests : `python manage.py test points`.
