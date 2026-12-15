-- REVIEW ONLY. Not executed. Requires the owner's separate approval before it is applied.
-- Target: hosted project eryvhdthinvdhsbmvwyj, storage.objects, bucket chat-attachments.
--
-- Finding: policy "yaarzo_chat_attachment_read" has no direct auth.uid() binding.
-- Verified today (read-only): the policy's sub-select runs under the caller's row security on
-- public.chat_attachments ("Attachments follow message visibility") and public.chat_messages
-- ("Readers of a room or conversation see its messages"), so a signed-in user can already only
-- read files of messages they can read. The protection is indirect and depends on those two
-- policies never being loosened.
--
-- Change: remove the direct client read rule. The application never reads this bucket from the
-- browser client: images are delivered through getChatAttachmentUrl, which verifies room/DM/guest
-- access on the server and issues a 30-second signed link. After this change no client role can
-- read storage objects in this bucket directly; uploads are unchanged.
--
-- Not changed: the bucket, its size/type limits, the upload policy, any table, function or grant.

BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname = 'yaarzo_chat_attachment_read'
  ) THEN
    RAISE EXCEPTION 'yaarzo_chat_attachment_read not found; nothing to change';
  END IF;
END $$;

DROP POLICY yaarzo_chat_attachment_read ON storage.objects;

-- Post-check: no SELECT/ALL policy for client roles may mention this bucket any more.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND cmd IN ('SELECT', 'ALL')
      AND coalesce(qual, '') LIKE '%chat-attachments%'
  ) THEN
    RAISE EXCEPTION 'a client read policy for chat-attachments still exists';
  END IF;
END $$;

COMMIT;
