#!/usr/bin/env bash
set -euo pipefail
bucket="${1:?Backup bucket required}"
[[ "$bucket" =~ ^[a-z0-9][a-z0-9.-]+$ ]] || { echo "Invalid bucket" >&2; exit 1; }
install -m 700 /opt/galley/current/scripts/postgres-backup.sh /usr/local/sbin/galley-postgres-backup
cat > /etc/systemd/system/galley-postgres-backup.service <<UNIT
[Unit]
Description=Galley PostgreSQL backup
Requires=docker.service
After=docker.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/galley-postgres-backup $bucket
UNIT
cat > /etc/systemd/system/galley-postgres-backup.timer <<'UNIT'
[Unit]
Description=Daily Galley PostgreSQL backup
[Timer]
OnCalendar=*-*-* 05:00:00 UTC
Persistent=true
RandomizedDelaySec=300
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now galley-postgres-backup.timer
