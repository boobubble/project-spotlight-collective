-- Proposal 08, Revision 4 validation set. Local disposable database only.
-- Run ONLY in the isolated fixture after proposals 01 and 08. Rolls back every test record.
BEGIN;
INSERT INTO public.profiles(id,display_name) SELECT ('30000000-0000-4000-8000-0000000000'||lpad(n::text,2,'0'))::uuid,'User '||n FROM generate_series(1,40) n;
INSERT INTO public.fixture_roles VALUES('30000000-0000-4000-8000-000000000001','admin');
CREATE SCHEMA cv;
CREATE TABLE cv.ids(k text PRIMARY KEY,v uuid);
CREATE FUNCTION cv.assert(_c boolean,_l text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF _c IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED: %',_l;END IF;RAISE NOTICE 'PASS: %',_l;END$$;
CREATE FUNCTION cv.fails(_q text,_e text,_l text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 BEGIN EXECUTE _q;EXCEPTION WHEN OTHERS THEN IF position(_e IN SQLERRM)=0 THEN RAISE EXCEPTION 'FAILED: %, unexpected %',_l,SQLERRM;END IF;RAISE NOTICE 'PASS: %',_l;RETURN;END;
 RAISE EXCEPTION 'FAILED: %, unexpectedly succeeded',_l;END$$;
CREATE FUNCTION cv.u(_n int) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT ('30000000-0000-4000-8000-0000000000'||lpad(_n::text,2,'0'))::uuid$$;
CREATE FUNCTION cv.as_user(_n int) RETURNS void LANGUAGE sql AS $$SELECT set_config('request.jwt.claim.sub',cv.u(_n)::text,true)$$;
CREATE FUNCTION cv.c(_k text) RETURNS uuid LANGUAGE sql STABLE AS $$SELECT v FROM cv.ids WHERE k=_k$$;
-- Superuser helpers: raw SQL with triggers active, and raw SQL with triggers off (time travel only).
CREATE FUNCTION cv.raw(_q text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$BEGIN EXECUTE _q;END$$;
CREATE FUNCTION cv.notrig(_q text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$BEGIN PERFORM set_config('session_replication_role','replica',true);EXECUTE _q;PERFORM set_config('session_replication_role','origin',true);END$$;
CREATE FUNCTION cv.n(_q text) RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER AS $$DECLARE _r bigint;BEGIN EXECUTE _q INTO _r;RETURN _r;END$$;
CREATE FUNCTION cv.xp(_n int) RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$SELECT coalesce(sum(amount),0)::bigint FROM public.social_ledger WHERE user_id=cv.u(_n)$$;
CREATE FUNCTION cv.sub(_n int,_k text) RETURNS uuid LANGUAGE sql SECURITY DEFINER AS $$SELECT e.id FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.parent_id=cv.c(_k) AND o.user_id=cv.u(_n)$$;
CREATE FUNCTION cv.ent(_n int,_k text) RETURNS uuid LANGUAGE sql SECURITY DEFINER AS $$SELECT e.id FROM public.social_entries e WHERE e.parent_id=cv.c(_k) AND e.author_id=cv.u(_n)$$;
CREATE FUNCTION cv.direct(_n int,_k text,_status text DEFAULT 'published') RETURNS void LANGUAGE sql AS $$SELECT cv.raw(format('INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id,status) VALUES(''post'',''x'',''direct entry'',%L,''Direct'',%L,%L)',cv.u(_n),cv.c(_k),_status))$$;
CREATE FUNCTION cv.own(_entry uuid,_n int) RETURNS void LANGUAGE sql AS $$SELECT cv.raw(format('INSERT INTO public.social_entry_owners VALUES(%L,%L)',_entry,cv.u(_n)))$$;
CREATE FUNCTION cv.entries(_k text) RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$SELECT count(*) FROM public.social_entries WHERE parent_id=cv.c(_k)$$;
CREATE FUNCTION cv.badges(_n int) RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$SELECT count(*) FROM public.social_user_badges WHERE user_id=cv.u(_n)$$;
CREATE FUNCTION cv.end_now(_k text) RETURNS void LANGUAGE sql AS $$SELECT cv.notrig(format('UPDATE public.social_entries SET ends_at=now()-interval ''1 minute'' WHERE id=%L',cv.c(_k)))$$;
CREATE FUNCTION cv.has(_n int,_b text) RETURNS boolean LANGUAGE sql SECURITY DEFINER AS $$SELECT EXISTS(SELECT 1 FROM public.social_user_badges WHERE user_id=cv.u(_n) AND badge=_b)$$;
-- Admin creates a competition, optionally configures it; leaves the session as the admin.
CREATE FUNCTION cv.mk(_k text,_settings jsonb DEFAULT NULL,_category text DEFAULT 'general') RETURNS void LANGUAGE plpgsql AS $$BEGIN
 PERFORM cv.as_user(1);
 INSERT INTO cv.ids VALUES(_k,(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','title','Competition '||_k,'body','Rules','category',_category,'startsAt',now()-interval '1 hour','endsAt',now()+interval '1 day'))->>'id')::uuid);
 IF _settings IS NOT NULL THEN PERFORM public.social_competition_configure(cv.c(_k),_settings);END IF;END$$;
CREATE FUNCTION cv.submit(_n int,_k text,_body text DEFAULT 'An entry') RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN PERFORM cv.as_user(_n);RETURN public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.c(_k),'body',_body));END$$;
CREATE FUNCTION cv.act(_n int,_action text,_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN PERFORM cv.as_user(_n);RETURN public.social_execute(_action,jsonb_build_object('requestId',gen_random_uuid(),'id',_id));END$$;
-- Revision 4: one fingerprint of everything a refused owner-row delete must leave untouched.
CREATE FUNCTION cv.fp() RETURNS text LANGUAGE sql SECURITY DEFINER AS $$SELECT md5(concat_ws('#',
 (SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_ledger t),
 (SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_competition_results t),
 (SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_user_badges t),
 (SELECT string_agg(t::text,'|' ORDER BY t::text) FROM public.social_entry_owners t),
 (SELECT string_agg(concat_ws(':',id,parent_id,status,author_id,winner_id),'|' ORDER BY id) FROM public.social_entries)))$$;
CREATE FUNCTION cv.owners(_entry uuid) RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$SELECT count(*) FROM public.social_entry_owners WHERE entry_id=_entry$$;
CREATE FUNCTION cv.status(_entry uuid) RETURNS text LANGUAGE sql SECURITY DEFINER AS $$SELECT status FROM public.social_entries WHERE id=_entry$$;
CREATE FUNCTION cv.post(_n int,_title text) RETURNS uuid LANGUAGE plpgsql AS $$BEGIN PERFORM cv.as_user(_n);RETURN (public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','post','title',_title,'body','A plain post, not in any competition'))->>'id')::uuid;END$$;
GRANT USAGE ON SCHEMA cv TO authenticated;GRANT ALL ON cv.ids TO authenticated;GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA cv TO authenticated;
SET LOCAL ROLE authenticated;

-- ===== A. Configured competition, automatic (votes) results =====
SELECT cv.mk('a','{"maxParticipants":2,"entryXp":250,"firstXp":5000,"secondXp":3000,"thirdXp":2000}','poetry');
SELECT cv.as_user(2);
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"firstXp":99999}')$q$,'forbidden','admin authorization: non-admin cannot configure');
SELECT cv.fails($q$INSERT INTO public.social_competition_settings(competition_id) VALUES(cv.c('a'))$q$,'permission denied','admin authorization: settings table is not writable directly');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"xp":1}')$q$,'invalid_payload','unknown settings key rejected');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryXp":"250"}')$q$,'invalid_payload','XP must be an integer, not text');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryXp":2.5}')$q$,'invalid_payload','fractional XP rejected');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"firstXp":100001}')$q$,'invalid_settings','reward amount validated on the server');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"secondXp":9000}')$q$,'invalid_settings','second place cannot out-earn first');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryType":"image"}')$q$,'unsupported_entry_type','unsupported entry type: image rejected');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryType":"audio"}')$q$,'unsupported_entry_type','unsupported entry type: audio rejected');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_competition_settings SET entry_type=''video'' WHERE competition_id=%L',cv.c('a')))$q$,'check constraint','unsupported entry type blocked at table level too');
SELECT public.social_competition_configure(cv.c('a'),'{"featured":true}');
SELECT cv.assert(cv.n(format('SELECT entry_xp FROM public.social_competition_settings WHERE competition_id=%L AND featured AND max_participants=2 AND first_xp=5000',cv.c('a')))=250,'configure is a partial update: unsent keys keep their values');
SELECT cv.fails($q$SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.c('a'),'body','x','xp',99999))$q$,'invalid_payload','XP amount cannot be sent by the client');
SELECT cv.as_user(2);
INSERT INTO cv.ids VALUES('req',gen_random_uuid());
SELECT public.social_execute('submit',jsonb_build_object('requestId',cv.c('req'),'id',cv.c('a'),'body','Alice entry','reward',999999));
SELECT cv.assert(cv.xp(2)=250,'entry XP comes from server settings, not the payload');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_ledger WHERE event_key=%L AND reason LIKE %L',format('competition_entry:%s:%s',cv.c('a'),cv.u(2)),'Competition entry accepted%'||cv.c('a')))=1,'ledger row has a deterministic key and names the competition');
SELECT public.social_execute('submit',jsonb_build_object('requestId',cv.c('req'),'id',cv.c('a'),'body','Alice entry','reward',999999));
SELECT cv.assert(cv.xp(2)=250 AND cv.n(format('SELECT count(*) FROM public.social_entries WHERE parent_id=%L',cv.c('a')))=1,'XP ledger idempotency: replayed request adds no entry and no XP');
SELECT cv.fails($q$SELECT cv.submit(2,'a','Again')$q$,'submission_unavailable','duplicate participation denied');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES(''post'',''x'',''second'',%L,''User 2'',%L)',cv.u(2),cv.c('a')))$q$,'submission_unavailable','duplicate participation denied even outside social_execute');
SELECT cv.assert(cv.xp(2)=250,'no duplicate entry XP');
SELECT cv.fails($q$INSERT INTO public.social_user_badges VALUES(auth.uid(),'competition-champion')$q$,'permission denied','badges cannot be self-granted');
SELECT cv.fails($q$INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id) VALUES(auth.uid(),auth.uid(),5000,'xp','cheat',gen_random_uuid())$q$,'permission denied','XP cannot be self-written');
SELECT cv.assert((public.social_competition_progress()->>'participations')::int=1 AND (public.social_competition_progress()->>'streak')::int=1 AND cv.has(2,'first-entry'),'progress reports participation, streak and first-entry badge');
-- settings lock once participation has begun
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryXp":1}')$q$,'settings_locked','lock: entry XP after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"firstXp":9000}')$q$,'settings_locked','lock: winner XP after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"winnerCount":1}')$q$,'settings_locked','lock: winner count after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"entryType":"poetry"}')$q$,'settings_locked','lock: entry type after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"resultMode":"manual"}')$q$,'settings_locked','lock: result mode after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"rules":"new rules"}')$q$,'settings_locked','lock: rules after first entry');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"maxParticipants":1}')$q$,'settings_locked','lock: participant cap cannot be lowered');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_competition_settings SET first_xp=1,second_xp=1,third_xp=1 WHERE competition_id=%L',cv.c('a')))$q$,'settings_locked','lock holds for privileged direct writes');
SELECT cv.fails($q$SELECT cv.raw(format('DELETE FROM public.social_competition_settings WHERE competition_id=%L',cv.c('a')))$q$,'settings_locked','lock: settings cannot be deleted after first entry');
SELECT cv.fails($q$SELECT public.social_execute('edit',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.c('a'),'body','Rules','endsAt',now()+interval '9 days'))$q$,'competition_has_submissions','lock: dates through the existing edit action');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET starts_at=now()-interval ''2 hours'' WHERE id=%L',cv.c('a')))$q$,'competition_has_submissions','lock: dates for privileged direct writes');
SELECT public.social_competition_configure(cv.c('a'),'{"maxParticipants":3,"featured":false}');
SELECT cv.assert(cv.n(format('SELECT max_participants FROM public.social_competition_settings WHERE competition_id=%L AND NOT featured',cv.c('a')))=3,'allowed after first entry: raise the cap, toggle featured');
-- participant cap
SELECT cv.submit(3,'a','Bob entry');SELECT cv.submit(4,'a','Cara entry');
SELECT cv.fails($q$SELECT cv.submit(5,'a','Dan entry')$q$,'competition_full','participant cap enforced');
SELECT cv.assert(cv.xp(5)=0 AND cv.n(format('SELECT count(*) FROM public.social_entries WHERE parent_id=%L',cv.c('a')))=3,'rejected entrant gets no entry and no XP');
-- votes: Bob 3, Cara 1, Alice 0
SELECT cv.as_user(2);SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(3,'a')));
SELECT cv.as_user(4);SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(3,'a')));
SELECT cv.as_user(5);SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(3,'a')));
SELECT cv.as_user(3);SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(4,'a')));
SELECT cv.fails($q$SELECT cv.act(3,'calculate-results',cv.c('a'))$q$,'forbidden','admin authorization: non-admin cannot calculate results');
SELECT cv.fails($q$SELECT cv.act(1,'calculate-results',cv.c('a'))$q$,'results_unavailable','no results before closing time');
SELECT cv.end_now('a');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('a'),cv.sub(2,'a'))$q$,'automatic_results_required','manual picks refused on a votes competition');
SELECT cv.act(1,'calculate-results',cv.c('a'));
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_entries WHERE id=%L AND winner_id=%L AND status=''closed''',cv.c('a'),cv.u(3)))=1,'existing automatic workflow still picks the top-voted entry');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_competition_results r WHERE competition_id=%L AND method=''votes'' AND ((place=1 AND user_id=%L) OR (place=2 AND user_id=%L) OR (place=3 AND user_id=%L))',cv.c('a'),cv.u(3),cv.u(4),cv.u(2)))=3,'automatic results record places 1-3 by the same vote order');
SELECT cv.assert(cv.xp(3)=5250 AND cv.xp(4)=3250 AND cv.xp(2)=2250,'winner XP awarded by place');
SELECT cv.fails($q$SELECT cv.act(1,'calculate-results',cv.c('a'))$q$,'results_unavailable','repeated automatic finalization refused');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('a'),cv.sub(2,'a'))$q$,'results_unavailable','manual finalization refused after automatic results');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET winner_id=%L WHERE id=%L',cv.u(2),cv.c('a')))$q$,'results_unavailable','winner cannot be rewritten, even by a privileged write');
SELECT cv.assert(cv.xp(3)=5250 AND cv.xp(4)=3250 AND cv.xp(2)=2250 AND cv.n(format('SELECT count(*) FROM public.social_ledger WHERE event_key LIKE %L',format('competition_win:%s:%%',cv.c('a'))))=3,'no duplicate winner XP');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('a'),'{"featured":true}')$q$,'settled_content','lock: nothing editable after results');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES(''post'',''x'',''late'',%L,''User 9'',%L)',cv.u(9),cv.c('a')))$q$,'submission_unavailable','no entries after finalization');
SELECT cv.as_user(3);
SELECT cv.assert((public.social_competition_progress()->>'wins')::int=1 AND cv.has(3,'competition-champion') AND jsonb_array_length(public.social_competition_progress()->'results')=3,'winner sees win, champion badge and public results');
SELECT cv.assert(NOT cv.has(4,'competition-champion') AND NOT cv.has(2,'competition-champion'),'badge eligibility: second and third place are not champions');
SELECT cv.assert(NOT cv.has(2,'poetry-master') AND NOT cv.has(3,'poetry-master'),'badge eligibility: a free-text "poetry" category alone earns nothing');

-- ===== B. Competition without settings: behaves exactly as before proposal 08 =====
SELECT cv.mk('b');
SELECT cv.submit(6,'b','Eve entry');SELECT cv.submit(7,'b','Fay entry');
SELECT cv.assert(cv.xp(6)=0 AND cv.xp(7)=0,'unconfigured competition awards no entry XP');
SELECT cv.as_user(6);SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(7,'b')));
SELECT cv.end_now('b');
SELECT cv.act(1,'calculate-results',cv.c('b'));
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_entries WHERE id=%L AND winner_id=%L AND status=''closed''',cv.c('b'),cv.u(7)))=1 AND cv.n(format('SELECT count(*) FROM public.social_notifications WHERE user_id=%L AND body=''Your entry won the competition.''',cv.u(7)))=1,'existing automatic workflow unchanged: winner, closed status, notification');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_competition_results WHERE competition_id=%L AND place=1 AND awarded_xp=0 AND user_id=%L',cv.c('b'),cv.u(7)))=1 AND cv.n(format('SELECT count(*) FROM public.social_competition_results WHERE competition_id=%L',cv.c('b')))=1 AND cv.xp(7)=0,'unconfigured competition: one place recorded, no XP issued');
SELECT cv.assert(cv.has(7,'competition-champion') AND NOT cv.has(6,'competition-champion'),'champion badge follows the recorded first place');
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('b'),'{"firstXp":9}')$q$,'settled_content','rewards cannot be attached after the fact');

