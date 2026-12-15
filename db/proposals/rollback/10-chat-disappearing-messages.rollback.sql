-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY the objects created by
-- 10-chat-disappearing-messages.sql.
-- Run AFTER stopping the sweep schedule (pg_cron unschedule or Edge Function
-- deletion) and BEFORE rolling back the application commit that reads
-- expires_at, if that ever happens.
-- DATA NOTE: tombstoned messages (body NULL, deleted_at set) are preserved as
-- tombstones; this script does not restore their bodies or clear deleted_at.
-- Expiring again is safe because expires_at values remain on the rows.
BEGIN;
-- Only if the sweep was scheduled via pg_cron; skip silently otherwise.
DO $rb$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron')
     AND EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'chat-disappearing-sweep') THEN
    PERFORM cron.unschedule('chat-disappearing-sweep');
  END IF;
END;
$rb$;
DROP TRIGGER IF EXISTS chat_apply_disappearing_ttl_trigger ON public.chat_messages;
DROP FUNCTION IF EXISTS public.chat_apply_disappearing_ttl();
DROP FUNCTION IF EXISTS public.chat_sweep_expired_messages();
DROP FUNCTION IF EXISTS public.chat_set_disappearing_room_ttl(uuid, integer);
ALTER TABLE public.chat_messages DROP COLUMN IF EXISTS expires_at;
ALTER TABLE public.chat_rooms DROP CONSTRAINT IF EXISTS chat_rooms_ttl_allowed;
ALTER TABLE public.chat_rooms DROP COLUMN IF EXISTS disappearing_messages_seconds;
COMMIT;
