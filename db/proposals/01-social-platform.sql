-- REVIEW ONLY. Not applied. Requires separate approval; never run at app startup.
-- Adds new social contracts; leaves existing tables, RLS, grants, Auth and RPCs unchanged.
-- Corrections (see 01-social-platform.changes.md): least-privilege grants, deterministic
-- aggregation order, scoped community roster, XP-only ledger.
BEGIN;
CREATE FUNCTION public.social_owns_entry(_id uuid) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$BEGIN RETURN EXISTS(SELECT 1 FROM public.social_entry_owners WHERE entry_id=_id AND user_id=auth.uid());END$$;
REVOKE ALL ON FUNCTION public.social_owns_entry(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_owns_entry(uuid) TO authenticated,service_role;
-- Hardened: a banned caller reads nothing; ancestry is walked iteratively with cycle and depth guards.
CREATE FUNCTION public.social_caller_banned() RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$BEGIN RETURN auth.uid() IS NULL OR chat_private.is_restricted('ban',auth.uid(),NULL,NULL) IS NOT FALSE;END$$;
REVOKE ALL ON FUNCTION public.social_caller_banned() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_caller_banned() TO authenticated,service_role;
CREATE FUNCTION public.social_entry_self_visible(_id uuid) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$BEGIN RETURN auth.uid() IS NOT NULL AND EXISTS(SELECT 1 FROM public.social_entries e WHERE e.id=_id AND (e.status IN('published','closed') OR public.social_owns_entry(e.id) OR public.current_user_has_role('admin')) AND (e.community_id IS NULL OR EXISTS(SELECT 1 FROM public.social_entries c WHERE c.id=e.community_id AND c.status='published' AND (EXISTS(SELECT 1 FROM public.social_interactions m WHERE m.entry_id=c.id AND m.user_id=auth.uid() AND m.kind='member') OR public.social_owns_entry(c.id))) OR public.current_user_has_role('admin')));END$$;
REVOKE ALL ON FUNCTION public.social_entry_self_visible(uuid) FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.social_can_read_entry(_id uuid) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$DECLARE _current uuid:=_id;_seen uuid[]:='{}';_parent uuid;_depth int:=0;BEGIN
 IF _id IS NULL OR public.social_caller_banned() THEN RETURN false;END IF;
 LOOP
  IF _current=ANY(_seen) OR _depth>16 THEN RETURN false;END IF;
  IF NOT public.social_entry_self_visible(_current) THEN RETURN false;END IF;
  SELECT parent_id INTO _parent FROM public.social_entries WHERE id=_current;
  IF _parent IS NULL THEN RETURN true;END IF;
  _seen:=_seen||_current;_current:=_parent;_depth:=_depth+1;
 END LOOP;
END$$;
REVOKE ALL ON FUNCTION public.social_can_read_entry(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_can_read_entry(uuid) TO authenticated,service_role;

CREATE FUNCTION public.social_is_community_member(_id uuid) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$BEGIN RETURN auth.uid() IS NOT NULL AND EXISTS(SELECT 1 FROM public.social_entries c WHERE c.id=_id AND c.kind='community' AND (public.social_owns_entry(c.id) OR EXISTS(SELECT 1 FROM public.social_interactions m WHERE m.entry_id=c.id AND m.user_id=auth.uid() AND m.kind='member') OR public.current_user_has_role('admin')));END$$;
REVOKE ALL ON FUNCTION public.social_is_community_member(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_is_community_member(uuid) TO authenticated,service_role;

CREATE TABLE public.social_entries (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), kind text NOT NULL, title text NOT NULL DEFAULT '', body text NOT NULL,
 author_id uuid REFERENCES public.profiles(id), author_name text NOT NULL, status text NOT NULL DEFAULT 'published',
 category text NOT NULL DEFAULT '', language text NOT NULL DEFAULT '', community_id uuid REFERENCES public.social_entries(id),
 parent_id uuid REFERENCES public.social_entries(id), starts_at timestamptz, ends_at timestamptz, reward integer NOT NULL DEFAULT 0,
 winner_id uuid REFERENCES public.profiles(id), image_path text, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON public.social_entries FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_entries TO authenticated;
GRANT ALL ON public.social_entries TO service_role;
ALTER TABLE public.social_entries ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_entry_read ON public.social_entries FOR SELECT TO authenticated USING(public.social_can_read_entry(id));
CREATE TABLE public.social_entry_owners(entry_id uuid PRIMARY KEY REFERENCES public.social_entries(id) ON DELETE CASCADE,user_id uuid NOT NULL REFERENCES public.profiles(id));
REVOKE ALL ON public.social_entry_owners FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_entry_owners TO authenticated;
GRANT ALL ON public.social_entry_owners TO service_role;
ALTER TABLE public.social_entry_owners ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_owner_private ON public.social_entry_owners FOR SELECT TO authenticated USING(user_id=auth.uid());
CREATE TABLE public.social_interactions(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),entry_id uuid NOT NULL REFERENCES public.social_entries(id),user_id uuid NOT NULL REFERENCES public.profiles(id),kind text NOT NULL CHECK(kind IN('like','bookmark','member','report','comment','vote')),body text NOT NULL DEFAULT '',author_name text NOT NULL DEFAULT '',parent_id uuid REFERENCES public.social_interactions(id),competition_id uuid REFERENCES public.social_entries(id),created_at timestamptz NOT NULL DEFAULT now(),CHECK((kind='vote')=(competition_id IS NOT NULL)));
REVOKE ALL ON public.social_interactions FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_interactions TO authenticated;
GRANT ALL ON public.social_interactions TO service_role;
ALTER TABLE public.social_interactions ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_interaction_read ON public.social_interactions FOR SELECT TO authenticated USING(public.social_can_read_entry(entry_id) AND (kind IN('like','comment','vote') OR (kind='member' AND public.social_is_community_member(entry_id)) OR user_id=auth.uid() OR (kind='report' AND public.current_user_has_role('admin'))));
CREATE UNIQUE INDEX social_unique_toggle ON public.social_interactions(entry_id,user_id,kind) WHERE kind IN ('like','bookmark','member','report');
CREATE UNIQUE INDEX social_unique_competition_vote ON public.social_interactions(competition_id,user_id) WHERE kind='vote';
CREATE TABLE public.social_community_roles(community_id uuid NOT NULL REFERENCES public.social_entries(id),user_id uuid NOT NULL REFERENCES public.profiles(id),role text NOT NULL CHECK(role='moderator'),created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(community_id,user_id));
REVOKE ALL ON public.social_community_roles FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_community_roles TO authenticated;
GRANT ALL ON public.social_community_roles TO service_role;
ALTER TABLE public.social_community_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_community_roles_read ON public.social_community_roles FOR SELECT TO authenticated USING(public.social_can_read_entry(community_id) AND public.social_is_community_member(community_id));
CREATE TABLE public.social_friendships(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),requester_id uuid NOT NULL REFERENCES public.profiles(id),recipient_id uuid NOT NULL REFERENCES public.profiles(id),status text NOT NULL DEFAULT 'pending' CHECK(status IN('pending','accepted')),created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now());
REVOKE ALL ON public.social_friendships FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_friendships TO authenticated;
GRANT ALL ON public.social_friendships TO service_role;
ALTER TABLE public.social_friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.social_friendships ADD CHECK(requester_id<>recipient_id);
CREATE UNIQUE INDEX social_unique_friend_pair ON public.social_friendships(least(requester_id,recipient_id),greatest(requester_id,recipient_id));
CREATE POLICY social_friend_read ON public.social_friendships FOR SELECT TO authenticated USING(auth.uid() IN(requester_id,recipient_id));
CREATE TABLE public.social_notifications(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),user_id uuid NOT NULL REFERENCES public.profiles(id),title text NOT NULL,body text NOT NULL,link text,read_at timestamptz,created_at timestamptz NOT NULL DEFAULT now());
REVOKE ALL ON public.social_notifications FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_notifications TO authenticated;
GRANT ALL ON public.social_notifications TO service_role;
ALTER TABLE public.social_notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_notification_read ON public.social_notifications FOR SELECT TO authenticated USING(user_id=auth.uid());
CREATE TABLE public.social_preferences(user_id uuid PRIMARY KEY REFERENCES public.profiles(id),settings jsonb NOT NULL DEFAULT '{}'::jsonb,updated_at timestamptz NOT NULL DEFAULT now());
REVOKE ALL ON public.social_preferences FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_preferences TO authenticated;
GRANT ALL ON public.social_preferences TO service_role;
ALTER TABLE public.social_preferences ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_preferences_read ON public.social_preferences FOR SELECT TO authenticated USING(user_id=auth.uid());
CREATE TABLE public.social_ledger(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),user_id uuid NOT NULL REFERENCES public.profiles(id),actor_id uuid NOT NULL REFERENCES public.profiles(id),amount bigint NOT NULL,currency text NOT NULL CHECK(currency='xp'),reason text NOT NULL,request_id uuid NOT NULL,event_key text,created_at timestamptz NOT NULL DEFAULT now(),UNIQUE(actor_id,user_id,currency,request_id),UNIQUE(event_key));
REVOKE ALL ON public.social_ledger FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_ledger TO authenticated;
GRANT ALL ON public.social_ledger TO service_role;
ALTER TABLE public.social_ledger ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_ledger_read ON public.social_ledger FOR SELECT TO authenticated USING(user_id=auth.uid() OR public.current_user_has_role('admin'));
CREATE TABLE public.social_requests(actor_id uuid NOT NULL REFERENCES public.profiles(id),request_id uuid NOT NULL,payload_hash text NOT NULL,result jsonb NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(actor_id,request_id));
REVOKE ALL ON public.social_requests FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_requests TO authenticated;
GRANT ALL ON public.social_requests TO service_role;
ALTER TABLE public.social_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_request_private ON public.social_requests FOR SELECT TO authenticated USING(actor_id=auth.uid());
CREATE TABLE public.social_audit(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),actor_id uuid NOT NULL REFERENCES public.profiles(id),action text NOT NULL,target_id uuid,details jsonb NOT NULL DEFAULT '{}'::jsonb,created_at timestamptz NOT NULL DEFAULT now());
REVOKE ALL ON public.social_audit FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_audit TO authenticated;
GRANT ALL ON public.social_audit TO service_role;
ALTER TABLE public.social_audit ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_audit_admin ON public.social_audit FOR SELECT TO authenticated USING(public.current_user_has_role('admin'));
CREATE TABLE public.social_rate_windows(actor_id uuid NOT NULL REFERENCES public.profiles(id),window_start timestamptz NOT NULL,hits integer NOT NULL,PRIMARY KEY(actor_id,window_start));
REVOKE ALL ON public.social_rate_windows FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_rate_windows TO authenticated;
GRANT ALL ON public.social_rate_windows TO service_role;
ALTER TABLE public.social_rate_windows ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_rate_private ON public.social_rate_windows FOR SELECT TO authenticated USING(actor_id=auth.uid());
CREATE TABLE public.social_configuration(key text PRIMARY KEY,value boolean NOT NULL,updated_at timestamptz NOT NULL DEFAULT now(),updated_by uuid REFERENCES public.profiles(id));
REVOKE ALL ON public.social_configuration FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_configuration TO authenticated;
GRANT ALL ON public.social_configuration TO service_role;
ALTER TABLE public.social_configuration ENABLE ROW LEVEL SECURITY;
-- Hardened: raw configuration rows (including updated_by) are admin-only; ordinary callers get flag values through social_flag().
CREATE POLICY social_configuration_read ON public.social_configuration FOR SELECT TO authenticated USING(public.current_user_has_role('admin') IS TRUE);
CREATE FUNCTION public.social_flag(_key text) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$SELECT value FROM public.social_configuration WHERE key=_key$$;
REVOKE ALL ON FUNCTION public.social_flag(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_flag(text) TO authenticated,service_role;

CREATE INDEX social_entries_feed ON public.social_entries(kind,status,created_at DESC,id);
CREATE INDEX social_entries_parent ON public.social_entries(parent_id,created_at,id);
CREATE INDEX social_entries_community ON public.social_entries(community_id,created_at,id);
CREATE INDEX social_interactions_entry ON public.social_interactions(entry_id,kind,created_at,id);
CREATE INDEX social_notifications_owner ON public.social_notifications(user_id,created_at DESC,id);
CREATE INDEX social_ledger_owner ON public.social_ledger(user_id,currency,created_at);
CREATE FUNCTION public.social_touch_updated() RETURNS trigger LANGUAGE plpgsql SET search_path=public,pg_temp AS $$BEGIN NEW.updated_at:=now();RETURN NEW;END$$;
REVOKE ALL ON FUNCTION public.social_touch_updated() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_friendship_updated BEFORE UPDATE ON public.social_friendships FOR EACH ROW EXECUTE FUNCTION public.social_touch_updated();
CREATE TRIGGER social_preferences_updated BEFORE UPDATE ON public.social_preferences FOR EACH ROW EXECUTE FUNCTION public.social_touch_updated();
CREATE TRIGGER social_configuration_updated BEFORE UPDATE ON public.social_configuration FOR EACH ROW EXECUTE FUNCTION public.social_touch_updated();
CREATE TRIGGER social_community_role_updated BEFORE UPDATE ON public.social_community_roles FOR EACH ROW EXECUTE FUNCTION public.social_touch_updated();

CREATE FUNCTION public.social_validate_entry() RETURNS trigger LANGUAGE plpgsql SET search_path=public,pg_temp AS $$BEGIN
 IF NEW.kind NOT IN('post','poem','confession','competition','community','live','announcement') OR NEW.status NOT IN('draft','pending','published','closed') OR length(NEW.title)>160 OR length(btrim(NEW.body)) NOT BETWEEN 1 AND 5000 OR length(NEW.category)>40 OR length(NEW.language)>40 THEN RAISE EXCEPTION 'invalid_content';END IF;
 IF NEW.parent_id IS NOT NULL AND NEW.parent_id=NEW.id THEN RAISE EXCEPTION 'invalid_parent';END IF;
 IF NEW.reward<>0 THEN RAISE EXCEPTION 'coins_out_of_scope';END IF;
 IF NEW.parent_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.social_entries p WHERE p.id=NEW.parent_id AND p.kind='competition' AND NEW.kind='post' AND NEW.community_id IS NOT DISTINCT FROM p.community_id) THEN RAISE EXCEPTION 'invalid_parent';END IF;
 IF NEW.community_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.social_entries c WHERE c.id=NEW.community_id AND c.kind='community' AND c.id<>NEW.id) THEN RAISE EXCEPTION 'invalid_community';END IF;
 IF NEW.kind='confession' AND (NEW.author_id IS NOT NULL OR NEW.author_name<>'Anonymous') THEN RAISE EXCEPTION 'anonymous_identity_must_be_private';END IF;
 IF NEW.reward NOT BETWEEN 0 AND 1000000 OR (NEW.kind='competition' AND (NEW.starts_at IS NULL OR NEW.ends_at IS NULL OR NEW.ends_at<=NEW.starts_at)) THEN RAISE EXCEPTION 'invalid_competition';END IF;
 NEW.updated_at:=now();RETURN NEW;END$$;
