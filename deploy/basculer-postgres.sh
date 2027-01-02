#!/usr/bin/env bash
# Passage de STEP-Up de SQLite à PostgreSQL, sur le serveur, depuis /opt/stepup.
#   bash deploy/basculer-postgres.sh prepare   mot de passe (créé sur place, jamais affiché) et base vide
#   bash deploy/basculer-postgres.sh essai     copie une photo de la base dans PostgreSQL ; le site continue sur SQLite
#   bash deploy/basculer-postgres.sh bascule   arrêt court, copie finale vérifiée, site relancé sur PostgreSQL
#   bash deploy/basculer-postgres.sh retour    site relancé sur l'ancienne base SQLite (perd ce qui a été écrit depuis la bascule)
set -euo pipefail
cd "$(dirname "$0")/.."
ENVF=deploy/.env
dc() { docker compose -f deploy/docker-compose.yml "$@"; }
regler() { # nom valeur : remplace ou ajoute une ligne de .env, sans rien afficher
  t=$(mktemp); grep -v "^$1=" "$ENVF" > "$t" || true
  [ -z "$(tail -c1 "$t")" ] || echo >> "$t"
  echo "$1=$2" >> "$t"; cat "$t" > "$ENVF"; rm -f "$t"
}
pg() { dc run --rm --no-deps -T -e DJANGO_DB_HOST=db api "$@" </dev/null; }
photo() { # sauvegarde cohérente de la base SQLite, même si le site tourne
  dc run --rm --no-deps -T api python -c "
import sqlite3
a=sqlite3.connect('file:/data/db.sqlite3?mode=ro',uri=True); b=sqlite3.connect('$1'); a.backup(b)
assert b.execute('pragma integrity_check').fetchone()[0]=='ok'; print('Photo de la base :', b.execute('select count(*) from accounts_user').fetchone()[0], 'comptes')" </dev/null
}
attendre() { i=0; until docker exec stepup-api python -c "import socket;socket.create_connection(('127.0.0.1',8000),2)" 2>/dev/null; do i=$((i+1)); [ $i -lt 40 ] || return 1; sleep 1; done; }
site() { # nginx retrouve la nouvelle adresse de l'api ; un refus (4xx) prouve qu'elle répond, une panne est 5xx
  docker exec stepup-web nginx -s reload 2>/dev/null; sleep 1
  r=$(docker exec stepup-web wget -S -qO /dev/null --header 'X-Forwarded-Proto: https' http://127.0.0.1/api/auth/me/ 2>&1 || true)
  echo "$r" | grep -qE "HTTP/1.1 [24]" || { echo "L'API ne répond pas derrière le site."; return 1; }
}
deja() { grep -q '^DJANGO_DB_HOST=..*' "$ENVF"; }

case "${1:-}" in
prepare)
  grep -q '^DJANGO_DB_PASSWORD=..*' "$ENVF" || regler DJANGO_DB_PASSWORD "$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')"
  dc up -d --wait db
  echo "PostgreSQL est prêt." ;;
essai)
  deja && { echo "Le site est déjà sur PostgreSQL."; exit 1; }
  photo /data/essai-postgres.sqlite3
  pg python manage.py migrate --noinput | tail -1
  pg python manage.py copier_vers_postgres /data/essai-postgres.sqlite3 --remplacer | tail -1 ;;
bascule)
  deja && { echo "Le site est déjà sur PostgreSQL."; exit 1; }
  echecs() { echo "ÉCHEC : le site repart sur SQLite, rien n'est perdu."; regler DJANGO_DB_HOST ""; dc up -d api rappels; attendre && site; exit 1; }
  pg python manage.py migrate --noinput | tail -1
  dc stop rappels api
  { photo /data/avant-postgres.sqlite3 && pg python manage.py copier_vers_postgres /data/avant-postgres.sqlite3 --remplacer > /tmp/stepup-copie.txt; } || { tail -5 /tmp/stepup-copie.txt; echecs; }
  tail -1 /tmp/stepup-copie.txt
  regler DJANGO_DB_HOST db
  dc up -d api rappels || echecs
  attendre || echecs
  site || echecs
  [ "$(docker exec stepup-api python -c "import os,django;os.environ['DJANGO_SETTINGS_MODULE']='config.settings';django.setup();from django.db import connection as c;from accounts.models import User;User.objects.exists();print(c.vendor)")" = postgresql ] || echecs
  echo "STEP-Up tourne sur PostgreSQL. Ancienne base gardée : /data/db.sqlite3 et /data/avant-postgres.sqlite3" ;;
retour)
  regler DJANGO_DB_HOST ""
  dc up -d api rappels; attendre; site
  echo "STEP-Up tourne de nouveau sur SQLite." ;;
*) sed -n 2,6p "$0"; exit 1 ;;
esac
