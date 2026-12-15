#!/usr/bin/env bash
# Proposal 08, Revision 4 validation set. Local disposable database only.
# Fixture only: preserve / rollback consistency for proposal 08 against the disposable Unix-socket
# cluster. Called by run-local.sh:  competition-preserve-rollback.sh <cycle1|cycle2> <psql args...>
#  cycle1: preserve -> writes refused -> archive tampering detected in both directions -> rollback.
#  cycle2 (proposal 08 re-applied, old archive still present): release, abandon, discard on request.
set -euo pipefail
phase="$1"; shift
args=("$@")
here="$(cd "$(dirname "$0")" && pwd)"
rb="$here/../proposals/rollback"
out="$(mktemp -d /tmp/yaarzo-preserve.XXXXXX)"
q() { psql "${args[@]}" -qAt -c "$1"; }
u() { printf '32000000-0000-4000-8000-0000000000%02d' "$1"; }
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAILED: %s\n' "$1" >&2; exit 1; }
as() { psql "${args[@]}" -qAt -c "SET ROLE authenticated" -c "SELECT set_config('request.jwt.claim.sub','$(u "$1")',false)" -c "$2"; }
bypass() { psql "${args[@]}" -q -c "SET session_replication_role=replica" -c "$1"; } # a writer that skips every trigger
refused() { # refused <label> <expected text> <command...>: the command must fail with that text
  local label="$1" expect="$2"; shift 2
  if "$@" >"$out/last.log" 2>&1; then fail "$label: unexpectedly succeeded"; fi
  grep -q "$expect" "$out/last.log" || fail "$label: failed for another reason: $(cat "$out/last.log")"
  pass "$label"
}
rollback() { psql "${args[@]}" -f "$rb/08-competition-gamification.rollback.sql"; }
preserve() { psql "${args[@]}" -f "$rb/08-competition-gamification.preserve.sql"; }
release() { psql "${args[@]}" -f "$rb/08-competition-gamification.release.sql"; }
live() { q "SELECT (SELECT count(*) FROM public.social_competition_settings)||'/'||(SELECT count(*) FROM public.social_competition_results)||'/'||(SELECT count(*) FROM public.social_user_badges)"; }
archived() { q "SELECT (SELECT count(*) FROM social_archive.p08_competition_settings)||'/'||(SELECT count(*) FROM social_archive.p08_competition_results)||'/'||(SELECT count(*) FROM social_archive.p08_user_badges)"; }
exists08() { test "$(q "SELECT to_regclass('public.social_user_badges') IS NOT NULL AND to_regclass('public.social_competition_results') IS NOT NULL AND to_regclass('public.social_competition_settings') IS NOT NULL")" = t || fail "$1: proposal 08 tables were dropped"; }
mk() { as 1 "SELECT public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','title','Maintenance','body','Rules','startsAt',now()-interval '1 hour','endsAt',now()+interval '1 day'))->>'id'" | tail -n1; }