REVOKE ALL ON FUNCTION public.social_validate_entry() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_entry_validation BEFORE INSERT OR UPDATE ON public.social_entries FOR EACH ROW EXECUTE FUNCTION public.social_validate_entry();
CREATE FUNCTION public.social_validate_ledger() RETURNS trigger LANGUAGE plpgsql SET search_path=public,pg_temp AS $$BEGIN IF NEW.currency<>'xp' OR NEW.amount=0 OR abs(NEW.amount)>1000000 OR length(btrim(NEW.reason)) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'invalid_adjustment';END IF;RETURN NEW;END$$;
REVOKE ALL ON FUNCTION public.social_validate_ledger() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_ledger_validation BEFORE INSERT ON public.social_ledger FOR EACH ROW EXECUTE FUNCTION public.social_validate_ledger();

CREATE FUNCTION public.social_validate_interaction() RETURNS trigger LANGUAGE plpgsql SET search_path=public,pg_temp AS $$BEGIN
 IF NEW.kind='vote' AND NOT EXISTS(SELECT 1 FROM public.social_entries e WHERE e.id=NEW.entry_id AND e.parent_id=NEW.competition_id AND e.kind='post') THEN RAISE EXCEPTION 'invalid_vote_target';END IF;
 IF NEW.kind='comment' AND NEW.parent_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.social_interactions p WHERE p.id=NEW.parent_id AND p.entry_id=NEW.entry_id AND p.kind='comment') THEN RAISE EXCEPTION 'invalid_reply';END IF;
 RETURN NEW;END$$;
