#!/usr/bin/env bash
# Proposal 08, Revision 4 validation set. Local disposable database only.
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
q "INSERT INTO public.profiles(id,display_name) SELECT ('32000000-0000-4000-8000-0000000000'||lpad(n::text,2,'0'))::uuid,'Racer '||n FROM generate_series(1,80) n" >/dev/null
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
# ---- Introduced in revision 3, kept in revision 4: canonical participant identity under parallel direct writes ----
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

# ---- Revision 4: deleting the owner row of a competition entry, against parallel sessions ----
del() { psql "${args[@]}" -q -c "DELETE FROM public.social_entry_owners WHERE entry_id='$1'"; }            # database owner, direct
del_all() { psql "${args[@]}" -q -c "DELETE FROM public.social_entry_owners WHERE entry_id IN(SELECT id FROM public.social_entries WHERE parent_id='$1')"; }
fp() { q "SELECT md5(concat_ws('#',(SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_ledger t WHERE event_key LIKE '%:$1:%'),(SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_competition_results t WHERE competition_id='$1'),(SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_user_badges t),(SELECT string_agg(o::text,'|' ORDER BY o::text) FROM public.social_entry_owners o JOIN public.social_entries e ON e.id=o.entry_id WHERE e.parent_id='$1'),(SELECT string_agg(concat_ws(':',id,status,author_id,winner_id),'|' ORDER BY id) FROM public.social_entries WHERE id='$1' OR parent_id='$1')))"; }

# 10. service_role, the role privileged server code uses: direct DELETE refused for a competition
#     entry, still allowed for an ordinary post.
c="$(mk x '{"entryXp":250}')"
submit 61 "$c" >/dev/null
e="$(q "SELECT id FROM public.social_entries WHERE parent_id='$c'")"
before="$(fp "$c")"
if psql "${args[@]}" -q -c "SET ROLE service_role" -c "DELETE FROM public.social_entry_owners WHERE entry_id='$e'" >"$out/svc.log" 2>&1; then fail "service_role: owner row of a competition entry was deleted"; fi
grep -q submission_owner_locked "$out/svc.log" || fail "service_role: delete failed for another reason: $(cat "$out/svc.log")"
test "$(fp "$c")" = "$before" || fail "service_role: refused delete changed stored state"
test "$(owners "$c")" = 1 || fail "service_role: owner row missing"
plain="$(as 61 "SELECT public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','post','title','Plain','body','An ordinary post'))->>'id'" | tail -n1)"
test "$(q "SELECT count(*) FROM public.social_entry_owners WHERE entry_id='$plain'")" = 1 || fail "service_role: ordinary post has no owner row"
psql "${args[@]}" -q -c "SET ROLE service_role" -c "DELETE FROM public.social_entry_owners WHERE entry_id='$plain'" >"$out/svc2.log" 2>&1 || fail "service_role: delete of an ordinary post owner row was refused: $(cat "$out/svc2.log")"
test "$(q "SELECT count(*) FROM public.social_entry_owners WHERE entry_id='$plain'")" = 0 || fail "service_role: ordinary post owner row still present"
pass "service_role direct DELETE: refused (submission_owner_locked) for a competition entry, state unchanged; still succeeds for an ordinary post"

# 11. DELETE against a finalization held open. A finalizes and keeps its transaction open for 2s;
#     B deletes the winning entry's owner row in the middle. B must be refused; A must commit intact.
c="$(mk x '{"resultMode":"manual","winnerCount":2,"firstXp":5000,"secondXp":3000,"thirdXp":0,"entryXp":250}')"
submit 62 "$c" >/dev/null; submit 63 "$c" >/dev/null; submit 64 "$c" >/dev/null
end_now "$c"
psql "${args[@]}" -q -c "SET ROLE authenticated" -c "SELECT set_config('request.jwt.claim.sub','$(u 1)',false)" -c "BEGIN" -c "SELECT public.social_competition_finalize('$c','$(s 62)','$(s 63)')" -c "SELECT pg_sleep(2)" -c "COMMIT" >"$out/dfin.a" 2>&1 &
sleep 0.7
if del "$(s 62)" >"$out/dfin.b" 2>&1; then fail "delete vs finalization: winner's owner row was deleted mid-finalization"; fi
grep -q submission_owner_locked "$out/dfin.b" || fail "delete vs finalization: delete failed for another reason: $(cat "$out/dfin.b")"
wait
grep -q ERROR "$out/dfin.a" && fail "delete vs finalization: finalization failed: $(cat "$out/dfin.a")"
test "$(owners "$c")" = 3 || fail "delete vs finalization: $(owners "$c") owner rows, expected 3"
test "$(q "SELECT count(*)||':'||sum(amount) FROM public.social_ledger WHERE event_key LIKE 'competition_win:$c:%'")" = 2:8000 || fail "delete vs finalization: winner XP wrong"
test "$(q "SELECT string_agg(place||'='||user_id,',' ORDER BY place) FROM public.social_competition_results WHERE competition_id='$c'")" = "1=$(u 62),2=$(u 63)" || fail "delete vs finalization: places wrong"
after="$(fp "$c")"
if del "$(s 62)" >"$out/dfin.c" 2>&1; then fail "delete vs finalization: owner row deleted after finalization"; fi
grep -q submission_owner_locked "$out/dfin.c" || fail "delete vs finalization: late delete failed for another reason"
test "$(fp "$c")" = "$after" || fail "delete vs finalization: refused delete changed ledger, results, badges or owner rows"
pass "DELETE during an open finalization: refused, finalization committed intact (2 places, winner XP once, 3 owner rows); later DELETE refused, state unchanged"

