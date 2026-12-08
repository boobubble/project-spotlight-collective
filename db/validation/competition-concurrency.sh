#!/usr/bin/env bash
# Fixture only: real parallel sessions against the disposable Unix-socket cluster (proposals 01 + 08
# applied). Called by run-local.sh with the psql connection arguments. Data is committed on purpose;
# the later preserve + rollback steps use it.
set -euo pipefail
args=("$@")
out="$(mktemp -d /tmp/yaarzo-concurrency.XXXXXX)"
q() { psql "${args[@]}" -qAt -c "$1"; }
u() { printf '32000000-0000-4000-8000-0000000000%02d' "$1"; }
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAILED: %s\n' "$1" >&2; exit 1; }
as() { # as <user-number> <sql> : one statement, as that signed-in user, in its own session
  psql "${args[@]}" -qAt -c "SET ROLE authenticated" -c "SELECT set_config('request.jwt.claim.sub','$(u "$1")',false)" -c "$2"
}
q "INSERT INTO public.profiles(id,display_name) SELECT ('32000000-0000-4000-8000-0000000000'||lpad(n::text,2,'0'))::uuid,'Racer '||n FROM generate_series(1,60) n" >/dev/null
q "INSERT INTO public.fixture_roles VALUES('$(u 1)','admin'),('$(u 2)','admin')" >/dev/null
mk() { # mk <settings-json|-> : prints the new competition id
  local id
  id="$(as 1 "SELECT public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','title','Race','body','Rules','startsAt',now()-interval '1 hour','endsAt',now()+interval '1 day'))->>'id'" | tail -n1)"
  test "$2" = - || as 1 "SELECT public.social_competition_configure('$id','$2')" >/dev/null
  printf '%s' "$id"
}
submit() { as "$1" "SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id','$2','body','entry from $1'))"; }
end_now() { psql "${args[@]}" -q -c "SET session_replication_role=replica" -c "UPDATE public.social_entries SET ends_at=now()-interval '1 minute' WHERE id='$1'"; }

# 1. Burst: 16 people submit at once to a competition capped at 5.
c="$(mk x '{"maxParticipants":5,"entryXp":250}')"
for n in $(seq 10 25); do submit "$n" "$c" >"$out/burst.$n" 2>&1 & done; wait
entries="$(q "SELECT count(*) FROM public.social_entries WHERE parent_id='$c'")"
xp="$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE event_key LIKE 'competition_entry:$c:%'")"
full="$(grep -l competition_full "$out"/burst.* | wc -l)"
test "$entries" = 5 || fail "burst: cap 5 but $entries entries exist"
test "$xp" = 5:1250 || fail "burst: entry XP rows $xp, expected 5:1250"
test "$full" = 11 || fail "burst: $full rejections with competition_full, expected 11"
pass "16 simultaneous submissions, cap 5: exactly 5 entries, 5 XP rows, 11 rejected as full"

# 2. Deterministic overlap, writing rows directly (not through social_execute, so only the
#    proposal 08 row lock can serialize it). A holds its transaction open; B must wait, then fail.
c="$(mk x '{"maxParticipants":1,"entryXp":0}')"
ins() { printf "INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES('post','Competition submission','direct','%s','Racer',%s)" "$(u "$1")" "'$c'"; }
psql "${args[@]}" -q -c "BEGIN" -c "$(ins 26)" -c "SELECT pg_sleep(2)" -c "COMMIT" >"$out/a.log" 2>&1 &
sleep 0.7
start="$(date +%s%N)"
if psql "${args[@]}" -q -c "$(ins 27)" >"$out/b.log" 2>&1; then fail "overlap: second writer got past the cap"; fi
waited=$(( ($(date +%s%N) - start) / 1000000 ))
wait
grep -q competition_full "$out/b.log" || fail "overlap: second writer failed for another reason: $(cat "$out/b.log")"
test "$waited" -ge 800 || fail "overlap: second writer did not wait for the lock (${waited}ms)"
test "$(q "SELECT count(*) FROM public.social_entries WHERE parent_id='$c'")" = 1 || fail "overlap: cap 1 exceeded"
pass "overlapping transactions: second writer waited ${waited}ms on the competition row lock, then was rejected as full"

