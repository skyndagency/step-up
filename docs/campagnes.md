# Campagnes d'inscription (lien + QR code)

L'administrateur crée une campagne ; l'étudiant scanne le QR code (ou ouvre le lien court) et crée son compte
en répondant à une question par écran, puis constitue son CV.

## Administrateur — `#/admin/campagnes` (menu « Campagnes »)

- **Nouvelle campagne** : nom (visible par l'étudiant), description, début et fin facultatifs, nombre maximal d'inscriptions facultatif.
- **Lien et QR code** : lien court `https://<domaine>/c/<CODE>` (code de 8 caractères, sans 0/O ni 1/I),
  QR code à télécharger (PNG) ou affiche à imprimer. Le QR code ne contient que le lien.
- **Inscrits** : nombre d'étudiants, nouveaux comptes, répartition par université, liste (nom, e-mail, date de naissance, niveau, filière).
- **Pause / Reprendre**, **Modifier**, **Supprimer** (les comptes créés sont conservés).

États : ouverte, en pause, pas encore ouverte, terminée, complète. Hors de l'état « ouverte », le lien affiche un message et refuse l'inscription.

## Étudiant — `/c/<CODE>` → `app.html#/campagne/<CODE>`

Une question par écran, barre de progression, Entrée pour valider, retour possible :

1. Nom (prénom, nom, postnom facultatif)
2. Date de naissance (JJ/MM/AAAA, entre 15 et 70 ans)
3. Université ou institut
4. Niveau (choix en un geste, passage automatique à la suite)
5. Filière
6. Pays et ville
7. E-mail (et téléphone facultatif)
8. Mot de passe et conditions d'utilisation → compte créé et rattaché à la campagne

Ensuite : installation de l'application proposée (l'étudiant n'a qu'à valider la fenêtre du navigateur ;
sur iPhone, mode d'emploi « Sur l'écran d'accueil »), puis **Constituer mon CV**.
La date de naissance et le postnom pré-remplissent aussi la candidature à la Cohorte.

### Membre déjà inscrit qui remplit le formulaire

Le formulaire va jusqu'au bout. Avant de créer le compte, le serveur croise les réponses avec les comptes étudiants :
même e-mail, ou même téléphone, ou même nom complet avec la même date de naissance (campagne précédente) ou la même université.
Le nom seul ne suffit jamais.

- Trouvé : écran **« Est-ce vous ? »** avec seulement le prénom et l'e-mail masqué (`d•••@e•••.com`).
- **Oui, c'est moi** : le compte s'ouvre avec le mot de passe saisi dans le formulaire s'il est le bon ; sinon l'application
  demande le mot de passe du compte (lien « Mot de passe oublié ? »). Mêmes règles que la connexion : 5 erreurs → compte verrouillé 5 minutes.
  Puis **« Bienvenue, <prénom> ! Heureux de vous revoir »**, compte rattaché à la campagne, aucun doublon créé.
- **Non, ce n'est pas moi** : le nouveau compte est créé (si l'e-mail est déjà pris, l'étudiant doit en indiquer un autre).

Le compte ne s'ouvre jamais sans son mot de passe : connaître le nom et la date de naissance de quelqu'un ne permet pas d'entrer dans son compte.

Déjà un compte : « Se connecter » sur la page de la campagne → simple rattachement. Un compte déjà connecté qui
scanne est rattaché directement ; un second scan affiche « Vous êtes déjà inscrit ».

## API (`backend/campagnes`)

| Méthode | Adresse | Accès |
|---|---|---|
| GET, POST | `/api/campagnes/admin/` | super administrateur |
| GET, PATCH, DELETE | `/api/campagnes/admin/<id>/` | super administrateur |
| GET | `/api/campagnes/c/<CODE>/` | public (nom, état ; aucune donnée personnelle) |
| POST | `/api/campagnes/c/<CODE>/join/` | étudiant connecté |
| POST | `/api/campagnes/c/<CODE>/match/` | public (« déjà membre ? » : prénom, e-mail masqué, référence signée 15 min) — 20/min |
| POST | `/api/campagnes/c/<CODE>/claim/` | public (référence + mot de passe du compte → e-mail pour la connexion) — limite `login` |

Limite de débit `campaign` : 60/min. Chaque création, modification, suppression et inscription est inscrite au journal.

## Avant la mise en ligne

- Les inscriptions sont limitées à **5 par minute et par adresse IP** (`register`). Sur un stand où tous les
  téléphones partagent le même Wi-Fi, il faudra relever cette limite pendant les campagnes.
- Le lien court `/c/<CODE>` est géré par `deploy/nginx-web.conf` (production) et `vite.config.js` (développement).