# 12. Burst: two administrators finalize while eight sessions try to delete every owner row.
c="$(mk x '{"resultMode":"manual","winnerCount":2,"firstXp":5000,"secondXp":3000,"thirdXp":0,"entryXp":250}')"
submit 65 "$c" >/dev/null; submit 66 "$c" >/dev/null; submit 67 "$c" >/dev/null
end_now "$c"
for n in 1 2 3 4 5 6 7 8; do del_all "$c" >"$out/bfin.d$n" 2>&1 & done
as 1 "SELECT public.social_competition_finalize('$c','$(s 65)','$(s 66)')" >"$out/bfin.f1" 2>&1 &
as 2 "SELECT public.social_competition_finalize('$c','$(s 67)','$(s 65)')" >"$out/bfin.f2" 2>&1 &
wait
test "$(grep -l submission_owner_locked "$out"/bfin.d* | wc -l)" = 8 || fail "finalization burst: expected 8 refused deletes: $(cat "$out"/bfin.d*)"
test "$(grep -l results_unavailable "$out"/bfin.f* | wc -l)" = 1 || fail "finalization burst: expected exactly one refused finalization: $(cat "$out"/bfin.f*)"
test "$(owners "$c")" = 3 || fail "finalization burst: $(owners "$c") owner rows, expected 3"
test "$(q "SELECT count(*) FROM public.social_competition_results WHERE competition_id='$c'")" = 2 || fail "finalization burst: wrong number of places"
test "$(q "SELECT count(*)||':'||sum(amount) FROM public.social_ledger WHERE event_key LIKE 'competition_win:$c:%'")" = 2:8000 || fail "finalization burst: winner XP not issued exactly once"
test "$(q "SELECT count(*) FROM public.social_competition_results r JOIN public.social_entries e ON e.parent_id=r.competition_id AND e.author_id=r.user_id JOIN public.social_entry_owners o ON o.entry_id=e.id AND o.user_id=r.user_id WHERE r.competition_id='$c'")" = 2 || fail "finalization burst: a placed user lost their owner row"
pass "8 simultaneous DELETEs against 2 simultaneous finalizations: all 8 refused, one finalization, winner XP once, every placed user keeps their owner row"

# 13. DELETE against submission, same person: four sessions delete a participant's owner row while
#     four sessions submit again as that participant. No second entry, no second reward.
c="$(mk x '{"entryXp":250}')"
submit 68 "$c" >/dev/null
e="$(q "SELECT id FROM public.social_entries WHERE parent_id='$c'")"
for n in 1 2 3 4; do del "$e" >"$out/dsub.d$n" 2>&1 & submit 68 "$c" >"$out/dsub.s$n" 2>&1 & done; wait
test "$(grep -l submission_owner_locked "$out"/dsub.d* | wc -l)" = 4 || fail "delete vs resubmission: expected 4 refused deletes: $(cat "$out"/dsub.d*)"
test "$(grep -l submission_unavailable "$out"/dsub.s* | wc -l)" = 4 || fail "delete vs resubmission: expected 4 refused submissions: $(cat "$out"/dsub.s*)"
test "$(count "$c")" = 1 || fail "delete vs resubmission: $(count "$c") entries"
test "$(owners "$c")" = 1 || fail "delete vs resubmission: $(owners "$c") owner rows"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 68)'")" = 1:250 || fail "delete vs resubmission: entry XP not issued exactly once"
pass "4 DELETEs and 4 resubmissions by the same participant at once: all refused, 1 entry, 1 owner row, entry XP once"

