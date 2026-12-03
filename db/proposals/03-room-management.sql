-- REVIEW ONLY; NOT APPLIED. Requires proposal 01 and verified existing Chat V5 definitions.
-- This draft adds RPCs; it would edit existing room/member rows only when explicitly invoked.
BEGIN;
CREATE TABLE public.yaarzo_room_audit(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),room_id uuid NOT NULL REFERENCES public.chat_rooms(id),actor_id uuid NOT NULL REFERENCES public.profiles(id),action text NOT NULL CHECK(action IN('edit','transfer','remove-member')),target_user_id uuid REFERENCES public.profiles(id),request_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now());
CREATE INDEX yaarzo_room_audit_room ON public.yaarzo_room_audit(room_id,created_at DESC,id);
CREATE UNIQUE INDEX yaarzo_room_audit_request ON public.yaarzo_room_audit(actor_id,request_id);
GRANT SELECT ON public.yaarzo_room_audit TO authenticated;
GRANT ALL ON public.yaarzo_room_audit TO service_role;
ALTER TABLE public.yaarzo_room_audit ENABLE ROW LEVEL SECURITY;
CREATE POLICY yaarzo_room_audit_read ON public.yaarzo_room_audit FOR SELECT TO authenticated USING(public.current_user_has_role('admin') OR actor_id=auth.uid());
CREATE FUNCTION public.yaarzo_manage_room(_action text,_payload jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_room uuid;_target uuid;_request uuid;_row public.chat_rooms;_stored public.social_requests;_result jsonb;_admin boolean;_hits int;
BEGIN
 IF _uid IS NULL THEN RAISE EXCEPTION 'unauthorized';END IF;
 IF chat_private.is_restricted('ban',_uid,NULL,NULL) THEN RAISE EXCEPTION 'restricted';END IF;
 IF _action IS NULL OR _action NOT IN('edit','transfer','remove-member') OR jsonb_typeof(_payload) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_payload';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(_payload) k WHERE k NOT IN('action','roomId','targetUserId','requestId','name','description','topic')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
 _room:=(_payload->>'roomId')::uuid;_request:=(_payload->>'requestId')::uuid;_target:=nullif(_payload->>'targetUserId','')::uuid;
 IF _room IS NULL OR _request IS NULL THEN RAISE EXCEPTION 'invalid_payload';END IF;
 _admin:=public.current_user_has_role('admin') IS TRUE;
 PERFORM pg_advisory_xact_lock(hashtextextended('social_actor:'||_uid,0));
-- Replay first: a completed request returns its stored result even after ownership moved away.
 SELECT * INTO _stored FROM public.social_requests WHERE actor_id=_uid AND request_id=_request;
 IF FOUND THEN IF _stored.payload_hash<>md5('room:'||_action||_payload::text) THEN RAISE EXCEPTION 'idempotency_key_reused';END IF;RETURN _stored.result;END IF;
 INSERT INTO public.social_rate_windows AS r VALUES(_uid,date_trunc('minute',now()),1) ON CONFLICT(actor_id,window_start) DO UPDATE SET hits=r.hits+1 RETURNING hits INTO _hits;
 IF _hits>60 THEN RAISE EXCEPTION 'rate_limited';END IF;
 SELECT * INTO _row FROM public.chat_rooms WHERE id=_room FOR UPDATE;
 IF NOT FOUND OR _row.archived_at IS NOT NULL OR (_row.owner_id IS DISTINCT FROM _uid AND NOT _admin) OR (_row.is_lobby AND NOT _admin) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF _action='edit' THEN
  IF length(btrim(coalesce(_payload->>'name',''))) NOT BETWEEN 2 AND 60 OR length(coalesce(_payload->>'description',''))>280 OR length(coalesce(_payload->>'topic',''))>160 THEN RAISE EXCEPTION 'invalid_metadata';END IF;
  UPDATE public.chat_rooms SET name=btrim(_payload->>'name'),description=coalesce(_payload->>'description',''),topic=coalesce(_payload->>'topic',''),updated_at=now() WHERE id=_room;
 ELSE
  IF _target IS NULL OR _target=_uid OR _target=_row.owner_id OR NOT EXISTS(SELECT 1 FROM public.chat_room_members WHERE room_id=_room AND user_id=_target) THEN RAISE EXCEPTION 'invalid_target';END IF;
  IF _action='transfer' THEN
   IF _row.is_lobby THEN RAISE EXCEPTION 'protected_lobby';END IF;
   IF chat_private.is_restricted('ban',_target,NULL,NULL) IS NOT FALSE OR chat_private.is_restricted('ban',_target,NULL,_room) IS NOT FALSE THEN RAISE EXCEPTION 'target_restricted';END IF;
   UPDATE public.chat_room_members SET role='member' WHERE room_id=_room AND user_id=_row.owner_id;
   UPDATE public.chat_room_members SET role='owner' WHERE room_id=_room AND user_id=_target;
   UPDATE public.chat_rooms SET owner_id=_target,updated_at=now() WHERE id=_room;
  ELSE
   IF NOT _admin AND EXISTS(SELECT 1 FROM public.user_roles WHERE user_id=_target AND role IN('admin','moderator')) THEN RAISE EXCEPTION 'protected_staff';END IF;
   DELETE FROM public.chat_room_members WHERE room_id=_room AND user_id=_target;
  END IF;
 END IF;
 _result:=jsonb_build_object('saved',true);
 INSERT INTO public.social_requests VALUES(_uid,_request,md5('room:'||_action||_payload::text),_result,now());
 INSERT INTO public.yaarzo_room_audit(room_id,actor_id,action,target_user_id,request_id) VALUES(_room,_uid,_action,_target,_request);
 RETURN _result;
END$$;
REVOKE ALL ON FUNCTION public.yaarzo_manage_room(text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.yaarzo_manage_room(text,jsonb) TO authenticated,service_role;
COMMIT;