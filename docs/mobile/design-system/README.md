# STEP-Up Mobile

Système de design de l'application mobile STEP-Up (Flutter, Android puis iOS), pour les espaces **Étudiant** et **Coordination**. Il reprend la marque du site stepup.oyobiso.org : encre indigo, bleu nuit, jaune STEP-Up, filets fins et aucune ombre.

C'est la **phase 1** de la feuille de route mobile (`docs/mobile/feuille-de-route.md`). Les maquettes des phases 2 et 3 se construisent uniquement avec ces jetons et ces composants.

## Mise en place dans Figma

1. **Variables.** Créer quatre collections :
   - « Couleurs », avec deux modes, Clair et Sombre : une variable par jeton de couleur, valeurs de `tokens.json` ;
   - « Espacements » : `space-*` ;
   - « Rayons » : `radius-*` ;
   - « Tailles » : `size`, `breakpoint`.

   Le fichier `docs/mobile/design-system/figma-variables.json` du dépôt contient les mêmes valeurs, au format des jetons de design (W3C), prêtes à importer.
2. **Styles de texte.** Un style par entrée de Typographie (display, title-lg, title, subtitle, body, body-strong, label, caption, overline, matricule), en Inter Tight (Roboto Mono pour les codes).
3. **Composants.** Un composant Figma par carte de cette page, avec ses variantes (état, taille, mode, sens) ; les noms restent ceux de cette page (Button, TextField…).
4. **Pages du fichier.** Fondations · Composants · Étudiant (phase 2) · Coordination (phase 3) · Prototype (phase 4).

Règle unique : aucune couleur, taille ni rayon saisi à la main dans une maquette. Tout passe par une variable.

## Voix et contenu

- **Français d'abord**, puis anglais, arabe et chinois (les quatre langues du site). Vouvoiement.
- **Phrases courtes**, majuscule initiale seulement. Pas de capitales dans les titres, sauf les sur-titres (`overline`) et les sigles (UNIKIN, CP, RDC).
- **Boutons** : un verbe à l'infinitif (« Candidater », « Déposer mon dossier », « Payer »).
- **Messages** : dire ce qui s'est passé, puis quoi faire. Exemple : « Serveur injoignable : réessayez. »
- **Dates** en toutes lettres : « 19 novembre 2026 ». **Montants** : « 10 000 FC ». **Téléphone** : « +243 820 111 222 ».
- **Références** : matricule `ETU-26-3635634-X`, dossier `C1-027-0001`, mention `C1` ou `C1-A`. Elles s'affichent en police à chasse fixe, toujours de gauche à droite.
- **Noms** : NOM en capitales, puis le prénom : « MBUYI Grâce ».

## Couleurs

Deux modes, **Clair** et **Sombre**, avec les mêmes noms de jetons. Un écran ne contient jamais de couleur écrite en dur. C'est ce qui avait rendu des textes invisibles en mode Nuit sur le web (corrigé en décembre 2026).

- **Marque**
  - `brand-indigo` : l'aplat d'action (boutons, pastilles pleines, onglet actif).
  - `brand-night` : la carte de membre.
  - `brand-yellow` : l'accent rare (logo, mention de cohorte).
  - `brand-blue` : réservé au logo.
- **Surfaces** : `bg` pour l'écran, `surface` pour les cartes et les champs, `surface-muted` pour le discret, `wash` pour la lavande des sélections.
- **Filets** :
  - `line` sépare, mais ne délimite jamais seul une commande ;
  - `line-control` borde les champs (3:1) ;
  - `line-strong` marque la sélection.
- **Texte** :
  - `ink` pour le texte principal, `ink-2` pour le secondaire, `ink-3` pour le discret ;
  - `ink-4` est un décor seulement, jamais du texte ;
  - `action` pour les liens et les icônes actives ;
  - en sombre, `action` est éclairci (`#9aabff`), mais les aplats restent `brand-indigo`.
- **États** : succès `ok` sur `ok-bg`, attente `warn` sur `warn-bg`, erreur `err` sur `err-bg`. Une forme (point, icône) double toujours la couleur.
- **Documents** : CV et lettre de stage restent sur `paper` (blanc) dans les deux modes, comme à l'impression.

