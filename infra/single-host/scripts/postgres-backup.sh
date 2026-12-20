#!/bin/bash
set -euo pipefail
umask 077
bucket="$1"
cd /opt/galley/current
mountpoint -q /srv/galley-data
mkdir -p /srv/galley-data/backups
file="/srv/galley-data/backups/postgres-$(date -u +%Y%m%dT%H%M%SZ).dump"
tmp="$file.partial"
trap 'rm -f "$tmp"' EXIT
docker compose -f compose.yaml run --rm --no-deps -T db-tools pg_dump --format=custom --no-owner --no-acl > "$tmp"
test -s "$tmp"
docker compose -f compose.yaml run --rm --no-deps -T db-tools pg_restore --list < "$tmp" >/dev/null
aws s3 cp "$tmp" "s3://$bucket/postgres/$(basename "$file")" --region us-east-2 --only-show-errors
mv "$tmp" "$file"
find /srv/galley-data/backups -type f -name 'postgres-*.dump' -mtime +7 -delete
echo "PostgreSQL backup completed"
