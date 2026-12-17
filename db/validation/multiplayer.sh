#!/usr/bin/env bash
# Disposable Unix-socket PostgreSQL only. No hosted credentials or network access.
set -euo pipefail
root="$(pwd)"; tmp="$(mktemp -d /tmp/yaarzo-games.XXXXXX)"; mkdir -p "$tmp/socket" "$tmp/data"
if test "$(id -u)" = 0; then chown -R nobody:nogroup "$tmp"; runner=(runuser -u nobody --); dbuser=nobody; else runner=(); dbuser="$(id -un)"; fi
"${runner[@]}" "$(command -v initdb)" -D "$tmp/data" --auth=trust --no-locale > "$tmp/init.log"
"${runner[@]}" "$(command -v pg_ctl)" -D "$tmp/data" -l "$tmp/server.log" -o "-k $tmp/socket -p 55442 -h ''" start
trap '"${runner[@]}" "$(command -v pg_ctl)" -D "$tmp/data" stop -m fast >/dev/null' EXIT
args=(-h "$tmp/socket" -p 55442 -U "$dbuser" -d postgres -v ON_ERROR_STOP=1)
psql "${args[@]}" -q -f "$root/db/validation/fixture.sql"
psql "${args[@]}" -q -c "CREATE TABLE public.social_friendships(requester_id uuid,recipient_id uuid,status text);"
psql "${args[@]}" -q -f "$root/db/proposals/12-yaarzo-multiplayer.sql"
psql "${args[@]}" -q -f "$root/db/proposals/12-yaarzo-multiplayer.security.sql"
psql "${args[@]}" -q -f "$root/db/validation/multiplayer-regressions.sql"
psql "${args[@]}" -q -f "$root/db/proposals/rollback/12-yaarzo-multiplayer.rollback.sql"
printf 'Proposal 12 disposable database checks passed. No hosted SQL executed.\n'