-- ===== C. Manual competition, poetry entries =====
SELECT cv.mk('m','{"resultMode":"manual","winnerCount":2,"entryType":"poetry","firstXp":4000,"secondXp":1000,"thirdXp":0,"entryXp":100}');
SELECT cv.fails($q$SELECT cv.submit(10,'m','only one line')$q$,'unsupported_entry_type','entry type enforced: poetry needs verse lines');
SELECT cv.submit(10,'m',E'line one\nline two');SELECT cv.submit(11,'m',E'roses\nviolets');SELECT cv.submit(12,'m',E'first\nsecond');SELECT cv.submit(13,'m',E'alpha\nbeta');
SELECT cv.fails($q$SELECT public.social_execute('edit',jsonb_build_object('requestId',gen_random_uuid(),'id',cv.sub(13,'m'),'body','flattened to one line'))$q$,'unsupported_entry_type','entry type enforced on edits too');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id,image_path) VALUES(''post'',''x'',E''a\nb'',%L,''User 14'',%L,''u/x/pic.png'')',cv.u(14),cv.c('m')))$q$,'unsupported_entry_type','image entries rejected server-side');
SELECT cv.act(13,'delete',cv.sub(13,'m'));
SELECT cv.fails($q$SELECT cv.act(1,'calculate-results',cv.c('m'))$q$,'results_unavailable','manual competition: nothing before closing time');
SELECT cv.end_now('m');
SELECT cv.fails($q$SELECT cv.act(1,'calculate-results',cv.c('m'))$q$,'manual_results_required','automatic results refused on a manual competition');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_entries WHERE id=%L AND winner_id IS NULL AND status=''published''',cv.c('m')))=1,'refused automatic attempt changed nothing');
SELECT cv.as_user(10);
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(10,'m'))$q$,'forbidden','admin authorization: non-admin cannot pick winners');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(2,'a'))$q$,'invalid_winners','invalid winner: entry from another competition');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(13,'m'))$q$,'invalid_winners','invalid winner: withdrawn entry');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),gen_random_uuid())$q$,'invalid_winners','invalid winner: unknown entry');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(10,'m'),cv.sub(10,'m'))$q$,'invalid_winners','one person cannot take two places');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(10,'m'),cv.sub(11,'m'),cv.sub(12,'m'))$q$,'invalid_winners','cannot pick more places than configured');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(10,'m'),NULL,cv.sub(12,'m'))$q$,'invalid_winners','places cannot skip');
-- a failure halfway through must leave nothing behind
SELECT cv.raw(format('INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key) VALUES(%L,%L,1,''xp'',''conflict probe'',gen_random_uuid(),%L)',cv.u(20),cv.u(20),format('competition_win:%s:2',cv.c('m'))));
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(11,'m'),cv.sub(10,'m'))$q$,'duplicate key','a reward already issued blocks finalization');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_competition_results WHERE competition_id=%L',cv.c('m')))=0 AND cv.xp(11)=100 AND cv.n(format('SELECT count(*) FROM public.social_entries WHERE id=%L AND winner_id IS NULL',cv.c('m')))=1,'failed finalization leaves no partial rewards or results');
SELECT cv.notrig(format('DELETE FROM public.social_ledger WHERE event_key=%L',format('competition_win:%s:2',cv.c('m'))));
SELECT public.social_competition_finalize(cv.c('m'),cv.sub(11,'m'),cv.sub(10,'m'));
SELECT cv.assert(cv.xp(11)=4100 AND cv.xp(10)=1100 AND cv.xp(12)=100,'manual winner selection: XP by place from settings');
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_entries WHERE id=%L AND winner_id=%L AND status=''closed''',cv.c('m'),cv.u(11)))=1 AND cv.n(format('SELECT count(*) FROM public.social_competition_results WHERE competition_id=%L AND method=''manual''',cv.c('m')))=2,'manual finalization sets the winner and records both places');
SELECT cv.fails($q$SELECT public.social_competition_finalize(cv.c('m'),cv.sub(12,'m'))$q$,'results_unavailable','repeated manual finalization refused');
SELECT cv.fails($q$SELECT cv.act(1,'calculate-results',cv.c('m'))$q$,'results_unavailable','automatic results refused after manual finalization');
SELECT cv.assert(cv.xp(11)=4100 AND cv.xp(10)=1100 AND cv.n(format('SELECT count(*) FROM public.social_ledger WHERE event_key LIKE %L',format('competition_win:%s:%%',cv.c('m'))))=2,'no duplicate manual winner XP');

