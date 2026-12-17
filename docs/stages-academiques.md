# Stages académiques partagés par le serveur (phase 3b)

Les stages académiques ne restent plus sur l'appareil : l'étudiant, son Département des stages et les entreprises
voient les mêmes données, à jour. Application Django `backend/stages`, pont `frontend/public/js/remote.js`
(actif en ligne, ou en local avec `localStorage["stepup.remote"] = "1"`).

## Parcours

1. **Entreprise** : Profil > Stage académique, « Ouvert aux demandes » (places, filières). Une entreprise ouverte
   aux demandes, ou qui a une offre « Stage académique » publiée, est proposée aux étudiants.
2. **Étudiant** : Stage académique, demande d'autorisation avec 2 entreprises et une période souhaitée. Il faut
   que l'inscription soit validée, que le Département des stages de son établissement soit inscrit, et qu'il n'y ait ni code actif ni demande en attente.
3. **Département des stages** : il valide et génère le code en une seule opération (code, lettre officielle, messages à l'étudiant et aux 2 entreprises) ou refuse avec un motif. Il peut aussi générer un code directement depuis « Étudiants et codes », ou révoquer un code actif.
4. **Code** `SA-SIGLE-27XXXXXX-C` (caractère de contrôle) :
   - il vaut lettre de stage, valable uniquement auprès des 2 entreprises, 2 utilisations au plus, et expire à la fin du stage ;
   - il est définitivement verrouillé dès qu'une entreprise admet l'étudiant : l'autre entreprise et l'établissement sont prévenus, et les autres candidatures liées sont clôturées.
5. **Entreprise** : sous Stagiaires > Autorisations, elle valide le stage (un stage est créé et le code est verrouillé) ou le décline avec un motif.
   L'étudiant peut aussi postuler à une offre « Stage académique » avec son code :
   - le serveur vérifie le code, et l'étape Coordination est validée d'office ;
   - quand l'entreprise retient le candidat, le code est verrouillé et le stage est créé.
6. **Cotation** /20 (savoir-être /8, compétences /8, initiative /4), avec mention automatique :
   - les cotations sont envoyées par lot (`LOT-027-xxxx`), un lot par établissement ; une cotation envoyée est verrouillée ;
   - l'établissement valide (l'étudiant est prévenu) ;
   - une **rectification** est demandée avec un motif, une justification et une note proposée ; si l'établissement l'approuve, la cotation est déverrouillée 24, 48 ou 72 h ;
   - quand la note corrigée est enregistrée, elle est retransmise et reverrouillée ; à l'expiration du délai, la cotation est reverrouillée automatiquement ;
   - tout est journalisé (journal d'audit de la cotation).
7. **Messagerie établissement ↔ entreprise** : un fil de groupe par couple établissement/entreprise et un fil par stagiaire, créés avec le stage. Chaque message prévient l'autre côté.

L'établissement est reconnu par son nom (`User.universite` / organisation du compte Département des stages).
Les membres d'équipe agissent selon leurs tâches (`ent.aca.*`, `ent.stag.*`, `ent.etab.threads`, `uni.dem.*`,
`uni.codes.*`, `uni.cot.*`, `uni.suivi.*`, `etu.stage.request`).

## API

- `GET /api/stages/sync/` : instantané selon le rôle (codes, étudiants, demandes, stages, cotations reçues, lots, rectifications, fils, entreprises disponibles, compteurs).
- `POST /api/stages/<action>/` :

| Action | Rôle |
| --- | --- |
| `disponibilite` | entreprise |
| `demande` | étudiant |
| `demande-valider`, `demande-refuser`, `generer`, `revoquer` | Département des stages |
| `decliner`, `accueillir` | entreprise |
| `cotation`, `lot`, `rectification` | entreprise |
| `valider`, `rectification-decider` | Département des stages |
| `fil-envoyer`, `fil-lu` | les deux côtés |

Données d'essai locales (DEBUG seulement) : `python manage.py demo_stages` (après `demo_elections`) ; `--effacer` les retire.