Contraste vérifié pour chaque paire annoncée dans les notes des jetons :
- au moins 4,5:1 pour le texte, dans les deux modes ;
- au moins 3:1 pour les bordures de commande et les icônes.

## Typographie

- **Inter Tight**, en graisses 300, 400 et 500. Roboto Mono pour les codes.
- Les tailles sont en dp, et suivent le réglage de taille de texte du téléphone jusqu'à 200 %.
- **Texte courant :**
  - en mode clair, `body` (300) ;
  - en mode sombre, `body-strong` (400), car le 300 paraît pâle sur le bleu nuit.
- **Titres :** interlettrage resserré quand la taille grandit. Chiffres tabulaires pour les scores et les compteurs.

## Espacement, formes, profondeur

- **Grille de 4 dp :**
  - marges d'écran `space-4` sur téléphone, `space-5` sur tablette ;
  - écart entre sections `space-6`.
- **Rayons :**
  - `radius-sm` (4) partout ;
  - `radius-md` (8) pour la carte de membre, la fenêtre du bas et les dialogues ;
  - `radius-pill` pour les pastilles.
- **Pas d'ombre :** la profondeur vient des teintes (`bg` → `surface` → `wash`) et des filets d'1 dp.

## Formats et mise en page

- **Conçu d'abord pour 360 dp** (`bp-compact`), le petit Android le plus répandu chez les étudiants. Rien ne déborde, et aucun texte n'est coupé au milieu d'un mot.
- **Téléphone** (`bp-phone`, 412 dp) : une colonne.
- **Tablette** (`bp-tablet`, ≥ 600 dp) : liste et détail côte à côte, et rail de navigation à la place de la barre du bas.
- **Zones tactiles :** 48 dp minimum (`touch-min`). Les actions principales se placent dans la moitié basse de l'écran, à portée du pouce.
- **Zones système :** respecter la barre d'état et la barre de gestes. La barre de navigation et le bandeau de décision restent au-dessus.

## Sens droite-gauche (arabe)

- **Mise en page en miroir :**
  - la navigation et le rail passent à droite, les onglets s'inversent ;
  - l'icône d'un bouton passe de l'autre côté ;
  - le reflet du squelette va de droite à gauche.
- **Icônes inversées :** celles qui indiquent une direction (`back`, `send`, `reply`, `ext`, `login`, `logout`).
- **Icônes jamais inversées :** coche, lecture et pause, horloge, logos.
- **Toujours de gauche à droite :** matricules, numéros de téléphone, montants et codes, même au milieu d'un texte arabe.
- **Dans Flutter :** utiliser les marges « début » et « fin » (EdgeInsetsDirectional), jamais « gauche » et « droite ».

## Iconographie

- **46 icônes** au trait (groupe Icons), sur une grille de 24 dp, trait de 1,5 dp, extrémités arrondies : ce sont les mêmes que sur le site web.
- **Couleur :** `ink-2` au repos, `action` quand l'icône est active, `on-brand` sur un aplat.
- **Taille :** 24 dp, ou 18 dp dans un bouton.
- **Dans les fichiers :** les SVG du groupe Icons sont tracés en `ink` (#061b31). Dans Flutter, les recolorer avec le jeton voulu.
- **Logo :** quatre barres montantes (Logos), toujours avec ses couleurs d'origine, jamais recoloré.

## Animations

- **Courbe standard :** `cubic-bezier(.2, .75, .1, 1)`.
- **Durées :**
  - `motion-fast` (120 ms) pour une pression ;
  - `motion-base` (200 ms) pour une sélection ou un message bref ;
  - `motion-slow` (320 ms) pour une fenêtre du bas ou un changement d'écran.
- **Réduire les animations** (réglage du téléphone) : plus de déplacement, seulement des fondus de 120 ms ou un changement direct.
- **Pas d'animation décorative** : chaque mouvement explique d'où vient ou où va un élément.

## Correspondance Flutter (phase 5)

- **Couleurs :** les jetons deviennent un `ThemeExtension`, avec deux instances (clair, sombre). Par exemple, `ColorScheme.primary` = `brand-indigo`.
- **Texte :** les styles de texte deviennent un `TextTheme` propre à STEP-Up.
- **Espacements et rayons :** des constantes `Space.s4`, `Radii.sm`.
- **Composants :** un widget par composant de cette page, avec le même nom (`SuButton`, `SuTextField`…).
