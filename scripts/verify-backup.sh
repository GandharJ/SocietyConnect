#!/usr/bin/env bash
# Proves a backup is usable WITHOUT touching the live data: restores it into a
# throw-away database and counts the users. Do this once a month.
# Usage: scripts/verify-backup.sh backups/societyconnect-YYYYMMDD-HHMMSS.dump
set -euo pipefail
cd "$(dirname "$0")/.."

file="${1:?Usage: scripts/verify-backup.sh <backup file>}"
[ -f "$file" ] || { echo "No such file: $file" >&2; exit 1; }

psql() { docker compose exec -T db psql -U postgres "$@"; }
psql -c 'DROP DATABASE IF EXISTS societyconnect_verify;' >/dev/null
psql -c 'CREATE DATABASE societyconnect_verify;' >/dev/null
docker compose exec -T db pg_restore -U postgres -d societyconnect_verify --no-owner < "$file"
users=$(psql -d societyconnect_verify -tAc 'SELECT count(*) FROM "Users";')
psql -c 'DROP DATABASE societyconnect_verify;' >/dev/null
echo "Backup OK: $file restores correctly and contains $users user(s)."