if test "$phase" = cycle1; then
  cm="$(mk)"; as 1 "SELECT public.social_competition_configure('$cm','{\"entryXp\":250}')" >/dev/null
  before="$(live)"
  case "$before" in 0/*|*/0/*|*/0) fail "fixture has no history to preserve ($before)";; esac

  refused "rollback before preserve is refused (maintenance lock not held)" 'history not preserved: the maintenance lock is not held' rollback
  exists08 "rollback before preserve"

  # A write that is still open when preserve starts must be waited for and must be in the archive.
  # A REPEATABLE READ transaction whose snapshot predates the lock must not write after it either.
  psql "${args[@]}" -q -c "BEGIN" -c "INSERT INTO public.social_user_badges(user_id,badge) VALUES('$(u 56)','first-entry')" -c "SELECT pg_sleep(2)" -c "COMMIT" >"$out/open.log" 2>&1 &
  psql "${args[@]}" -q -c "BEGIN ISOLATION LEVEL REPEATABLE READ" -c "SELECT count(*) FROM public.social_competition_maintenance" -c "SELECT pg_sleep(4)" -c "INSERT INTO public.social_user_badges(user_id,badge) VALUES('$(u 57)','first-entry')" -c "COMMIT" >"$out/rr.log" 2>&1 &
  sleep 0.7
  start="$(date +%s%N)"
  preserve >"$out/preserve.log" 2>&1 || fail "preserve failed: $(cat "$out/preserve.log")"
  waited=$(( ($(date +%s%N) - start) / 1000000 ))
  wait
  test "$waited" -ge 800 || fail "preserve did not wait for the open write (${waited}ms)"
  test "$(q "SELECT count(*) FROM social_archive.p08_user_badges WHERE user_id='$(u 56)'")" = 1 || fail "the write that was open during preserve is missing from the archive"
  pass "preserve waited ${waited}ms for an open write and archived it"
  grep -Eq 'could not serialize access|competition_maintenance' "$out/rr.log" || fail "stale-snapshot writer was not refused: $(cat "$out/rr.log")"
  test "$(q "SELECT count(*) FROM public.social_user_badges WHERE user_id='$(u 57)'")" = 0 || fail "stale-snapshot writer got a row in after preserve"
  pass "a REPEATABLE READ transaction opened before preserve cannot write after it ($(grep -Eo 'could not serialize access|competition_maintenance' "$out/rr.log" | head -n1))"
  test "$(live)" = "$(archived)" || fail "archive counts $(archived) differ from live $(live)"
  pass "archive holds every row: settings/results/badges $(archived)"
  test "$(q "SELECT locked FROM public.social_competition_maintenance")" = t || fail "preserve did not set the maintenance lock"
  refused "a second preserve is refused while the lock is held" 'maintenance lock is already held' preserve

  # Writes between preserve and rollback, through the application paths and as a privileged writer.
  set_id="$(q "SELECT competition_id FROM public.social_competition_settings ORDER BY competition_id LIMIT 1")"
  res="$(q "SELECT competition_id||' '||place FROM public.social_competition_results ORDER BY competition_id,place LIMIT 1")"; res_c="${res% *}"; res_p="${res#* }"
  refused "after preserve: new competition entry refused" competition_maintenance as 58 "SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id','$cm','body','late entry'))"
  test "$(q "SELECT (SELECT count(*) FROM public.social_entries WHERE parent_id='$cm')||':'||(SELECT count(*) FROM public.social_ledger WHERE user_id='$(u 58)')")" = 0:0 || fail "refused entry left a row or XP behind"
  pass "after preserve: refused entry left no entry row and no XP"
  refused "after preserve: settings change through the admin function refused" competition_maintenance as 1 "SELECT public.social_competition_configure('$cm','{\"featured\":true}')"
  cn="$(mk)"
  refused "after preserve: configuring a new competition refused" competition_maintenance as 1 "SELECT public.social_competition_configure('$cn','{\"entryXp\":100}')"
  refused "after preserve: privileged INSERT into badges refused" competition_maintenance psql "${args[@]}" -q -c "INSERT INTO public.social_user_badges(user_id,badge) VALUES('$(u 59)','first-entry')"
  refused "after preserve: privileged UPDATE of badges refused" competition_maintenance psql "${args[@]}" -q -c "UPDATE public.social_user_badges SET earned_at=now() WHERE user_id='$(u 56)'"
  refused "after preserve: privileged DELETE from badges refused" competition_maintenance psql "${args[@]}" -q -c "DELETE FROM public.social_user_badges WHERE user_id='$(u 56)'"
  refused "after preserve: privileged INSERT into settings refused" competition_maintenance psql "${args[@]}" -q -c "INSERT INTO public.social_competition_settings(competition_id) VALUES('$cn')"
  refused "after preserve: privileged UPDATE of settings refused" competition_maintenance psql "${args[@]}" -q -c "UPDATE public.social_competition_settings SET featured=NOT featured WHERE competition_id='$set_id'"
  refused "after preserve: privileged DELETE from settings refused" competition_maintenance psql "${args[@]}" -q -c "DELETE FROM public.social_competition_settings WHERE competition_id='$cm'"
  refused "after preserve: privileged UPDATE of results refused" competition_maintenance psql "${args[@]}" -q -c "UPDATE public.social_competition_results SET awarded_xp=awarded_xp+1 WHERE competition_id='$res_c' AND place=$res_p"
  refused "after preserve: privileged DELETE from results refused" competition_maintenance psql "${args[@]}" -q -c "DELETE FROM public.social_competition_results WHERE competition_id='$res_c' AND place=$res_p"
  refused "after preserve: TRUNCATE of badges refused" competition_maintenance psql "${args[@]}" -q -c "TRUNCATE public.social_user_badges"
  refused "after preserve: deleting a competition that has settings refused" competition_maintenance psql "${args[@]}" -q -c "DELETE FROM public.social_entries WHERE id='$cm'"
  test "$(live)" = "$(archived)" || fail "a refused write changed the history tables"
  pass "after preserve: history tables unchanged by every refused write ($(live))"

  # A writer that skips the lock entirely (all triggers off). The rollback itself must still notice.
  bypass "INSERT INTO public.social_user_badges(user_id,badge) VALUES('$(u 59)','first-entry')"
  refused "rollback refused after an INSERT made behind the lock (live row missing from the archive)" 'archive is stale: 1 live rows of social_user_badges are missing from the archive' rollback
  exists08 "insert tamper"
  bypass "DELETE FROM public.social_user_badges WHERE user_id='$(u 59)'"

  bypass "UPDATE public.social_competition_settings SET featured=NOT featured WHERE competition_id='$set_id'"
  refused "rollback refused after an UPDATE made behind the lock" 'archive is stale: 1 live rows of social_competition_settings are missing from the archive' rollback
  exists08 "update tamper"
  bypass "UPDATE public.social_competition_settings SET featured=NOT featured WHERE competition_id='$set_id'"

  bypass "DELETE FROM public.social_competition_results WHERE competition_id='$res_c' AND place=$res_p"
  refused "rollback refused after a DELETE made behind the lock (archived row no longer live)" 'archive is stale: 1 archived rows of social_competition_results are no longer in the live table' rollback
  exists08 "delete tamper"
  bypass "INSERT INTO public.social_competition_results SELECT * FROM social_archive.p08_competition_results WHERE competition_id='$res_c' AND place=$res_p"

  q "DELETE FROM social_archive.p08_user_badges WHERE user_id='$(u 56)'" >/dev/null
  refused "rollback refused when the archive itself lost a row" 'archive is stale: 1 live rows of social_user_badges are missing from the archive' rollback
  q "INSERT INTO social_archive.p08_user_badges SELECT * FROM public.social_user_badges WHERE user_id='$(u 56)'" >/dev/null
  q "INSERT INTO social_archive.p08_user_badges SELECT * FROM public.social_user_badges WHERE user_id='$(u 56)'" >/dev/null
  refused "rollback refused when the archive holds a duplicate row" 'archive is stale: 1 archived rows of social_user_badges are no longer in the live table' rollback
  q "DELETE FROM social_archive.p08_user_badges WHERE ctid IN(SELECT min(ctid) FROM social_archive.p08_user_badges WHERE user_id='$(u 56)')" >/dev/null

  q "ALTER TABLE social_archive.p08_competition_results RENAME TO p08_competition_results_hidden" >/dev/null
  refused "rollback refused when one archive table is missing" 'history not preserved: no archive for social_competition_results' rollback
  q "ALTER TABLE social_archive.p08_competition_results_hidden RENAME TO p08_competition_results" >/dev/null

  bypass "UPDATE public.social_competition_maintenance SET locked=false"
  refused "rollback refused when the lock was cleared by hand, even with a matching archive" 'history not preserved: the maintenance lock is not held' rollback
  bypass "UPDATE public.social_competition_maintenance SET locked=true"
  exists08 "tamper series"

  test "$(live)" = "$(archived)" || fail "fixture not restored before the final rollback"
  q "CREATE TABLE public.fixture_p08_counts AS SELECT 'ledger' k,(SELECT count(*) FROM public.social_ledger WHERE event_key LIKE 'competition\_%') v UNION ALL SELECT 'results',(SELECT count(*) FROM public.social_competition_results) UNION ALL SELECT 'badges',(SELECT count(*) FROM public.social_user_badges) UNION ALL SELECT 'settings',(SELECT count(*) FROM public.social_competition_settings) UNION ALL SELECT 'winners',(SELECT count(*) FROM public.social_entries WHERE winner_id IS NOT NULL)" >/dev/null
  final="$(live)"
  rollback >"$out/rollback.log" 2>&1 || fail "rollback with a complete, current archive failed: $(cat "$out/rollback.log")"
  test "$(q "SELECT to_regclass('public.social_user_badges') IS NULL AND to_regclass('public.social_competition_maintenance') IS NULL")" = t || fail "rollback left proposal 08 tables"
  test "$(archived)" = "$final" || fail "archive after rollback ($(archived)) differs from the history at rollback time ($final)"
  pass "rollback succeeds once the archive matches in both directions; archive kept ($(archived))"
