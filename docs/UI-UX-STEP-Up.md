# STEP-Up · Spécification UI / UX complète

> Document de référence pour **reproduire à l'identique** l'interface et l'expérience STEP-Up dans une autre application (web, React/Next, Vue, Flutter, natif…).
> Il décrit le **quoi** (apparence, composants, écrans), le **comment** (animations, comportements, règles) et le **pourquoi** (principes UX).
> Source : le prototype `D:\SiteWeb` (`index.html`, `connexion.html`, `app.html`, `presentation-mobile.html`, `css/*`, `js/*`).

**Ordre conseillé pour reproduire :** 1. Tokens (§2) → 2. Composants de base (§5.1 à 5.4) → 3. Coque de l'application (§7.3) → 4. Écrans par rôle (§7.4) → 5. Site public et animations (§6, §7.1) → 6. Règles UX et états (§8) → 7. Vérifier la checklist (§11).

---

## Sommaire

1. [Identité et principes](#1-identité-et-principes)
2. [Design tokens](#2-design-tokens)
3. [Logo et icônes](#3-logo-et-icônes)
4. [Grilles, mise en page, points de rupture](#4-grilles-mise-en-page-points-de-rupture)
5. [Composants](#5-composants)
6. [Système d'animation](#6-système-danimation)
7. [Pages et écrans](#7-pages-et-écrans)
8. [Expérience utilisateur : navigation, parcours, règles](#8-expérience-utilisateur)
9. [Contenus et microcopie](#9-contenus-et-microcopie)
10. [Accessibilité, responsive, langues](#10-accessibilité-responsive-langues)
11. [Checklist de reproduction](#11-checklist-de-reproduction)

---

## 1. Identité et principes

**Signature :** « registre à l'encre indigo sur verre dépoli ». Un langage d'instrument financier : fond blanc froid, titres bleu nuit très fins, **une seule couleur d'action** (indigo `#533afd`), presque aucun décor, de grands blancs, des filets de 1 px.

**STEP-Up** = *step up*, « monter d'une marche ». Métaphore visuelle centrale : **l'escalier à 5 marches** (barres de hauteurs croissantes 34 / 50 / 66 / 83 / 100 %), la 5ᵉ marche pleine en indigo, surmontée d'un triangle (l'étoile du logo).

### Les 12 règles à ne jamais casser

| # | Règle |
|---|---|
| 1 | **Une seule couleur d'accent** : indigo `#533afd` pour boutons, liens, icônes actives, focus. Jamais en aplat sur de grandes zones (sauf bandeau CTA final et cartes de contraste). |
| 2 | **Graisse 300 partout**, même à 112 px. 400 uniquement pour boutons, navigation, libellés courts. 500 seulement pour le mot-symbole « STEP-UP ». Jamais de gras 600/700. |
| 3 | **L'interlettrage se resserre quand la taille augmente** : −0,01 em (≤ 26 px), −0,02 em (32–48 px), −0,025 em (56 px), −0,03 à −0,04 em au-delà. |
| 4 | **Chiffres tabulaires** : `font-feature-settings: "ss01" on, "tnum" on` sur tout le texte. |
| 5 | **Rayon 4 px** pour boutons, champs, cartes, menus. Pilule (9999 px) uniquement pour les tags/chips. Rond uniquement pour avatars-points, curseur, pastilles. |
| 6 | **Pas d'ombre portée** sur l'UI. La profondeur vient des teintes de fond (blanc → mist → frost → wash → indigo) et des filets 1 px. (Exceptions : le téléphone de la démo, et le flou de verre `backdrop-filter`.) |
| 7 | **Texte aligné à gauche**. Le centrage est réservé aux états vides et à la légende de la démo mobile. |
| 8 | Chaque bouton principal est **accompagné d'un bouton secondaire « ghost »** (contour lavande). |
| 9 | Les sections sont séparées par **des filets 1 px `#e5edf5` et ~96–144 px d'espace**, pas par des ombres. |
| 10 | **Tout bouge, mais avec retenue** : une seule courbe d'accélération (`cubic-bezier(.2,.75,.1,1)`), des durées de 0,25 à 1,3 s, et tout se coupe si l'utilisateur demande moins d'animations. |
| 11 | **Une étiquette de section** (12 px, majuscules, couleur smoke, trait indigo de 24 px devant) précède chaque grand titre. |
| 12 | Les **statuts** sont toujours un tag pilule avec pastille de couleur (vert actif, ambre en attente, rouge suspendu/refusé, indigo pour le rôle). |

---

## 2. Design tokens

### 2.1 Couleurs

| Token | Hex | Rôle |
|---|---|---|
| `--indigo` | `#533afd` | Action : bouton principal, lien, icône active, focus, barre de progression, sélection |
| `--indigo-hover` | `#7389ff` | Survol du bouton principal, accents secondaires, pastilles « live » |
| `--ink` | `#061b31` | Texte principal, titres |
| `--steel` | `#50617a` | Texte courant secondaire (paragraphes de corps dans les cartes) |
| `--slate` | `#64748d` | Texte d'aide, légendes, métadonnées (≤ 1 phrase) |
| `--smoke` | `#839bc8` | Étiquettes de section, dates, éléments décoratifs |
| `--white` | `#ffffff` | Fond principal, cartes |
| `--mist` | `#f8fafd` | Bandeaux de section, barre latérale, pied de page, survols légers |
| `--frost` | `#e5edf5` | Bordures, filets, pistes de jauges, fonds de tag neutres |
| `--lavender` | `#b9b9f9` | Contour des boutons ghost, survol de cartes |
| `--lilac` | `#d6d9fc` | Bordures douces (chips, puces numérotées) |
| `--wash` | `#e8e9ff` | Fond teinté : tag de rôle, élément sélectionné, chip actif |
| `--deep` | `#182659` | Avatar entreprise, carte membre, dégradés sombres |
| `--amethyst` | `#7f71e6` | Variante de dégradé (texte animé, formes) |

**Couleurs sémantiques (application uniquement)**

| Token | Hex | Fond associé | Usage |
|---|---|---|---|
| `--ok` | `#0f7b4f` | `--okbg #e3f4ec` | Actif, validé, admis, retenu |
| `--warn` | `#8a5a00` | `--warnbg #fff4d6` | En attente, entretien, à examiner, mot de passe temporaire |
| `--err` | `#c0273b` | `--errbg #fde8eb` | Suspendu, refusé, erreur, action destructive |

**Couleurs de marque du logo (uniquement dans le logo)** : nuit `#061b31` (ou blanc sur fond sombre), bleu `#1F7AE0`, jaune `#F7C918`.

**Progression des surfaces (de la plus calme à la plus forte)** : `#fff` → `#f8fafd` → `#e5edf5` → `#e8e9ff` → `#533afd`.

### 2.2 Typographie

- **Police** : Söhne (sohne-var) d'origine ; **substitut utilisé : Inter Tight** (Google Fonts, graisses 300/400/500). Pile de secours : `ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif`.
- **Monospace** (codes, endpoints) : `ui-monospace, Consolas, monospace`.
- `-webkit-font-smoothing: antialiased`, `line-height` de base 1,4.

| Rôle | Taille | Graisse | Interligne | Interlettrage | Où |
|---|---|---|---|---|---|
| Display (hero) | `clamp(52px, 8vw, 112px)` | 300 | 0,96 | −0,04 em | Titre d'accueil |
| H2 section | `clamp(34px, 4.4vw, 56px)` | 300 | 1,03 | −0,025 em | Titres de sections (max 16 ch) |
| H2 CTA final | `clamp(40px, 6vw, 84px)` | 300 | 1,03 | −0,025 em | Bandeau final (max 14 ch) |
| Manifeste | `clamp(28px, 3.8vw, 52px)` | 300 | 1,12 | −0,025 em | Texte révélé au défilement |
| Chiffre-clé | `clamp(48px, 5.6vw, 80px)` | 300 | 1 | −0,04 em | Statistiques |
| H1 écran app | `clamp(30px, 3.2vw, 44px)` | 300 | 1,05 | −0,03 em | Titre de page de l'espace connecté |
| H1 connexion | `clamp(30px, 3vw, 40px)` | 300 | 1,05 | −0,025 em | Formulaires d'auth |
| Titre de carte | 20–24 px | 300 | 1,15 | −0,015 em | Cartes, lecteur de message |
| Lead | `clamp(18px, 1.7vw, 22px)` | 300 | 1,4 | −0,01 em | Chapeau sous H2 (couleur slate/steel, max 46 ch) |
| Corps | 15–16 px | 300 | 1,5 | 0 | Paragraphes |
| Bouton / nav | 14 px | 400 | 1 | −0,01 em | Boutons, liens de menu |
| Petit / aide | 12–13 px | 300 | 1,4 | 0 | Hints, métadonnées |
| Étiquette | 11–12 px | 400 | — | +0,08 à +0,1 em, MAJUSCULES | Étiquettes de section, en-têtes de groupe |

### 2.3 Espacements, rayons, profondeur

- **Unité de base : 8 px.** Échelle : 4 · 6 · 8 · 12 · 16 · 20 · 24 · 28 · 32 · 40 · 48 · 56 · 64 · 80 · 96 · 144.
- Padding des sections publiques : `clamp(80px, 10vw, 144px)` haut et bas.
- Padding des cartes : 24 px (app), 32 px (site public).
- Espace entre cartes d'une grille : 12–16 px. Espace entre boutons d'une paire : 8 px.
- **Rayons** : `--r: 4px` (défaut) · 6 px (modale, carte membre arrondie 12 px, maquette 8 px) · 9999 px (tags, chips, badges).
- **Profondeur** : aucune `box-shadow` d'UI. Verre dépoli : `background: rgba(255,255,255,.8); backdrop-filter: saturate(180%) blur(18px)` (barre de navigation, topbar, barre d'onglets mobile).
- **Voile de modale** : `rgba(6,27,49,.38)` + `backdrop-filter: blur(3px)`.

### 2.4 Mouvement

| Token | Valeur |
|---|---|
| `--ease` | `cubic-bezier(.2,.75,.1,1)` (sortie rapide, arrivée très douce) — **la seule courbe du projet** |
| Micro (couleur, bordure) | 0,2–0,3 s |
| Survol de carte / élévation | 0,4–0,6 s |
| Entrée d'élément (reveal) | 1–1,1 s |
| Croissance de l'escalier / filets | 1,2–1,4 s |
| Décalage entre éléments (stagger) | 60–100 ms (app), 70 ms par mot (titres) |
| Interpolation curseur / dégradé | `lerp` 0,18 (anneau), 0,04 (dégradé) |

### 2.5 Points de rupture et calques

| Largeur | Effet |
|---|---|
| ≤ 1180 px | App : cartes KPI 4 → 2 colonnes ; messagerie resserrée |
| ≤ 1080 px | Site : la nav se replie en burger ; lignes d'offres simplifiées |
| ≤ 980 px | App : barre latérale hors champ + barre d'onglets en bas ; messagerie en une colonne |
| ≤ 900 px | Site : toutes les grilles à 2 colonnes passent à 1 ; défilement horizontal natif pour la vitrine ; auth en une colonne |
| ≤ 700 px | App : tableaux transformés en cartes |
| ≤ 600 px | Formulaires sur 1 colonne ; cartes KPI 1 colonne |

`z-index` : curseur 200 · barre de progression 120 · nav 100 · toasts 100 · menu contextuel 90 · modale/drawer 81 · voile 80 · topbar imperso. 60 · tabbar 45 · sidebar 40 · topbar 30.

### 2.6 Tokens prêts à copier

**CSS**

```css
:root{
  --indigo:#533afd;--indigo-hover:#7389ff;--ink:#061b31;--steel:#50617a;--slate:#64748d;--smoke:#839bc8;
  --mist:#f8fafd;--frost:#e5edf5;--lavender:#b9b9f9;--lilac:#d6d9fc;--wash:#e8e9ff;--deep:#182659;--amethyst:#7f71e6;
  --ok:#0f7b4f;--okbg:#e3f4ec;--warn:#8a5a00;--warnbg:#fff4d6;--err:#c0273b;--errbg:#fde8eb;
  --font:'Inter Tight','sohne-var',ui-sans-serif,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;
  --ease:cubic-bezier(.2,.75,.1,1);--r:4px;--max:1320px;
}
body{font-family:var(--font);font-weight:300;color:var(--ink);font-feature-settings:"ss01" on,"tnum" on;-webkit-font-smoothing:antialiased;line-height:1.4}
::selection{background:var(--wash);color:var(--indigo)}
:focus-visible{outline:2px solid var(--indigo);outline-offset:2px}
```

**Tailwind (v3 `theme.extend`)**

```js
colors:{ indigo:{DEFAULT:'#533afd',hover:'#7389ff'}, ink:'#061b31', steel:'#50617a', slate:'#64748d', smoke:'#839bc8',
  mist:'#f8fafd', frost:'#e5edf5', lavender:'#b9b9f9', lilac:'#d6d9fc', wash:'#e8e9ff', deep:'#182659', amethyst:'#7f71e6',
  ok:{DEFAULT:'#0f7b4f',bg:'#e3f4ec'}, warn:{DEFAULT:'#8a5a00',bg:'#fff4d6'}, err:{DEFAULT:'#c0273b',bg:'#fde8eb'} },
fontFamily:{ sans:['"Inter Tight"','sohne-var','ui-sans-serif','system-ui','sans-serif'] },
fontWeight:{ light:'300', normal:'400', medium:'500' },
borderRadius:{ DEFAULT:'4px', pill:'9999px' },
transitionTimingFunction:{ step:'cubic-bezier(.2,.75,.1,1)' },
maxWidth:{ page:'1320px' }
```

**Flutter / natif** : `primary #533AFD`, `onSurface #061B31`, `surface #FFFFFF`, `surfaceVariant #F8FAFD`, `outline #E5EDF5`, `secondaryContainer #E8E9FF`, `error #C0273B`; `fontWeight: w300` par défaut; `BorderRadius.circular(4)`; `Curves` : `Cubic(.2,.75,.1,1)`; `elevation: 0` partout.

---

## 3. Logo et icônes

### 3.1 Logo (escalier + étoile)

```html
<svg viewBox="0 0 120 120" width="30" height="30" aria-hidden="true">
  <rect x="8"  y="82" width="22" height="30" rx="3" fill="#061b31"/>
  <rect x="36" y="62" width="22" height="50" rx="3" fill="#061b31"/>
  <rect x="64" y="42" width="22" height="70" rx="3" fill="#1F7AE0"/>
  <rect x="92" y="34" width="22" height="78" rx="3" fill="#F7C918"/>
  <path d="M103 6 L118 28 L88 28 Z" fill="#F7C918"/>
</svg>
```

- Mot-symbole « **STEP-UP** » : 15–16 px, graisse 500, interlettrage +0,04 em, espacé de 10 px du pictogramme.
- **Sur fond sombre** (carte membre, panneau de connexion) : les deux premières barres passent en `#fff`.
- **Survol** : le pictogramme tourne de −8° et grossit à 1,08 en 0,6 s.
- Tailles : 30 px (nav), 28 px (sidebar), 26 px (carte membre, démo), 20 px (dos de carte).

### 3.2 Icônes

Style unique : **trait 1,5 px, `stroke-linecap/linejoin: round`, sans remplissage**, `viewBox 0 0 24 24`, 18 px (22 px dans la barre d'onglets mobile), couleur `currentColor`.

Jeu utilisé (chemins SVG dans `js/app.js`, objet `P`) : `home, mail, user, users, grid, pulse, sliders, inbox, send, trash, pen, reply, fwd, eye, undo, search, plus, dots, check, x, key, login, pause, play, dl, shield, id, back, ext` + `news, board, cv, bag, globe` (modules).

**Flèche de survol « Stripe »** (dans tous les boutons/liens d'action) — 10 × 10 px, trait 1,6 :

```html
<svg class="ha" viewBox="0 0 10 10"><path class="l" d="M0 5h7"/><path class="t" d="M1 1l4 4-4 4"/></svg>
```
Au repos : chevron seul. Au survol du parent : la tige `.l` apparaît (opacité 0 → 1, 0,25 s) et la pointe `.t` glisse de 3 px à droite (0,3 s, `--ease`).

---

## 4. Grilles, mise en page, points de rupture

### 4.1 Site public
- Conteneur : `max-width: 1320px; margin: auto; padding: 0 clamp(20px, 4vw, 48px)`.
- Grilles : 2 colonnes asymétriques (1,15 / 0,85 pour le hero ; 0,9 / 1,1 pour les piliers ; 0,8 / 1,2 pour le parcours) ; 3 colonnes (avantages, partenaires) ; 4 colonnes (statistiques) ; acronyme 4 + 1,25.
- Alternance de fonds : blanc, puis bandeau `mist` (avec filets haut/bas) pour « L'application », « Carte membre » et « Vitrine ».

### 4.2 Espace connecté (coque)
```
┌──────────────┬───────────────────────────────────────────────┐
│ SIDEBAR 252  │ TOPBAR 64 (verre) : ☰ · rôle · page   ✉ Site ⎋ │
│ mist, sticky │───────────────────────────────────────────────│
│ logo         │ VUE  padding clamp(24,3vw,40) · max 1280      │
│ nav (groupes)│                                               │
│ ...          │                                               │
│ carte « moi »│                                               │
└──────────────┴───────────────────────────────────────────────┘
mobile (≤980) : sidebar hors champ (272 px, glisse) + voile + TABBAR en bas
```

### 4.3 Connexion
Écran partagé 50 / 50 : à gauche panneau de marque animé (dégradé indigo), à droite formulaire centré `max-width: 440px`. Mobile : panneau en bandeau au-dessus.

---

## 5. Composants

> Pour chaque composant : **anatomie → dimensions → états → comportement**.

### 5.1 Boutons

| Variante | Fond | Texte | Bordure | Survol |
|---|---|---|---|---|
| `primary` | `#533afd` | blanc | — | fond `#7389ff` + **reflet** (bande blanche à 35 % qui balaie de gauche à droite en 0,8 s) |
| `ghost` | blanc/transparent | indigo | 1 px `#b9b9f9` | fond `wash`, bordure indigo |
| `quiet` | transparent | steel | — | fond `mist`, texte ink |
| `light` (sur indigo) | blanc | indigo | — | fond `wash` |
| `ghost-light` (sur indigo) | transparent | blanc | 1 px blanc 45 % | fond blanc 12 % |
| `danger` | `#c0273b` | blanc | — | `#a51f31` |

- Dimensions : texte 14 px / 400, padding **15,5 × 24 px** (site) ou 13 × 20 px (app), `sm` = 9–11 × 13–16 px, 13 px. Espace icône–texte 8–10 px.
- États : `disabled` opacité 0,55 ; **chargement** : spinner 14 px (anneau 1,5 px, rotation 0,7 s) + libellé d'action (« Connexion… », « Envoi via Gmail API… »).
- **Sur téléphone (≤ 600 px) et dans l’application : la pilule** (`boutons.css`, `lib/boutons.js`, `Bouton` en Flutter). Hauteur 48 px (`sm` 42 px), rayon 24 px, sans ombre. Plein : action principale ; teinté (`primary` en `sm`, `--ton`) : action utile ; contour : secondaire ; texte seul : annuler ; rouge doux : action risquée. Appui : rayon 12 px, voile à 10 % et onde depuis le doigt. Attente : un arc. Réussi (site) : vert `#137a48` et coche 1,5 s, quand un message de succès s’est affiché. Icône activée : carré doux plein. Choix actif : plein, avec une coche. Mouvement réduit : ni onde, ni transition. C’est l’exception à la règle 5.
- **Magnétique** (site public, pointeur fin uniquement) : le bouton suit le curseur de 22 % en X et 35 % en Y ; retour en 0,5 s à la sortie.
- Lien d'action (`.link`) : indigo 400, 16 px, flèche de survol.

### 5.2 Champs de formulaire
- `input/select` : hauteur 44 px (40 px dans les barres d'outils), padding 0 14 px, 15 px / 300, bordure 1 px frost, rayon 4. Survol : bordure lilac. Focus : bordure indigo (pas d'anneau épais).
- `textarea` : min 140 px, padding 12 × 14, interligne 1,5, redimensionnable verticalement.
- Libellé au-dessus (13 px / 400, ink), aide dessous (12 px slate), erreur dessous (12 px rouge).
- **Erreur** : bordure rouge + **secousse** horizontale ±4 px en 0,4 s.
- Mot de passe : bouton œil (36 × 36) à droite ; actif = icône indigo.
- **Jauge de mot de passe** : 4 segments de 3 px ; couleurs selon le score : rouge → orange `#d9822b` → `#7389ff` → vert. Texte : « Faible / Correct / Bon / Excellent » ou « Il manque : … ».
- Case à cocher : 16 × 16, bordure lavande, rayon 3 ; cochée = fond indigo + coche blanche dessinée en CSS.
- **Interrupteur** : 40 × 22, piste frost → indigo, pastille blanche 16 px qui glisse de 18 px (0,35 s).
- **Champ destinataires (chips)** : boîte qui grandit ; chaque adresse devient une pilule `wash/indigo` avec ×, rouge si invalide ; suggestions sous le champ (avatar + nom + e-mail · rôle), navigation ↑ ↓ Entrée, ajout par Entrée, virgule, point-virgule, Tab ou perte de focus ; Retour arrière supprime le dernier.
- **Combobox référentiels** (pays/ville, université, niveau, filière) : rôle ARIA `combobox` + `listbox`, recherche sans accents ni casse, correspondance surlignée, option « Utiliser « … » » pour une saisie libre, normalisation automatique (majuscule initiale, sigles conservés, apostrophe typographique).

### 5.3 Tags, chips, badges, avatars
- **Tag de statut** : pilule 12 px / 400, padding 3 × 10, pastille ronde 6 px de la couleur du texte. `actif` vert, `en_attente` ambre, `suspendu` rouge, neutre `frost/steel`. **Tag de rôle** : `wash/indigo`, sans pastille.
- **Chip filtre** (site, offres) : pilule bordure lilac ; actif = fond indigo, texte blanc.
- **Badge de compteur** (menu) : pilule indigo, 11 px, texte blanc, min 20 px, à droite de l'entrée.
- **Avatar** : carré 36 px rayon 4, initiales 12 px. Couleur par rôle : étudiant `wash/indigo`, entreprise `deep/blanc`, coordination `indigo/blanc`, super admin `ink/blanc`. Grande taille 56 px / 18 px.

### 5.4 Cartes et surfaces
- **Carte** : bordure 1 px frost, rayon 4, padding 24, fond blanc. Survol (si cliquable) : bordure lavande + montée de 2–3 px (0,45 s).
- **Projecteur (spotlight)** sur les cartes : halo radial `rgba(83,58,253,.07–.09)` de 320–420 px qui **suit la souris** (variables `--mx/--my`), apparaît en 0,3–0,4 s.
- **Inclinaison 3D (tilt)** : `perspective(900px) rotateY(x·max) rotateX(−y·max) translateY(−6px)`, max 7° (4–5° pour les grandes surfaces), retour doux à la sortie.
- **Carte KPI** : icône 36 px sur `wash`, nombre 40 px (compteur animé), libellé 14 px slate.
- **Alerte** : bloc pleine largeur, icône + texte 14 px, variantes `err / ok / info / warn`, apparition « pop » (descend de 6 px, 0,4 s).
- **Zone sensible** : bordure rose `#f4c7cf`, titre rouge, actions destructives.
- **Bloc info** : grille clé/valeur 13 px sur fond mist.

### 5.5 Navigation
- **Barre de navigation publique** (72 px, fixe) : transparente en haut ; après 10 px de défilement → verre dépoli + filet bas. **Se cache** en descendant (au-delà de 500 px), **réapparaît** en remontant (translation 0,6 s). Liens 14 px / 400 avec **soulignement qui se dessine** de gauche à droite au survol (et reste sur la section active). À droite : « Connexion » (ghost) + « Candidater » (primary).
- **Menu mobile** : burger 40 × 40 (deux traits qui forment une croix) ; panneau plein écran qui se déroule de haut en bas (`clip-path`, 0,6 s), liens 32 px séparés par des filets.
- **Sidebar app** : fond mist ; groupes titrés (11 px majuscules) ; entrée = icône + libellé 14 px / 400 ; active = fond blanc + bordure frost + **barre indigo de 2 px** à gauche qui pousse depuis le centre ; l'icône glisse de 2 px au survol ; en bas, carte « moi » (avatar, nom, e-mail).
- **Topbar app** (64 px, verre) : fil « Rôle · Page », icône messagerie avec point indigo si non lus, « Voir le site », bouton déconnexion.
- **Barre d'onglets mobile** : 4–5 onglets (icône 22 px + libellé 11 px), actif indigo + icône remontée de 2 px + point de 4 px sous l'onglet ; badge de non-lus.
- **Bandeau d'imitation** (admin connecté en tant que…) : bande ink collante en haut, « Vue administrateur : vous êtes connecté en tant que X » + bouton blanc « Revenir à mon compte ».

### 5.6 Calques
- **Modale** : 520 px (680 px pour la rédaction), rayon 6, padding 28 ; entrée : de `scale(.97) translateY(4%)` vers 1 en 0,45 s + fondu ; actions alignées à droite (Annuler `quiet` + action).
- **Confirmation** : titre + phrase qui dit **ce qui va se passer et si c'est réversible** ; bouton rouge pour le destructif.
- **Tiroir (drawer)** : panneau droit 520 px, glisse en 0,55 s ; en-tête (titre + ×), corps défilant, pied mist (Annuler + Enregistrer).
- **Menu contextuel** (⋯) : 240 px min, positionné sous/au-dessus du bouton selon la place, éléments icône + libellé, séparateurs, élément destructif en rouge. Fermeture : clic extérieur, Échap, défilement.
- **Toast** : bas-droite (mobile : pleine largeur au-dessus de la tabbar), fond ink, texte blanc 14 px, pastille indigo (rose si erreur), entre par le bas (0,5 s), sort vers la droite après **3,2 s**.
- Échap ferme toujours le calque du dessus.

### 5.7 Données
- **Tableau** : bordure 1 px frost autour, en-têtes 12 px slate sur mist (collants), cellules 12 × 14 px, survol de ligne mist, ligne sélectionnée wash. **Tri** au clic sur l'en-tête (flèche qui pivote). Lignes qui entrent en cascade (35 ms d'écart). Pagination « N éléments · page x / y » + Précédent / Suivant. ≤ 700 px : chaque ligne devient une carte (case · avatar+nom · menu / rôle · statut).
- **Barre d'actions groupées** : apparaît au-dessus du tableau quand ≥ 1 ligne est cochée ; fond ink, « N sélectionnés » + Activer / Suspendre / Écrire / Supprimer / ×.
- **Barres horizontales** (répartition) : piste frost 8 px, remplissage indigo qui grandit depuis la gauche en 1,2 s, décalé de 90 ms par ligne.
- **Jauge /100** (Cohorte) : piste avec deux repères (65 et 80) ; couleur `lo` (< 65), `ok` (≥ 65), `hi` (≥ 80).
- **Fil d'activité** : puce lavande 7 px, action en 400, détail 12 px slate, date à droite.

### 5.8 Composants signature du site public
- **Escalier 3D du hero** : 5 marches en verre dépoli (`rgba(255,255,255,.5)` + `blur(16px) saturate(170%)` + bordure blanche 85 %), hauteurs 34/50/66/83/100 %, 5ᵉ pleine indigo. Libellés `P1…P5` (indigo 12 px) + nom. Chaque marche est un lien vers son pilier.
- **Carte membre** : format carte bancaire (85,6 : 54), rayon 12, recto dégradé `#182659 → #1f2f7a → #533afd` avec halo, logo blanc, « Cohorte 1 · 2027 », nom 28 px, université, identifiant `SU-C1-027-0001`, QR blanc, bande tricolore de 5 px en bas ; verso blanc avec bande magnétique ink, logo et mentions.
- **Maquette d'application** (section « L'application ») : fenêtre navigateur stylisée (3 points, URL `stepup · …`), légèrement inclinée (`rotateY(-6deg) rotateX(2deg)`), menu latéral + volet qui change selon l'onglet de rôle.
- **Lignes d'offres** : grille tags / titre+entreprise / lieu+salaire / date limite / bouton flèche 40 × 40.
- **Cartes projet** : couverture mist avec quadrillage 32 px, disque dégradé, monogramme géant indigo (64–104 px), tag format ; corps : titre + flèche, résumé, auteur et vues.

---

## 6. Système d'animation

### 6.1 Site public — au chargement
| Élément | Animation |
|---|---|
| Titre hero | Chaque **mot monte** depuis un masque (`translateY(108%) → 0`, 1,1 s, 70 ms d'écart par mot). Le mot « l'emploi. » a un **dégradé animé** indigo → `#7389ff` → `#7f71e6` qui défile en boucle (8 s). |
| Chip, lead, boutons, méta | Fondu + montée de 32 px, décalés de 0,5 / 0,65 / 0,8 s. |
| Escalier | Chaque marche **pousse depuis le bas** (`scaleY 0 → 1`, 1,3 s), décalée de 0,3 → 0,78 s ; le triangle apparaît à 1,5 s puis **flotte** (±10 px, rotation 8°, boucle 4 s). |
| Fond du hero | **Dégradé maillé vivant** : 6 halos (indigo, #7389ff, lavande, deep, amethyst, wash) qui dérivent en sinusoïde ; le halo principal **suit la souris** (interpolation 0,04). Rendu en basse définition (1/8) puis agrandi = flou gratuit. Découpé en biais (`clip-path: polygon(0 0,100% 0,100% 72%,0 100%)`) et effacé vers la gauche (masque dégradé) pour garder le texte lisible. S'arrête quand le hero sort de l'écran. |
| Indice de défilement | Trait vertical de 44 px dans lequel une goutte indigo descend en boucle (2 s). |

### 6.2 Site public — au survol de la souris
| Élément | Effet |
|---|---|
| **Curseur personnalisé** | Point indigo 6 px (suit exactement) + anneau 36 px (suit avec retard, lerp 0,18). Sur un lien/bouton : anneau 60 px teinté. Sur un élément `data-cursor` : anneau plein indigo 82 px avec un mot (« Voir », « Postuler », « Ouvrir », « Retourner », « Déposer »). Désactivé sur écran tactile et dans un iframe. |
| Escalier du hero | Toute la scène s'**incline en 3D** selon la position de la souris (±8° Y, ±5° X) ; une marche survolée **monte de 12 px** et s'éclaircit. |
| Boutons | Magnétisme + reflet + flèche (voir §5.1). |
| Liens de nav | Soulignement qui se dessine. |
| Cartes (acronyme, offres, projets, tableau de bord) | Projecteur qui suit la souris + inclinaison 3D. |
| Lignes d'offres | Un **lavis indigo** balaie la ligne de gauche à droite (0,6 s), le titre glisse de 6 px, le bouton flèche se remplit d'indigo. |
| Cartes projet | Le quadrillage dérive, le disque grossit, le monogramme monte de 8 px ; carte « Votre projet ici » : le + tourne de 90°. |
| Carte membre | Inclinaison ±22°/±16° + **reflet lumineux** qui suit la souris ; **clic = retournement** 3D (1 s). Le logo tourne au survol. |
| Statistiques | Un filet indigo se dessine au-dessus du chiffre survolé. |
| Bandeau défilant | Se met en pause au survol ; le mot survolé passe en indigo. |
| Lettres géantes « STEP-UP » du pied de page | La lettre survolée remonte et devient indigo. |
| Logo | Rotation −8°, ×1,08. |

### 6.3 Site public — au défilement
| Élément | Effet |
|---|---|
| Barre de progression | Trait indigo de 2 px en haut de page, largeur = proportion défilée. |
| Navigation | Verre dépoli après 10 px ; masquée en descendant, visible en remontant. |
| Hero | Parallaxe : le texte descend à 18 % de la vitesse et s'efface ; l'escalier remonte légèrement (−6 %). |
| Révélations | Tout élément `data-reveal` apparaît (fondu + 32 px, ou glissé gauche, ou zoom 0,94) quand 15 % est visible ; groupes décalés de 100 ms. Les titres de section se révèlent **mot par mot**. Les filets de séparation se **dessinent** de gauche à droite (1,4 s). |
| Manifeste | Chaque mot passe de 14 % à 100 % d'opacité au fil du défilement ; les mots-clés deviennent indigo. |
| Compteurs | Les chiffres comptent de 0 à la valeur (1,6 s, sortie exponentielle) à l'entrée dans l'écran. |
| « L'application » | Les 4 onglets de rôle **défilent seuls toutes les 5,5 s** (barre de progression sous l'onglet actif) quand la section est visible ; clic = sélection manuelle. Les lignes de la maquette entrent en cascade. |
| Cinq piliers | **Panneau collant** à gauche : grand code `P1…P5` qui **roule** verticalement quand on change de pilier, nom du pilier, compteur 01/05, mini-escalier (marche active indigo, précédentes lilas). À droite, les piliers non actifs sont à 28 % d'opacité. |
| Parcours (7 étapes) | Une ligne verticale indigo **se remplit** au fil de la lecture ; chaque pastille numérotée devient indigo et pivote de −6° quand on la dépasse. |
| QR de la carte | Les modules apparaissent en vague diagonale. |
| Vitrine des projets | **Défilement horizontal piloté par le défilement vertical** (section collante de 100 vh, rail translaté) avec une barre de progression ; ≤ 900 px : rail horizontal natif avec aimantation. |
| Tableau de bord entreprise (maquette) | Les jauges de score se remplissent ; des **notifications** apparaissent en bas toutes les 3,4 s. |
| Pied de page | Les lettres géantes remontent à l'apparition. |

### 6.4 Espace connecté
- Chaque écran : en-tête, cartes et sections entrent en **cascade** (fondu + 16 px, 0,7 s, 60 ms d'écart).
- Compteurs KPI animés (1,1 s). Barres de répartition qui poussent. Lignes de tableau en cascade.
- Lecture d'un message : le lecteur glisse de 10 px vers le haut (0,5 s).
- Badges de menu, points de non-lus et sélection mis à jour **sans rechargement**.
- Connexion : panneau de marque avec dégradé vivant qui suit la souris ; mini-escalier qui pousse ; changement de vue du formulaire avec fondu + 14 px ; étapes d'inscription en barres qui se remplissent ; coche de succès **dessinée** (tracé SVG).

### 6.5 Mouvement réduit
Avec `prefers-reduced-motion: reduce` : toutes les animations et transitions sont coupées, les éléments révélés sont visibles d'emblée, pas de curseur personnalisé, pas de défilement horizontal piloté, dégradé figé.

---

## 7. Pages et écrans

### 7.1 Site public (`index.html`) — visiteur, sans compte

| # | Section (ancre) | Contenu | Interactions clés |
|---|---|---|---|
| 0 | Nav | Logo · Programme · Parcours · Carte membre · Offres · Vitrine · Entreprises · [Connexion] [Candidater →] | Voir §5.5 |
| 1 | Hero `#hero` | Chip « Avril 2027 · Lancement officiel au Centre Wallonie-Bruxelles » ; titre « De l'amphi / à **l'emploi.** » ; lead (programme qui relie les étudiants de RDC aux entreprises FEC/Makutano) ; [Candidater à la Cohorte 1 →] [Voir les offres] ; méta « 5 piliers · 65/100 seuil · 3 à 5 profils par poste » ; escalier 3D | Dégradé vivant, inclinaison, mots qui montent |
| 2 | Bandeau défilant | Mentorat · Stage académique · Stage professionnel · Stage à l'étranger · Emploi mi-temps · Training · Vitrine · Short-lists vérifiées · Convention tripartite | Boucle 46 s, pause au survol |
| 3 | À propos `#apropos` | « Une marche à gravir. Quatre lettres pour la monter. » ; **acronyme S·T·E·P** (Stages, Training & mentorat, Emploi, Projets) en 4 cartes + carte « Up » avec mini-escalier ; double définition (programme / application) + citation | Cartes spotlight + tilt |
| 4 | L'application `#plateforme` (bandeau mist) | « Un seul espace pour tout le parcours. » ; 4 onglets de rôle (Étudiant, Entreprise, Université, Coordination) + maquette animée ; 6 avantages (CV à jour, lettre de stage en un clic, temps réel, profils vérifiés, rendez-vous, notes qui font foi) ; CTA [Créer mon compte étudiant] [Inscrire mon entreprise] « J'ai déjà un compte » | Onglets auto 5,5 s |
| 5 | Pourquoi | Manifeste révélé mot à mot ; 4 chiffres : 5 piliers · 3–5 profils/poste · 65/100 · 80/100 | Compteurs |
| 6 | Programme `#programme` | « Cinq marches. Un seul escalier. » ; P1 Mentorat · P2 Stages (2A/2B/2C) · P3 Emploi mi-temps · P4 Training · P5 Projets, chacun avec 3 puces | Panneau collant |
| 7 | Parcours `#parcours` | « De la candidature au contrat. » 7 étapes : candidature → jury (/100, seuil 65, 80 étranger) → admission + identifiant → carte membre → training → short-list 3–5 → convention tripartite | Ligne qui se remplit |
| 8 | Carte membre `#carte` (mist) | « Une carte. Un scan. Un statut vérifié. » ; champ de vérification + exemples cliquables (saisie animée) ; carte 3D recto/verso | Résultat en accordéon (vert valide / gris introuvable) |
| 9 | Offres `#offres` | « Dernières offres d'emploi. » ; filtres Toutes/CDI/CDD/Premier emploi ; 3 lignes d'offres | Filtrage avec sortie/entrée animée |
| 10 | Vitrine `#vitrine` (mist) | « La vitrine des solutions étudiantes. » ; 4 projets + carte « Votre projet ici » | Défilement horizontal piloté |
| 11 | Entreprises `#entreprises` | « Publiez une offre. Recevez des profils prêts. » ; 3 engagements ; maquette de tableau de bord (KPI, short-list avec jauges, notifications) | Tilt léger |
| 12 | Partenaires | 3 cartes logo (The Colibri Student – Pilotage ; ONG Congo Meilleur – Label ; FEC – Partenaire stratégique) | Montée au survol |
| 13 | CTA final `#cohorte` (fond indigo) | « Votre première marche commence ici. » ; [Candidater à la Cohorte 1] (blanc) [Je suis une entreprise] (ghost blanc) | Halos dérivants (14 s / 18 s) |
| 14 | Pied de page (mist) | 4 colonnes (marque, Programme, Plateforme, Gouvernance) ; lettres géantes STEP-UP ; bas de page © | Lettres au survol |

### 7.2 Authentification (`connexion.html`)
- **Accès** : tout le monde sauf le visiteur doit passer ici. Si déjà connecté → redirection directe vers l'espace. Paramètre `?next=` pour revenir à la page demandée.
- **Vues** (par ancre) : `#login`, `#inscription` (choix du profil), `#inscription-etudiant` / `#inscription-entreprise` (formulaire), `#oubli`, `#attente` (compte entreprise à valider).
- **Connexion** : e-mail, mot de passe (œil), « Rester connecté sur cet appareil », lien « Mot de passe oublié ? », bouton [Se connecter →] ; sous un séparateur : **comptes de démonstration** (grille 2 × 2 de boutons avatar + rôle + e-mail, connexion en un clic).
- **Inscription étape 1** : barre d'étapes (2 segments) ; 2 cartes de profil (icône 44 px, titre, description, flèche ; projecteur au survol) — « Les comptes Coordination sont créés par l'administration ».
- **Inscription étape 2** : « Changer de profil » ; champs selon le profil (raison sociale pour l'entreprise ; université via combobox pour l'étudiant) ; prénom/nom (« du contact » pour l'entreprise) ; e-mail + **encart messagerie** qui détecte Gmail/Outlook ; téléphone facultatif ; mot de passe + jauge ; confirmation ; acceptation des conditions ; [Créer mon compte →].
- **Résultats** : étudiant → connecté directement (« Bienvenue … ») ; entreprise → écran « Compte créé. » avec coche dessinée, en attente de validation.
- **Panneau gauche** : dégradé indigo vivant, logo blanc, « De l'amphi à l'emploi. », texte, mini-escalier en verre ; pied « Visiteur ? Aucun compte n'est nécessaire. » + [Parcourir le site →].

### 7.3 Coque de l'espace connecté (`app.html`)
- Garde : sans session → `connexion.html?next=…`. Compte suspendu/en attente → session refusée.
- Routage par ancre `#/chemin?param=…` ; chaque rôle a sa page d'accueil (`/tableau`, `/admin`, `/universite`).
- Une route non autorisée pour le rôle renvoie vers l'accueil du rôle.
- Mise à jour inter-onglets : si les données changent dans un autre onglet, la page se recharge.

### 7.4 Écrans par rôle

**Rôles** : `etudiant` (Étudiant) · `entreprise` (Entreprise) · `maitre` (Maître de stage) · `universite` (Université / Institut) · `coordination` (Coordination) · `superadmin` (Super administrateur). Visiteur = pas de compte.

| Rôle | Menu (dans l'ordre) |
|---|---|
| Étudiant | Tableau de bord · Actualités · e-Valve · Candidature Cohorte 1 · Mon CV · Mon stage académique · Offres et candidatures · Mes rendez-vous · Messagerie · Mon profil |
| Entreprise | Tableau de bord · Actualités · e-Valve · Mes offres · Candidatures reçues · Agenda · Stagiaires et cotations · Messagerie établissements · Messagerie · Mon profil |
| Maître de stage | Tableau de bord · Actualités · e-Valve · Mes stagiaires et cotations · Messagerie établissements · Messagerie · Mon profil |
| Université | Tableau de bord · Actualités · e-Valve · Codes de stage · Cotations reçues · Messagerie maîtres de stage · Messagerie · Mon profil |
| Coordination | Tableau de bord · Actualités · e-Valve · Sélection Cohorte 1 · Candidatures emploi · Agenda des rendez-vous · Messagerie · Mon profil |
| Super admin | *Administration* : Vue d'ensemble · Utilisateurs · Référentiels · Sélection Cohorte 1 · Candidatures emploi · Agenda · Journal d'audit · Paramètres — *Information* : Actualités · e-Valve — *Personnel* : Messagerie · Mon profil |

**Badges de menu (travail en attente)** : messages non lus, dossiers Cohorte à traiter, universités à valider, cotations reçues, stagiaires à coter, demandes d'autorisation en attente, fils de discussion non lus, avis e-Valve non vus.

#### Écrans communs
| Écran | Composition |
|---|---|
| **Tableau de bord** | Alerte bienvenue / mot de passe temporaire ; en-tête « Bonjour {prénom ou entreprise}. » + date longue + [Nouveau message] ; 4 KPI (non lus · statut du compte · identifiant / entreprise / coordination · boîte mail) ; « Derniers messages » (5) ; « Prochaines étapes » (liste à cocher, cases cochées barrées) |
| **Messagerie** | 3 colonnes : dossiers (Nouveau message, Réception avec compteur, Envoyés, Corbeille, encart « Vos messages partent de … via … ») · liste (recherche, avatar, nom, date, objet, extrait, point non lu) · lecteur (actions Répondre/Transférer/Marquer non lu/Corbeille ou Restaurer/Supprimer définitivement ; objet 24–32 px ; expéditeur, destinataires, tag « Envoyé via Gmail API » ; corps). Mobile : liste puis lecteur avec « Retour ». |
| **Rédaction** (modale) | À (chips + suggestions), Objet, Message ; pied : « De : adresse · Envoi via … » + lien « Ouvrir dans mon application e-mail » ; [Annuler] [Envoyer] (« Envoi via Gmail API… ») ; toast de confirmation puis ouverture de « Envoyés ». |
| **Mon profil** | Carte identité (avatar 56, nom, rôle, statut, identifiant) ; Informations (modifiables) ; Sécurité (changement de mot de passe + dates) ; **Messagerie e-mail** : 3 cartes fournisseurs (Gmail, Outlook/Microsoft 365, Relais STEP-Up) avec état « Connecté le … / Non connecté / Actif », bouton Connecter (principal si le domaine correspond) / Déconnecter ; écran de consentement OAuth (portée `gmail.send` / `Mail.Send`, « STEP-Up ne lit pas votre boîte »). |
| **Actualités** | Grille de cartes (couverture, catégorie, titre, extrait, date), recherche, filtres de catégorie (Annonce officielle · Opportunités · Partenariats · Événements · Success Story), article mis à la une ; page article. Coordination : publier/modifier/mettre à la une/supprimer, brouillons. |
| **e-Valve** (tableau d'affichage) | 2 onglets : *Student Valve* (avis de l'établissement de l'étudiant uniquement) et *Public Valve* ; avis épinglés en tête ; fichiers PDF/JPEG avec aperçu ; dépôt par glisser-déposer. Publient : Université (Student Valve de son établissement), Coordination (Public Valve). |

#### Étudiant
| Écran | Composition / comportement |
|---|---|
| **Candidature Cohorte 1** | Formulaire officiel en sections A–E (assistant), brouillon **enregistré automatiquement** (pastille d'état « Brouillon »), section E (étranger) obligatoire si stage à l'étranger coché, alerte de critères renforcés. Après dépôt : frise de statut (Déposé → Présélection → Entretien & test → Délibération → Admis / Liste d'attente / Non retenu / Éliminé) avec message explicatif. |
| **Mon CV** | Éditeur écran partagé : à gauche formulaire (photo passeport + recadrage non destructif 3:4 avec zoom/glisser, informations, sections réordonnables par glisser-déposer, masquables), à droite **aperçu en direct** A4 ; 3 modèles (classique, moderne, minimal), couleur, cadre photo ; auto-enregistrement + « Mettre à jour mon CV » (versions, restauration des 10 dernières) ; partage (lien public `/cv/slug`, QR) ; export PDF. |
| **Mon stage académique** | Demande d'autorisation (2 entreprises disponibles, badges « Ouvert aux demandes » / « Offre active », période, année académique, message) ; suivi en temps réel ; code `SA-{SIGLE}-27XXXXXX-C` et lettre officielle PDF. |
| **Offres et candidatures** | Offres publiées, candidature (lettre + CV joint automatiquement), champ **code de stage vérifié pendant la frappe** (états : en cours, faute de frappe, inconnu, pas le vôtre, verrouillé, révoqué, expiré, quota 2/2, même entreprise, OK + utilisations restantes) ; suivi des candidatures (étapes Coordination puis entreprise), complément à fournir, retrait. |
| **Mes rendez-vous** | Agenda : entretiens/convocations (date, mode Sur site/Visio/Téléphone, lieu, contact). |

#### Entreprise / Maître de stage
| Écran | Composition / comportement |
|---|---|
| **Mes offres** | Création/édition (5 contrats : CDI, CDD, Stage académique, Stage professionnel, Premier emploi ; lieu, secteur, salaire, date limite, description, profil) ; statuts brouillon → revue → publiée → fermée. Disponibilité stages académiques (ouvert oui/non, capacité 1–200 ou illimitée, filières préférées) enregistrée immédiatement. |
| **Candidatures reçues** | Uniquement les candidatures **validées par la Coordination** (ou avec code). Pipeline : Nouvelle → En examen → Entretien (date future obligatoire + mode + lieu) → Retenue / Non retenue ; note privée ; CV en dernière version ; **modale « Retenu »** (rendez-vous obligatoire). |
| **Agenda** | Rendez-vous des deux côtés, créneaux vérifiés. |
| **Stagiaires et cotations** | Liste des stages ; **cotation sur 20** (savoir-être 8 · compétences techniques 8 · initiative 4, pas de 0,5) avec **mention automatique** (≥ 18 la plus grande distinction · ≥ 16 grande distinction · ≥ 14 distinction · ≥ 10 satisfaction · < 10 ajourné), appréciations (générale obligatoire) ; sélection multiple → **envoi par lot** (un lot par établissement) → cotations **verrouillées** ; demande de **rectification** (motif + justification ≥ 30 caractères + nouvelle note) ; autorisations reçues à valider/décliner. |
| **Messagerie établissements** | Fils par stage (individuel) et par couple établissement + entreprise (groupe), badges non lus. |

#### Université / Institut
Tableau de bord ; **Codes de stage** (onglet « Demandes d'autorisation » : valider → **« Valider & Générer le Code »** en une transaction, ou refuser avec motif ; génération directe ; révocation ; lettre PDF) ; **Cotations reçues** (filtres entreprise/lot/statut, validation académique groupée, export CSV, rectifications : approuver pour 24/48/72 h ou refuser avec motif ; journal par cotation) ; Messagerie maîtres de stage ; publication sur la Student Valve.

#### Coordination
Tableau de bord ; **Sélection Cohorte 1** (liste avec jauges /100, fiche dossier, **grille de 5 critères** : parcours académique 20 · motivation 25 · compétences 20 · expérience 20 · posture 15 ; total en direct et jauge colorée ; décisions par étape : présélection → entretien / éliminer ; délibération → admettre (désactivé sous 65) / liste d'attente / non retenu ; **motifs prédéfinis** cliquables ; éligibilité internationale ≥ 80) ; **Candidatures emploi** (grille 4 points profil / CV / lettre / éligibilité ; Valider et transmettre (+ mot à l'entreprise) · Demander un complément (motif obligatoire) · Ne pas transmettre (motif)) ; Agenda ; publication d'actualités et Public Valve.

#### Super administrateur
| Écran | Composition |
|---|---|
| **Vue d'ensemble** | 4 KPI cliquables (utilisateurs, actifs, en attente, suspendus → liste filtrée) ; « À valider » (Valider / Refuser) ; répartition par rôle ; boîtes mail connectées par fournisseur ; activité récente (6). |
| **Utilisateurs** | Recherche (nom, e-mail, organisation, identifiant), filtres rôle/statut, tri (nom, rôle, statut, dernière connexion, inscription), pagination par 8, sélection multiple + actions groupées, export CSV ; menu ⋯ : Modifier · Envoyer un message · Valider / Réactiver / Suspendre · Réinitialiser le mot de passe · Se connecter en tant que · Supprimer. **Tiroir** création/édition (identité, e-mail, téléphone, rôle, statut, organisation, université, identifiant `SU-C1-027-XXXX` généré, infos, zone sensible). Mot de passe temporaire affiché **une seule fois** avec bouton Copier. |
| **Référentiels** | Pays (208), villes (419), niveaux (8), filières (54), universités (20) ; validation des universités et filières proposées « à valider ». |
| **Journal d'audit** | Tableau date / auteur / action / cible / détail, recherche, filtre par action, export CSV. |
| **Paramètres** | Interrupteurs « Inscriptions ouvertes » et « Validation des comptes entreprise » ; API de messagerie (état + routes) ; réinitialisation des données. |

### 7.5 Démo mobile de présentation (`presentation-mobile.html`)
- Scène mist avec halos dérivants ; **panneau gauche 380 px** (marque, « Démo mobile », appareil iPhone 15 393×852 / Pixel 8 412×915 / petit écran 375×667, « Voir en tant que » 5 profils, **parcours en 13 étapes** groupées, [Mode présentation] [Recharger] [Réinitialiser]).
- **Téléphone** : cadre noir 12 px, rayon 58 px, îlot dynamique (s'élargit et pulse pendant les chargements), barre d'état (heure réelle, réseau, wifi, batterie), écran = iframe de l'application réelle (même origine), indicateur d'accueil ; mis à l'échelle pour tenir dans la hauteur ; curseur rond gris « doigt ».
- **Légende** sous le téléphone : « 03 / 13 · Groupe », titre, description, flèches ‹ ›. Clavier : ← → étapes, P présentation, Échap quitter. Mode présentation : panneau masqué, téléphone centré.

---

## 8. Expérience utilisateur

### 8.1 Principes UX
1. **Le visiteur voit tout sans compte** ; l'action (candidater, postuler, publier) demande un compte.
2. **Chacun voit d'abord ce qu'il a à faire aujourd'hui** : badges de menu, « Prochaines étapes », KPI cliquables.
3. **Aucun dossier ne passe sans contrôle** : la Coordination filtre avant l'entreprise ; l'université autorise avant le stage.
4. **Ce qui est envoyé fait foi** : cotations verrouillées, rectifications tracées, journal d'audit inaltérable.
5. **Une action = un retour visible** : toast, changement de statut, message automatique à la bonne personne.
6. **Les actions irréversibles sont confirmées** avec une phrase qui dit ce qui va se passer.
7. **Rien n'est perdu** : brouillons et CV enregistrés automatiquement, versions restaurables, corbeille avant suppression.

### 8.2 Parcours clés

**A. Visiteur → étudiant inscrit**
Accueil → « Candidater à la Cohorte 1 » ou « Créer mon compte étudiant » → profil Étudiant → formulaire (université en combobox, e-mail détecté) → compte actif immédiatement → tableau de bord avec « Bienvenue » et prochaines étapes.

**B. Entreprise**
« Inscrire mon entreprise » → formulaire → écran « Compte créé, en attente » → l'admin valide (Vue d'ensemble → Valider) → e-mail/message « Votre compte a été validé » → connexion possible.

**C. Connexion protégée**
Lien profond vers l'espace → redirection vers la connexion avec `next` → connexion → retour exact à la page demandée. 5 échecs → blocage 30 s (« Réessayez dans N s »). Message d'erreur **générique** (« E-mail ou mot de passe incorrect »). Compte suspendu / en attente : message dédié.

**D. Candidature à une offre d'emploi**
```
Étudiant postule (lettre + CV auto) ─► Coordination examine (grille 4 points)
   ├─ Valider et transmettre ─► Entreprise : Nouvelle → Examen → Entretien → Retenue / Non retenue
   ├─ Demander un complément (motif) ─► l'étudiant corrige et renvoie
   └─ Ne pas transmettre (motif communiqué)
```
L'entreprise ne voit jamais une candidature non validée ni celles des autres. Chaque décision notifie et s'ajoute à l'historique.

**E. Stage académique**
```
Étudiant : demande (2 entreprises dispo, période) ─► Université : Valider & Générer le Code / Refuser (motif)
   ─► code SA-… + lettre PDF (e-mail étudiant + 2 entreprises)
   ─► l'étudiant postule avec le code (vérifié à la frappe, quota 2) ─► candidature transmise directement
   ─► une entreprise retient / valide le stage ─► code verrouillé, l'autre entreprise clôturée, stage créé
   ─► fin de stage : cotation /20 ─► envoi par lot (verrouillage) ─► validation académique groupée
   ─► rectification possible : demande ─► université approuve (24/48/72 h) ou refuse ─► reverrouillage auto
```

**F. Sélection Cohorte 1**
Dépôt → présélection documentaire (ou élimination avec motif) → entretien & test pratique → délibération (grille /100 par juré) → Admis (identifiant `SU-C1-027-XXXX`) / Liste d'attente / Non retenu. Seuil 65 ; mobilité internationale 80.

**G. Messagerie e-mail**
L'adresse saisie à l'inscription = identifiant + adresse d'expédition. Profil → connecter Gmail (`gmail.send`) ou Outlook (`Mail.Send`) via OAuth ; sinon relais STEP-Up (réponses vers l'adresse de l'utilisateur). Le compositeur affiche toujours **depuis quelle adresse et par quel canal** part le message.

**H. Administration**
Valider/refuser les comptes, créer un utilisateur (mot de passe temporaire montré une fois, changement imposé à la 1ʳᵉ connexion), modifier rôle/statut, suspendre, réinitialiser, supprimer, se connecter en tant que (bandeau + retour), exporter, auditer.

### 8.3 Machines à états (libellés affichés)

| Objet | États |
|---|---|
| Compte | Actif · En attente · Suspendu |
| Candidature (Coordination) | À examiner · Complément demandé · Validée · Refusée |
| Candidature (entreprise) | Nouvelle · En examen · Entretien · Retenue · Non retenue |
| Offre | Brouillon · En revue · Publiée · Fermée |
| Dossier Cohorte | Brouillon · Dossier déposé · Présélection documentaire · Entretien & test pratique · Délibération · Admis · Liste d'attente · Non retenu · Éliminé |
| Demande d'autorisation | En attente · Validée · Refusée · Annulée |
| Code de stage | Actif · Verrouillé (validé) · Révoqué · Expiré |
| Réponse entreprise au code | En attente · Validée · Déclinée · Clôturée |
| Cotation | Brouillon · Transmise (verrouillée) · Déverrouillée (délai) · Validée |
| Rectification | En attente · Approuvée · Refusée · Appliquée · Expirée |
| Actualité | Brouillon · Publiée (± À la une) |

### 8.4 Règles et garde-fous
- Impossible de suspendre/supprimer **son propre compte** ou le **dernier super administrateur**.
- Donner le rôle super admin demande une confirmation.
- Changer son e-mail demande confirmation et déconnecte la boîte mail.
- Motif **obligatoire** pour : complément, refus, élimination, non retenu, refus de rectification.
- Date d'entretien obligatoire et future.
- Une seule demande d'autorisation en attente et un seul code actif par étudiant ; 2 entreprises différentes.
- Le Super admin ne publie ni actualités ni avis (réservé à la Coordination / université).
- Le mot de passe oublié répond **toujours** la même chose, que le compte existe ou non.
- Toute action sensible écrit dans le journal d'audit (auteur, action, cible, détail, date).

### 8.5 États systématiques
| État | Traitement |
|---|---|
| Vide | Icône lavande 28 px + phrase courte centrée (« Aucun message pour le moment. », « Aucun résultat. », « La corbeille est vide. ») |
| Chargement | Spinner dans le bouton + verbe d'action ; voile blanc 65 % dans la démo mobile |
| Erreur de champ | Bordure rouge + secousse + message sous le champ + alerte récapitulative en haut du formulaire |
| Erreur serveur | Alerte rouge dans le formulaire ou toast rouge |
| Succès | Toast 3,2 s (+ mise à jour immédiate de la liste / du badge) |
| Désactivé | Opacité 0,55 + explication à côté (ex. « Score 58/100 inférieur au seuil de 65 : admission impossible. ») |

---

## 9. Contenus et microcopie

- **Langue** : français, vouvoiement, phrases courtes, verbes d'action. Aucun jargon technique côté utilisateur (« Envoi via Gmail API » est le seul terme technique assumé).
- **Boutons** : verbe à l'infinitif + objet (« Candidater à la Cohorte 1 », « Valider et transmettre », « Créer le compte »). Bouton de confirmation = reprend l'action exacte (« Supprimer », « Suspendre », « Déconnecter »).
- **Titres de confirmation** sous forme de question (« Supprimer Grâce Mbuyi ? ») + conséquence (« … sera supprimé définitivement. Cette action est irréversible. »).
- **Toasts** au passé composé : « Message envoyé via Gmail API », « Compte validé », « Profil enregistré ».
- **Dates** : `fr-FR` ; aujourd'hui → `14:05`, hier → « Hier », sinon « 12 mai » (année si différente) ; dates longues « 12 mai 2027 à 14:05 ».
- **Formats d'identifiants** :

| Objet | Format | Exemple |
|---|---|---|
| Membre | `SU-C{cohorte}-{027}-{0000}` | `SU-C1-027-0001` |
| Dossier Cohorte | `C1-027-{0000}` | `C1-027-0003` |
| Candidature | `CAN-027-{0000}` | `CAN-027-0007` |
| Stage | `STG-027-{0000}` | `STG-027-0001` |
| Lot de cotations | `LOT-027-{0000}` | `LOT-027-0002` |
| Code de stage | `SA-{SIGLE}-27{6 car. sans I/O}-{contrôle}` | `SA-UNIKIN-27K4QX9M-7` |

- **Expressions-signatures** : « De l'amphi à l'emploi. » · « Cinq marches. Un seul escalier. » · « Une carte. Un scan. Un statut vérifié. » · « Votre première marche commence ici. » · « Entre le diplôme et le premier poste, il manque souvent une marche. »

---

## 10. Accessibilité, responsive, langues

### Accessibilité
- Contraste : texte ink sur blanc ; slate/smoke réservés aux textes courts ; indigo sur blanc pour liens et boutons.
- Focus visible partout : contour indigo 2 px décalé de 2 px.
- Rôles ARIA : `dialog` + `aria-modal` (modales, tiroirs), `menu/menuitem`, `tablist/tab` (onglets de rôle), `combobox/listbox` (référentiels), `aria-live` (toasts, résultat de vérification), `aria-pressed` (filtres, appareils), `aria-label` sur toutes les icônes seules.
- Clavier : Échap ferme, Entrée/Espace retourne la carte, ↑ ↓ dans les suggestions, ← → dans la démo.
- Images décoratives `aria-hidden`, logos partenaires avec `alt`.
- Mouvement réduit respecté (§6.5).

### Responsive / mobile
- Mobile-first pour l'espace connecté : barre d'onglets, sidebar hors champ avec voile, cartes empilées, tableaux en cartes, messagerie liste → lecteur, toasts pleine largeur au-dessus de la tabbar, zones de toucher ≥ 40 px, `env(safe-area-inset-bottom)`.
- Site public : burger dès 1080 px, colonnes uniques à 900 px, défilement horizontal natif pour la vitrine, pas de curseur ni de magnétisme sur écran tactile.

### Langues
Sélecteur de langue (composant `LangSwitcher`) : **FR (défaut), EN, ES, ZH, AR** ; bouton 36 px (icône globe + code + chevron qui pivote), menu ancré à droite, mémorisation du choix ; **arabe en RTL** (`dir="rtl"`) avec chiffres latins ; les zones éditoriales basculent, l'interface technique reste stable.

---

## 11. Checklist de reproduction

**Fondations**
- [ ] Police Inter Tight 300/400/500, `tnum` + `ss01`, antialiasing
- [ ] Tous les tokens couleur / rayon / courbe (§2.6)
- [ ] Aucune ombre d'UI, rayons 4 px, une seule couleur d'accent
- [ ] Logo SVG + règle « barres blanches sur fond sombre »
- [ ] Jeu d'icônes trait 1,5 px + flèche de survol

**Composants**
- [ ] 6 variantes de boutons + magnétisme + reflet + spinner
- [ ] Champs avec erreur secouée, jauge de mot de passe, interrupteur, case à cocher, chips destinataires, combobox
- [ ] Tags de statut, avatars par rôle, badges de menu
- [ ] Cartes avec projecteur + inclinaison
- [ ] Modale, confirmation, tiroir, menu ⋯, toasts
- [ ] Tableau triable/paginé/sélectionnable + barre d'actions groupées + version cartes mobile

**Animations**
- [ ] Dégradé maillé vivant (basse définition, suit la souris, pause hors écran)
- [ ] Curseur point + anneau à étiquette
- [ ] Mots qui montent, révélations, filets qui se dessinent, compteurs
- [ ] Manifeste mot par mot, panneau collant des piliers, ligne de parcours, défilement horizontal piloté
- [ ] Carte membre 3D (tilt, reflet, retournement, QR en vague)
- [ ] Barre de progression + nav qui se cache
- [ ] Cascade d'entrée des écrans de l'app
- [ ] Coupure complète en mouvement réduit

**Expérience**
- [ ] Visiteur libre / tous les autres derrière la connexion avec retour `next`
- [ ] 6 rôles, menus et accueils par rôle, badges de travail en attente
- [ ] Parcours A à H (§8.2) et machines à états (§8.3)
- [ ] Garde-fous (§8.4), états vides/erreur/chargement (§8.5)
- [ ] Journal d'audit, imitation avec bandeau
- [ ] Messagerie avec canal d'envoi visible (Gmail / Outlook / relais)
- [ ] Microcopie et formats d'identifiants (§9)
- [ ] Mobile : tabbar, tableaux en cartes ; langues dont RTL

### Correspondance avec les fichiers du prototype
| Besoin | Fichier source |
|---|---|
| Tokens, composants de base de l'app | `css/app.css` |
| Site public complet (styles + animations inline) | `index.html` |
| Authentification | `connexion.html` |
| Coque, routage, messagerie, profil, administration | `app.html`, `js/app.js` |
| Données, rôles, règles métier | `js/store.js` |
| CV | `js/cv-core.js`, `js/cv-editor.js`, `css/cv.css`, `cv.html` |
| Offres, candidatures, agenda | `js/jobs.js`, `css/jobs.css` |
| Cohorte 1 | `js/cohorte.js`, `css/cohorte.css` |
| Stages, cotations, codes, fils | `js/stages.js`, `css/stages.css` |
| Actualités, e-Valve | `js/news.js`, `css/news.css` |
| Référentiels (combobox) | `js/ref.js`, `js/ref-data.js`, `css/ref.css` |
| Sélecteur de langue | `js/lang-switcher.js`, `css/lang-switcher.css`, `langues-demo.html` |
| Démo mobile | `presentation-mobile.html` |
| API et modèles de données | `docs/*/API.md`, `docs/*/schema.sql` |
| Captures de tous les écrans | `docs/manuel/captures/01…49.jpg` |
