# STEP-Up Style Kit

Le style de STEP-Up (« registre à l'encre indigo sur verre dépoli »), prêt à copier dans n'importe quel projet.

| Fichier | Contenu |
|---|---|
| `stepup.css` | Tokens + base + tous les composants (préfixe `su-`, aucun conflit) |
| `stepup-motion.js` | Les effets : révélations, titres mot par mot, compteurs, curseur, magnétisme, inclinaison 3D, projecteur, dégradé vivant, barre de progression, nav qui se cache, toasts, modales, tiroirs |
| `tokens.json` | Les valeurs brutes (Figma Tokens, Style Dictionary, app native) |
| `tailwind.preset.js` | Preset Tailwind CSS v3 |
| `index.html` | **Catalogue** : chaque composant en direct + le code à copier |

## 1. Installer (HTML, PHP, Django, Laravel…)

Copiez le dossier dans votre projet, puis dans le `<head>` :

```html
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Inter+Tight:wght@300;400;500&display=swap" rel="stylesheet">
<link rel="stylesheet" href="stepup-style-kit/stepup.css">
<script src="stepup-style-kit/stepup-motion.js" defer></script>
```

et ajoutez la classe `su` au `<body>` (police, couleurs, focus). Pour le curseur personnalisé : `<body class="su" data-su-cursor>`.

## 2. React / Next.js / Vue

- Importez `stepup.css` dans le fichier racine (`app/layout.tsx`, `main.ts`…) et la police via `next/font` (Inter Tight 300/400/500).
- Chargez `stepup-motion.js` une fois (`<Script src=… strategy="afterInteractive">`), puis après chaque rendu de page : `window.StepUp?.init(conteneur)`.
- Utilisez `className="su-btn su-btn--primary"` etc.

## 3. Tailwind

```js
// tailwind.config.js
module.exports = { presets: [require("./stepup-style-kit/tailwind.preset.js")], content: ["./src/**/*.{html,js,jsx,tsx,vue}"] };
```
Vous pouvez aussi garder `stepup.css` à côté de Tailwind : les classes `su-` ne se chevauchent pas.

## 4. Flutter / natif

Reprenez `tokens.json` : `primary #533AFD`, texte `#061B31`, surface `#FFFFFF`, variante `#F8FAFD`, contour `#E5EDF5`, conteneur secondaire `#E8E9FF`, erreur `#C0273B`, `fontWeight w300` par défaut, rayon 4, élévation 0, courbe `Cubic(.2,.75,.1,1)`.

## 5. Les effets par attribut

| Attribut / classe | Effet |
|---|---|
| `data-su-reveal` (`="left"`, `="scale"`) | Apparaît au défilement |
| `data-su-stagger` sur un parent | Décale l'apparition des enfants (100 ms, ou la valeur donnée) |
| `data-su-split` sur un titre | Les mots montent un par un ; un `<span class="su-grad">` garde le dégradé animé |
| `data-su-scrub` sur un paragraphe | Les mots s'éclairent pendant la lecture ; les `<em>` deviennent indigo |
| `data-su-count="65"` | Compte de 0 à 65 à l'apparition |
| `class="su-magnetic"` | Le bouton suit légèrement la souris |
| `data-su-tilt` (`="4"`) | Inclinaison 3D au survol |
| `class="su-spot"` | Halo indigo qui suit la souris |
| `<canvas class="su-mesh" data-su-mesh>` | Dégradé maillé vivant (`data-su-mesh="indigo"` pour la version sombre) |
| `<div class="su-progress">` | Barre de lecture en haut de page |
| `<header class="su-nav" data-su-autohide>` | Verre dépoli après 10 px, se cache en descendant |
| `data-su-timeline` + `.su-timeline-line` + `.su-step` | Ligne de parcours qui se remplit |
| `data-su-enter` sur un parent | Entrée en cascade des enfants (écrans d'application) |
| `data-su-cursor-label="Voir"` | Mot affiché dans le curseur |

JavaScript : `StepUp.toast("Profil enregistré")`, `StepUp.modal(html, {actions})`, `await StepUp.confirm(titre, texte, "Supprimer", true)`, `StepUp.drawer(titre, corps, pied)`, `StepUp.busy(bouton, true, "Envoi…")`, `StepUp.passwordScore(mdp)`.

Tout est coupé automatiquement si l'utilisateur a demandé moins d'animations.

## 6. Les règles du style (à respecter pour que ça « fasse STEP-Up »)

1. **Une seule couleur d'action** : l'indigo `#533afd`. Pas d'autres couleurs vives (sauf statuts vert/ambre/rouge).
2. **Graisse 300 partout**, 400 pour les boutons et menus. Jamais de gras.
3. **Interlettrage négatif** sur les grands titres (déjà dans les classes).
4. **Rayon 4 px** ; pilule seulement pour tags et chips.
5. **Aucune ombre** : séparez avec les fonds `mist`/`wash` et des filets 1 px `frost`.
6. **Texte aligné à gauche** ; une étiquette `.su-label` avant chaque grand titre.
7. **Un bouton principal toujours accompagné d'un bouton ghost.**
8. **Une seule courbe d'animation** : `cubic-bezier(.2,.75,.1,1)`.

Spécification complète (écrans, parcours, microcopie) : `docs/UI-UX-STEP-Up.md` du projet STEP-Up.
