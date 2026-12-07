-- REVIEW-ONLY PROPOSAL. Do not apply until this branch's code and SQL have been reviewed.
-- Target: Yaarzo DEV only after separate explicit approval.
-- This is an additive schema + RPC contract update. It does not touch Storage, RLS policies,
-- grants, secrets, or production. Existing rows remain NULL and keep the standard card.
-- Rollback: db/proposals/rollback/07-poetry-background-persistence.rollback.sql
-- Verified 2026-12-07 against the live social_execute/social_entry_dto definitions: the only
-- differences are the backgroundId additions below.
BEGIN;
ALTER TABLE public.social_entries ADD COLUMN IF NOT EXISTS background_id text;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='social_entries_background_id_valid' AND conrelid='public.social_entries'::regclass) THEN
    ALTER TABLE public.social_entries ADD CONSTRAINT social_entries_background_id_valid
      CHECK (background_id IS NULL OR background_id IN ('love-rose-bokeh','love-purple-sunset','love-rose-petals','love-moonlit-romance','life-moonlit-lake','life-quiet-road','life-twilight-landscape','friends-sunset','friends-silhouettes','friends-bonfire','motivation-golden-sunrise','motivation-mountain-peak','motivation-road-to-light','sadness-rainy-window','sadness-lonely-silhouette','sadness-rain-street','nature-misty-mountains','nature-forest-light','nature-ocean-sky','social-city-lights','social-community-silhouettes','spiritual-lotus-gold','spiritual-temple-calm','spiritual-celestial-purple','general-abstract-gradient'));
  END IF;
