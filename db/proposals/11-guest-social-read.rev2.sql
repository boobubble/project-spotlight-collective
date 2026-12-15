-- REVIEW ONLY. Not executed. Requires the owner's separate approval before it is applied.
-- REVISION 2 of proposal 11 (supersedes 11-guest-social-read.sql; apply one of them, never both).
-- Changes from revision 1, from the review in .lovable/reviews/proposal-11-review.md:
--   1. guest_access_enabled is tested with IS NOT TRUE, so a missing settings row denies access
--      (revision 1 allowed the read when chat_settings had no row).
--   2. A guest session under an active site-wide chat ban is refused with 'restricted', matching
--      social_caller_banned() for registered users (revision 1 let banned guests keep reading).
--   3. Backslashes are stripped from the search text, so a search ending in "\" cannot raise a
--      pattern error.
-- Signature and grants are unchanged, so the existing rollback file still applies as written.
-- This revision has NOT been run anywhere, including the local disposable fixture.
-- Target: hosted project eryvhdthinvdhsbmvwyj, schema public. Additive: one new function.
--
-- Purpose: read-only Feed and Poetry for chat guests. Today social_page raises 'unauthorized'
-- without auth.uid(), and social_entry_self_visible requires auth.uid(), so guests read nothing.
--
-- Design: mirrors the Chat V5 guest pattern. The application server resolves the guest cookie to a
-- guest session id (chat_resolve_guest_session) and passes it here. EXECUTE is granted to
-- service_role only; anon and authenticated cannot call it, so no client role gains any read.
--
-- Returns only: published, top-level posts (feed) or poems (poetry) outside communities, their
-- public like/comment counts, and on a detail page that entry's comments. Never returns drafts,
-- pending or closed entries, community content, confessions, competitions, profiles,
-- notifications, ledger rows, preferences or per-caller state (liked/bookmarked/owned are false).
--
-- Not changed: any table, policy, grant, existing function, social_page, social_execute, RLS.
-- Guests still cannot write: social_execute derives identity from auth.uid(), which guests lack.

BEGIN;

CREATE FUNCTION public.social_guest_page(
  _guest_id uuid, _section text, _search text DEFAULT '', _page integer DEFAULT 0,
  _entry_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE _kind text; _needle text; _entries jsonb := '[]'; _comments jsonb := '[]'; _more boolean := false;
BEGIN
  IF _guest_id IS NULL OR _section IS NULL OR _search IS NULL OR _page IS NULL
     OR _section NOT IN ('feed', 'poetry') THEN RAISE EXCEPTION 'invalid_page'; END IF;
  IF _page < 0 OR _page > 10000 OR length(_search) > 100 THEN RAISE EXCEPTION 'unauthorized'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.chat_guest_sessions g
                 WHERE g.id = _guest_id AND g.revoked_at IS NULL AND g.expires_at > now())
     OR (SELECT s.guest_access_enabled FROM public.chat_settings s LIMIT 1) IS NOT TRUE
  THEN RAISE EXCEPTION 'unauthorized'; END IF;
  IF EXISTS (SELECT 1 FROM public.chat_restrictions r
             WHERE r.kind = 'ban' AND r.guest_session_id = _guest_id AND r.room_id IS NULL
               AND r.revoked_at IS NULL AND (r.expires_at IS NULL OR r.expires_at > now()))
  THEN RAISE EXCEPTION 'restricted'; END IF;
  IF public.social_flag(_section) IS FALSE OR public.social_flag('maintenance') IS TRUE
  THEN RAISE EXCEPTION 'feature_disabled'; END IF;

  _kind := CASE _section WHEN 'feed' THEN 'post' ELSE 'poem' END;
  _needle := '%' || replace(replace(replace(_search, E'\\', ''), '%', ''), '_', '') || '%';

  IF _entry_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.social_entries e
    WHERE e.id = _entry_id AND e.kind = _kind AND e.status = 'published'
      AND e.parent_id IS NULL AND e.community_id IS NULL)
  THEN RAISE EXCEPTION 'detail_unavailable'; END IF;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'id', t.id, 'kind', t.kind, 'title', t.title, 'body', t.body,
      'authorId', t.author_id, 'authorName', t.author_name, 'createdAt', t.created_at,
      'status', t.status, 'category', t.category, 'language', t.language, 'communityId', NULL,
      'likes', (SELECT count(*) FROM public.social_interactions i WHERE i.entry_id = t.id AND i.kind = 'like'),
      'comments', (SELECT count(*) FROM public.social_interactions i WHERE i.entry_id = t.id AND i.kind = 'comment'),
      'votes', 0, 'liked', false, 'bookmarked', false, 'member', false, 'voted', false,
      'startsAt', NULL, 'endsAt', NULL, 'reward', 0, 'winnerId', NULL, 'parentId', NULL,
      'imagePath', NULL, 'backgroundId', t.background_id, 'owned', false)
    ORDER BY t.created_at DESC, t.id), '[]'), count(*) > 30
  INTO _entries, _more
  FROM (SELECT e.* FROM public.social_entries e
        WHERE e.kind = _kind AND e.status = 'published'
          AND e.parent_id IS NULL AND e.community_id IS NULL
          AND (_entry_id IS NULL OR e.id = _entry_id)
          AND (e.title ILIKE _needle OR e.body ILIKE _needle OR e.category ILIKE _needle)
        ORDER BY e.created_at DESC, e.id
        OFFSET CASE WHEN _entry_id IS NULL THEN _page * 30 ELSE 0 END LIMIT 31) t;
  IF jsonb_array_length(_entries) > 30 THEN _entries := _entries - 30; END IF;

  IF _entry_id IS NOT NULL THEN
    SELECT coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'entryId', c.entry_id, 'parentId', c.parent_id, 'authorId', c.user_id,
        'authorName', c.author_name, 'body', c.body, 'createdAt', c.created_at)
      ORDER BY c.created_at, c.id), '[]')
    INTO _comments
    FROM (SELECT * FROM public.social_interactions
          WHERE entry_id = _entry_id AND kind = 'comment'
          ORDER BY created_at, id OFFSET _page * 30 LIMIT 31) c;
    IF jsonb_array_length(_comments) > 30 THEN _comments := _comments - 30; _more := true; END IF;
  END IF;

  RETURN jsonb_build_object('ready', true, 'message', NULL, 'entries', _entries, 'profiles', '[]'::jsonb,
    'comments', _comments, 'notifications', '[]'::jsonb, 'transactions', '[]'::jsonb,
    'stats', '{}'::jsonb, 'hasMore', _more, 'xp', 0, 'preferences', '{}'::jsonb, 'admin', false,
    'members', '[]'::jsonb, 'topics', '[]'::jsonb);
END
$function$;

REVOKE ALL ON FUNCTION public.social_guest_page(uuid, text, text, integer, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.social_guest_page(uuid, text, text, integer, uuid) TO service_role;

-- Post-check: no client role may execute the function.
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.social_guest_page(uuid, text, text, integer, uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.social_guest_page(uuid, text, text, integer, uuid)', 'EXECUTE')
  THEN RAISE EXCEPTION 'social_guest_page must not be executable by client roles'; END IF;
END $$;

COMMIT;
