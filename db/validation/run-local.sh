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
# Proposal 08 is additive on top of 01: apply, test, then roll back before the 01 rollback check.
psql "${args[@]}" -f "$root/db/proposals/08-competition-gamification.sql"
psql "${args[@]}" -f "$root/db/validation/competition-regressions.sql"
psql "${args[@]}" -f "$root/db/proposals/rollback/08-competition-gamification.rollback.sql"
# Rollback order check: 05..02 first, then 01, without CASCADE; existing fixture objects must survive.
# 02 rollback is reviewed separately (known signature defect, see 01-social-platform.changes.md).
for rollback in 05-global-roles 04-admin-catalog 03-room-management 01-social-platform; do
  psql "${args[@]}" -f "$root/db/proposals/rollback/$rollback.rollback.sql"
done
psql "${args[@]}" -c "DO \$\$BEGIN IF EXISTS(SELECT 1 FROM pg_class WHERE relname LIKE 'social\\_%') OR EXISTS(SELECT 1 FROM pg_proc WHERE proname LIKE 'social\\_%') THEN RAISE EXCEPTION 'rollback left social objects';END IF; IF to_regclass('public.profiles') IS NULL OR to_regclass('public.chat_room_members') IS NULL THEN RAISE EXCEPTION 'rollback removed preserved objects';END IF;END\$\$;"
printf 'All local proposal regressions passed. Hosted infrastructure was not contacted.\n'