#!/usr/bin/env bash
# Optional: BACKUP_S3_URI=s3://YOUR-BUCKET/postgres
set -euo pipefail
umask 077
infra_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$infra_dir/backups"
backup_file="$infra_dir/backups/postgres-$(date -u +%Y%m%dT%H%M%SZ).dump"
partial_file="$(mktemp "$infra_dir/backups/.postgres.XXXXXX")"
trap 'rm -f -- "$partial_file"' EXIT
docker compose --project-directory "$infra_dir" -f "$infra_dir/compose.yaml" run --rm --no-deps -T db-tools pg_dump --format=custom > "$partial_file"
mv -- "$partial_file" "$backup_file"
if [[ -n "${BACKUP_S3_URI:-}" ]]; then
  aws s3 cp "$backup_file" "${BACKUP_S3_URI%/}/$(basename -- "$backup_file")" --only-show-errors
fi
printf 'Backup saved: %s\n' "$backup_file"
