# Phase 2A · Compte et parcours (Étudiant)

23 écrans de 360 dp, en mode clair et en mode nuit, plus 2 écrans témoins en arabe (50 fichiers).

- `../kit.mjs` : composants du système de design, à partir de `design-system/tokens.json`. Il servira aux phases 2B à 3D.
- `ecrans.mjs` : contenu des écrans et liens entre eux. Données fictives.
- `construire.mjs` : `node construire.mjs <dossier>` écrit le canevas (un fichier par écran et `canvas.json`).

| Rangée | Écrans |
| --- | --- |
| Entrer | Bienvenue, Connexion, erreur, mot de passe oublié, lien envoyé |
| S'inscrire | Identité, Contact, Études, choix de l'université, Mot de passe, fin d'inscription après Google |
| Mon parcours | Demande envoyée, à corriger, matricule attribué, carte à régler, carte débloquée |
| Carte et paiement | Moyen, Mobile Money, en attente, refusé, virement, confirmé, carte en plein écran |

## Choix faits

- Le long formulaire du site devient **quatre étapes courtes**, avec les mêmes champs et les mêmes règles.
- L'accueil met en avant **une seule action**, puis les cinq étapes : inscription, matricule, confirmation par le CP, dossier Cohorte, carte.
- La confirmation par le CP et le dossier Cohorte peuvent avancer **en même temps**, comme sur le site.
- La carte s'ouvre en plein écran ; son QR code contient le matricule.

## À trancher plus tard

- Coordonnées bancaires du virement : laissées entre crochets.
- La luminosité au maximum et le paiement suivi hors de l'application se feront en Flutter (phases 6A et 9E).
- Module Points, ajouté au site après la feuille de route : une tuile sur l'accueil, les écrans restent à placer en 2D.
