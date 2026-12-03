-- REVIEW ONLY. Requires a PRIVATE chat-attachments bucket created through the Storage API FIRST.
-- Do not execute against the current hosted project without separate approval.
-- Required native bucket settings: name=chat-attachments, public=false,
-- file_size_limit=5MB, allowed_mime_types=[image/png,image/jpeg,image/webp,image/gif].
-- These are NEW bucket-specific policies, not changes to existing policies.
BEGIN;
CREATE POLICY yaarzo_chat_attachment_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK (
 bucket_id='chat-attachments' AND name ~ ('^u/'||auth.uid()::text||'/[0-9a-f-]{36}\.(png|jpg|webp|gif)$')
);
CREATE POLICY yaarzo_chat_attachment_read ON storage.objects FOR SELECT TO authenticated USING (
 bucket_id='chat-attachments' AND EXISTS (
  SELECT 1 FROM public.chat_attachments a JOIN public.chat_messages m ON m.id=a.message_id
  WHERE a.storage_path=storage.objects.name AND m.deleted_at IS NULL
  -- Existing chat_messages and chat_attachments RLS restrict room/DM access.
 )
);
-- Intentionally NO UPDATE/DELETE or uploader-path SELECT policy.
-- Preview drafts via browser object URLs; an owner prefix must not bypass room/DM restrictions.
-- Guest retrieval stays on the existing server path with verified guest cookies.
-- Destructive draft deletion requires atomic infrastructure, not a separate association query.
COMMIT;