REVOKE ALL ON FUNCTION public.social_validate_interaction() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_interaction_validation BEFORE INSERT OR UPDATE ON public.social_interactions FOR EACH ROW EXECUTE FUNCTION public.social_validate_interaction();

CREATE FUNCTION public.social_execute(_action text,_payload jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_id uuid;_request uuid;_kind text;_target uuid;_entry public.social_entries;_competition public.social_entries;_owner uuid;_name text;_amount bigint;_currency text;_result jsonb;_stored public.social_requests;_hits int;_winner uuid;_submission uuid;_k text;_v jsonb;_feature text;
BEGIN
 IF _action IS NULL OR jsonb_typeof(_payload) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_payload';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(_payload) k WHERE k NOT IN('action','id','requestId','kind','targetUserId','title','body','category','language','parentId','communityId','amount','reason','startsAt','endsAt','reward','preferences','imagePath','role')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
 _id:=nullif(_payload->>'id','')::uuid;_request:=(_payload->>'requestId')::uuid;_kind:=_payload->>'kind';_target:=nullif(_payload->>'targetUserId','')::uuid;
 IF _action NOT IN('create','announce','preferences','configure','adjust-xp','friend-request') AND _id IS NULL THEN RAISE EXCEPTION 'record_required';END IF;
 IF _action='create' AND _kind IS NULL THEN RAISE EXCEPTION 'kind_required';END IF;
 IF _action IN('create','announce','edit','submit','comment') AND length(btrim(coalesce(_payload->>'body',''))) NOT BETWEEN 1 AND 5000 THEN RAISE EXCEPTION 'invalid_content';END IF;
 IF _action='adjust-xp' AND (coalesce(_payload->>'amount','') !~ '^-?[0-9]+$' OR length(btrim(coalesce(_payload->>'reason',''))) NOT BETWEEN 3 AND 500) THEN RAISE EXCEPTION 'invalid_adjustment';END IF;
 IF _uid IS NULL OR _request IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=_uid) THEN RAISE EXCEPTION 'unauthorized';END IF;
 IF chat_private.is_restricted('ban',_uid,NULL,NULL) THEN RAISE EXCEPTION 'restricted';END IF;
 IF _action NOT IN('create','edit','delete','like','bookmark','comment','delete-comment','report','friend-request','friend-accept','friend-reject','friend-cancel','friend-remove','join','leave','submit','vote','mark-read','preferences','publish','close','calculate-results','adjust-xp','announce','configure','member-role','remove-member','transfer-community') THEN RAISE EXCEPTION 'invalid_action';END IF;
 IF (_action IN('publish','close','calculate-results','adjust-xp','announce','configure') OR (_action='create' AND _kind IN('competition','announcement','live'))) AND (public.current_user_has_role('admin') IS NOT TRUE) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF EXISTS(SELECT 1 FROM public.social_configuration WHERE key='maintenance' AND value) AND (public.current_user_has_role('admin') IS NOT TRUE) THEN RAISE EXCEPTION 'maintenance';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('social_actor:'||_uid,0));
 SELECT * INTO _stored FROM public.social_requests WHERE actor_id=_uid AND request_id=_request;
 IF FOUND THEN IF _stored.payload_hash<>md5(_payload::text||_action) THEN RAISE EXCEPTION 'idempotency_key_reused';END IF;RETURN _stored.result;END IF;
 INSERT INTO public.social_rate_windows AS r VALUES(_uid,date_trunc('minute',now()),1) ON CONFLICT(actor_id,window_start) DO UPDATE SET hits=r.hits+1 RETURNING hits INTO _hits;
 IF _hits>60 THEN RAISE EXCEPTION 'rate_limited';END IF;
 SELECT display_name INTO _name FROM public.profiles WHERE id=_uid;
 IF _id IS NOT NULL AND _action NOT IN('friend-accept','friend-reject','friend-cancel','friend-remove','mark-read','delete-comment') THEN
  SELECT * INTO _entry FROM public.social_entries WHERE id=_id FOR UPDATE;
  IF NOT FOUND OR NOT public.social_can_read_entry(_id) THEN RAISE EXCEPTION 'content_not_found';END IF;
 END IF;
 _feature:=CASE coalesce(_entry.kind,_kind) WHEN 'post' THEN 'feed' WHEN 'poem' THEN 'poetry' WHEN 'confession' THEN 'confessions' WHEN 'competition' THEN 'competitions' WHEN 'community' THEN 'communities' WHEN 'live' THEN 'live' ELSE NULL END;
 IF (public.current_user_has_role('admin') IS NOT TRUE) AND EXISTS(SELECT 1 FROM public.social_configuration WHERE key=_feature AND value=false) THEN RAISE EXCEPTION 'feature_disabled';END IF;
 IF _action IN('create','announce') THEN
  IF _action='announce' THEN _kind:='announcement';END IF;
  IF length(btrim(coalesce(_payload->>'body',''))) NOT BETWEEN 1 AND 5000 THEN RAISE EXCEPTION 'invalid_content';END IF;
  IF nullif(_payload->>'communityId','') IS NOT NULL AND (_kind='community' OR NOT EXISTS(SELECT 1 FROM public.social_entries c WHERE c.id=(_payload->>'communityId')::uuid AND c.kind='community' AND c.status='published' AND (public.social_owns_entry(c.id) OR EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=c.id AND user_id=_uid AND kind='member')))) THEN RAISE EXCEPTION 'not_a_member';END IF;
  IF _payload->>'imagePath' IS NOT NULL THEN RAISE EXCEPTION 'social_media_not_enabled';END IF;
  INSERT INTO public.social_entries(kind,title,body,author_id,author_name,status,category,language,community_id,starts_at,ends_at,reward) VALUES(_kind,coalesce(_payload->>'title',''),_payload->>'body',CASE WHEN _kind='confession' THEN NULL ELSE _uid END,CASE WHEN _kind='confession' THEN 'Anonymous' ELSE _name END,CASE WHEN _kind='confession' THEN 'pending' ELSE 'published' END,coalesce(_payload->>'category',''),coalesce(_payload->>'language',''),nullif(_payload->>'communityId','')::uuid,nullif(_payload->>'startsAt','')::timestamptz,nullif(_payload->>'endsAt','')::timestamptz,coalesce((_payload->>'reward')::int,0)) RETURNING id INTO _id;
  INSERT INTO public.social_entry_owners VALUES(_id,_uid);
  IF _kind='community' THEN INSERT INTO public.social_interactions(entry_id,user_id,kind) VALUES(_id,_uid,'member');END IF;
  IF _kind='announcement' THEN INSERT INTO public.social_notifications(user_id,title,body,link) SELECT p.id,coalesce(_payload->>'title','Announcement'),_payload->>'body','/social/notifications' FROM public.profiles p WHERE NOT EXISTS(SELECT 1 FROM public.social_preferences x WHERE x.user_id=p.id AND x.settings->>'announcements'='false');END IF;
 ELSIF _action IN('edit','delete') THEN
  IF NOT public.social_owns_entry(_id) THEN RAISE EXCEPTION 'not_owner';END IF;
  IF _entry.winner_id IS NOT NULL OR _entry.status='closed' THEN RAISE EXCEPTION 'settled_content';END IF;
  IF _action='delete' THEN UPDATE public.social_entries SET status='draft' WHERE id=_id;ELSE
   IF _entry.kind='competition' AND EXISTS(SELECT 1 FROM public.social_entries WHERE parent_id=_id) THEN RAISE EXCEPTION 'competition_has_submissions';END IF;
   UPDATE public.social_entries SET title=coalesce(_payload->>'title',title),body=_payload->>'body',category=coalesce(_payload->>'category',category),language=coalesce(_payload->>'language',language),starts_at=coalesce(nullif(_payload->>'startsAt','')::timestamptz,starts_at),ends_at=coalesce(nullif(_payload->>'endsAt','')::timestamptz,ends_at),reward=coalesce((_payload->>'reward')::int,reward),status=CASE WHEN kind='confession' THEN 'pending' ELSE status END WHERE id=_id;
  END IF;
 ELSIF _action IN('like','bookmark') THEN
  DELETE FROM public.social_interactions WHERE entry_id=_id AND user_id=_uid AND kind=_action;
  IF NOT FOUND THEN INSERT INTO public.social_interactions(entry_id,user_id,kind) VALUES(_id,_uid,_action);END IF;
 ELSIF _action='comment' THEN
  IF _entry.status<>'published' OR length(btrim(coalesce(_payload->>'body',''))) NOT BETWEEN 1 AND 5000 THEN RAISE EXCEPTION 'invalid_comment';END IF;
  IF nullif(_payload->>'parentId','') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.social_interactions WHERE id=(_payload->>'parentId')::uuid AND entry_id=_id AND kind='comment') THEN RAISE EXCEPTION 'invalid_reply';END IF;
  INSERT INTO public.social_interactions(entry_id,user_id,kind,body,author_name,parent_id) VALUES(_id,_uid,'comment',_payload->>'body',_name,nullif(_payload->>'parentId','')::uuid);
  SELECT user_id INTO _owner FROM public.social_entry_owners WHERE entry_id=_id;
  IF _owner<>_uid AND NOT EXISTS(SELECT 1 FROM public.social_preferences WHERE user_id=_owner AND settings->>'feed'='false') THEN INSERT INTO public.social_notifications(user_id,title,body,link) VALUES(_owner,'New comment',_name||' commented on your contribution.','/social/feed?entry='||_id);END IF;
 ELSIF _action='delete-comment' THEN
  UPDATE public.social_interactions SET body='[deleted]' WHERE id=_id AND user_id=_uid AND kind='comment';IF NOT FOUND THEN RAISE EXCEPTION 'not_owner';END IF;
 ELSIF _action='report' THEN
  IF length(btrim(coalesce(_payload->>'reason',''))) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'invalid_reason';END IF;
  INSERT INTO public.social_interactions(entry_id,user_id,kind,body) VALUES(_id,_uid,'report',_payload->>'reason') ON CONFLICT DO NOTHING;
 ELSIF _action='friend-request' THEN
  IF _target IS NULL OR _target=_uid OR NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=_target AND (p.id=_uid OR public.chat_is_staff() OR EXISTS(SELECT 1 FROM public.chat_room_members rm WHERE rm.user_id=p.id AND public.chat_can_read_room(rm.room_id)) OR EXISTS(SELECT 1 FROM public.chat_conversation_members cm WHERE cm.user_id=p.id AND public.chat_is_conversation_member(cm.conversation_id)))) THEN RAISE EXCEPTION 'user_unavailable';END IF;
  INSERT INTO public.social_friendships(requester_id,recipient_id) VALUES(_uid,_target) ON CONFLICT DO NOTHING;
  IF FOUND AND NOT EXISTS(SELECT 1 FROM public.social_preferences WHERE user_id=_target AND settings->>'friend_requests'='false') THEN INSERT INTO public.social_notifications(user_id,title,body,link) VALUES(_target,'Friend request',_name||' sent you a friend request.','/social/friend-requests');END IF;
 ELSIF _action IN('friend-accept','friend-reject','friend-cancel','friend-remove') THEN
  IF _id IS NULL OR _id=_uid THEN RAISE EXCEPTION 'invalid_friend';END IF;
  IF _action='friend-accept' THEN UPDATE public.social_friendships SET status='accepted',updated_at=now() WHERE recipient_id=_uid AND requester_id=_id AND status='pending'; IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found';END IF; INSERT INTO public.social_notifications(user_id,title,body,link) SELECT _id,'Friend request accepted',_name||' accepted your request.','/social/friend-requests' WHERE NOT EXISTS(SELECT 1 FROM public.social_preferences WHERE user_id=_id AND settings->>'friend_requests'='false');
  ELSIF _action='friend-reject' THEN DELETE FROM public.social_friendships WHERE recipient_id=_uid AND requester_id=_id AND status='pending';
  ELSIF _action='friend-cancel' THEN DELETE FROM public.social_friendships WHERE requester_id=_uid AND recipient_id=_id AND status='pending';
  ELSE DELETE FROM public.social_friendships WHERE ((requester_id=_uid AND recipient_id=_id) OR (recipient_id=_uid AND requester_id=_id)) AND status='accepted';END IF;
  IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found';END IF;
 ELSIF _action IN('member-role','remove-member','transfer-community') THEN
  IF _entry.kind IS DISTINCT FROM 'community' OR _entry.status IS DISTINCT FROM 'published' OR _target IS NULL OR _target=_uid OR NOT EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=_id AND user_id=_target AND kind='member') THEN RAISE EXCEPTION 'invalid_member';END IF;
  IF NOT public.social_owns_entry(_id) AND (public.current_user_has_role('admin') IS NOT TRUE) AND NOT (_action='remove-member' AND EXISTS(SELECT 1 FROM public.social_community_roles WHERE community_id=_id AND user_id=_uid AND role='moderator') AND NOT EXISTS(SELECT 1 FROM public.social_community_roles WHERE community_id=_id AND user_id=_target)) THEN RAISE EXCEPTION 'forbidden';END IF;
  IF EXISTS(SELECT 1 FROM public.social_entry_owners WHERE entry_id=_id AND user_id=_target) THEN RAISE EXCEPTION 'protected_owner';END IF;
  IF _action='member-role' THEN
   IF _payload->>'role' NOT IN('member','moderator') OR _payload->>'role' IS NULL THEN RAISE EXCEPTION 'invalid_role';END IF;
   IF _payload->>'role'='moderator' THEN INSERT INTO public.social_community_roles(community_id,user_id,role) VALUES(_id,_target,'moderator') ON CONFLICT(community_id,user_id) DO UPDATE SET role='moderator',updated_at=now();ELSE DELETE FROM public.social_community_roles WHERE community_id=_id AND user_id=_target;END IF;
  ELSIF _action='transfer-community' THEN
   UPDATE public.social_entry_owners SET user_id=_target WHERE entry_id=_id;
   UPDATE public.social_entries SET author_id=_target,author_name=(SELECT display_name FROM public.profiles WHERE id=_target) WHERE id=_id;
   DELETE FROM public.social_community_roles WHERE community_id=_id AND user_id=_target;
  ELSE DELETE FROM public.social_community_roles WHERE community_id=_id AND user_id=_target;DELETE FROM public.social_interactions WHERE entry_id=_id AND user_id=_target AND kind='member';END IF;
 ELSIF _action IN('join','leave') THEN
  IF _entry.kind<>'community' OR _entry.status<>'published' THEN RAISE EXCEPTION 'invalid_community';END IF;
  IF _action='join' THEN INSERT INTO public.social_interactions(entry_id,user_id,kind) VALUES(_id,_uid,'member') ON CONFLICT DO NOTHING;
  ELSE IF public.social_owns_entry(_id) THEN RAISE EXCEPTION 'owner_must_transfer';END IF;DELETE FROM public.social_community_roles WHERE community_id=_id AND user_id=_uid;DELETE FROM public.social_interactions WHERE entry_id=_id AND user_id=_uid AND kind='member';END IF;
 ELSIF _action='submit' THEN
  IF _entry.kind<>'competition' OR _entry.status<>'published' OR now()<_entry.starts_at OR now()>=_entry.ends_at OR EXISTS(SELECT 1 FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.parent_id=_id AND o.user_id=_uid) THEN RAISE EXCEPTION 'submission_unavailable';END IF;
  INSERT INTO public.social_entries(kind,title,body,author_id,author_name,parent_id,ends_at,community_id) VALUES('post','Competition submission',_payload->>'body',_uid,_name,_id,_entry.ends_at,_entry.community_id) RETURNING id INTO _submission;
  INSERT INTO public.social_entry_owners VALUES(_submission,_uid);
 ELSIF _action='vote' THEN
  SELECT * INTO _competition FROM public.social_entries WHERE id=_entry.parent_id FOR UPDATE;
  IF NOT FOUND OR _entry.kind IS DISTINCT FROM 'post' OR _entry.status IS DISTINCT FROM 'published' OR NOT public.social_can_read_entry(_competition.id) OR _entry.community_id IS DISTINCT FROM _competition.community_id OR _competition.kind<>'competition' OR _competition.status<>'published' OR now()<_competition.starts_at OR now()>=_competition.ends_at OR _competition.winner_id IS NOT NULL OR public.social_owns_entry(_id) THEN RAISE EXCEPTION 'voting_unavailable';END IF;
  INSERT INTO public.social_interactions(entry_id,user_id,kind,competition_id) VALUES(_id,_uid,'vote',_competition.id);
 ELSIF _action='calculate-results' THEN
  IF _entry.kind IS DISTINCT FROM 'competition' OR _entry.status NOT IN('published','closed') OR now()<_entry.ends_at OR _entry.winner_id IS NOT NULL THEN RAISE EXCEPTION 'results_unavailable';END IF;
  SELECT s.author_id INTO _winner FROM public.social_entries s LEFT JOIN public.social_interactions v ON v.entry_id=s.id AND v.kind='vote' WHERE s.parent_id=_id AND s.status='published' GROUP BY s.id,s.author_id,s.created_at ORDER BY count(v.id) DESC,s.created_at,s.id LIMIT 1;
  IF _winner IS NULL THEN RAISE EXCEPTION 'no_eligible_submissions';END IF;
  UPDATE public.social_entries SET winner_id=_winner,status='closed' WHERE id=_id;
  INSERT INTO public.social_notifications(user_id,title,body,link) VALUES(_winner,'Competition result','Your entry won the competition.','/social/competitions?entry='||_id);
 ELSIF _action IN('publish','close') THEN
  IF _entry.winner_id IS NOT NULL OR _entry.status='closed' THEN RAISE EXCEPTION 'settled_content';END IF;
  UPDATE public.social_entries SET status=CASE WHEN _action='publish' THEN 'published' ELSE 'closed' END WHERE id=_id;
 ELSIF _action='adjust-xp' THEN
  _amount:=(_payload->>'amount')::bigint;_currency:='xp';
  IF _target IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=_target) OR _amount IS NULL OR _amount=0 OR abs(_amount)>1000000 THEN RAISE EXCEPTION 'invalid_adjustment';END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('social_balance:'||_target,0));
  IF coalesce((SELECT sum(amount) FROM public.social_ledger WHERE user_id=_target AND currency=_currency),0)+_amount<0 THEN RAISE EXCEPTION 'insufficient_xp';END IF;
  INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id) VALUES(_target,_uid,_amount,_currency,_payload->>'reason',_request);
 ELSIF _action='mark-read' THEN UPDATE public.social_notifications SET read_at=coalesce(read_at,now()) WHERE id=_id AND user_id=_uid;IF NOT FOUND THEN RAISE EXCEPTION 'notification_not_found';END IF;
 ELSIF _action='preferences' THEN
  IF jsonb_typeof(_payload->'preferences') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_preferences';END IF;
  FOR _k,_v IN SELECT * FROM jsonb_each(_payload->'preferences') LOOP IF _k NOT IN('friend_requests','messages','feed','competitions','announcements') OR jsonb_typeof(_v)<>'boolean' THEN RAISE EXCEPTION 'invalid_preferences';END IF;END LOOP;
  INSERT INTO public.social_preferences VALUES(_uid,_payload->'preferences',now()) ON CONFLICT(user_id) DO UPDATE SET settings=EXCLUDED.settings,updated_at=now();
 ELSIF _action='configure' THEN
  IF jsonb_typeof(_payload->'preferences') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_configuration';END IF;
  FOR _k,_v IN SELECT * FROM jsonb_each(_payload->'preferences') LOOP IF _k NOT IN('feed','poetry','confessions','competitions','communities','live','maintenance') OR jsonb_typeof(_v)<>'boolean' THEN RAISE EXCEPTION 'invalid_configuration';END IF;INSERT INTO public.social_configuration VALUES(_k,(_v::text)::boolean,now(),_uid) ON CONFLICT(key) DO UPDATE SET value=EXCLUDED.value,updated_at=now(),updated_by=_uid;END LOOP;
 END IF;
 _result:=jsonb_build_object('id',coalesce(_submission,_id),'saved',true);
 INSERT INTO public.social_requests VALUES(_uid,_request,md5(_payload::text||_action),_result,now());
 INSERT INTO public.social_audit(actor_id,action,target_id,details) SELECT _uid,_action,coalesce(_id,_target),jsonb_build_object('requestId',_request) WHERE NOT EXISTS(SELECT 1 FROM public.social_entries WHERE id=_id AND kind='confession');
 RETURN _result;
