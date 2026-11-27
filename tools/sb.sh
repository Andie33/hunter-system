#!/usr/bin/env bash
# Run SQL against the Supabase project via the Management API.
# Auth: the session's network proxy injects the Supabase access token (or set
# SUPABASE_ACCESS_TOKEN yourself when running locally).
#   tools/sb.sh query "select 1"
#   tools/sb.sh file path/to/file.sql
#   tools/sb.sh migrate            # apply unapplied supabase/migrations/*.sql, then seeds
set -euo pipefail
REF="${SUPABASE_PROJECT_REF:-tpdruaepnvuqlmofgbhj}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AUTH=()
[[ -n "${SUPABASE_ACCESS_TOKEN:-}" ]] && AUTH=(-H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN")

run() { # $1 = sql
  local body; body=$(python3 -c 'import json,sys; print(json.dumps({"query": sys.stdin.read()}))' <<<"$1")
  local out code
  out=$(curl -sS -w '\n%{http_code}' -X POST "https://api.supabase.com/v1/projects/$REF/database/query" \
        "${AUTH[@]}" -H 'Content-Type: application/json' --data-binary "$body")
  code=${out##*$'\n'}; out=${out%$'\n'*}
  echo "$out"
  [[ "$code" =~ ^2 ]] || { echo "HTTP $code" >&2; return 1; }
}

case "${1:-}" in
  query) run "$2" ;;
  file)  run "$(cat "$2")" ;;
  migrate)
    run "create schema if not exists supabase_migrations;
         create table if not exists supabase_migrations.schema_migrations
           (version text primary key, name text, statements text[]);" >/dev/null
    applied=$(run "select coalesce(json_agg(version),'[]') as v from supabase_migrations.schema_migrations" \
              | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin)[0]["v"]))')
    for f in "$ROOT"/supabase/migrations/*.sql; do
      base=$(basename "$f" .sql); ver=${base%%_*}; name=${base#*_}
      if [[ " $applied " == *" $ver "* ]]; then continue; fi
      echo "Applying $base"
      run "begin;
$(cat "$f")
;
insert into supabase_migrations.schema_migrations(version, name) values ('$ver', '$name');
commit;" >/dev/null
    done
    for f in "$ROOT"/supabase/seed/*.sql; do echo "Seeding $(basename "$f")"; run "$(cat "$f")" >/dev/null; done
    echo "Migrations up to date." ;;
  *) echo "usage: $0 query SQL | file PATH | migrate" >&2; exit 2 ;;
esac
