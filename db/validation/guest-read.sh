#!/usr/bin/env bash
# Proposal 11 validation. Local disposable database only; Unix socket, TCP disabled, no hosted credentials.
set -euo pipefail
root="$(pwd)"
temporary="$(mktemp -d /tmp/yaarzo-guest-read.XXXXXX)"
mkdir -p "$temporary/socket" "$temporary/data"
if test "$(id -u)" = 0; then chown -R nobody:nogroup "$temporary"; runner=(runuser -u nobody --); dbuser=nobody; else runner=(); dbuser="$(id -un)"; fi
"${runner[@]}" "$(command -v initdb)" -D "$temporary/data" --auth=trust --no-locale > "$temporary/init.log"
"${runner[@]}" "$(command -v pg_ctl)" -D "$temporary/data" -l "$temporary/server.log" -o "-k $temporary/socket -p 55440 -h ''" start
trap '"${runner[@]}" "$(command -v pg_ctl)" -D "$temporary/data" stop -m fast >/dev/null' EXIT
args=(-h "$temporary/socket" -p 55440 -U "$dbuser" -d postgres -v ON_ERROR_STOP=1)
psql "${args[@]}" -q -f "$root/db/validation/fixture.sql"
psql "${args[@]}" -q -f "$root/db/proposals/01-social-platform.sql"
psql "${args[@]}" -q -f "$root/db/proposals/07-poetry-background-persistence.sql"
psql "${args[@]}" -q -f "$root/db/validation/guest-read-regressions.sql"
printf 'Proposal 11 local checks passed. Hosted infrastructure was not contacted.\n'