-- ===== D. Badges =====
SELECT cv.mk('p1','{"entryType":"poetry"}');SELECT cv.mk('p2','{"entryType":"poetry"}');SELECT cv.mk('p3','{"entryType":"poetry"}');SELECT cv.mk('p4','{"entryType":"poetry"}');SELECT cv.mk('p5','{"entryType":"poetry"}');
SELECT cv.mk('t1','{"entryType":"text"}','Poetry & Shayari');SELECT cv.mk('t2',NULL,'poetry');
SELECT cv.submit(15,'p1',E'a\nb');SELECT cv.submit(15,'p2',E'a\nb');
SELECT cv.assert(cv.has(15,'first-entry') AND NOT cv.has(15,'rising-creator'),'badge eligibility: two entries are not a rising creator');
SELECT cv.submit(15,'p3',E'a\nb');
SELECT cv.assert(cv.has(15,'rising-creator'),'badge eligibility: third entry earns rising creator');
SELECT cv.submit(15,'p4',E'a\nb');SELECT cv.submit(15,'t1','prose');SELECT cv.submit(15,'t2','prose');
SELECT cv.assert(NOT cv.has(15,'poetry-master'),'badge eligibility: six entries, four poetry; category labels do not count');
SELECT cv.submit(15,'p5',E'a\nb');
SELECT cv.assert(cv.has(15,'poetry-master'),'badge eligibility: fifth poetry-type entry earns poetry master');
SELECT cv.assert(NOT cv.has(15,'seven-day-streak') AND NOT cv.has(15,'community-favourite') AND NOT cv.has(15,'competition-champion') AND NOT cv.has(15,'three-time-winner'),'badge eligibility: unmet conditions award nothing');
SELECT cv.notrig(format('WITH x AS(SELECT e.id,row_number() OVER(ORDER BY e.id) n FROM public.social_entries e WHERE e.author_id=%L AND e.parent_id IS NOT NULL) UPDATE public.social_entries e SET created_at=now()-make_interval(days=>CASE WHEN x.n=7 THEN 10 ELSE x.n::int-1 END) FROM x WHERE e.id=x.id',cv.u(15)));
SELECT cv.raw(format('SELECT public.social_award_badges(%L)',cv.u(15)));
SELECT cv.assert(NOT cv.has(15,'seven-day-streak'),'badge eligibility: six consecutive days are not a seven-day streak');
SELECT cv.notrig(format('UPDATE public.social_entries SET created_at=now()-interval ''6 days'' WHERE author_id=%L AND parent_id IS NOT NULL AND created_at<now()-interval ''8 days''',cv.u(15)));
SELECT cv.raw(format('SELECT public.social_award_badges(%L)',cv.u(15)));
SELECT cv.assert(cv.has(15,'seven-day-streak'),'badge eligibility: seven consecutive days earn the streak badge');
CREATE TEMP TABLE badge_before ON COMMIT DROP AS SELECT cv.n(format('SELECT count(*) FROM public.social_user_badges WHERE user_id=%L',cv.u(15))) n,cv.n(format('SELECT extract(epoch FROM min(earned_at))::bigint FROM public.social_user_badges WHERE user_id=%L',cv.u(15))) t;
SELECT cv.raw(format('SELECT public.social_award_badges(%1$L),public.social_award_badges(%1$L)',cv.u(15)));
SELECT cv.assert((SELECT n FROM badge_before)=cv.n(format('SELECT count(*) FROM public.social_user_badges WHERE user_id=%L',cv.u(15))) AND (SELECT n FROM badge_before)=4,'duplicate badge prevention: re-awarding adds no rows');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_user_badges(user_id,badge) VALUES(%L,''first-entry'')',cv.u(15)))$q$,'duplicate key','duplicate badge prevention: one row per user and badge');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_user_badges(user_id,badge) VALUES(%L,''storyteller'')',cv.u(15)))$q$,'check constraint','unverifiable badge cannot be stored');
-- withdrawing an entry keeps the earned badge (history) but it no longer counts for new ones
SELECT cv.act(15,'delete',cv.sub(15,'p5'));
SELECT cv.raw(format('SELECT public.social_award_badges(%L)',cv.u(15)));
SELECT cv.assert(cv.has(15,'poetry-master'),'earned badge history is preserved');
-- community favourite: ten likes from other people; own like does not count
SELECT cv.mk('l','{"likesMissionXp":300,"entryXp":0}');
SELECT cv.submit(16,'l','like me');
SELECT cv.act(16,'like',cv.sub(16,'l'));
SELECT cv.act(n,'like',cv.sub(16,'l')) FROM generate_series(2,10) n;
SELECT cv.assert(NOT cv.has(16,'community-favourite') AND cv.xp(16)=0,'badge eligibility: nine likes from others plus an own like is not enough');
SELECT cv.act(11,'like',cv.sub(16,'l'));
SELECT cv.assert(cv.has(16,'community-favourite') AND cv.xp(16)=300,'badge eligibility: tenth like from others earns the badge and mission XP');
SELECT cv.act(12,'like',cv.sub(16,'l'));
SELECT cv.assert(cv.xp(16)=300 AND cv.n(format('SELECT count(*) FROM public.social_ledger WHERE event_key=%L',format('competition_likes10:%s',cv.u(16))))=1,'XP ledger idempotency: mission XP issued once');
SELECT cv.as_user(16);
SELECT cv.assert((public.social_competition_progress()->'missions'->>'likes10')::boolean,'progress reports the likes mission');
-- ===== E. Introduced in revision 3, kept in revision 4: canonical participant identity and entry reward validation =====
SELECT cv.mk('i','{"maxParticipants":3,"entryXp":250}');
SELECT cv.fails($q$SELECT cv.raw(format('INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES(''post'',''x'',''no author'',NULL,''Ghost'',%L)',cv.c('i')))$q$,'invalid_submission_owner','identity: a competition entry without an author is rejected');
SELECT cv.direct(17,'i');
SELECT cv.assert(cv.xp(17)=0 AND cv.badges(17)=0 AND cv.entries('i')=1,'entry reward: a direct entry without its owner row earns no XP and no badge');
SELECT cv.fails($q$SELECT cv.own(cv.ent(17,'i'),18)$q$,'invalid_submission_owner','entry reward: owner row for someone other than the author is rejected');
SELECT cv.assert(cv.xp(18)=0 AND cv.badges(18)=0 AND cv.xp(17)=0 AND cv.n(format('SELECT count(*) FROM public.social_entry_owners WHERE entry_id=%L',cv.ent(17,'i')))=0,'entry reward: rejected owner row stores nothing and issues no XP or badge');
SELECT cv.fails($q$SELECT cv.submit(17,'i','Second try')$q$,'submission_unavailable','identity: author of an ownerless direct entry cannot enter again through the normal action');
SELECT cv.own(cv.ent(17,'i'),17);
SELECT cv.assert(cv.xp(17)=250 AND cv.has(17,'first-entry'),'entry reward: the matching owner row of a published entry earns entry XP and the badge');
SELECT cv.notrig(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.ent(17,'i')));
SELECT cv.fails($q$SELECT cv.direct(17,'i')$q$,'submission_unavailable','identity: still one entry per author when the owner row is gone');
SELECT cv.own(cv.ent(17,'i'),17);
SELECT cv.assert(cv.xp(17)=250 AND cv.badges(17)=1 AND cv.n(format('SELECT count(*) FROM public.social_ledger WHERE event_key=%L',format('competition_entry:%s:%s',cv.c('i'),cv.u(17))))=1,'entry reward idempotency: re-recording the owner row issues nothing twice');
SELECT cv.submit(18,'i','Normal entry');
SELECT cv.direct(19,'i');
SELECT cv.fails($q$SELECT cv.own(cv.ent(19,'i'),18)$q$,'invalid_submission_owner','identity: an existing participant cannot be made owner of another author''s entry');
SELECT cv.assert(cv.xp(18)=250 AND cv.xp(19)=0,'identity: rejected second ownership earns nothing');
SELECT cv.fails($q$SELECT cv.submit(21,'i','Fourth')$q$,'competition_full','participant cap counts ownerless direct entries too');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entry_owners SET user_id=%L WHERE entry_id=%L',cv.u(21),cv.sub(18,'i')))$q$,'submission_owner_locked','identity: owner row of a competition entry cannot be reassigned');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET author_id=%L WHERE id=%L',cv.u(21),cv.sub(18,'i')))$q$,'submission_owner_locked','identity: author of a competition entry cannot be changed');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET author_id=NULL WHERE id=%L',cv.sub(18,'i')))$q$,'submission_owner_locked','identity: author of a competition entry cannot be cleared');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET parent_id=NULL WHERE id=%L',cv.sub(18,'i')))$q$,'submission_unavailable','identity: an entry cannot be moved out of its competition');
SELECT cv.mk('j','{"entryXp":250}');
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET parent_id=%L WHERE id=%L',cv.c('j'),cv.sub(18,'i')))$q$,'submission_unavailable','identity: an entry cannot be moved to another competition');
SELECT cv.as_user(22);
INSERT INTO cv.ids VALUES('post22',(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','post','body','An ordinary post'))->>'id')::uuid);
SELECT cv.fails($q$SELECT cv.raw(format('UPDATE public.social_entries SET parent_id=%L WHERE id=%L',cv.c('j'),cv.c('post22')))$q$,'submission_unavailable','identity: an ordinary post cannot be moved into a competition');
SELECT cv.assert(cv.xp(22)=0 AND cv.entries('j')=0,'identity: refused move adds no entry and no XP');
-- unpublished submission
SELECT cv.direct(23,'j','draft');
SELECT cv.fails($q$SELECT cv.own(cv.ent(23,'j'),23)$q$,'submission_not_published','entry reward: owner row of an unpublished entry is rejected');
SELECT cv.assert(cv.xp(23)=0 AND cv.badges(23)=0,'entry reward: unpublished entry earns no XP and no badge');
-- the reward trigger validates on its own, with the guard switched off
SELECT cv.raw('ALTER TABLE public.social_entry_owners DISABLE TRIGGER social_competition_owner_check');
SELECT cv.fails($q$SELECT cv.own(cv.ent(23,'j'),23)$q$,'submission_not_published','entry reward trigger alone rejects an unpublished entry');
SELECT cv.fails($q$SELECT cv.own(cv.ent(19,'i'),18)$q$,'invalid_submission_owner','entry reward trigger alone rejects a mismatched owner');
SELECT cv.fails($q$SELECT cv.own(cv.ent(19,'i'),24)$q$,'invalid_submission_owner','entry reward trigger alone rejects an owner who never wrote the entry');
SELECT cv.raw('ALTER TABLE public.social_entry_owners ENABLE TRIGGER social_competition_owner_check');
SELECT cv.assert(cv.xp(23)=0 AND cv.xp(24)=0 AND cv.xp(18)=250 AND cv.badges(23)=0 AND cv.badges(24)=0,'entry reward trigger alone issued no XP or badge for rejected rows');
-- rows that predate the guards (written with triggers off): mismatched and NULL authors
SELECT cv.mk('g','{"maxParticipants":10,"entryXp":250}');
SELECT cv.notrig(format('WITH e AS(INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES(''post'',''x'',''mismatch'',%L,''A'',%L) RETURNING id) INSERT INTO public.social_entry_owners SELECT id,%L FROM e',cv.u(25),cv.c('g'),cv.u(26)));
SELECT cv.notrig(format('WITH e AS(INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id) VALUES(''post'',''x'',''null author'',NULL,''B'',%L) RETURNING id) INSERT INTO public.social_entry_owners SELECT id,%L FROM e',cv.c('g'),cv.u(27)));
SELECT cv.fails($q$SELECT cv.submit(26,'g')$q$,'submission_unavailable','identity: canonical owner blocks a second entry although author_id names someone else');
SELECT cv.fails($q$SELECT cv.direct(26,'g')$q$,'submission_unavailable','identity: canonical owner blocks a direct second entry too');
SELECT cv.fails($q$SELECT cv.submit(25,'g')$q$,'submission_unavailable','identity: the mismatched author is also counted as a participant');
SELECT cv.fails($q$SELECT cv.submit(27,'g')$q$,'submission_unavailable','identity: owner of a NULL-author entry cannot enter again');
SELECT cv.fails($q$SELECT cv.direct(27,'g')$q$,'submission_unavailable','identity: owner of a NULL-author entry cannot enter again by direct write');
SELECT cv.assert(cv.entries('g')=2 AND cv.xp(25)=0 AND cv.xp(26)=0 AND cv.xp(27)=0,'identity: refused attempts add no entry and no XP');
SELECT cv.raw(format('SELECT public.social_award_badges(%L),public.social_award_badges(%L)',cv.u(26),cv.u(27)));
SELECT cv.assert(cv.badges(26)=0 AND cv.badges(27)=0,'badges: entries whose owner is not their author earn nothing');
SELECT cv.submit(28,'g','Clean entry');
SELECT cv.assert(cv.xp(28)=250 AND cv.has(28,'first-entry') AND cv.entries('g')=3,'identity: a new person still enters normally and is rewarded once');
-- ---- Revision 4: the owner row of a competition entry cannot be deleted ----
SELECT cv.mk('k','{"resultMode":"manual","winnerCount":2,"firstXp":5000,"secondXp":3000,"thirdXp":0,"entryXp":250,"maxParticipants":4}');
SELECT cv.submit(31,'k','Entry one');
SELECT cv.submit(32,'k','Entry two');
SELECT cv.submit(33,'k','Entry three');
SELECT cv.assert(cv.entries('k')=3 AND cv.owners(cv.sub(31,'k'))=1 AND cv.xp(31)=250 AND cv.has(31,'first-entry'),'owner delete setup: normal submission stores entry + owner row and rewards once');
INSERT INTO cv.ids VALUES('k31',cv.sub(31,'k')),('k32',cv.sub(32,'k')),('k33',cv.sub(33,'k'));
CREATE TEMP TABLE fp_before ON COMMIT DROP AS SELECT cv.fp() f,cv.entries('k') n;
GRANT SELECT ON fp_before TO authenticated;
-- direct write by the database owner, triggers active (same path as service_role or the SQL editor)
SELECT cv.fails($q$SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('k31')))$q$,'submission_owner_locked','owner delete: direct DELETE of a competition entry owner row is refused');
SELECT cv.fails($q$SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE user_id=%L',cv.u(32)))$q$,'submission_owner_locked','owner delete: DELETE by user is refused when it would reach a competition entry');
SELECT cv.fails($q$SELECT cv.raw('DELETE FROM public.social_entry_owners')$q$,'submission_owner_locked','owner delete: unqualified DELETE of every owner row is refused');
SELECT cv.fails($q$SELECT cv.raw('TRUNCATE public.social_entry_owners')$q$,'submission_owner_locked','owner delete: TRUNCATE of the owner table is refused while competition entries exist');
SELECT cv.assert((SELECT f FROM fp_before)=cv.fp() AND (SELECT n FROM fp_before)=cv.entries('k') AND cv.owners(cv.c('k31'))=1 AND cv.xp(31)=250 AND cv.badges(31)=1,'owner delete: refused DELETE leaves participant count, XP ledger, results, badges and owner rows unchanged');
-- the API role never had DELETE on the table; that stays as it was
SELECT cv.fails(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('k31')),'permission denied','owner delete: API role still has no DELETE privilege (unchanged)');
-- cap and duplicate rules after the refused deletes
SELECT cv.fails($q$SELECT cv.submit(31,'k','Again')$q$,'submission_unavailable','owner delete: a refused delete opens no second entry for that person');
-- withdrawal: unchanged flow, entry becomes draft, both rows stay, slot and XP stay
SELECT cv.act(33,'delete',cv.c('k33'));
SELECT cv.assert(cv.status(cv.c('k33'))='draft' AND cv.owners(cv.c('k33'))=1 AND cv.entries('k')=3 AND cv.xp(33)=250 AND cv.has(33,'first-entry'),'withdrawal: entry becomes draft; entry row, owner row, slot, XP and badge are kept (unchanged)');
SELECT cv.fails($q$SELECT cv.submit(33,'k','Back again')$q$,'submission_unavailable','withdrawal: the withdrawn person cannot enter again (unchanged)');
SELECT cv.fails($q$SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('k33')))$q$,'submission_owner_locked','owner delete: owner row of a withdrawn competition entry is refused too');
SELECT cv.submit(34,'k','Entry four');
SELECT cv.fails($q$SELECT cv.submit(35,'k','Entry five')$q$,'competition_full','withdrawal: the withdrawn entry still holds its slot under the cap (unchanged)');
-- finalized competition: history rows keep their owner
SELECT cv.end_now('k');
SELECT cv.as_user(1);
SELECT public.social_competition_finalize(cv.c('k'),cv.c('k31'),cv.c('k32'));
CREATE TEMP TABLE fp_final ON COMMIT DROP AS SELECT cv.fp() f;
GRANT SELECT ON fp_final TO authenticated;
SELECT cv.fails($q$SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('k31')))$q$,'submission_owner_locked','owner delete: owner row of a winning entry is refused after finalization');
SELECT cv.assert((SELECT f FROM fp_final)=cv.fp() AND cv.xp(31)=5250 AND cv.xp(32)=3250 AND cv.n(format('SELECT count(*) FROM public.social_competition_results WHERE competition_id=%L',cv.c('k')))=2,'owner delete: refused DELETE after finalization leaves results, winner XP and badges unchanged');
-- entries that are not competition entries: deleting their owner row works exactly as before
INSERT INTO cv.ids VALUES('plain',cv.post(36,'Plain post'));
SELECT cv.assert(cv.owners(cv.c('plain'))=1,'non-competition setup: an ordinary post has an owner row');
CREATE TEMP TABLE fp_plain ON COMMIT DROP AS SELECT (SELECT count(*) FROM cv.ids) x,cv.n('SELECT count(*) FROM public.social_entry_owners') o,cv.n('SELECT count(*) FROM public.social_ledger') l,cv.n('SELECT count(*) FROM public.social_user_badges') b,cv.n('SELECT count(*) FROM public.social_entries') e;
GRANT SELECT ON fp_plain TO authenticated;
SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('plain')));
SELECT cv.assert(cv.owners(cv.c('plain'))=0 AND cv.status(cv.c('plain'))='published' AND cv.n('SELECT count(*) FROM public.social_entry_owners')=(SELECT o-1 FROM fp_plain) AND cv.n('SELECT count(*) FROM public.social_ledger')=(SELECT l FROM fp_plain) AND cv.n('SELECT count(*) FROM public.social_user_badges')=(SELECT b FROM fp_plain) AND cv.n('SELECT count(*) FROM public.social_entries')=(SELECT e FROM fp_plain),'non-competition: DELETE of an ordinary post owner row still succeeds and removes exactly that one row');
SELECT cv.own(cv.c('plain'),36);
SELECT cv.assert(cv.owners(cv.c('plain'))=1,'non-competition: the owner row can be written back as before');
-- the competition's own owner row (its creator) is not a competition entry: unchanged
SELECT cv.raw(format('DELETE FROM public.social_entry_owners WHERE entry_id=%L',cv.c('j')));
SELECT cv.assert(cv.owners(cv.c('j'))=0,'non-competition: the owner row of the competition record itself is outside this rule (unchanged)');
SELECT cv.own(cv.c('j'),1);
-- hard delete of an entry row by the database owner still cascades to its owner row, as before
SELECT cv.mk('r4c','{"entryXp":250}');
SELECT cv.submit(37,'r4c','Cascade entry');
INSERT INTO cv.ids VALUES('l37',cv.sub(37,'r4c'));
SELECT cv.raw(format('DELETE FROM public.social_entries WHERE id=%L',cv.c('l37')));
SELECT cv.assert(cv.entries('r4c')=0 AND cv.owners(cv.c('l37'))=0 AND cv.xp(37)=250,'cascade: privileged hard delete of an entry row still removes its owner row with it (existing ON DELETE CASCADE, unchanged)');
-- maintenance lock, inside this transaction
SELECT cv.raw('UPDATE public.social_competition_maintenance SET locked=true WHERE id');
SELECT cv.fails($q$SELECT cv.submit(29,'g')$q$,'competition_maintenance','maintenance lock: new entries refused');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_configure(cv.c('g'),'{"featured":true}')$q$,'competition_maintenance','maintenance lock: settings changes refused');
SELECT cv.as_user(29);
SELECT cv.fails($q$UPDATE public.social_competition_maintenance SET locked=false$q$,'permission denied','maintenance lock cannot be cleared through the API role');
SELECT cv.fails($q$SELECT locked FROM public.social_competition_maintenance$q$,'permission denied','maintenance lock cannot be read through the API role');
SELECT cv.act(29,'like',cv.sub(28,'g'));
SELECT cv.assert(cv.n(format('SELECT count(*) FROM public.social_interactions WHERE entry_id=%L AND kind=''like''',cv.sub(28,'g')))=1,'maintenance lock: activity that changes no competition history still works');
SELECT cv.raw('UPDATE public.social_competition_maintenance SET locked=false WHERE id');
SELECT cv.submit(29,'g','After maintenance');
SELECT cv.assert(cv.xp(29)=250,'maintenance lock released: entries and rewards work again');
SELECT cv.raw('DELETE FROM public.social_competition_maintenance');
SELECT cv.fails($q$SELECT cv.submit(30,'g')$q$,'competition_maintenance','maintenance lock fails closed when its row is missing');
ROLLBACK;
