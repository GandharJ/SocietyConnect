#!/usr/bin/env bash
# Saves a copy of the database into ./backups and deletes copies older than 30 days.
# Run it by hand, or every night with cron (see deploy/README.md).
set -euo pipefail
cd "$(dirname "$0")/.."

BACKUP_DIR="${BACKUP_DIR:-./backups}"
KEEP_DAYS="${KEEP_DAYS:-30}"
mkdir -p "$BACKUP_DIR"

file="$BACKUP_DIR/societyconnect-$(date +%Y%m%d-%H%M%S).dump"
# -T: no terminal needed, so this also works from cron.
docker compose exec -T db pg_dump -U postgres -F c societyconnect > "$file.tmp" \
  || { rm -f "$file.tmp"; echo "Backup FAILED" >&2; exit 1; }
mv "$file.tmp" "$file"

find "$BACKUP_DIR" -name 'societyconnect-*.dump' -mtime +"$KEEP_DAYS" -delete
echo "$(date -Is) Backup written: $file ($(du -h "$file" | cut -f1))"