END$$;
REVOKE ALL ON FUNCTION public.social_execute(text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_execute(text,jsonb) TO authenticated,service_role;

CREATE FUNCTION public.social_visible_xp(_profile_id uuid,_since timestamptz DEFAULT '-infinity') RETURNS bigint LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=_profile_id AND (p.id=auth.uid() OR public.chat_is_staff() OR EXISTS(SELECT 1 FROM public.chat_room_members m WHERE m.user_id=p.id AND public.chat_can_read_room(m.room_id)) OR EXISTS(SELECT 1 FROM public.chat_conversation_members m WHERE m.user_id=p.id AND public.chat_is_conversation_member(m.conversation_id)))) THEN RAISE EXCEPTION 'profile_unavailable';END IF;
 RETURN greatest(coalesce((SELECT sum(amount) FROM public.social_ledger WHERE user_id=_profile_id AND currency='xp' AND created_at>=_since),0),0);END$$;
REVOKE ALL ON FUNCTION public.social_visible_xp(uuid,timestamptz) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_visible_xp(uuid,timestamptz) TO authenticated,service_role;

CREATE FUNCTION public.social_entry_dto(e public.social_entries) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=public,pg_temp AS $$SELECT jsonb_build_object('id',e.id,'kind',e.kind,'title',e.title,'body',e.body,'authorId',CASE WHEN e.kind='confession' THEN NULL ELSE e.author_id END,'authorName',CASE WHEN e.kind='confession' THEN 'Anonymous' ELSE e.author_name END,'createdAt',e.created_at,'status',e.status,'category',e.category,'language',e.language,'communityId',e.community_id,'likes',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='like'),'comments',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='comment'),'votes',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='vote'),'liked',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='like' AND user_id=auth.uid()),'bookmarked',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='bookmark' AND user_id=auth.uid()),'member',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='member' AND user_id=auth.uid()),'voted',EXISTS(SELECT 1 FROM public.social_interactions WHERE kind='vote' AND competition_id=e.parent_id AND user_id=auth.uid()),'startsAt',e.starts_at,'endsAt',e.ends_at,'reward',e.reward,'winnerId',e.winner_id,'parentId',e.parent_id,'imagePath',e.image_path,'owned',public.social_owns_entry(e.id))$$;
REVOKE ALL ON FUNCTION public.social_entry_dto(public.social_entries) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_entry_dto(public.social_entries) TO authenticated,service_role;
-- Community roster: profiles RLS stays unchanged; members of a readable community see only
-- userId, display name and community role of fellow members (no username, bio, avatar or gender).
CREATE FUNCTION public.social_community_members(_community_id uuid,_page int DEFAULT 0) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$DECLARE _rows jsonb;BEGIN
 IF auth.uid() IS NULL OR _community_id IS NULL OR _page IS NULL OR _page<0 OR _page>10000 OR public.social_caller_banned() OR NOT public.social_can_read_entry(_community_id) OR NOT public.social_is_community_member(_community_id) THEN RAISE EXCEPTION 'members_unavailable';END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('userId',t.user_id,'name',t.display_name,'role',t.role) ORDER BY t.rank,t.display_name,t.user_id),'[]') INTO _rows FROM(
  SELECT m.user_id,p.display_name,CASE WHEN o.user_id IS NOT NULL THEN 'owner' WHEN r.user_id IS NOT NULL THEN 'moderator' ELSE 'member' END AS role,CASE WHEN o.user_id IS NOT NULL THEN 0 WHEN r.user_id IS NOT NULL THEN 1 ELSE 2 END AS rank
  FROM public.social_interactions m JOIN public.profiles p ON p.id=m.user_id
  LEFT JOIN public.social_entry_owners o ON o.entry_id=m.entry_id AND o.user_id=m.user_id
  LEFT JOIN public.social_community_roles r ON r.community_id=m.entry_id AND r.user_id=m.user_id
  WHERE m.entry_id=_community_id AND m.kind='member'
  ORDER BY rank,p.display_name,m.user_id OFFSET _page*30 LIMIT 31)t;
 RETURN jsonb_build_object('members',CASE WHEN jsonb_array_length(_rows)>30 THEN _rows-30 ELSE _rows END,'more',jsonb_array_length(_rows)>30);END$$;
