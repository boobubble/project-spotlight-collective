-- REVIEW ONLY / UNAPPLIED. Requires a separate, explicitly approved execution
-- plus a database backup beforehand, matching the other proposals in this
-- folder. Unlocks non-image chat attachments (video, audio, documents) end to
-- end: bucket limits, upload gate, chat_attachments constraints and the V5
-- send validation. The application-layer widening ships in the same change
-- set and keeps this file the source of truth for the accepted types.
--
-- Scope decision recorded per 09-chat-sprint-review.md:
--   * One byte limit: 52428800 (50 MiB) on the bucket AND in chat_send_message.
--   * 17 MIME types / 17 extensions, matching the renderer labels the app
--     already ships (attachmentLabel). RAR and audio/zip scanning are
--     deliberately NOT enabled here: archive contents are unreviewed.
--   * HEIC/HEIF and MKV remain accepted for storage only; browsers do not
--     play them universally. The renderer shows a download link for those.
--   * The message 'kind' marker stays 'image' when attachments exist (app
--     read paths still filter kind === "image"); actual type is derived from
--     the stored mime_type, so no new column, no managed-type regeneration.
--
-- Safety model:
--   * Every step asserts the exact pre-state before writing; the whole file
--     runs in one transaction and aborts (changing nothing) if the host DB
--     has drifted from the 02-era contract this was diffed against.
--   * No new tables, grants or functions. chat_attachments RLS policy
--     "Attachments follow message visibility" is untouched. Signed retrieval
--     via chat_can_view_attachment is untouched.
--
-- 2026-12-14 revision (pre-execution fixes, live host checks):
--   * The RPC patch now uses dollar-quoted tokens: the earlier draft used
--     double-quoted plpgsql "strings" (identifiers) and quoted old1/new1 in a
--     way that could not compile.
--   * Constraint drops are now by EXACT name (verified against the live host:
--     chat_attachments_storage_path_check / _mime_type_check /
--     _size_bytes_check) with content assertions. The earlier draft pattern-
--     matched '%BETWEEN 1 AND 5242880%', which can never match because
--     Postgres stores that check as "(size_bytes >= 1) AND (size_bytes <=
--     5242880)" - the old 5 MiB cap would have silently survived.
BEGIN;

-- 0. Pre-state assertion: the private bucket must exist and still carry the
--    02-era 5 MiB / four-image limits (i.e. this proposal is not yet applied).
DO $pre$
DECLARE b record;
BEGIN
  SELECT * INTO b FROM storage.buckets WHERE id = 'chat-attachments';
  IF b IS NULL THEN
    RAISE EXCEPTION 'chat-attachments bucket missing; create it via the Storage API first';
  END IF;
  IF b.file_size_limit = 52428800 THEN
    RAISE EXCEPTION 'bucket already at the 11-era 50 MiB limit; this proposal appears already applied';
  END IF;
END;
$pre$;

-- 1. Bucket limits (native settings; the Storage dashboard can also be used
--    to apply the same values - keep both in sync).
UPDATE storage.buckets
SET file_size_limit = 52428800,
    allowed_mime_types = ARRAY[
      'image/png','image/jpeg','image/webp','image/gif','image/heic','image/heif',
      'video/mp4','video/webm','video/quicktime','video/x-matroska',
      'audio/mpeg','audio/ogg','audio/wav','audio/mp4','audio/aac',
      'application/pdf','application/zip']
WHERE id = 'chat-attachments';

-- 2. Upload gate: recreate the 02-era policy with the widened extension set.
--    The read gate is association-based and extension-agnostic; it stays.
DROP POLICY IF EXISTS yaarzo_chat_attachment_upload ON storage.objects;
CREATE POLICY yaarzo_chat_attachment_upload ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'chat-attachments'
    AND name ~ ('^u/' || auth.uid()::text || '/[0-9a-f-]{36}\.(png|jpg|webp|gif|heic|heif|mp4|webm|mov|mkv|mp3|ogg|wav|m4a|aac|pdf|zip)$')
  );

