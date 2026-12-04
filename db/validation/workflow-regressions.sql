-- Run ONLY in the isolated fixture after all proposals. Rolls back every test record.
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES
 ('10000000-0000-4000-8000-000000000001','Admin'),
 ('10000000-0000-4000-8000-000000000002','Alice'),
 ('10000000-0000-4000-8000-000000000003','Bob'),
 ('10000000-0000-4000-8000-000000000004','Outsider');
INSERT INTO public.fixture_roles VALUES('10000000-0000-4000-8000-000000000001','admin');
INSERT INTO public.chat_rooms(id,name,owner_id) VALUES('20000000-0000-4000-8000-000000000001','Local room','10000000-0000-4000-8000-000000000002');
INSERT INTO public.chat_rooms(id,name) VALUES('20000000-0000-4000-8000-000000000002','Unowned fixture');
INSERT INTO public.chat_room_members(room_id,user_id,role) VALUES
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','owner'),
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000003','member');
CREATE SCHEMA validation;
CREATE FUNCTION validation.assert(_condition boolean,_label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF _condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED: %',_label;END IF;RAISE NOTICE 'PASS: %',_label;END$$;
CREATE FUNCTION validation.expect_error(_query text,_expected text,_label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 BEGIN EXECUTE _query;EXCEPTION WHEN OTHERS THEN IF position(_expected IN SQLERRM)=0 THEN RAISE EXCEPTION 'FAILED: %, unexpected error %',_label,SQLERRM;END IF;RAISE NOTICE 'PASS: %',_label;RETURN;END;
 RAISE EXCEPTION 'FAILED: %, unexpectedly succeeded',_label;
END$$;
GRANT USAGE ON SCHEMA validation TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA validation TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
DO $$DECLARE _community uuid;BEGIN
 _community:=(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','community','title','Local community','body','Private member posts'))->>'id')::uuid;
 PERFORM set_config('validation.community',_community::text,true);
 PERFORM public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','post','communityId',_community,'body','Member-only post'));
 PERFORM validation.assert(jsonb_array_length(public.social_page('communities','',0,'all',_community)->'entries')=2,'community detail includes root and member posts');
END$$;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT public.social_execute('join',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.community')));
SELECT validation.assert(jsonb_array_length(public.social_page('communities','',0,'all',current_setting('validation.community')::uuid)->'members')=2,'community member roster reads back');
SELECT validation.expect_error(format('SELECT public.social_execute(''member-role'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L,''targetUserId'',''10000000-0000-4000-8000-000000000002'',''role'',''moderator''))',current_setting('validation.community')),'forbidden','members cannot promote others');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT public.social_execute('member-role',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.community'),'targetUserId','10000000-0000-4000-8000-000000000003','role','moderator'));
SELECT validation.assert((SELECT count(*)=1 FROM public.social_community_roles),'owner can assign a moderator');
SELECT public.social_execute('transfer-community',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.community'),'targetUserId','10000000-0000-4000-8000-000000000003'));
SELECT validation.assert(NOT public.social_owns_entry(current_setting('validation.community')::uuid),'former owner loses community authority');
SELECT public.yaarzo_manage_room('edit',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','name','Renamed room','description','Updated description','topic','New topic'));
SELECT public.yaarzo_manage_room('transfer',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','targetUserId','10000000-0000-4000-8000-000000000003'));
SELECT validation.expect_error($q$SELECT public.yaarzo_manage_room('edit',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','name','Forbidden edit'))$q$,'forbidden','former room owner loses edit authority');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT validation.assert((SELECT count(*)=0 FROM public.social_entries WHERE community_id=current_setting('validation.community')::uuid),'community posts remain private to nonmembers');
SELECT validation.assert((SELECT count(*)=0 FROM public.yaarzo_room_audit),'other accounts cannot read room audit');
SELECT validation.expect_error($q$SELECT public.yaarzo_admin_catalog('blog')$q$,'forbidden','catalog requires admin authority');
SELECT validation.expect_error($q$SELECT public.yaarzo_manage_room('edit',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000002','name','Unauthorized edit'))$q$,'forbidden','unowned rooms do not grant implicit edit authority');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
DO $$DECLARE _payload jsonb;_record jsonb;_id uuid;_competition uuid;BEGIN
 _payload:=jsonb_build_object('requestId',gen_random_uuid(),'section','blog','name','Local blog','value','Plain text','enabled',false,'expectedVersion',0);
 _record:=public.yaarzo_save_admin_catalog(_payload);_id:=(_record->>'id')::uuid;
 PERFORM validation.assert(public.yaarzo_save_admin_catalog(_payload)=_record,'catalog retry is idempotent');
 PERFORM public.yaarzo_save_admin_catalog(jsonb_build_object('requestId',gen_random_uuid(),'section','blog','id',_id,'name','Edited blog','value','New text','enabled',true,'expectedVersion',1));
 PERFORM validation.expect_error(format('SELECT public.yaarzo_save_admin_catalog(jsonb_build_object(''requestId'',gen_random_uuid(),''section'',''blog'',''id'',%L,''name'',''Stale edit'',''value'',''Stale'',''enabled'',true,''expectedVersion'',1))',_id),'version_conflict','stale administrative edit cannot overwrite current data');
 PERFORM validation.assert(jsonb_array_length(public.yaarzo_admin_catalog('blog')->'rows')=1,'catalog readback contains one acknowledged record');
 _competition:=(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','body','Local rules','startsAt',now()-interval '1 hour','endsAt',now()+interval '1 hour'))->>'id')::uuid;
 PERFORM set_config('validation.competition',_competition::text,true);
END$$;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
DO $$DECLARE _submission uuid;BEGIN
 _submission:=(public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.competition'),'body','Local submission'))->>'id')::uuid;
 PERFORM set_config('validation.submission',_submission::text,true);
 PERFORM validation.expect_error(format('SELECT public.social_execute(''vote'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L))',_submission),'voting_unavailable','self voting is denied');
 PERFORM validation.expect_error(format('SELECT public.social_execute(''submit'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L,''body'',''Duplicate''))',current_setting('validation.competition')),'submission_unavailable','duplicate submission is denied');
END$$;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT public.social_execute('vote',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.submission')));
SELECT validation.expect_error(format('SELECT public.social_execute(''vote'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L))',current_setting('validation.submission')),'social_unique_competition_vote','only one vote per competition');
SELECT validation.assert((public.social_page('competitions','',0,'all',current_setting('validation.competition')::uuid)->'entries'->1->>'votes')::integer=1,'vote reads back through detail DTO');
RESET ROLE;
-- Fixture time advance, never editing a hosted or settled record.
UPDATE public.social_entries SET ends_at=now()-interval '1 minute' WHERE id=current_setting('validation.competition')::uuid;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT public.social_execute('calculate-results',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.competition')));
SELECT validation.assert((SELECT winner_id IS NOT NULL AND status='closed' FROM public.social_entries WHERE id=current_setting('validation.competition')::uuid) AND NOT EXISTS(SELECT 1 FROM public.social_ledger WHERE event_key LIKE 'competition:%'),'result is settled once with no currency reward');
SELECT public.yaarzo_set_global_role(jsonb_build_object('action','role','requestId',gen_random_uuid(),'userId','10000000-0000-4000-8000-000000000003','role','moderator','operation','grant'));
SELECT public.yaarzo_set_global_role(jsonb_build_object('action','role','requestId',gen_random_uuid(),'userId','10000000-0000-4000-8000-000000000003','role','moderator','operation','grant'));
RESET ROLE;
SELECT validation.assert((SELECT count(*)=1 FROM public.user_roles WHERE user_id='10000000-0000-4000-8000-000000000003' AND role='moderator'),'global role grants do not duplicate');
SET LOCAL ROLE authenticated;
SELECT public.yaarzo_set_global_role(jsonb_build_object('action','role','requestId',gen_random_uuid(),'userId','10000000-0000-4000-8000-000000000003','role','moderator','operation','revoke'));
SELECT validation.expect_error($q$SELECT public.yaarzo_set_global_role(jsonb_build_object('requestId',gen_random_uuid(),'userId',auth.uid(),'role','admin','operation','revoke'))$q$,'protected_admin','administrator cannot revoke their own access');
SELECT validation.expect_error(format('SELECT public.social_execute(''calculate-results'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L))',current_setting('validation.competition')),'results_unavailable','settled competition cannot be recalculated');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
DO $$DECLARE _post uuid;BEGIN
 _post:=(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','post','body','Trending regression','category','regression-topic'))->>'id')::uuid;
 PERFORM set_config('validation.trending_post',_post::text,true);
END$$;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT public.social_execute('like',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.trending_post')));
SELECT validation.assert(public.social_page('trending','',0,'users')->'profiles'->0->>'id'='10000000-0000-4000-8000-000000000002','trending users rank by persisted activity');
SELECT validation.assert(public.social_page('trending','',0,'topics')->'topics'->0->>'name'='regression-topic','trending topics rank actual categories');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT public.social_execute('configure',jsonb_build_object('requestId',gen_random_uuid(),'preferences',jsonb_build_object('feed',false)));
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT validation.expect_error($q$SELECT public.social_page('feed')$q$,'feature_disabled','disabled feature blocks ordinary reads');
SELECT validation.expect_error(format('SELECT public.social_execute(''like'',jsonb_build_object(''requestId'',gen_random_uuid(),''id'',%L))',current_setting('validation.trending_post')),'feature_disabled','disabled feature blocks interactions');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT public.social_execute('join',jsonb_build_object('requestId',gen_random_uuid(),'id',current_setting('validation.community')));
SELECT validation.assert(jsonb_array_length(public.social_page('communities','',0,'all',current_setting('validation.community')::uuid)->'members')=3,'member sharing no chat room still sees the full roster');
-- Corrections: roster works for members who share no chat room, exposes only minimal fields, ordered owner first.
DO $$DECLARE _m jsonb;BEGIN
 _m:=public.social_page('communities','',0,'all',current_setting('validation.community')::uuid)->'members';
 PERFORM validation.assert(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(_m) x WHERE (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(x) k)<>ARRAY['name','role','userId']),'roster returns only userId, name and role');
 PERFORM validation.assert(_m->0->>'role'='owner','roster is ordered owner first');
 PERFORM validation.assert(public.social_page('communities','',0,'all',current_setting('validation.community')::uuid)->'members'=_m,'roster order is stable across reads');
END$$;
ROLLBACK;
