# Application installable (PWA)

STEP-Up s'installe comme une application sur Android, iPhone/iPad (iOS 16.4+), Windows, macOS et ChromeOS, sans magasin d'applications.

## Fichiers

| Fichier | Rôle |
|---|---|
| `frontend/public/manifest.webmanifest` | Nom, couleurs, icônes, raccourcis (Messages, Actualités, e-Valve, Profil), ouverture sur `/app.html` |
| `frontend/public/sw.js` | **Service worker unique** : cache et hors ligne + notifications push Firebase (ne pas en créer un second : il remplacerait celui-ci) |
| `frontend/public/js/pwa.js` | Chargé dans chaque page : enregistre le service worker, capte la proposition d'installation, annonce les nouvelles versions (`window.SUPwa`) |
| `frontend/src/components/Pwa.jsx` | Bandeau en bas d'écran (nouvelle version, hors ligne, installer / mode d'emploi iPhone) et bouton d'installation dans l'en-tête |
| `frontend/public/offline.html` | Page affichée hors ligne quand la page demandée n'a jamais été ouverte (4 langues) |
| `frontend/public/icons/` | Icônes générées par `python frontend/scripts/make-icons.py` (logo complet, version « maskable » avec zone sûre) |
| `frontend/vite.config.js` (plugin `pwa-sw`) | À la construction : numéro de version et liste des fichiers à mettre en cache dans `dist/sw.js` |

## Mise en cache

- **Pages** : réseau d'abord ; hors ligne, dernière copie consultée, sinon `offline.html`.
- **Fichiers de build** (`/assets/…`, nom à empreinte) : cache d'abord.
- **CSS, JS, icônes** : réseau d'abord, copie de secours hors ligne.
- **Jamais en cache** : `/api/` (données, jetons, fichiers d'auditoire), `/media/`, `/admin/`, autres domaines, envois (POST…). Rien de personnel ne reste sur un appareil partagé. Le test E2E « Application installable » le vérifie.
- Après la première visite, toute l'application (≈ 1,7 Mo) est en cache : elle s'ouvre même sans réseau. Chaque nouvelle version crée un nouveau cache et supprime l'ancien ; l'utilisateur voit « Nouvelle version disponible — Recharger ».

## Mise en ligne

- **HTTPS obligatoire** (sinon ni installation ni notifications). `localhost` est accepté en développement.
- Servir `sw.js` à la racine du site, **sans cache HTTP** (`Cache-Control: no-cache`), pour que les nouvelles versions soient détectées.
- Servir `manifest.webmanifest` avec le type `application/manifest+json`.
- Tester la version de production en local : `npm --prefix frontend run build`, puis `npx vite preview frontend --port 5300` (configuration « frontend-prod »).

## iPhone / iPad

Apple ne propose pas de bouton d'installation : le bandeau explique « Partager → Sur l'écran d'accueil ». Sur iPhone, **les notifications push ne fonctionnent qu'une fois l'application installée** sur l'écran d'accueil.