END $$;
CREATE OR REPLACE FUNCTION public.social_execute(_action text,_payload jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_id uuid;_request uuid;_kind text;_target uuid;_entry public.social_entries;_competition public.social_entries;_owner uuid;_name text;_amount bigint;_currency text;_result jsonb;_stored public.social_requests;_hits int;_winner uuid;_submission uuid;_k text;_v jsonb;_feature text;
BEGIN
 IF _action IS NULL OR jsonb_typeof(_payload) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_payload';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(_payload) k WHERE k NOT IN('action','id','requestId','kind','targetUserId','title','body','category','language','parentId','communityId','amount','reason','startsAt','endsAt','reward','preferences','imagePath','backgroundId','role')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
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
 IF nullif(_payload->>'backgroundId','') IS NOT NULL AND (_kind<>'poem' OR _payload->>'backgroundId' NOT IN('love-rose-bokeh','love-purple-sunset','love-rose-petals','love-moonlit-romance','life-moonlit-lake','life-quiet-road','life-twilight-landscape','friends-sunset','friends-silhouettes','friends-bonfire','motivation-golden-sunrise','motivation-mountain-peak','motivation-road-to-light','sadness-rainy-window','sadness-lonely-silhouette','sadness-rain-street','nature-misty-mountains','nature-forest-light','nature-ocean-sky','social-city-lights','social-community-silhouettes','spiritual-lotus-gold','spiritual-temple-calm','spiritual-celestial-purple','general-abstract-gradient')) THEN RAISE EXCEPTION 'invalid_poetry_background';END IF;

  INSERT INTO public.social_entries(kind,title,body,author_id,author_name,status,category,language,community_id,starts_at,ends_at,reward,background_id) VALUES(_kind,coalesce(_payload->>'title',''),_payload->>'body',CASE WHEN _kind='confession' THEN NULL ELSE _uid END,CASE WHEN _kind='confession' THEN 'Anonymous' ELSE _name END,CASE WHEN _kind='confession' THEN 'pending' ELSE 'published' END,coalesce(_payload->>'category',''),coalesce(_payload->>'language',''),nullif(_payload->>'communityId','')::uuid,nullif(_payload->>'startsAt','')::timestamptz,nullif(_payload->>'endsAt','')::timestamptz,coalesce((_payload->>'reward')::int,0),CASE WHEN _kind='poem' THEN nullif(_payload->>'backgroundId','') ELSE NULL END) RETURNING id INTO _id;
  INSERT INTO public.social_entry_owners VALUES(_id,_uid);
  IF _kind='community' THEN INSERT INTO public.social_interactions(entry_id,user_id,kind) VALUES(_id,_uid,'member');END IF;
  IF _kind='announcement' THEN INSERT INTO public.social_notifications(user_id,title,body,link) SELECT p.id,coalesce(_payload->>'title','Announcement'),_payload->>'body','/social/notifications' FROM public.profiles p WHERE NOT EXISTS(SELECT 1 FROM public.social_preferences x WHERE x.user_id=p.id AND x.settings->>'announcements'='false');END IF;
 ELSIF _action IN('edit','delete') THEN
  IF NOT public.social_owns_entry(_id) THEN RAISE EXCEPTION 'not_owner';END IF;
  IF _entry.winner_id IS NOT NULL OR _entry.status='closed' THEN RAISE EXCEPTION 'settled_content';END IF;
  IF _action='delete' THEN UPDATE public.social_entries SET status='draft' WHERE id=_id;ELSE
   IF nullif(_payload->>'backgroundId','') IS NOT NULL AND (_entry.kind<>'poem' OR _payload->>'backgroundId' NOT IN('love-rose-bokeh','love-purple-sunset','love-rose-petals','love-moonlit-romance','life-moonlit-lake','life-quiet-road','life-twilight-landscape','friends-sunset','friends-silhouettes','friends-bonfire','motivation-golden-sunrise','motivation-mountain-peak','motivation-road-to-light','sadness-rainy-window','sadness-lonely-silhouette','sadness-rain-street','nature-misty-mountains','nature-forest-light','nature-ocean-sky','social-city-lights','social-community-silhouettes','spiritual-lotus-gold','spiritual-temple-calm','spiritual-celestial-purple','general-abstract-gradient')) THEN RAISE EXCEPTION 'invalid_poetry_background';END IF;
   IF _entry.kind='competition' AND EXISTS(SELECT 1 FROM public.social_entries WHERE parent_id=_id) THEN RAISE EXCEPTION 'competition_has_submissions';END IF;
   UPDATE public.social_entries SET title=coalesce(_payload->>'title',title),body=_payload->>'body',category=coalesce(_payload->>'category',category),language=coalesce(_payload->>'language',language),starts_at=coalesce(nullif(_payload->>'startsAt','')::timestamptz,starts_at),ends_at=coalesce(nullif(_payload->>'endsAt','')::timestamptz,ends_at),reward=coalesce((_payload->>'reward')::int,reward),background_id=CASE WHEN _entry.kind='poem' THEN nullif(_payload->>'backgroundId','') ELSE background_id END,status=CASE WHEN kind='confession' THEN 'pending' ELSE status END WHERE id=_id;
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
CREATE OR REPLACE FUNCTION public.social_entry_dto(e public.social_entries) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=public,pg_temp AS $$SELECT jsonb_build_object('id',e.id,'kind',e.kind,'title',e.title,'body',e.body,'authorId',CASE WHEN e.kind='confession' THEN NULL ELSE e.author_id END,'authorName',CASE WHEN e.kind='confession' THEN 'Anonymous' ELSE e.author_name END,'createdAt',e.created_at,'status',e.status,'category',e.category,'language',e.language,'communityId',e.community_id,'likes',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='like'),'comments',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='comment'),'votes',(SELECT count(*) FROM public.social_interactions WHERE entry_id=e.id AND kind='vote'),'liked',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='like' AND user_id=auth.uid()),'bookmarked',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='bookmark' AND user_id=auth.uid()),'member',EXISTS(SELECT 1 FROM public.social_interactions WHERE entry_id=e.id AND kind='member' AND user_id=auth.uid()),'voted',EXISTS(SELECT 1 FROM public.social_interactions WHERE kind='vote' AND competition_id=e.parent_id AND user_id=auth.uid()),'startsAt',e.starts_at,'endsAt',e.ends_at,'reward',e.reward,'winnerId',e.winner_id,'parentId',e.parent_id,'imagePath',e.image_path,'backgroundId',e.background_id,'owned',public.social_owns_entry(e.id))$$;
COMMIT;
