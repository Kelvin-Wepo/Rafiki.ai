#!/usr/bin/env bash
# Daily PostgreSQL dump with 7-day retention.
# Run from the repository root, or let the cron installed by server-setup.sh run it.
#
# Restore:
#   gunzip -c backups/rafiki-YYYYMMDD-HHMMSS.sql.gz | docker compose exec -T postgres \
#     psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"
# Stop the backend first if you are replacing the live database:
#   docker compose stop backend
#
# Do not source .env here. Values in that file can contain characters that the
# shell would try to execute. Read the database user from the running container.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

BACKUP_DIR="${BACKUP_DIR:-${ROOT_DIR}/backups}"
STAMP="$(date -u +%Y%m%d-%H%M%S)"
OUT_FILE="${BACKUP_DIR}/rafiki-${STAMP}.sql.gz"

mkdir -p "${BACKUP_DIR}"

if ! docker compose ps --status running --services | grep -qx postgres; then
  echo "Postgres container is not running." >&2
  exit 1
fi

POSTGRES_USER="$(docker compose exec -T postgres printenv POSTGRES_USER | tr -d '\r')"
POSTGRES_DB="$(docker compose exec -T postgres printenv POSTGRES_DB | tr -d '\r')"

docker compose exec -T postgres pg_dump -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" --no-owner --format=plain \
  | gzip -c > "${OUT_FILE}"

# Keep the newest 7 days of dumps.
find "${BACKUP_DIR}" -type f -name 'rafiki-*.sql.gz' -mtime +7 -delete

echo "Wrote ${OUT_FILE}"
