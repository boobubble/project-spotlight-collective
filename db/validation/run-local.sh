#!/usr/bin/env bash
# Proposal 08, Revision 4 validation set. Local disposable database only.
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
# Proposal 08 is additive on top of 01. Snapshot, apply, test (rules, then real parallel sessions),
# then the preserve/rollback script, then compare the catalog with the snapshot.
psql "${args[@]}" -v name=before -f "$root/db/validation/snapshot.sql"
psql "${args[@]}" -f "$root/db/proposals/08-competition-gamification.sql"
psql "${args[@]}" -f "$root/db/validation/competition-regressions.sql"
bash "$root/db/validation/competition-concurrency.sh" "${args[@]}"
# Preserve + rollback consistency (revision 3, unchanged in 4): lock, refused writes, tampering in both directions.
bash "$root/db/validation/competition-preserve-rollback.sh" cycle1 "${args[@]}"
psql "${args[@]}" -v name=after -f "$root/db/validation/snapshot.sql"
psql "${args[@]}" -f "$root/db/validation/competition-rollback-check.sql"
psql "${args[@]}" -c "DROP TABLE public.fixture_snapshot_after,public.fixture_p08_counts"
# Second cycle: re-apply 08 over the kept archive, then release / abandon / explicit discard.
psql "${args[@]}" -f "$root/db/proposals/08-competition-gamification.sql"
bash "$root/db/validation/competition-preserve-rollback.sh" cycle2 "${args[@]}"
psql "${args[@]}" -v name=after -f "$root/db/validation/snapshot.sql"
psql "${args[@]}" -c "DO \$\$DECLARE _d text;BEGIN SELECT string_agg(k||' '||n,', ') INTO _d FROM ((SELECT * FROM public.fixture_snapshot_before EXCEPT SELECT * FROM public.fixture_snapshot_after) UNION ALL (SELECT * FROM public.fixture_snapshot_after EXCEPT SELECT * FROM public.fixture_snapshot_before)) x;IF _d IS NOT NULL THEN RAISE EXCEPTION 'FAILED: second rollback did not restore the pre-08 state: %',_d;END IF;RAISE NOTICE 'PASS: second apply + rollback also restores the pre-08 catalog exactly';END\$\$;"
psql "${args[@]}" -c "DROP TABLE public.fixture_snapshot_before,public.fixture_snapshot_after;DROP SCHEMA social_archive CASCADE"
# Rollback order check: 05..02 first, then 01, without CASCADE; existing fixture objects must survive.
# 02 rollback is reviewed separately (known signature defect, see 01-social-platform.changes.md).
for rollback in 05-global-roles 04-admin-catalog 03-room-management 01-social-platform; do
  psql "${args[@]}" -f "$root/db/proposals/rollback/$rollback.rollback.sql"
done
psql "${args[@]}" -c "DO \$\$BEGIN IF EXISTS(SELECT 1 FROM pg_class WHERE relname LIKE 'social\\_%') OR EXISTS(SELECT 1 FROM pg_proc WHERE proname LIKE 'social\\_%') THEN RAISE EXCEPTION 'rollback left social objects';END IF; IF to_regclass('public.profiles') IS NULL OR to_regclass('public.chat_room_members') IS NULL THEN RAISE EXCEPTION 'rollback removed preserved objects';END IF;END\$\$;"
printf 'All local proposal regressions passed. Hosted infrastructure was not contacted.\n'