REVOKE ALL ON FUNCTION public.social_community_members(uuid,int) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_community_members(uuid,int) TO authenticated,service_role;
CREATE FUNCTION public.social_page(_section text,_search text DEFAULT '',_page int DEFAULT 0,_filter text DEFAULT 'all',_entry_id uuid DEFAULT NULL,_period text DEFAULT 'all',_admin boolean DEFAULT false) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_kind text;_entries jsonb:='[]';_profiles jsonb:='[]';_topics jsonb:='[]';_profile_more boolean:=false;_members jsonb:='[]';_comments jsonb:='[]';_notifications jsonb:='[]';_transactions jsonb:='[]';_preferences jsonb:='{}';_stats jsonb:='{}';_xp bigint;_roster jsonb;_since timestamptz;_more boolean:=false;
BEGIN
 IF _section IS NULL OR _search IS NULL OR _page IS NULL OR _filter IS NULL OR _period IS NULL OR _admin IS NULL OR _section NOT IN('home','feed','trending','poetry','confessions','competitions','communities','live-arena','radio','profile','find-friends','friend-requests','leaderboard','notifications','wallet','rewards','levels','users','profiles','features','settings') OR _period NOT IN('all','week','month') THEN RAISE EXCEPTION 'invalid_page';END IF;
 IF _section IN('radio','rewards','levels','users','profiles','features','settings') AND (NOT _admin OR (public.current_user_has_role('admin') IS NOT TRUE)) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF _uid IS NULL OR _page<0 OR _page>10000 OR length(_search)>100 THEN RAISE EXCEPTION 'unauthorized';END IF;
 IF _admin AND (public.current_user_has_role('admin') IS NOT TRUE) THEN RAISE EXCEPTION 'forbidden';END IF;
 IF public.social_caller_banned() THEN RAISE EXCEPTION 'restricted';END IF;
 IF (public.current_user_has_role('admin') IS NOT TRUE) AND (public.social_flag(CASE _section WHEN 'trending' THEN 'feed' WHEN 'live-arena' THEN 'live' ELSE _section END) IS FALSE OR public.social_flag('maintenance') IS TRUE) THEN RAISE EXCEPTION 'feature_disabled';END IF;
 _since:=CASE WHEN _period='week' THEN now()-interval '7 days' WHEN _period='month' THEN now()-interval '30 days' ELSE '-infinity'::timestamptz END;
 _kind:=CASE _section WHEN 'feed' THEN 'post' WHEN 'trending' THEN 'post' WHEN 'poetry' THEN 'poem' WHEN 'confessions' THEN 'confession' WHEN 'competitions' THEN 'competition' WHEN 'communities' THEN 'community' WHEN 'live-arena' THEN 'live' WHEN 'radio' THEN 'live' ELSE NULL END;
 IF _entry_id IS NOT NULL AND (_kind IS NULL OR NOT EXISTS(SELECT 1 FROM public.social_entries e WHERE e.id=_entry_id AND e.kind=_kind AND e.parent_id IS NULL)) THEN RAISE EXCEPTION 'detail_unavailable';END IF;
 IF _kind IS NOT NULL OR _entry_id IS NOT NULL OR _section='home' THEN
 SELECT coalesce(jsonb_agg(public.social_entry_dto(t.r) ORDER BY t.rank DESC,t.created_at DESC,t.id),'[]'),count(*)>30 INTO _entries,_more FROM(SELECT e AS r,CASE WHEN _section='trending' THEN ((SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='like')+2*(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='comment'))/power(greatest(extract(epoch FROM now()-e.created_at)/3600,0)+2,1.5) ELSE 0 END AS rank,e.created_at,e.id FROM public.social_entries e WHERE (_entry_id IS NOT NULL AND (e.id=_entry_id OR (_kind='competition' AND e.parent_id=_entry_id) OR (_kind='community' AND e.community_id=_entry_id)) OR _entry_id IS NULL AND (_kind IS NULL OR e.kind=_kind) AND e.parent_id IS NULL) AND (e.title ILIKE '%'||replace(replace(_search,'%',''),'_','')||'%' OR e.body ILIKE '%'||replace(replace(_search,'%',''),'_','')||'%' OR e.category ILIKE '%'||replace(replace(_search,'%',''),'_','')||'%') AND (_filter='all' OR _filter='mine' AND public.social_owns_entry(e.id) OR _admin AND e.status=_filter) AND e.created_at>=_since ORDER BY rank DESC,e.created_at DESC,e.id OFFSET _page*30 LIMIT 31)t;
 IF jsonb_array_length(_entries)>30 THEN _entries:=_entries-30;END IF;
 END IF;
 IF _entry_id IS NOT NULL THEN
 SELECT coalesce(jsonb_agg(public.social_entry_dto(t::public.social_entries) ORDER BY t.created_at,t.id),'[]'),count(*)>30 INTO _entries,_more FROM(SELECT e.* FROM public.social_entries e WHERE ((_kind='competition' AND e.parent_id=_entry_id) OR (_kind='community' AND e.community_id=_entry_id)) ORDER BY e.created_at,e.id OFFSET _page*30 LIMIT 31)t;
 IF jsonb_array_length(_entries)>30 THEN _entries:=_entries-30;END IF;
 SELECT jsonb_build_array(public.social_entry_dto(e))||_entries INTO _entries FROM public.social_entries e WHERE e.id=_entry_id;
 END IF;
 IF _entry_id IS NOT NULL AND _kind='community' AND public.social_is_community_member(_entry_id) THEN _roster:=public.social_community_members(_entry_id,_page);_members:=_roster->'members';_more:=_more OR (_roster->>'more')::boolean;END IF;
 IF _entry_id IS NOT NULL THEN SELECT coalesce(jsonb_agg(jsonb_build_object('id',c.id,'entryId',c.entry_id,'parentId',c.parent_id,'authorId',c.user_id,'authorName',c.author_name,'body',c.body,'createdAt',c.created_at) ORDER BY c.created_at,c.id),'[]') INTO _comments FROM(SELECT * FROM public.social_interactions WHERE entry_id=_entry_id AND kind='comment' ORDER BY created_at,id OFFSET _page*30 LIMIT 31)c;IF jsonb_array_length(_comments)>30 THEN _comments:=_comments-30;_more:=true;END IF;END IF;
 IF _section IN('profile','find-friends','friend-requests','leaderboard','home','users','profiles') OR (_section='trending' AND _filter='users') THEN
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.display_name,'username',p.username,'bio',p.bio,'avatarUrl',p.avatar_url,'gender',p.gender,'friendship',coalesce((SELECT CASE WHEN f.status='accepted' THEN 'friends' WHEN f.requester_id=_uid THEN 'outgoing' ELSE 'incoming' END FROM public.social_friendships f WHERE (f.requester_id=_uid AND f.recipient_id=p.id) OR(f.recipient_id=_uid AND f.requester_id=p.id)),'none'),'xp',public.social_visible_xp(p.id,_since),'trendingScore',CASE WHEN _section='trending' THEN coalesce((SELECT count(i.id) FROM public.social_entries e JOIN public.social_interactions i ON i.entry_id=e.id AND i.kind IN('like','comment') WHERE e.author_id=p.id AND e.status='published' AND e.created_at>=_since),0) ELSE 0 END) ORDER BY p._rank DESC,p.display_name,p.id),'[]'),count(*)>30 INTO _profiles,_profile_more FROM(SELECT p.*,CASE WHEN _section='leaderboard' THEN public.social_visible_xp(p.id,_since) WHEN _section='trending' THEN coalesce((SELECT count(i.id) FROM public.social_entries e JOIN public.social_interactions i ON i.entry_id=e.id AND i.kind IN('like','comment') WHERE e.author_id=p.id AND e.status='published' AND e.created_at>=_since),0) ELSE 0 END AS _rank FROM public.profiles p WHERE (_section NOT IN('profile','home') OR p.id=_uid) AND p.display_name ILIKE '%'||replace(replace(_search,'%',''),'_','')||'%' AND (_section<>'friend-requests' OR EXISTS(SELECT 1 FROM public.social_friendships f WHERE ((f.requester_id=_uid AND f.recipient_id=p.id) OR(f.recipient_id=_uid AND f.requester_id=p.id)) AND (_filter='all' OR _filter='friends' AND f.status='accepted' OR _filter='incoming' AND f.recipient_id=_uid AND f.status='pending' OR _filter='outgoing' AND f.requester_id=_uid AND f.status='pending'))) ORDER BY _rank DESC,p.display_name,p.id OFFSET _page*30 LIMIT 31)p;
 IF jsonb_array_length(_profiles)>30 THEN _profiles:=_profiles-30;END IF;_more:=_more OR _profile_more;
 END IF;
 IF _section='trending' AND _filter='topics' THEN
 SELECT coalesce(jsonb_agg(jsonb_build_object('name',t.category,'posts',t.posts,'score',t.score) ORDER BY t.score DESC,t.category),'[]'),count(*)>30 INTO _topics,_more FROM(SELECT e.category,count(*) AS posts,sum((SELECT count(*) FROM public.social_interactions i WHERE i.entry_id=e.id AND i.kind IN('like','comment'))) AS score FROM public.social_entries e WHERE e.kind='post' AND e.status='published' AND e.category<>'' AND e.created_at>=_since AND e.category ILIKE '%'||replace(replace(_search,'%',''),'_','')||'%' GROUP BY e.category ORDER BY score DESC,e.category OFFSET _page*30 LIMIT 31)t;
 IF jsonb_array_length(_topics)>30 THEN _topics:=_topics-30;END IF;
 END IF;
 IF _section='notifications' THEN SELECT coalesce(jsonb_agg(jsonb_build_object('id',n.id,'title',n.title,'body',n.body,'link',n.link,'readAt',n.read_at,'createdAt',n.created_at) ORDER BY n.created_at DESC,n.id),'[]'),count(*)>30 INTO _notifications,_more FROM(SELECT * FROM public.social_notifications WHERE user_id=_uid ORDER BY created_at DESC,id OFFSET _page*30 LIMIT 31)n;IF jsonb_array_length(_notifications)>30 THEN _notifications:=_notifications-30;END IF;END IF;
 SELECT coalesce(sum(amount),0) INTO _xp FROM public.social_ledger WHERE user_id=_uid AND currency='xp';
 IF _section IN('wallet','rewards','levels') THEN SELECT coalesce(jsonb_agg(jsonb_build_object('id',t.id,'userId',t.user_id,'amount',t.amount,'currency',t.currency,'reason',t.reason,'createdAt',t.created_at) ORDER BY t.created_at DESC,t.id),'[]'),count(*)>30 INTO _transactions,_more FROM(SELECT * FROM public.social_ledger WHERE _admin OR user_id=_uid ORDER BY created_at DESC,id OFFSET _page*30 LIMIT 31)t;IF jsonb_array_length(_transactions)>30 THEN _transactions:=_transactions-30;END IF;END IF;
 SELECT coalesce(settings,'{}') INTO _preferences FROM public.social_preferences WHERE user_id=_uid;
 IF _section IN('features','settings') AND _admin THEN SELECT coalesce(jsonb_object_agg(key,value),'{}') INTO _preferences FROM public.social_configuration;END IF;
 IF _section='home' THEN _stats:=jsonb_build_object('friends',(SELECT count(*) FROM public.social_friendships WHERE status='accepted'),'notifications',(SELECT count(*) FROM public.social_notifications WHERE user_id=_uid AND read_at IS NULL),'contributions',(SELECT count(*) FROM public.social_entry_owners WHERE user_id=_uid),'xp',_xp);END IF;
 RETURN jsonb_build_object('ready',true,'message',NULL,'entries',_entries,'profiles',_profiles,'comments',_comments,'notifications',_notifications,'transactions',_transactions,'stats',_stats,'hasMore',_more,'xp',_xp,'preferences',coalesce(_preferences,'{}'),'admin',_admin,'members',_members,'topics',_topics);
END$$;
REVOKE ALL ON FUNCTION public.social_page(text,text,int,text,uuid,text,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.social_page(text,text,int,text,uuid,text,boolean) TO authenticated,service_role;
COMMIT;
