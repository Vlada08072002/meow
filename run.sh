#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

src=/srv/gpfdist/taxi_small.csv
csv=/srv/gpfdist/team39/taxi_small_hw6.csv
psql_cmd=(psql -X -U team39 -d idp -v ON_ERROR_STOP=1)

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "$(whoami)" == team39 ]] || fail 'Run as team39 on the course edge server.'
[[ -f "$src" ]] || fail 'Source CSV not found.'
[[ "$(wc -l < "$src")" -eq 100001 ]] || fail 'Unexpected source line count.'
stat -c 'Source CSV: %s bytes' "$src"
identity=$("${psql_cmd[@]}" -Atc "SELECT current_user || ':' || current_database()")
[[ "$identity" == team39:idp ]] || fail 'Unexpected database identity.'

case "${1:-load}" in
  --verify)
    "${psql_cmd[@]}" -f verify.sql
    [[ ! -e "$csv" ]] || fail 'Temporary CSV still exists; inspect before removal.'
    echo 'CSV cleanup OK; original preserved.'
    exit 0
    ;;
  load) ;;
  *) fail 'Usage: bash run.sh [--verify]' ;;
esac

# Never delete or overwrite a table created by the team on a previous run.
existing=$("${psql_cmd[@]}" -Atc "SELECT COUNT(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='team39' AND c.relname IN ('team39_ext','team39_taxi','team39_daily')")
[[ "$existing" == 0 ]] || fail 'Target objects already exist. Use bash run.sh --verify; no objects changed.'
[[ ! -e "$csv" ]] || fail 'Temporary CSV already exists. Inspect it before retrying.'
[[ -d "$(dirname "$csv")" ]] || fail 'Team gpfdist directory not found.'

# Create only our own copy without overwriting an existing file.
(umask 022; set -o noclobber; cat "$src" > "$csv")
cmp "$src" "$csv"
stat -c 'Temporary CSV: %s bytes' "$csv"
wc -l "$csv"

# Stop on SQL errors; do not silently repeat a partial load or delete evidence.
"${psql_cmd[@]}" --single-transaction -f load.sql
"${psql_cmd[@]}" -f verify.sql

rm -- "$csv"
[[ ! -e "$csv" && -f "$src" ]] || fail 'CSV cleanup verification failed.'
echo 'CSV cleanup OK; original preserved.'