# 3. Same person, six simultaneous submissions.
c="$(mk x '{"entryXp":250}')"
for n in 1 2 3 4 5 6; do submit 28 "$c" >"$out/dup.$n" 2>&1 & done; wait
test "$(q "SELECT count(*) FROM public.social_entries WHERE parent_id='$c'")" = 1 || fail "duplicate: more than one entry for one person"
test "$(q "SELECT coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 28)'")" = 250 || fail "duplicate: entry XP issued more than once"
test "$(grep -l submission_unavailable "$out"/dup.* | wc -l)" = 5 || fail "duplicate: expected 5 rejections"
pass "6 simultaneous submissions by one person: 1 entry, entry XP once, 5 rejected"

# 4. Two administrators finalize the same manual competition at once, with different picks.
c="$(mk x '{"resultMode":"manual","winnerCount":2,"firstXp":5000,"secondXp":3000,"thirdXp":0,"entryXp":0}')"
submit 30 "$c" >/dev/null; submit 31 "$c" >/dev/null; submit 32 "$c" >/dev/null
end_now "$c"
s() { q "SELECT id FROM public.social_entries WHERE parent_id='$c' AND author_id='$(u "$1")'"; }
as 1 "SELECT public.social_competition_finalize('$c','$(s 30)','$(s 31)')" >"$out/fin.1" 2>&1 &
as 2 "SELECT public.social_competition_finalize('$c','$(s 32)','$(s 30)')" >"$out/fin.2" 2>&1 &
wait
test "$(grep -l results_unavailable "$out"/fin.* | wc -l)" = 1 || fail "finalize race: expected exactly one refusal: $(cat "$out"/fin.*)"
test "$(q "SELECT count(*) FROM public.social_competition_results WHERE competition_id='$c'")" = 2 || fail "finalize race: wrong number of places"
test "$(q "SELECT count(*)||':'||sum(amount) FROM public.social_ledger WHERE event_key LIKE 'competition_win:$c:%'")" = 2:8000 || fail "finalize race: winner XP not issued exactly once"
test "$(q "SELECT count(*) FROM public.social_entries e JOIN public.social_competition_results r ON r.competition_id=e.id AND r.place=1 AND r.user_id=e.winner_id WHERE e.id='$c'")" = 1 || fail "finalize race: winner and place 1 disagree"
pass "2 administrators finalizing at once: one succeeds, one refused, winner XP issued exactly once"

# 5. Automatic results requested four times at once by two administrators.
c="$(mk x '{"winnerCount":3,"firstXp":5000,"secondXp":3000,"thirdXp":2000,"entryXp":0}')"
submit 33 "$c" >/dev/null; submit 34 "$c" >/dev/null; submit 35 "$c" >/dev/null
end_now "$c"
for n in 1 2 3 4; do as $(( n % 2 + 1 )) "SELECT public.social_execute('calculate-results',jsonb_build_object('requestId',gen_random_uuid(),'id','$c'))" >"$out/calc.$n" 2>&1 & done; wait
test "$(grep -l results_unavailable "$out"/calc.* | wc -l)" = 3 || fail "automatic race: expected three refusals: $(cat "$out"/calc.*)"
test "$(q "SELECT count(*)||':'||sum(amount) FROM public.social_ledger WHERE event_key LIKE 'competition_win:$c:%'")" = 3:10000 || fail "automatic race: winner XP not issued exactly once"
pass "4 simultaneous automatic result requests: one finalization, winner XP issued exactly once"
# ---- Revision 3: canonical participant identity under parallel direct writes ----
direct() { # direct <user-number> <competition>: entry row + owner row written straight to the tables in one transaction
  psql "${args[@]}" -q -c "DO \$\$DECLARE _id uuid;BEGIN INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES('post','Competition submission','direct','$(u "$1")','Racer','$2') RETURNING id INTO _id;INSERT INTO public.social_entry_owners VALUES(_id,'$(u "$1")');END\$\$"
}
owners() { q "SELECT count(*) FROM public.social_entry_owners o JOIN public.social_entries e ON e.id=o.entry_id WHERE e.parent_id='$1'"; }
count() { q "SELECT count(*) FROM public.social_entries WHERE parent_id='$1'"; }

