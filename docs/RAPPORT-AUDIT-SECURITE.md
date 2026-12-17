# STEP-Up · audit, refonte et test d'intrusion

Date : 2 décembre 2026. Périmètre : `D:\STEP-Up-local\STEP-Up-local` (front-end prototype + nouveau backend `backend/`).

## 1. Méthode et outils

| Outil / compétence | Usage |
|---|---|
| **Graphify** (AST, 402 nœuds, 988 liens, 20 communautés) | Cartographie du code : `graphify-out/GRAPH_REPORT.md`, `graph.html` |
| Navigateur intégré | Tests E2E réels : 5 rôles, 48 écrans, saisie clavier, mobile 375 px, mode lecture, FR/EN |
| Django `manage.py test` | 26 tests d'API (auth, JWT, rôles, IDOR, tableau de bord) |
| `backend/security/attack_sim.py` | Test d'intrusion boîte grise, 37 attaques, uniquement en local |
| `manage.py check --deploy` | Revue de configuration de production |

## 2. Points faibles relevés (vue d'ensemble)

| # | Point faible | Gravité | Statut |
|---|---|---|---|
| 1 | Aucune authentification serveur : session et rôles dans `localStorage`, falsifiables | Critique | **Corrigé pour l'authentification** : API Django + JWT ; les données métier restent locales (voir §6) |
| 2 | `store.js` « objet dieu » (Graphify : `current()` 84 liens, `save()` 71, cohésion 0,06) | Élevée (maintenabilité) | Backend découpé en apps `accounts`, `messaging`, `jobs`, `dashboard` ; front à migrer module par module |
| 3 | Le serveur statique servait `backend/db.sqlite3`, `settings.py`, `graphify-out/` | **Critique (trouvé pendant le test d'intrusion)** | **Corrigé** dans `serve.ps1` (404) |
| 4 | Mot de passe : règle vérifiée seulement côté client, confirmation contrôlée à l'envoi uniquement | Moyenne | **Corrigé** : validateurs Django (8 caractères, lettre + chiffre, mots courants, similarité) + contrôle en direct pendant la frappe |
| 5 | Tableaux de bord non industriels (pas de période, de tendance, d'export, d'alertes, de rafraîchissement) | UX | **Ajouté** (§3) |
| 6 | Interface uniquement en français | UX | **Ajouté** : FR/EN |
| 7 | Pas de mode lecture, pas d'accessibilité de lecture prolongée | UX | **Ajouté** |
| 8 | `/admin` Django exposé | Faible (dev) | Désactivé par défaut hors DEBUG (`DJANGO_ADMIN_URL`) |
| 9 | Dépendance CDN sans contrôle d'intégrité | Moyenne | Three.js chargé avec **SRI sha384** |

## 3. Ce qui a été construit

### Backend Django + DRF + JWT (`backend/`)
- **Comptes** : `User` par e-mail, rôle, statut ; inscription libre limitée aux rôles étudiant/entreprise ; entreprise « en attente » jusqu'à validation du super admin.
- **JWT (SimpleJWT)** : accès 15 min en mémoire côté client ; rafraîchissement 1 jour en **cookie HttpOnly SameSite=Strict**, rotation + liste noire (rejeu refusé) ; un compte suspendu perd l'accès immédiatement (`ActiveJWTAuthentication`).
- **Mots de passe** : Argon2 ; règles serveur ; `password_confirm` obligatoire ; verrouillage 5 échecs / 5 min ; limitation 10 connexions/min et 30 inscriptions/min par IP (relevée de 5 : réseaux mobiles et salles partageant une même adresse) ; temps de réponse identique compte connu/inconnu.
- **API** : `/api/auth/{register,login,refresh,logout,me,password,audit,admin/users}`, `/api/messages/`, `/api/offers/`, `/api/applications/` (+ `review`, `status`), `/api/dashboard/`. Chaque requête est filtrée par l'identité du JWT (pas d'IDOR).
- **Journal d'audit** serveur (connexion, verrouillage, changements de rôle/statut…).

### Front-end industriel
- **Couleurs** : menu gauche **bleu nuit acier `#0F1E33`** (actif ambre `#F5A524`) ; panneau droit **graphite `#1F2730`** ; centre gris process `#F2F4F7` ; primaire bleu acier `#1F5FBF`, succès `#1E8E5A`, alerte ambre, arrêt `#D64545` (`css/industrial.css`).
- **Panneau droit** : état du système (API/local, stockage), alertes par rôle, actions rapides, activité en direct ; tiroir sur mobile.
- **Tableau de bord** (accueil de chaque rôle) : KPI avec tendance vs période précédente et mini-courbes, filtre 7/30/90 jours, courbe temporelle, entonnoir de recrutement (taux de transmission/succès, délai moyen), actualisation auto 30 s, export CSV (anti-injection de formules), impression, données serveur via JWT (`js/industrial.js`).
- **Mode lecture** : fond papier, texte 17 px, interligne 1,7, panneaux et animations coupés, mémorisé.
- **Langue FR/EN** : `js/i18n.js` (dictionnaire + règles, suit les rendus dynamiques).
- **Mot de passe en direct** : `js/pw-live.js` coche les règles et signale l'écart de confirmation à chaque frappe (inscription et profil).

