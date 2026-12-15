-- REVIEW ONLY / UNAPPLIED. request6410. Requires separate owner approval.
-- Stage with two authenticated users (allowed room, unrelated private room,
-- participant DM, nonparticipant DM, blocked sender) before hosted execution.
-- Guests have no auth.uid() and must keep the V5 cookie-authorized polling path.
-- This does not modify any V5 RPC, table grant, RLS policy or trigger.
BEGIN;
DO $proposal$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    RAISE EXCEPTION 'supabase_realtime publication is absent';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.chat_messages'::regclass) THEN
    RAISE EXCEPTION 'chat_messages must have RLS enabled';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.chat_messages', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated SELECT privilege must be reviewed first';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public'
     AND tablename = 'chat_messages' AND cmd = 'SELECT' AND 'authenticated' = ANY(roles)) THEN
    RAISE EXCEPTION 'review caller-scoped chat_messages SELECT policy first';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime'
    AND schemaname = 'public' AND tablename = 'chat_messages') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_messages;
  END IF;
END;
$proposal$;
COMMIT;
