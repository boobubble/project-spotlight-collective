#!/usr/bin/env bash
set -euo pipefail
# Execute with a packaged PostgreSQL installation, e.g. nix shell nixpkgs#postgresql_16 -c bash db/validation/run-local.sh.
# All database connections explicitly use a temporary Unix socket; no hosted credentials are read.
root="$(pwd)"
test -f "$root/db/validation/fixture.sql"
temporary="$(mktemp -d /tmp/yaarzo-sql-validation.XXXXXX)"
mkdir -p "$temporary/socket" "$temporary/data"
if test "$(id -u)" = 0; then
  chown -R nobody:nogroup "$temporary"
  runner=(runuser -u nobody --)
  dbuser=nobody
else
  runner=()
  dbuser="$(id -un)"
fi
init="$(command -v initdb)"
control="$(command -v pg_ctl)"
"${runner[@]}" "$init" -D "$temporary/data" --auth=trust --no-locale > "$temporary/init.log"
"${runner[@]}" "$control" -D "$temporary/data" -l "$temporary/server.log" -o "-k $temporary/socket -p 55439 -h ''" start
trap '"${runner[@]}" "$control" -D "$temporary/data" stop -m fast >/dev/null' EXIT
args=(-h "$temporary/socket" -p 55439 -U "$dbuser" -d postgres -v ON_ERROR_STOP=1)
psql "${args[@]}" -f "$root/db/validation/fixture.sql"
for proposal in 01-social-platform.sql 02-chat-attachment-policies.sql 03-room-management.sql 04-admin-catalog.sql 05-global-roles.sql; do
  psql "${args[@]}" -f "$root/db/proposals/$proposal"
done
psql "${args[@]}" -f "$root/db/validation/social-regressions.sql"
psql "${args[@]}" -f "$root/db/validation/workflow-regressions.sql"
psql "${args[@]}" -f "$root/db/validation/authorization-regressions.sql"
printf 'All local proposal regressions passed. Hosted infrastructure was not contacted.\n'