-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Restores the 02-era 5 MB / 4 image types
-- bucket limits and re-creates the 02-era upload gate.
-- Run AFTER restoring the previous application commit (the branch's application
-- layer expects the expanded contract) and BEFORE the 02 rollback script, if that
-- one is ever run.
-- DATA NOTE: files uploaded during the expanded window (video/audio/documents)
-- remain in the bucket and stay readable while associated with a live message;
-- they simply cannot be uploaded or attached again. This script never deletes
-- storage bytes.
BEGIN;
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/png','image/jpeg','image/webp','image/gif']
WHERE id = 'chat-attachments';
DROP POLICY IF EXISTS yaarzo_chat_attachment_upload ON storage.objects;
CREATE POLICY yaarzo_chat_attachment_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK (
  bucket_id = 'chat-attachments'
  AND name ~ ('^u/' || auth.uid()::text || '/[0-9a-f-]{36}\.(png|jpg|webp|gif)$')
);
COMMIT;
