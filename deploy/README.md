# Déploiement de STEP-Up (stepup.oyobiso.org)

Serveur : VPS Hostinger (Ubuntu 24.04, Docker, nginx, certbot). Code dans `/opt/stepup`.

```
Internet ─► nginx du serveur (HTTPS Let's Encrypt) ─► 127.0.0.1:8082
            └─► conteneur stepup-web (nginx : pages compilées, en-têtes de sécurité)
                 └─► /api/ ─► conteneur stepup-api (Django + gunicorn)
                               └─► volume stepup-data : /data/db.sqlite3 et /data/media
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
- Sauvegarde de la base : `docker exec stepup-api python -c "import sqlite3;s=sqlite3.connect('/data/db.sqlite3');d=sqlite3.connect('/data/backup.sqlite3');s.backup(d)"` puis copie de `/data/backup.sqlite3`.

## E-mails (notifications et mot de passe oublié)

Le plus simple : `deploy\activer-emails.ps1` depuis Windows (docs/emails.md). À la main :

Remplir `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_HOST_USER` et `EMAIL_HOST_PASSWORD` dans `deploy/.env` sur le serveur, puis relancer `docker compose -f deploy/docker-compose.yml up -d`. Tant que `EMAIL_HOST` est vide, le site et l'application disent que la fonction n'est pas encore disponible. Un envoi raté apparaît au journal d'administration (« Envoi du lien de réinitialisation échoué ») et dans `docker logs stepup-api`.
