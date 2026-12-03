-- REVIEW ONLY, NOT APPLIED. Requires 01-social-platform.sql.
-- Catalog persistence is not bot execution, payment processing, SEO publication, or reward issuance.
BEGIN;
CREATE TABLE public.yaarzo_admin_catalog_records(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),section text NOT NULL CHECK(section IN('filters','word-filters','url-filters','bots','stickers','achievements','badges','plans','landing-pages','blog','categories','seo','sitemap','branding','rewards')),name text NOT NULL CHECK(length(btrim(name)) BETWEEN 2 AND 100),value text NOT NULL DEFAULT '' CHECK(length(value)<=5000),enabled boolean NOT NULL DEFAULT false,version integer NOT NULL DEFAULT 1 CHECK(version>0),created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now());
GRANT SELECT ON public.yaarzo_admin_catalog_records TO authenticated;
GRANT ALL ON public.yaarzo_admin_catalog_records TO service_role;
ALTER TABLE public.yaarzo_admin_catalog_records ENABLE ROW LEVEL SECURITY;
CREATE POLICY yaarzo_admin_catalog_read ON public.yaarzo_admin_catalog_records FOR SELECT TO authenticated USING(public.current_user_has_role('admin'));
CREATE TRIGGER yaarzo_admin_catalog_updated BEFORE UPDATE ON public.yaarzo_admin_catalog_records FOR EACH ROW EXECUTE FUNCTION public.social_touch_updated();
CREATE FUNCTION public.yaarzo_catalog_dto(_row public.yaarzo_admin_catalog_records) RETURNS jsonb LANGUAGE sql STABLE SET search_path=public,pg_temp AS $$SELECT jsonb_build_object('id',_row.id,'section',_row.section,'name',_row.name,'value',_row.value,'enabled',_row.enabled,'version',_row.version,'updatedAt',_row.updated_at)$$;
REVOKE ALL ON FUNCTION public.yaarzo_catalog_dto(public.yaarzo_admin_catalog_records) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.yaarzo_catalog_dto(public.yaarzo_admin_catalog_records) TO authenticated,service_role;
CREATE FUNCTION public.yaarzo_admin_catalog(_section text,_search text DEFAULT '',_page integer DEFAULT 0) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=public,pg_temp AS $$DECLARE _rows jsonb;_more boolean;BEGIN
 IF (public.current_user_has_role('admin') IS NOT TRUE) OR auth.uid() IS NULL THEN RAISE EXCEPTION 'forbidden';END IF;
 IF _section IS NULL OR _search IS NULL OR _page IS NULL OR length(_search)>100 OR _page NOT BETWEEN 0 AND 10000 THEN RAISE EXCEPTION 'invalid_page';END IF;
 SELECT coalesce(jsonb_agg(public.yaarzo_catalog_dto(t::public.yaarzo_admin_catalog_records) ORDER BY t.updated_at DESC,t.id),'[]'),count(*)>30 INTO _rows,_more FROM(SELECT * FROM public.yaarzo_admin_catalog_records WHERE section=_section AND name ILIKE '%'||replace(replace(replace(_search,'%',''),'_',''),chr(92),'')||'%' ORDER BY updated_at DESC,id OFFSET _page*30 LIMIT 31)t;
 IF jsonb_array_length(_rows)>30 THEN _rows:=_rows-30;END IF;
 RETURN jsonb_build_object('rows',_rows,'hasMore',_more);
END$$;
REVOKE ALL ON FUNCTION public.yaarzo_admin_catalog(text,text,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.yaarzo_admin_catalog(text,text,integer) TO authenticated,service_role;
CREATE FUNCTION public.yaarzo_save_admin_catalog(_payload jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_id uuid;_request uuid;_expected integer;_row public.yaarzo_admin_catalog_records;_stored public.social_requests;_result jsonb;_hits int;
BEGIN
 IF _uid IS NULL OR (public.current_user_has_role('admin') IS NOT TRUE) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF jsonb_typeof(_payload) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(_payload) k WHERE k NOT IN('id','section','name','value','enabled','expectedVersion','requestId')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
 _id:=nullif(_payload->>'id','')::uuid;_request:=(_payload->>'requestId')::uuid;_expected:=(_payload->>'expectedVersion')::integer;
 IF _request IS NULL OR _expected IS NULL OR jsonb_typeof(_payload->'enabled') IS DISTINCT FROM 'boolean' OR length(btrim(coalesce(_payload->>'name',''))) NOT BETWEEN 2 AND 100 OR coalesce(_payload->>'name','') ~* '(private.?key|service.?role|access.?token|password|secret)' THEN RAISE EXCEPTION 'invalid_record';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('social_actor:'||_uid,0));
 -- Shared role lock: serialises with yaarzo_set_global_role revocations; recheck admin after waiting.
 PERFORM pg_advisory_xact_lock_shared(hashtextextended('yaarzo_global_roles',0));
 IF (public.current_user_has_role('admin') IS NOT TRUE) OR chat_private.is_restricted('ban',_uid,NULL,NULL) IS NOT FALSE THEN RAISE EXCEPTION 'forbidden';END IF;
 SELECT * INTO _stored FROM public.social_requests WHERE actor_id=_uid AND request_id=_request;
 IF FOUND THEN IF _stored.payload_hash<>md5('catalog:'||_payload::text) THEN RAISE EXCEPTION 'idempotency_key_reused';END IF;RETURN _stored.result;END IF;
 INSERT INTO public.social_rate_windows AS r VALUES(_uid,date_trunc('minute',now()),1) ON CONFLICT(actor_id,window_start) DO UPDATE SET hits=r.hits+1 RETURNING hits INTO _hits;
 IF _hits>60 THEN RAISE EXCEPTION 'rate_limited';END IF;
 IF _id IS NULL THEN
  IF _expected<>0 THEN RAISE EXCEPTION 'invalid_version';END IF;
  INSERT INTO public.yaarzo_admin_catalog_records(section,name,value,enabled) VALUES(_payload->>'section',btrim(_payload->>'name'),coalesce(_payload->>'value',''),(_payload->>'enabled')::boolean) RETURNING * INTO _row;
 ELSE
  SELECT * INTO _row FROM public.yaarzo_admin_catalog_records WHERE id=_id FOR UPDATE;
  IF NOT FOUND OR _row.version<>_expected OR _row.section IS DISTINCT FROM _payload->>'section' THEN RAISE EXCEPTION 'version_conflict';END IF;
  UPDATE public.yaarzo_admin_catalog_records SET name=btrim(_payload->>'name'),value=coalesce(_payload->>'value',''),enabled=(_payload->>'enabled')::boolean,version=version+1,updated_at=now() WHERE id=_id RETURNING * INTO _row;
 END IF;
 _result:=public.yaarzo_catalog_dto(_row);
 INSERT INTO public.social_requests VALUES(_uid,_request,md5('catalog:'||_payload::text),_result,now());
 INSERT INTO public.social_audit(actor_id,action,target_id,details) VALUES(_uid,'catalog-save',_row.id,jsonb_build_object('section',_row.section,'version',_row.version,'requestId',_request));
 RETURN _result;
END$$;
REVOKE ALL ON FUNCTION public.yaarzo_save_admin_catalog(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.yaarzo_save_admin_catalog(jsonb) TO authenticated,service_role;
COMMIT;