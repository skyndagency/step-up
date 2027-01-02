#!/usr/bin/env bash
# Sauvegarde de la base PostgreSQL (site en marche), relue pour contrôle. Usage : bash deploy/sauver-base.sh [dossier]
# Restaurer : docker exec -i stepup-db pg_restore -U stepup -d stepup --clean --if-exists --single-transaction < fichier.dump
set -euo pipefail
umask 077
D=${1:-/opt/stepup-sauvegardes}; mkdir -p "$D"
F="$D/stepup-$(date +%Y%m%d-%H%M%S).dump"
docker exec stepup-db pg_dump -U stepup -d stepup -Fc > "$F.part"
N=$(docker exec -i stepup-db pg_restore --list < "$F.part" | grep -c "TABLE DATA")
[ "$N" -gt 50 ] || { echo "Sauvegarde incomplète : $F.part"; exit 1; }
mv "$F.part" "$F"
echo "Sauvegarde : $F ($(du -h "$F" | cut -f1), $N tables)"