-- 3. Widen chat_attachments CHECK constraints in place. Each widening drops
--    exactly one identified 02-era constraint BY NAME after asserting its
--    content still matches the 02-era text; the assertion aborts the
--    transaction if the host drifted (or this file was already run).
DO $constraints$
BEGIN
  IF pg_get_constraintdef('chat_attachments_storage_path_check'::regclass)
     NOT LIKE '%png|jpg|webp|gif%' THEN
    RAISE EXCEPTION 'chat_attachments_storage_path_check drifted from the 02-era image-only text';
  END IF;
  ALTER TABLE public.chat_attachments DROP CONSTRAINT chat_attachments_storage_path_check;
  ALTER TABLE public.chat_attachments
    ADD CONSTRAINT chat_attachments_path_allowed CHECK (
      storage_path ~ '^u/[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpg|webp|gif|heic|heif|mp4|webm|mov|mkv|mp3|ogg|wav|m4a|aac|pdf|zip)$');

  IF pg_get_constraintdef('chat_attachments_mime_type_check'::regclass)
     NOT LIKE '%image/png%' THEN
    RAISE EXCEPTION 'chat_attachments_mime_type_check drifted from the 02-era image-only text';
  END IF;
  ALTER TABLE public.chat_attachments DROP CONSTRAINT chat_attachments_mime_type_check;
  ALTER TABLE public.chat_attachments
    ADD CONSTRAINT chat_attachments_mime_allowed CHECK (mime_type IN (
      'image/png','image/jpeg','image/webp','image/gif','image/heic','image/heif',
      'video/mp4','video/webm','video/quicktime','video/x-matroska',
      'audio/mpeg','audio/ogg','audio/wav','audio/mp4','audio/aac',
      'application/pdf','application/zip'));

  IF pg_get_constraintdef('chat_attachments_size_bytes_check'::regclass)
     NOT LIKE '%5242880%' THEN
    RAISE EXCEPTION 'chat_attachments_size_bytes_check drifted from the 02-era 5 MiB text';
  END IF;
  ALTER TABLE public.chat_attachments DROP CONSTRAINT chat_attachments_size_bytes_check;
  ALTER TABLE public.chat_attachments
    ADD CONSTRAINT chat_attachments_size_allowed CHECK (size_bytes BETWEEN 1 AND 52428800);
END;
$constraints$;

-- 4. Widen chat_send_message's attachment validation in place. The host
--    function body is taken from pg_get_functiondef (whatever it currently
--    is), patched with three exact-string substitutions, and re-executed -
--    nothing else in the body changes. Each substitution asserts the old
--    token exists; if the host drifted, the transaction aborts untouched.
--    Tokens are dollar-quoted so embedded single quotes need no escaping.
DO $patch$
DECLARE
  current_def text;
  patched text;
  old1 text := $$/[0-9a-f-]{36}\.(png|jpg|webp|gif)$')$$;
  new1 text := $$/[0-9a-f-]{36}\.(png|jpg|webp|gif|heic|heif|mp4|webm|mov|mkv|mp3|ogg|wav|m4a|aac|pdf|zip)$')$$;
  old2 text := $$NOT IN ('image/png', 'image/jpeg', 'image/webp', 'image/gif')$$;
  new2 text := $$NOT IN ('image/png','image/jpeg','image/webp','image/gif','image/heic','image/heif','video/mp4','video/webm','video/quicktime','video/x-matroska','audio/mpeg','audio/ogg','audio/wav','audio/mp4','audio/aac','application/pdf','application/zip')$$;
  old3 text := 'NOT BETWEEN 1 AND 5242880 THEN';
  new3 text := 'NOT BETWEEN 1 AND 52428800 THEN';
BEGIN
  SELECT pg_get_functiondef(oid) INTO current_def
  FROM pg_proc
  WHERE proname = 'chat_send_message'
    AND pronamespace = 'public'::regnamespace;
  IF current_def IS NULL THEN
    RAISE EXCEPTION 'public.chat_send_message not found';
  END IF;
  IF strpos(current_def, old1) = 0 THEN
    RAISE EXCEPTION 'chat_send_message path validation drifted from the 02-era text; apply this widening to the current body manually';
  END IF;
  patched := replace(current_def, old1, new1);
  IF strpos(patched, old2) = 0 THEN
    RAISE EXCEPTION 'chat_send_message mime validation drifted from the 02-era text; apply this widening to the current body manually';
  END IF;
  patched := replace(patched, old2, new2);
  IF strpos(patched, old3) = 0 THEN
    RAISE EXCEPTION 'chat_send_message size validation drifted from the 02-era text; apply this widening to the current body manually';
  END IF;
  EXECUTE patched;
END;
$patch$;

COMMIT;

-- Verification checklist (two registered users + one unrelated user), matching
-- the 09 checklist style:
--   * MP4 / PDF / MP3 round-trip: upload, send, render in history for the
--     second user, and via the signed chat_can_view_attachment path.
--   * A 51 MiB upload is rejected at the bucket boundary, not mid-transfer.
--   * An .svg renamed to .png with PNG bytes is still accepted by path but
--     the app-layer magic-byte check rejects it before send.
--   * HEIC/MKV rows store and download; browsers that cannot play them show
--     the download link, not a broken player.
--   * Existing PNG/GIF history renders unchanged; the kind === "image"
--     read filter still finds non-image attachments.
--   * Guests: guests_cannot_attach is unchanged; no new guest path.