else
  # Proposal 08 has been applied again; the archive of cycle 1 still exists.
  kept="$(archived)"
  cm="$(mk)"; as 1 "SELECT public.social_competition_configure('$cm','{\"entryXp\":250}')" >/dev/null
  as 54 "SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id','$cm','body','second cycle'))" >/dev/null
  refused "preserve refused while an older archive exists (never overwritten)" 'archive already exists' preserve
  test "$(q "SELECT locked FROM public.social_competition_maintenance")" = f || fail "a refused preserve left the lock set"
  release >"$out/release.log" 2>&1 || fail "release failed: $(cat "$out/release.log")"
  old="$(q "SELECT (SELECT count(*) FROM pg_tables WHERE schemaname='social_archive' AND tablename LIKE 'p08\_%\_superseded\_%')||':'||(SELECT count(*) FROM pg_tables WHERE schemaname='social_archive')")"
  test "$old" = 3:3 || fail "release did not keep the three old archive tables under dated names ($old)"
  kept_now=""
  for t in competition_settings competition_results user_badges; do
    name="$(q "SELECT tablename FROM pg_tables WHERE schemaname='social_archive' AND tablename LIKE 'p08\_${t}\_superseded\_%'")"
    kept_now="${kept_now:+$kept_now/}$(q "SELECT count(*) FROM social_archive.\"$name\"")"
  done
  test "$kept_now" = "$kept" || fail "release changed the old archive ($kept -> $kept_now)"
  pass "release keeps the older archive under dated names with every row ($kept_now)"
  preserve >"$out/preserve.log" 2>&1 || fail "preserve after release failed: $(cat "$out/preserve.log")"
  refused "second cycle: entries refused while preserved" competition_maintenance as 55 "SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id','$cm','body','late'))"
  release >"$out/release.log" 2>&1 || fail "release (abandon) failed: $(cat "$out/release.log")"
  as 55 "SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id','$cm','body','after release'))" >/dev/null
  test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE event_key='competition_entry:$cm:$(u 55)'")" = 1:250 || fail "entries do not work again after release"
  pass "abandoning a preserve with the release file: lock cleared, entries and XP work again"
  refused "rollback refused after an abandoned preserve" 'history not preserved: the maintenance lock is not held' rollback
  test "$(q "SELECT count(*) FROM pg_tables WHERE schemaname='social_archive'")" = 6 || fail "abandoned archive was not kept"
  psql "${args[@]}" -c "SET yaarzo.p08_discard_history='yes'" -f "$rb/08-competition-gamification.rollback.sql" >"$out/discard.log" 2>&1 || fail "explicit discard rollback failed: $(cat "$out/discard.log")"
  test "$(grep -c 'WARNING:  proposal 08 rollback: discarding' "$out/discard.log")" = 3 || fail "explicit discard did not report what it discarded: $(cat "$out/discard.log")"
  test "$(q "SELECT to_regclass('public.social_user_badges') IS NULL")" = t || fail "explicit discard rollback left proposal 08 tables"
  test "$(q "SELECT count(*) FROM pg_tables WHERE schemaname='social_archive'")" = 6 || fail "discard rollback removed archives"
  pass "discarding needs the explicit session setting and reports each table's row count; earlier archives are kept"
fi
rm -rf "$out"
