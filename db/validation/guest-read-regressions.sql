-- Local disposable fixture only. Stand-ins for the two Chat V5 tables proposal 11 reads.
CREATE TABLE public.chat_guest_sessions (id uuid PRIMARY KEY, revoked_at timestamptz, expires_at timestamptz NOT NULL);
CREATE TABLE public.chat_settings (id boolean PRIMARY KEY DEFAULT true, guest_access_enabled boolean NOT NULL);
INSERT INTO public.chat_settings VALUES (true, true);
\i db/proposals/11-guest-social-read.sql
DO $$
DECLARE g uuid := gen_random_uuid(); dead uuid := gen_random_uuid(); author uuid; comm uuid := gen_random_uuid();
  pub uuid := gen_random_uuid(); r jsonb; n int := 0;
BEGIN
  author := gen_random_uuid();
  INSERT INTO public.profiles (id, display_name) VALUES (author, 'A');
  INSERT INTO public.chat_guest_sessions VALUES (g, NULL, now() + interval '1 hour'), (dead, NULL, now() - interval '1 minute');
  ALTER TABLE public.social_entries DISABLE TRIGGER USER;
  ALTER TABLE public.social_interactions DISABLE TRIGGER USER;
  INSERT INTO public.social_entries (id, kind, title, body, author_id, author_name, status, category, language, community_id)
  VALUES (pub, 'post', 'Public post', 'hello', author, 'A', 'published', 'x', 'en', NULL),
         (gen_random_uuid(), 'post', 'Draft post', 'secret', author, 'A', 'draft', 'x', 'en', NULL),
         (gen_random_uuid(), 'post', 'Pending post', 'secret', author, 'A', 'pending', 'x', 'en', NULL),
         (comm, 'community', 'Club', 'c', author, 'A', 'published', 'x', 'en', NULL),
         (gen_random_uuid(), 'poem', 'Public poem', 'verse', author, 'A', 'published', 'x', 'en', NULL),
         (gen_random_uuid(), 'confession', 'Conf', 'private', author, 'A', 'published', 'x', 'en', NULL);
  INSERT INTO public.social_entries (id, kind, title, body, author_id, author_name, status, category, language, community_id)
  VALUES (gen_random_uuid(), 'post', 'Community post', 'members', author, 'A', 'published', 'x', 'en', comm);
  INSERT INTO public.social_interactions (id, entry_id, user_id, kind, body, author_name)
  VALUES (gen_random_uuid(), pub, author, 'comment', 'nice', 'A'), (gen_random_uuid(), pub, author, 'like', '', 'A');
  ALTER TABLE public.social_entries ENABLE TRIGGER USER;
  ALTER TABLE public.social_interactions ENABLE TRIGGER USER;

  r := public.social_guest_page(g, 'feed');
  IF jsonb_array_length(r->'entries') <> 1 OR r->'entries'->0->>'title' <> 'Public post' THEN RAISE EXCEPTION 'FAILED feed list: %', r->'entries'; END IF;
  IF (r->'entries'->0->>'likes')::int <> 1 OR (r->'entries'->0->>'comments')::int <> 1 OR (r->'entries'->0->>'liked')::boolean THEN RAISE EXCEPTION 'FAILED counts'; END IF;
  n := n + 2;
  r := public.social_guest_page(g, 'poetry');
  IF jsonb_array_length(r->'entries') <> 1 OR r->'entries'->0->>'kind' <> 'poem' THEN RAISE EXCEPTION 'FAILED poetry list'; END IF; n := n + 1;
  r := public.social_guest_page(g, 'feed', '', 0, pub);
  IF jsonb_array_length(r->'comments') <> 1 THEN RAISE EXCEPTION 'FAILED detail comments'; END IF; n := n + 1;
  IF r->'profiles' <> '[]' OR r->'notifications' <> '[]' OR r->'transactions' <> '[]' OR (r->>'xp')::int <> 0 THEN RAISE EXCEPTION 'FAILED private fields'; END IF; n := n + 1;

  BEGIN PERFORM public.social_guest_page(g, 'confessions'); RAISE EXCEPTION 'FAILED: confessions readable';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'invalid_page' THEN RAISE; END IF; END; n := n + 1;
  BEGIN PERFORM public.social_guest_page(dead, 'feed'); RAISE EXCEPTION 'FAILED: expired guest read';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'unauthorized' THEN RAISE; END IF; END; n := n + 1;
  BEGIN PERFORM public.social_guest_page(gen_random_uuid(), 'feed'); RAISE EXCEPTION 'FAILED: unknown guest read';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'unauthorized' THEN RAISE; END IF; END; n := n + 1;
  BEGIN PERFORM public.social_guest_page(g, 'feed', '', 0, comm); RAISE EXCEPTION 'FAILED: community detail readable';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'detail_unavailable' THEN RAISE; END IF; END; n := n + 1;
  UPDATE public.chat_guest_sessions SET revoked_at = now() WHERE id = g;
  BEGIN PERFORM public.social_guest_page(g, 'feed'); RAISE EXCEPTION 'FAILED: revoked guest read';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'unauthorized' THEN RAISE; END IF; END; n := n + 1;
  UPDATE public.chat_guest_sessions SET revoked_at = NULL WHERE id = g;
  UPDATE public.chat_settings SET guest_access_enabled = false;
  BEGIN PERFORM public.social_guest_page(g, 'feed'); RAISE EXCEPTION 'FAILED: read with guest access off';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'unauthorized' THEN RAISE; END IF; END; n := n + 1;

  IF has_function_privilege('anon', 'public.social_guest_page(uuid,text,text,integer,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.social_guest_page(uuid,text,text,integer,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.social_guest_page(uuid,text,text,integer,uuid)', 'EXECUTE')
  THEN RAISE EXCEPTION 'FAILED grants'; END IF; n := n + 1;
  RAISE NOTICE 'PASS: % guest-read checks', n;
END $$;
\i db/proposals/rollback/11-guest-social-read.rollback.sql
DO $$BEGIN IF EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'social_guest_page') THEN RAISE EXCEPTION 'FAILED: rollback left the function'; END IF; RAISE NOTICE 'PASS: rollback removes only social_guest_page'; END$$;
