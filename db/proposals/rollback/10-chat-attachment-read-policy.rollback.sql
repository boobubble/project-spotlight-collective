-- REVIEW ONLY. Restores the read policy exactly as it existed on 2026-12-15.
BEGIN;
CREATE POLICY yaarzo_chat_attachment_read ON storage.objects FOR SELECT TO authenticated USING (
  bucket_id = 'chat-attachments' AND EXISTS (
    SELECT 1 FROM public.chat_attachments a
    JOIN public.chat_messages m ON m.id = a.message_id
    WHERE a.storage_path = storage.objects.name AND m.deleted_at IS NULL
  )
);
COMMIT;
