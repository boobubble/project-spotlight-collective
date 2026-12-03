-- REVIEW ONLY, NOT APPLIED. Requires 01 and the existing separate user_roles/app_role definitions.
BEGIN;
CREATE FUNCTION public.yaarzo_set_global_role(_payload jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_target uuid;_request uuid;_role public.app_role;_operation text;_stored public.social_requests;_result jsonb;_hits int;
BEGIN
 IF _uid IS NULL OR (public.current_user_has_role('admin') IS NOT TRUE) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF jsonb_typeof(_payload) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(_payload) k WHERE k NOT IN('action','userId','role','operation','requestId')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
  -- Explicit allowlist before the enum cast: future enum values are never assignable through this RPC.
 IF coalesce(_payload->>'role','') NOT IN('admin','moderator','user') THEN RAISE EXCEPTION 'invalid_role_change';END IF;
 _target:=(_payload->>'userId')::uuid;_request:=(_payload->>'requestId')::uuid;_role:=(_payload->>'role')::public.app_role;_operation:=_payload->>'operation';
 IF _target IS NULL OR _request IS NULL OR _role IS NULL OR _operation IS NULL OR _operation NOT IN('grant','revoke') OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=_target) THEN RAISE EXCEPTION 'invalid_role_change';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('social_actor:'||_uid,0));
 PERFORM pg_advisory_xact_lock(hashtextextended('yaarzo_global_roles',0));
 -- Recheck caller after the role lock: concurrent revocation must fail closed.
 IF (public.current_user_has_role('admin') IS NOT TRUE) OR chat_private.is_restricted('ban',_uid,NULL,NULL) IS NOT FALSE THEN RAISE EXCEPTION 'forbidden';END IF;
 SELECT * INTO _stored FROM public.social_requests WHERE actor_id=_uid AND request_id=_request;
 IF FOUND THEN IF _stored.payload_hash<>md5('role:'||_payload::text) THEN RAISE EXCEPTION 'idempotency_key_reused';END IF;RETURN _stored.result;END IF;
 INSERT INTO public.social_rate_windows AS r VALUES(_uid,date_trunc('minute',now()),1) ON CONFLICT(actor_id,window_start) DO UPDATE SET hits=r.hits+1 RETURNING hits INTO _hits;
 IF _hits>30 THEN RAISE EXCEPTION 'rate_limited';END IF;
 IF _operation='revoke' AND _role='admin' AND (_target=_uid OR (SELECT count(*) FROM public.user_roles WHERE role='admin')<=1) THEN RAISE EXCEPTION 'protected_admin';END IF;
 IF _operation='grant' THEN INSERT INTO public.user_roles(user_id,role) VALUES(_target,_role) ON CONFLICT(user_id,role) DO NOTHING;
 ELSE DELETE FROM public.user_roles WHERE user_id=_target AND role=_role;END IF;
 _result:=jsonb_build_object('saved',true);
 INSERT INTO public.social_requests VALUES(_uid,_request,md5('role:'||_payload::text),_result,now());
 INSERT INTO public.social_audit(actor_id,action,target_id,details) VALUES(_uid,'global-role',_target,jsonb_build_object('role',_role,'operation',_operation,'requestId',_request));
 RETURN _result;
END$$;
REVOKE ALL ON FUNCTION public.yaarzo_set_global_role(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.yaarzo_set_global_role(jsonb) TO authenticated,service_role;
COMMIT;