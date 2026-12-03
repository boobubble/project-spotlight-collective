-- Disposable local fixture ONLY. This file is never a hosted migration.
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES
 ('10000000-0000-4000-8000-000000000001','Local admin'),
 ('10000000-0000-4000-8000-000000000002','Local Alice'),
 ('10000000-0000-4000-8000-000000000003','Local Bob'),
 ('10000000-0000-4000-8000-000000000004','Local outsider');
INSERT INTO public.fixture_roles VALUES('10000000-0000-4000-8000-000000000001','admin');
INSERT INTO public.chat_room_members VALUES
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002'),
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000003');
CREATE SCHEMA validation;
CREATE FUNCTION validation.assert(_condition boolean,_label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF _condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED: %',_label;END IF;RAISE NOTICE 'PASS: %',_label;END$$;
CREATE FUNCTION validation.expect_error(_query text,_expected text,_label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 BEGIN EXECUTE _query;EXCEPTION WHEN OTHERS THEN IF position(_expected IN SQLERRM)=0 THEN RAISE EXCEPTION 'FAILED: %, unexpected error %',_label,SQLERRM;END IF;RAISE NOTICE 'PASS: %',_label;RETURN;END;
 RAISE EXCEPTION 'FAILED: %, operation unexpectedly succeeded',_label;
END$$;
GRANT USAGE ON SCHEMA validation TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA validation TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT validation.expect_error($q$SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'body','no target'))$q$,'record_required','submission requires a competition');
SELECT validation.expect_error($q$SELECT public.social_execute('preferences',jsonb_build_object('requestId',gen_random_uuid()))$q$,'invalid_preferences','missing preferences rejected');
SELECT validation.expect_error($q$SELECT public.social_execute('adjust-xp',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000002','amount',1,'reason','unauthorized'))$q$,'forbidden','ordinary users cannot credit XP');
SELECT validation.expect_error($q$SELECT public.social_execute('like',jsonb_build_object('requestId',gen_random_uuid(),'id',gen_random_uuid(),'admin',true))$q$,'invalid_payload','invented authority rejected');
SELECT validation.assert(public.social_page('friend-requests')->'profiles'='[]'::jsonb,'friend requests does not show unrelated profiles');
SELECT validation.assert(public.social_page('feed')->>'ready'='true','feed DTO executes under caller RLS');
DO $$DECLARE _result jsonb;_id uuid;_payload jsonb;BEGIN
 _payload:=jsonb_build_object('requestId',gen_random_uuid(),'kind','confession','body','Anonymous draft');
 _result:=public.social_execute('create',_payload);_id:=(_result->>'id')::uuid;
 PERFORM validation.assert(public.social_execute('create',_payload)=_result,'idempotent content replay');
 PERFORM validation.assert((SELECT author_id IS NULL AND author_name='Anonymous' FROM public.social_entries WHERE id=_id),'confession identity is redacted');
 PERFORM validation.assert((SELECT count(*)=1 FROM public.social_entries WHERE id=_id AND status='pending'),'owner can read pending confession');
 PERFORM validation.assert(public.social_page('confessions','',0,'mine',_id)->'entries'->0->>'owned'='true','anonymous owners can manage their own content without author IDs');
 PERFORM validation.expect_error(format('SELECT public.social_page(''feed'','''',0,''all'',%L::uuid)',_id),'detail_unavailable','detail cannot bypass section kind');
END$$;
SELECT public.social_execute('friend-request',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000003'));
SELECT public.social_execute('friend-request',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000003'));
SELECT validation.assert((SELECT count(*)=1 FROM public.social_friendships),'friendship pair is unique');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT public.social_execute('friend-accept',jsonb_build_object('requestId',gen_random_uuid(),'id','10000000-0000-4000-8000-000000000002'));
SELECT validation.assert((SELECT count(*)=1 FROM public.social_notifications WHERE title='Friend request'),'recipient owns request notification');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
DO $$DECLARE _payload jsonb;_result jsonb;BEGIN
 _payload:=jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000002','amount',25,'reason','Local regression credit');
 _result:=public.social_execute('adjust-wallet',_payload);
 PERFORM validation.assert(public.social_execute('adjust-wallet',_payload)=_result,'wallet retries are idempotent');
 PERFORM validation.assert((SELECT sum(amount)=25 FROM public.social_ledger WHERE currency='coins'),'wallet replay credits only once');
 PERFORM validation.expect_error($q$SELECT public.social_execute('adjust-wallet',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000002','amount',-26,'reason','Local regression debit'))$q$,'insufficient_balance','overdraft rejected');
 PERFORM validation.expect_error($q$SELECT public.social_execute('adjust-wallet',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000002','amount',1.5,'reason','Fractional credit'))$q$,'invalid_adjustment','fractional credits rejected');
 PERFORM validation.assert((SELECT count(*)=0 FROM public.social_audit a JOIN public.social_entries e ON e.id=a.target_id WHERE e.kind='confession'),'admin audit does not identify confession authors');
END$$;
SELECT public.social_execute('adjust-xp',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId','10000000-0000-4000-8000-000000000003','amount',40,'reason','Local XP regression'));
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT validation.assert(public.social_visible_xp('10000000-0000-4000-8000-000000000003')=40,'visible users have real aggregate XP');
SELECT validation.assert((SELECT count(*)=0 FROM public.social_ledger WHERE user_id='10000000-0000-4000-8000-000000000003'),'aggregate XP does not expose private ledger');
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT validation.expect_error($q$SELECT public.social_visible_xp('10000000-0000-4000-8000-000000000003')$q$,'profile_unavailable','hidden profile XP cannot be queried');
SELECT validation.assert((SELECT count(*)=0 FROM public.social_entries WHERE kind='confession'),'unpublished anonymous draft stays private');
SELECT validation.expect_error($q$INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id) VALUES(auth.uid(),auth.uid(),999,'coins','Direct attempt',gen_random_uuid())$q$,'permission denied','direct ledger writes denied');
ROLLBACK;