# 14. DELETE against new submissions under a cap: 2 participants exist, cap 3; six new people submit
#     while six sessions each try three times to delete every owner row of the competition.
c="$(mk x '{"maxParticipants":3,"entryXp":250}')"
submit 69 "$c" >/dev/null; submit 70 "$c" >/dev/null
for n in $(seq 71 76); do submit "$n" "$c" >"$out/dcap2.s$n" 2>&1 & done
for n in 1 2 3 4 5 6; do ( for t in 1 2 3; do del_all "$c" >"$out/dcap2.d$n.$t" 2>&1 || true; done ) & done
wait
test "$(grep -l submission_owner_locked "$out"/dcap2.d* | wc -l)" = 18 || fail "delete vs submission: expected 18 refused deletes, got $(grep -l submission_owner_locked "$out"/dcap2.d* | wc -l): $(cat "$out"/dcap2.d*)"
test "$(grep -l competition_full "$out"/dcap2.s* | wc -l)" = 5 || fail "delete vs submission: expected 5 rejections as full: $(cat "$out"/dcap2.s*)"
test "$(count "$c")" = 3 || fail "delete vs submission: cap 3 but $(count "$c") entries"
test "$(owners "$c")" = 3 || fail "delete vs submission: $(owners "$c") owner rows, expected 3"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE event_key LIKE 'competition_entry:$c:%'")" = 3:750 || fail "delete vs submission: entry XP rows wrong"
pass "18 DELETE attempts against 6 simultaneous submissions, cap 3: every delete refused, exactly 3 entries, 3 owner rows, 3 XP rows, 5 rejected as full"

# 15. DELETE while a submission transaction is held open on the same competition (it holds the
#     competition row lock). The delete of an existing participant's owner row is still refused.
c="$(mk x '{"entryXp":250}')"
submit 78 "$c" >/dev/null
e="$(q "SELECT id FROM public.social_entries WHERE parent_id='$c'")"
psql "${args[@]}" -q -c "BEGIN" -c "DO \$\$DECLARE _id uuid;BEGIN INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES('post','Competition submission','held open','$(u 77)','Racer','$c') RETURNING id INTO _id;INSERT INTO public.social_entry_owners VALUES(_id,'$(u 77)');END\$\$" -c "SELECT pg_sleep(2)" -c "COMMIT" >"$out/hold.a" 2>&1 &
sleep 0.7
if del "$e" >"$out/hold.b" 2>&1; then fail "delete vs open submission: owner row was deleted"; fi
grep -q submission_owner_locked "$out/hold.b" || fail "delete vs open submission: delete failed for another reason: $(cat "$out/hold.b")"
wait
grep -q ERROR "$out/hold.a" && fail "delete vs open submission: the open submission failed: $(cat "$out/hold.a")"
test "$(count "$c")" = 2 || fail "delete vs open submission: $(count "$c") entries, expected 2"
test "$(owners "$c")" = 2 || fail "delete vs open submission: $(owners "$c") owner rows, expected 2"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE event_key LIKE 'competition_entry:$c:%'")" = 2:500 || fail "delete vs open submission: entry XP rows wrong"
pass "DELETE during an open submission transaction: refused; the submission commits; 2 entries, 2 owner rows, entry XP once each"

# 16. Withdrawal through the normal action, with deletes running against it: the entry becomes a
#     draft, the owner row stays, nothing is rewarded twice, the person cannot enter again.
c="$(mk x '{"entryXp":250}')"
submit 79 "$c" >/dev/null
e="$(q "SELECT id FROM public.social_entries WHERE parent_id='$c'")"
for n in 1 2 3; do del "$e" >"$out/wd.d$n" 2>&1 & done
as 79 "SELECT public.social_execute('delete',jsonb_build_object('requestId',gen_random_uuid(),'id','$e'))" >"$out/wd.w" 2>&1 &
wait
grep -q ERROR "$out/wd.w" && fail "withdrawal: the normal withdraw action failed: $(cat "$out/wd.w")"
test "$(grep -l submission_owner_locked "$out"/wd.d* | wc -l)" = 3 || fail "withdrawal: expected 3 refused deletes"
test "$(q "SELECT status FROM public.social_entries WHERE id='$e'")" = draft || fail "withdrawal: entry is not a draft"
test "$(owners "$c")" = 1 || fail "withdrawal: owner row missing"
test "$(q "SELECT count(*)||':'||coalesce(sum(amount),0) FROM public.social_ledger WHERE user_id='$(u 79)'")" = 1:250 || fail "withdrawal: entry XP changed"
if submit 79 "$c" >"$out/wd.r" 2>&1; then fail "withdrawal: withdrawn person entered again"; fi
grep -q submission_unavailable "$out/wd.r" || fail "withdrawal: re-entry failed for another reason"
pass "normal withdrawal with 3 simultaneous DELETEs: withdrawal succeeds (draft), deletes refused, owner row and entry XP kept, no re-entry"
rm -rf "$out"
