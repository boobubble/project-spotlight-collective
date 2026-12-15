-- REVIEW ONLY / UNAPPLIED. Requires separate owner approval and a database backup
-- taken beforehand, matching the other proposals in this folder.
--
-- Adds optional room-scoped disappearing messages on top of the existing
-- chat V5 tombstone model:
--   1. chat_rooms.disappearing_messages_seconds -- nullable TTL; CHECK-restricted
--      to 3,600 / 86,400 / 604,800 / 2,592,000 seconds. NULL means off.
--      DMs (chat_conversations) never carry a TTL.
--   2. chat_messages.expires_at -- immutable snapshot taken at send time.
--      Existing messages are not backfilled; changing a room's TTL does not
--      retroactively alter already-sent messages.
--   3. A partial index on expires_at so the sweep never scans full history.
--   4. chat_sweep_expired_messages() -- service-role-only batch that soft-removes
--      expired messages with the existing tombstone model (body = NULL,
--      deleted_at set). No hard DELETE anywhere: reply references, reactions,
--      reconciliations and seq stay intact.
--   5. chat_set_disappearing_room_ttl() -- caller-authorized owner/admin setter.
--
-- This file is additive: it creates new columns, two new functions and one
-- INSERT trigger. It does not modify V5 RPCs, existing grants, existing RLS
-- policies or the 09 publication change. After this proposal ships, expired
-- attachments stop resolving because the 02-era attachment read policy
-- already requires the parent message to have deleted_at IS NULL.
BEGIN;

-- 1. Room-level TTL with trigger-validated allowed values.
ALTER TABLE public.chat_rooms
  ADD COLUMN IF NOT EXISTS disappearing_messages_seconds integer;
ALTER TABLE public.chat_rooms DROP CONSTRAINT IF EXISTS chat_rooms_ttl_allowed;
ALTER TABLE public.chat_rooms
  ADD CONSTRAINT chat_rooms_ttl_allowed
  CHECK (disappearing_messages_seconds IS NULL
       OR disappearing_messages_seconds IN (3600, 86400, 604800, 2592000));

-- 2. Per-message immutable expiry snapshot.
ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS expires_at timestamptz;

-- 2b. Index so the sweep scans only expirable rows, not the full history.
CREATE INDEX IF NOT EXISTS chat_messages_expiry_idx
  ON public.chat_messages (expires_at)
  WHERE expires_at IS NOT NULL;

-- 3. On insert, snapshot the room TTL in effect at send time.
CREATE OR REPLACE FUNCTION public.chat_apply_disappearing_ttl()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
AS $body$
DECLARE
  ttl_seconds integer;
BEGIN
  IF NEW.id IS NULL OR NEW.room_id IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT disappearing_messages_seconds INTO ttl_seconds
  FROM public.chat_rooms
  WHERE id = NEW.room_id;
  IF ttl_seconds IS NOT NULL THEN
    UPDATE public.chat_messages
    SET expires_at = now() + make_interval(secs => ttl_seconds)
    WHERE id = NEW.id;
  END IF;
  RETURN NULL;
END;
$body$;
DROP TRIGGER IF EXISTS chat_apply_disappearing_ttl_trigger ON public.chat_messages;
CREATE TRIGGER chat_apply_disappearing_ttl_trigger
  AFTER INSERT ON public.chat_messages
  FOR EACH ROW
  WHEN (NEW.room_id IS NOT NULL)
  EXECUTE FUNCTION public.chat_apply_disappearing_ttl();

-- 4. Service-role-only sweep. Batch-limited so idle rooms are covered on a
-- schedule (every five minutes is recommended) without long transactions.
CREATE OR REPLACE FUNCTION public.chat_sweep_expired_messages()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $body$
DECLARE
  swept integer;
BEGIN
  WITH candidates AS (
    SELECT id
    FROM public.chat_messages
    WHERE expires_at IS NOT NULL
      AND expires_at <= now()
      AND deleted_at IS NULL
    ORDER BY expires_at
    LIMIT 5000
  )
  UPDATE public.chat_messages m
  SET body = NULL,
      deleted_at = now()
  FROM candidates c
  WHERE m.id = c.id;
  GET DIAGNOSTICS swept = ROW_COUNT;
  RETURN swept;
END;
$body$;
REVOKE EXECUTE ON FUNCTION public.chat_sweep_expired_messages() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.chat_sweep_expired_messages() FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.chat_sweep_expired_messages() TO service_role;

-- 5. Caller-authorized owner/admin setter. DMs are not rooms and never get
-- a TTL. The caller's own row lock serializes concurrent settings writes.
CREATE OR REPLACE FUNCTION public.chat_set_disappearing_room_ttl(
  _room_id uuid,
  _seconds integer DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $body$
DECLARE
  room public.chat_rooms;
  is_admin boolean;
BEGIN
  IF _seconds IS NOT NULL AND _seconds NOT IN (3600, 86400, 604800, 2592000) THEN
    RAISE EXCEPTION 'invalid_ttl' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO room FROM public.chat_rooms WHERE id = _room_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF room.owner_id IS DISTINCT FROM auth.uid() THEN
    SELECT COALESCE(MAX(r.role = 'admin'), false) INTO is_admin
    FROM public.user_roles r
    WHERE r.user_id = auth.uid();
    IF NOT is_admin THEN
      RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
    END IF;
  END IF;
  UPDATE public.chat_rooms
  SET disappearing_messages_seconds = _seconds
  WHERE id = _room_id;
  -- chat_rooms already carries an AFTER UPDATE trigger that stamps updated_at.
END;
$body$;
REVOKE EXECUTE ON FUNCTION public.chat_set_disappearing_room_ttl() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.chat_set_disappearing_room_ttl() FROM anon, service_role;
GRANT EXECUTE ON FUNCTION public.chat_set_disappearing_room_ttl() TO authenticated;

COMMIT;

-- Scheduling (choose one, both review-only):
-- (a) pg_cron, if enabled in the project:
--     SELECT cron.schedule('chat-disappearing-sweep',
--       '*/5 * * * *', $sweep$CALL public.chat_sweep_expired_messages()$sweep$);
-- (b) Supabase Edge Function on a 5-minute cron calling
--     public.chat_sweep_expired_messages() via the service-role client.
--
-- Verification checklist before marking complete:
--  * Sender in a TTL room: message tombstones after the TTL elapses in every
--    read path (history, id lookup, reactions, replies, search, guests).
--  * Changing a room TTL does not alter already-sent messages.
--  * A DM never exposes or accepts a TTL.
--  * Sweeps on idle rooms tombstone without any new sends.
--  * Expired attachments no longer resolve; signed URLs issued before
--    expiry remain valid only up to their existing short lifetime.
--  * Concurrent setter calls serialize; non-owner non-admin calls fail.
