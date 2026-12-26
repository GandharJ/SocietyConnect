#!/usr/bin/env bash
# Replaces the live database with a backup file. This DELETES the current data.
# Usage: scripts/restore.sh backups/societyconnect-YYYYMMDD-HHMMSS.dump
set -euo pipefail
cd "$(dirname "$0")/.."

file="${1:?Usage: scripts/restore.sh <backup file>}"
[ -f "$file" ] || { echo "No such file: $file" >&2; exit 1; }

read -r -p "This will REPLACE the current database with $file. Type YES to continue: " answer
[ "$answer" = "YES" ] || { echo "Cancelled."; exit 1; }

docker compose stop api
docker compose exec -T db pg_restore -U postgres -d societyconnect --clean --if-exists --no-owner < "$file"
docker compose start api
echo "Restore finished."
