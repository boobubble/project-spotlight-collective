-- Disposable fixture-only fault injection: prove authorization fails closed on NULL helpers.
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES('10000000-0000-4000-8000-000000000002','Fixture caller');
INSERT INTO public.chat_rooms(id,name,owner_id) VALUES('20000000-0000-4000-8000-000000000001','Fixture room','10000000-0000-4000-8000-000000000002');
CREATE OR REPLACE FUNCTION public.current_user_has_role(_role text) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$SELECT NULL::boolean$$;
CREATE SCHEMA validation;
CREATE FUNCTION validation.expect_error(_query text,_expected text,_label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN
 BEGIN EXECUTE _query;EXCEPTION WHEN OTHERS THEN IF position(_expected IN SQLERRM)=0 THEN RAISE EXCEPTION 'FAILED: %, unexpected error %',_label,SQLERRM;END IF;RAISE NOTICE 'PASS: %',_label;RETURN;END;
 RAISE EXCEPTION 'FAILED: %, unexpectedly succeeded',_label;
END$$;
GRANT USAGE ON SCHEMA validation TO authenticated;
GRANT EXECUTE ON FUNCTION validation.expect_error(text,text,text) TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT validation.expect_error($q$SELECT public.social_execute('adjust-wallet',jsonb_build_object('requestId',gen_random_uuid(),'targetUserId',auth.uid(),'amount',10,'reason','Attempt'))$q$,'forbidden','NULL role cannot authorize wallet credits');
SELECT validation.expect_error($q$SELECT public.social_execute('configure',jsonb_build_object('requestId',gen_random_uuid(),'preferences',jsonb_build_object('feed',true)))$q$,'forbidden','NULL role cannot authorize settings');
SELECT validation.expect_error($q$SELECT public.yaarzo_save_admin_catalog(jsonb_build_object('requestId',gen_random_uuid(),'section','blog','name','Attempt','value','Text','enabled',false,'expectedVersion',0))$q$,'forbidden','NULL role cannot authorize catalog writes');
SELECT validation.expect_error($q$SELECT public.yaarzo_set_global_role(jsonb_build_object('requestId',gen_random_uuid(),'userId',auth.uid(),'role','admin','operation','grant'))$q$,'forbidden','NULL role cannot authorize global role grants');
RESET ROLE;
CREATE OR REPLACE FUNCTION chat_private.is_restricted(text,uuid,uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$;
SET LOCAL ROLE authenticated;
SELECT validation.expect_error($q$SELECT public.yaarzo_manage_room('edit',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','name','Attempt'))$q$,'restricted','banned owner cannot edit a room');
SELECT validation.expect_error($q$SELECT public.yaarzo_manage_room('transfer',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','targetUserId',auth.uid()))$q$,'restricted','banned owner cannot transfer a room');
SELECT validation.expect_error($q$SELECT public.yaarzo_manage_room('remove-member',jsonb_build_object('requestId',gen_random_uuid(),'roomId','20000000-0000-4000-8000-000000000001','targetUserId',auth.uid()))$q$,'restricted','banned owner cannot remove members');
ROLLBACK;