# 6. Same person, six simultaneous direct writers (entry + owner row), bypassing social_execute.
c="$(mk x '{"entryXp":250}')"
for n in 1 2 3 4 5 6; do direct 41 "$c" >"$out/ddup.$n" 2>&1 & done; wait
test "$(count "$c")" = 1 || fail "direct duplicate: $(count "$c") entries for one person"
test "$(owners "$c")" = 1 || fail "direct duplicate: $(owners "$c") owner rows"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 41)'")" = 1:250 || fail "direct duplicate: entry XP not issued exactly once"
test "$(grep -l submission_unavailable "$out"/ddup.* | wc -l)" = 5 || fail "direct duplicate: expected 5 rejections: $(cat "$out"/ddup.*)"
pass "6 simultaneous direct writes (entry + owner row) by one person: 1 entry, 1 owner row, entry XP once, 5 rejected"

# 7. Same person through both paths at once: three normal submissions and three direct writes.
c="$(mk x '{"entryXp":250}')"
for n in 1 2 3; do submit 42 "$c" >"$out/mix.s$n" 2>&1 & direct 42 "$c" >"$out/mix.d$n" 2>&1 & done; wait
test "$(count "$c")" = 1 || fail "mixed paths: $(count "$c") entries for one person"
test "$(owners "$c")" = 1 || fail "mixed paths: $(owners "$c") owner rows"
test "$(q "SELECT coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 42)'")" = 250 || fail "mixed paths: entry XP not issued exactly once"
test "$(grep -l submission_unavailable "$out"/mix.* | wc -l)" = 5 || fail "mixed paths: expected 5 rejections: $(cat "$out"/mix.*)"
pass "3 normal submissions and 3 direct writes by one person at once: 1 entry, 1 owner row, entry XP once, 5 rejected"

# 8. Ten different people write entry + owner rows directly at once to a cap of 3.
c="$(mk x '{"maxParticipants":3,"entryXp":250}')"
for n in $(seq 43 52); do direct "$n" "$c" >"$out/dcap.$n" 2>&1 & done; wait
test "$(count "$c")" = 3 || fail "direct cap: cap 3 but $(count "$c") entries"
test "$(owners "$c")" = 3 || fail "direct cap: $(owners "$c") owner rows"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE event_key LIKE 'competition_entry:$c:%'")" = 3:750 || fail "direct cap: entry XP rows wrong"
test "$(grep -l competition_full "$out"/dcap.* | wc -l)" = 7 || fail "direct cap: expected 7 rejections: $(cat "$out"/dcap.*)"
pass "10 simultaneous direct writes (entry + owner row), cap 3: exactly 3 entries, 3 owner rows, 3 XP rows, 7 rejected as full"

# 9. An ownerless direct entry exists; at once: four sessions record its owner row, four submit normally for that person.
c="$(mk x '{"entryXp":250}')"
psql "${args[@]}" -q -c "INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES('post','Competition submission','ownerless','$(u 53)','Racer','$c')"
e="$(q "SELECT id FROM public.social_entries WHERE parent_id='$c'")"
test "$(q "SELECT count(*) FROM public.social_ledger WHERE user_id='$(u 53)'")" = 0 || fail "ownerless: XP issued without an owner row"
for n in 1 2 3 4; do psql "${args[@]}" -q -c "INSERT INTO public.social_entry_owners VALUES('$e','$(u 53)')" >"$out/own.o$n" 2>&1 & submit 53 "$c" >"$out/own.s$n" 2>&1 & done; wait
test "$(count "$c")" = 1 || fail "ownerless: $(count "$c") entries for one person"
test "$(owners "$c")" = 1 || fail "ownerless: $(owners "$c") owner rows"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 53)'")" = 1:250 || fail "ownerless: entry XP not issued exactly once"
test "$(grep -l submission_unavailable "$out"/own.s* | wc -l)" = 4 || fail "ownerless: expected 4 refused submissions: $(cat "$out"/own.s*)"
pass "ownerless entry, 4 owner-row writes and 4 normal submissions at once: 1 entry, 1 owner row, entry XP once"
rm -rf "$out"
