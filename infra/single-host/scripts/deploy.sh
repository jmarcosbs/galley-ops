#!/usr/bin/env bash
# Invoked by SSM on the host; AWS_REGION and resource locations are non-secret arguments.
set -euo pipefail
umask 077
: "${RELEASE_SHA:?}" "${RELEASE_BUCKET:?}" "${RUNTIME_SECRET_ARN:?}"
: "${SERVICE_REPOSITORY:?}" "${FRONTEND_REPOSITORY:?}" "${AWS_REGION:?}" "${BACKUP_BUCKET:?}"
[[ "$RELEASE_SHA" =~ ^[a-f0-9]{40}$ ]] || { echo 'Invalid release ID' >&2; exit 1; }
[[ -f /var/lib/galley/bootstrap-complete ]] || { echo 'Host bootstrap is incomplete' >&2; exit 1; }
exec 9>/var/lock/galley-deploy.lock
flock -n 9 || { echo 'Another deployment is running' >&2; exit 1; }
release_dir="/opt/galley/releases/$RELEASE_SHA"
mkdir -p "$release_dir"
aws s3 cp "s3://$RELEASE_BUCKET/releases/$RELEASE_SHA.tar.gz" "$release_dir/release.tar.gz" --only-show-errors
# The archive is a trusted build artifact from the scoped deployment role.
tar -xzf "$release_dir/release.tar.gz" -C "$release_dir"
aws secretsmanager get-secret-value --secret-id "$RUNTIME_SECRET_ARN" --query SecretString --output text \
  | python3 "$release_dir/scripts/render-runtime.py" "$release_dir" "$SERVICE_REPOSITORY:$RELEASE_SHA" "$FRONTEND_REPOSITORY:$RELEASE_SHA"
registry="${SERVICE_REPOSITORY%%/*}"
auth_dir=$(mktemp -d)
trap 'rm -rf -- "$auth_dir"' EXIT
export DOCKER_CONFIG="$auth_dir"
aws ecr get-login-password | docker login --username AWS --password-stdin "$registry" >/dev/null
ln -sfn /etc/galley/rds-ca.pem "$release_dir/rds-ca.pem"
cd "$release_dir"
mountpoint -q /srv/galley-data
mkdir -p /srv/galley-data/postgres
compose=(docker compose --profile printing-vpn -f compose.yaml)
# CloudFront provides public HTTPS; Nginx serves the application on EC2.
if [[ "${ENTRYPOINT_MODE:-cloudfront}" == cloudfront ]]; then
  compose+=(-f compose.cloudfront.yaml)
elif [[ "${ENTRYPOINT_MODE:-cloudfront}" != nginx ]]; then
  echo 'ENTRYPOINT_MODE must be nginx or cloudfront' >&2
  exit 1
fi
# Do not stop the running deployment before direct HTTPS is ready.
if [[ "${ENTRYPOINT_MODE:-cloudfront}" == nginx ]]; then
  [[ -f /etc/galley/certs/fullchain.pem && -f /etc/galley/certs/privkey.pem ]] || {
    echo 'Direct Nginx deployment requires a trusted certificate on the host.' >&2; exit 1;
  }
  site_host=$(python3 -c 'import json,urllib.parse; u=urllib.parse.urlparse(json.load(open("build-origins.json"))["NEXT_PUBLIC_API_BASE_URL"]); assert u.scheme == "https"; print(u.hostname)')
  openssl x509 -in /etc/galley/certs/fullchain.pem -noout -checkhost "$site_host" | grep -q "does match certificate" || {
    echo 'Certificate does not match the frontend hostname.' >&2; exit 1;
  }
fi
# TLS is enabled only when matching certificates are deliberately installed on the host.
if [[ "${ENTRYPOINT_MODE:-cloudfront}" == nginx ]]; then
  ln -sfn /etc/galley/certs "$release_dir/certs"
  compose+=(-f compose.tls.yaml)
fi
"${compose[@]}" config --quiet
if [[ -L /opt/galley/current && -f /opt/galley/current/.env ]]; then
  old_project=$(docker compose --project-directory /opt/galley/current -f /opt/galley/current/compose.yaml config --format json | python3 -c 'import sys,json; print(json.load(sys.stdin)["name"])')
  new_project=$("${compose[@]}" config --format json | python3 -c 'import sys,json; print(json.load(sys.stdin)["name"])')
  [[ "$old_project" == "$new_project" ]] || { echo 'Refusing a project name change: existing data volumes must be preserved' >&2; exit 1; }
fi
"${compose[@]}" pull --quiet
# Quiesce old writers, then back up before running migrations once.
"${compose[@]}" stop worker-fast worker-ai web asgi gateway
"${compose[@]}" up -d --wait redis postgres
if "${compose[@]}" run --rm --no-deps web python manage.py migrate --check; then
  echo 'Database schema is already up to date; no migration is applied.'
else
  BACKUP_S3_URI="s3://$BACKUP_BUCKET/postgres" bash scripts/backup.sh
  "${compose[@]}" run --rm --no-deps web python manage.py migrate --noinput
fi
"${compose[@]}" up -d --no-build --wait --wait-timeout 180
"${compose[@]}" exec -T gateway nginx -t
if [[ "${ENTRYPOINT_MODE:-cloudfront}" == nginx ]]; then
  site_host=$(python3 -c 'import json,urllib.parse; print(urllib.parse.urlparse(json.load(open("build-origins.json"))["NEXT_PUBLIC_API_BASE_URL"]).hostname)')
  curl --fail --silent --show-error --resolve "$site_host:443:127.0.0.1" "https://$site_host/health/" >/dev/null
else
  "${compose[@]}" exec -T gateway wget -q -O /dev/null http://127.0.0.1/health/
fi
# Update the active path only after verification. Database migrations are not automatically reverted.
ln -sfn "$release_dir" /opt/galley/current
bash "$release_dir/scripts/install-postgres-backup.sh" "$BACKUP_BUCKET"
printf 'Release %s deployed successfully.\n' "$RELEASE_SHA"
