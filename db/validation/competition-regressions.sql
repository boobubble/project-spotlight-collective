-- Run ONLY in the isolated fixture after proposals 01 and 08. Rolls back every test record.
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES
 ('30000000-0000-4000-8000-000000000001','Admin'),('30000000-0000-4000-8000-000000000002','Alice'),
 ('30000000-0000-4000-8000-000000000003','Bob'),('30000000-0000-4000-8000-000000000004','Cara');
INSERT INTO public.fixture_roles VALUES('30000000-0000-4000-8000-000000000001','admin');
CREATE SCHEMA cv;
CREATE TABLE cv.ids(k text PRIMARY KEY,v uuid);
CREATE FUNCTION cv.assert(_c boolean,_l text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF _c IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED: %',_l;END IF;RAISE NOTICE 'PASS: %',_l;END$$;
CREATE FUNCTION cv.fails(_q text,_e text,_l text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 BEGIN EXECUTE _q;EXCEPTION WHEN OTHERS THEN IF position(_e IN SQLERRM)=0 THEN RAISE EXCEPTION 'FAILED: %, unexpected %',_l,SQLERRM;END IF;RAISE NOTICE 'PASS: %',_l;RETURN;END;
 RAISE EXCEPTION 'FAILED: %, unexpectedly succeeded',_l;END$$;
CREATE FUNCTION cv.as_user(_n int) RETURNS void LANGUAGE sql AS $$SELECT set_config('request.jwt.claim.sub','30000000-0000-4000-8000-00000000000'||_n,true)$$;
CREATE FUNCTION cv.xp(_n int) RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$SELECT coalesce(sum(amount),0)::bigint FROM public.social_ledger WHERE user_id=('30000000-0000-4000-8000-00000000000'||_n)::uuid$$;
CREATE FUNCTION cv.sub(_n int) RETURNS uuid LANGUAGE sql SECURITY DEFINER AS $$SELECT e.id FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.parent_id=(SELECT v FROM cv.ids WHERE k='c') AND o.user_id=('30000000-0000-4000-8000-00000000000'||_n)::uuid$$;
CREATE FUNCTION cv.close_now() RETURNS void LANGUAGE sql SECURITY DEFINER AS $$UPDATE public.social_entries SET ends_at=now()-interval '1 minute' WHERE id=(SELECT v FROM cv.ids WHERE k='c')$$;
GRANT USAGE ON SCHEMA cv TO authenticated;GRANT ALL ON cv.ids TO authenticated;GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA cv TO authenticated;
SET LOCAL ROLE authenticated;
SELECT cv.as_user(1);
INSERT INTO cv.ids VALUES('c',(public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','title','Shayari Showdown','body','Best original shayari','category','poetry','startsAt',now()-interval '1 hour','endsAt',now()+interval '1 day'))->>'id')::uuid);
SELECT public.social_competition_configure((SELECT v FROM cv.ids WHERE k='c'),'{"entryXp":250,"firstXp":5000,"secondXp":3000,"thirdXp":2000,"featured":true}');
SELECT cv.as_user(2);
SELECT cv.fails($q$SELECT public.social_competition_configure((SELECT v FROM cv.ids WHERE k='c'),'{"firstXp":99999}')$q$,'forbidden','non-admin cannot configure rewards');
SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',(SELECT v FROM cv.ids WHERE k='c'),'body','Alice entry'));
SELECT cv.assert(cv.xp(2)=250,'entry XP awarded from server settings');
SELECT cv.fails($q$SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',(SELECT v FROM cv.ids WHERE k='c'),'body','Again'))$q$,'submission_unavailable','duplicate participation denied');
SELECT cv.assert(cv.xp(2)=250,'no duplicate entry XP');
SELECT cv.assert((public.social_competition_progress()->>'participations')::int=1 AND (public.social_competition_progress()->>'streak')::int=1,'progress reports participation and streak');
SELECT cv.assert(public.social_competition_progress()->'badges' @> '[{"badge":"first-entry"}]','first-entry badge earned');
SELECT cv.fails($q$INSERT INTO public.social_user_badges VALUES(auth.uid(),'competition-champion')$q$,'permission denied','badges cannot be self-granted');
SELECT cv.fails($q$INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id) VALUES(auth.uid(),auth.uid(),5000,'xp','cheat',gen_random_uuid())$q$,'permission denied','XP cannot be self-written');
SELECT cv.as_user(3);
SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',(SELECT v FROM cv.ids WHERE k='c'),'body','Bob entry'));
SELECT cv.fails($q$SELECT public.social_competition_finalize((SELECT v FROM cv.ids WHERE k='c'),cv.sub(3))$q$,'forbidden','non-admin cannot finalize');
SELECT cv.as_user(1);
SELECT cv.fails($q$SELECT public.social_competition_finalize((SELECT v FROM cv.ids WHERE k='c'),cv.sub(2))$q$,'results_unavailable','no winner XP before closing time');
SELECT cv.close_now();
SELECT cv.fails($q$SELECT public.social_competition_finalize((SELECT v FROM cv.ids WHERE k='c'),cv.sub(2),cv.sub(2))$q$,'invalid_winners','same entry cannot take two places');
SELECT public.social_competition_finalize((SELECT v FROM cv.ids WHERE k='c'),cv.sub(2),cv.sub(3));
SELECT cv.assert(cv.xp(2)=5250 AND cv.xp(3)=3250,'winner XP awarded by place');
SELECT cv.fails($q$SELECT public.social_competition_finalize((SELECT v FROM cv.ids WHERE k='c'),cv.sub(3))$q$,'results_unavailable','results finalize exactly once');
SELECT cv.assert(cv.xp(2)=5250 AND cv.xp(3)=3250,'no duplicate winner XP');
SELECT cv.fails($q$SELECT public.social_competition_configure((SELECT v FROM cv.ids WHERE k='c'),'{"firstXp":1}')$q$,'settled_content','rewards locked after results');
SELECT cv.as_user(2);
SELECT cv.assert((public.social_competition_progress()->>'wins')::int=1 AND public.social_competition_progress()->'badges' @> '[{"badge":"competition-champion"}]','winner sees win and champion badge');
SELECT cv.assert(jsonb_array_length(public.social_competition_progress()->'results')=2,'results are publicly readable');
SELECT cv.as_user(3);
SELECT cv.assert((public.social_competition_progress()->>'wins')::int=0 AND NOT public.social_competition_progress()->'badges' @> '[{"badge":"competition-champion"}]','second place is not a champion');
ROLLBACK;
