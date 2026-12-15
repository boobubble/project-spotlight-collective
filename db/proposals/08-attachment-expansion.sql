-- REVIEW ONLY. Not applied. Requires a separate, explicitly approved execution.
-- Prerequisite: the PRIVATE 'chat-attachments' bucket already exists (created in
-- the earlier bucket step). This script widens its limits and the 02-era upload
-- gate from 4 image types / 5 MB to 20 MIME types / 50 MB (video, audio,
-- documents), matching the application-layer contract in src/lib/chat/attachments.ts.
-- It changes only that bucket's settings and one policy; it creates no tables,
-- functions, grants or other objects.
-- No chat_attachments schema change is needed: attachment kind is derived from
-- the stored mime_type in the application layer.
BEGIN;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'chat-attachments') THEN
    RAISE EXCEPTION 'chat-attachments bucket does not exist; create it via the Storage API first';
  END IF;
END
$$;
-- 1. Bucket limits. The application validates the same 20 MIME types and the
-- 50 MB ceiling; the bucket enforces them at the storage boundary.
UPDATE storage.buckets
SET file_size_limit = 52428800,
    allowed_mime_types = ARRAY[
      'image/png','image/jpeg','image/webp','image/gif','image/heic','image/heif',
      'video/mp4','video/webm','video/quicktime','video/x-matroska',
      'audio/mpeg','audio/ogg','audio/webm','audio/mp4','audio/aac','audio/m4a','audio/wav',
      'application/pdf','application/zip','application/x-rar-compressed'
    ]
WHERE id = 'chat-attachments';
-- 2. Upload gate. Same shape as the 02-era policy, widened to exactly the
-- extensions attachmentPath() can produce (u/{uid}/{uuid}.{ext}).
-- The 02-era read gate is association-based and extension-agnostic; it stays.
DROP POLICY IF EXISTS yaarzo_chat_attachment_upload ON storage.objects;
CREATE POLICY yaarzo_chat_attachment_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK (
  bucket_id = 'chat-attachments'
  AND name ~ ('^u/' || auth.uid()::text || '/[0-9a-f-]{36}\.(png|jpg|webp|gif|heic|heif|mp4|webm|mov|mkv|mp3|ogg|m4a|aac|wav|pdf|zip|rar)$')
);
COMMIT;