## 4. Où placer l'animation 3D (Three.js)

| Emplacement | Fichier | Contenu 3D | Statut |
|---|---|---|---|
| Vue d'ensemble super admin et tableau de bord Coordination | `js/dash3d.js` via `js/industrial.js` | Histogramme 3D 6 périodes × 4 étapes du pipeline | **Réalisé** |
| Tableau de bord Université | `js/stages.js` (`uniHome`) | Barres 3D stages par entreprise × statut de cotation | Proposé |
| Sélection Cohorte 1 | `js/cohorte.js` (`coord`) | Nuage 3D des dossiers (3 critères de la grille /100) | Proposé |
| Site public, section « L'application » | `index.html` | Maquette 3D légère des 4 espaces, chargée à la demande | Proposé (marketing) |
| **À éviter** | messagerie, formulaires, CV, connexion | La 3D y gêne la saisie et l'accessibilité | — |

Règles appliquées : chargement à la demande, SRI, pause en mode lecture / onglet masqué / `prefers-reduced-motion`, repli texte si WebGL absent, libellé accessible avec les totaux.

**Choix technique** : React n'a pas été introduit. Réécrire ~8 000 lignes de vues vanilla aurait cassé des parcours validés sans gain fonctionnel immédiat. Three.js couvre le besoin 3D ; une migration React se ferait module par module, en même temps que la migration des données vers l'API.

## 5. Résultats des tests

| Campagne | Résultat |
|---|---|
| Tests API Django | **26/26** |
| E2E navigateur, 5 rôles × 48 écrans | 0 erreur JS, 0 violation CSP, tableau de bord présent pour chaque rôle, 3D admin/coordination |
| Intégration front ↔ API | 9/9 (connexion JWT, refus serveur, cookie illisible en JS, inscription avec règles) |
| Mot de passe en direct (saisie réelle) | règles cochées et écart signalé pendant la frappe |
| Mobile 375 px | pas de débordement horizontal ; panneau droit en tiroir |
| **Test d'intrusion** | **37/37 attaques bloquées** après correctifs (1 faille critique trouvée et corrigée : point 3) |

Attaques couvertes : CORS, énumération (message et temps), force brute, injection SQL (connexion et recherche), JWT `alg=none` / falsifié / tronqué / aléatoire, rejeu du refresh token, attributs du cookie, élévation de privilèges (inscription admin, affectation de masse, `PATCH /me`), IDOR messages et candidatures, offre d'une autre entreprise, décision hors rôle, XSS stockée, abus de taille et de paramètres, fichiers sensibles et traversée de répertoires, CSP/anti-clickjacking, `/admin`.

## 6. Risques restants et suite

1. **Données métier encore locales** (Cohorte, stages, CV, actualités, e-Valve) : modifiables dans le navigateur. → Migrer chaque module vers l'API (les schémas existent dans `docs/*/schema.sql`).
2. CSP avec `'unsafe-inline'` (scripts intégrés aux pages). → Extraire les scripts, puis passer à des nonces.
3. SQLite et HTTP en local. → PostgreSQL, HTTPS, `DJANGO_DEBUG=false`, `DJANGO_SECRET_KEY` (voir `backend/.env.example`), `check --deploy`.
4. La limite par IP peut gêner des utilisateurs derrière un même NAT. → Limite par compte + CAPTCHA côté fournisseur après N échecs.
5. Traduction EN par dictionnaire : les textes longs des modules métier restent partiellement en français. → Externaliser les chaînes au moment de la migration.

## 7. Lancer l'ensemble

```powershell
cd backend
uv venv .venv; uv pip install --python .venv\Scripts\python.exe -r requirements.txt
.venv\Scripts\python.exe manage.py migrate
.venv\Scripts\python.exe manage.py seed_demo
.venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000
```

Dans un second terminal, à la racine : `powershell -ExecutionPolicy Bypass -File serve.ps1`, puis ouvrir http://localhost:5173. Sans l'API, le front revient automatiquement au mode local.

Tests : `.venv\Scripts\python.exe manage.py test` · Intrusion (serveurs démarrés) : `.venv\Scripts\python.exe security\attack_sim.py`.
