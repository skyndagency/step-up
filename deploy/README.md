# Déploiement de STEP-Up (stepup.oyobiso.org)

Serveur : VPS Hostinger (Ubuntu 24.04, Docker, nginx, certbot). Code dans `/opt/stepup`.

```
Internet ─► nginx du serveur (HTTPS Let's Encrypt) ─► 127.0.0.1:8082
            └─► conteneur stepup-web (nginx : pages compilées, en-têtes de sécurité)
                 └─► /api/ ─► conteneur stepup-api (Django + gunicorn)
                               ├─► conteneur stepup-db (PostgreSQL 16, réseau Docker seulement) : volume stepup-pg
                               └─► volume stepup-data : /data/media
```

## Fichiers présents seulement sur le serveur (jamais dans git)

- `/opt/stepup/deploy/.env` : clé secrète Django, domaine, clés Google et Firebase (modèle : `.env.example`).
- `/opt/stepup/deploy/secrets/firebase-service-account.json` : compte de service Firebase (propriétaire uid 10001, lecture seule).

## Mettre à jour

```
cd /opt/stepup            # nouvelle version du code (git pull ou archive)
docker compose -f deploy/docker-compose.yml up -d --build
```

Les migrations s'appliquent au démarrage du conteneur api.

## Tâches

- Premier compte administrateur : `docker exec -it stepup-api python manage.py createsuperuser`
- Rappels des auditoires (cron quotidien du serveur) : `docker exec stepup-api python manage.py auditoire_reminders`
- Sauvegarde de la base (site en marche, relue pour contrôle) : `bash deploy/sauver-base.sh`, fichiers dans `/opt/stepup-sauvegardes`. La commande pour restaurer est en tête du script.

## Passage de SQLite à PostgreSQL (une seule fois)

Après avoir déposé cette version du code, depuis `/opt/stepup` :

1. `bash deploy/basculer-postgres.sh prepare` : mot de passe créé sur place, base vide.
2. `docker compose -f deploy/docker-compose.yml up -d --build` : le site tourne encore sur SQLite.
3. `bash deploy/basculer-postgres.sh essai` : copie d'essai comparée ligne par ligne, sans arrêt.
4. `bash deploy/sauver-base.sh`, puis `bash deploy/basculer-postgres.sh bascule` : arrêt court ; à la moindre différence, le site repart sur SQLite.
5. `bash deploy/basculer-postgres.sh retour` revient à l'ancienne base, mais perd ce qui a été écrit depuis la bascule.

Développement : sans `DJANGO_DB_HOST`, Django utilise `backend/db.sqlite3`. Les tests passent sur les deux bases ; les lancer sur PostgreSQL avant chaque mise en ligne (`DJANGO_DB_HOST`, `DJANGO_DB_PORT`, `DJANGO_DB_PASSWORD`).

## E-mails (notifications et mot de passe oublié)

Le plus simple : `deploy\activer-emails.ps1` depuis Windows (docs/emails.md). À la main :

Remplir `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_HOST_USER` et `EMAIL_HOST_PASSWORD` dans `deploy/.env` sur le serveur, puis relancer `docker compose -f deploy/docker-compose.yml up -d`. Tant que `EMAIL_HOST` est vide, le site et l'application disent que la fonction n'est pas encore disponible. Un envoi raté apparaît au journal d'administration (« Envoi du lien de réinitialisation échoué ») et dans `docker logs stepup-api`.
