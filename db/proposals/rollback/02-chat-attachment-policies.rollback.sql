-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY the storage policies added by
-- 02-chat-attachment-policies.sql.
-- Run AFTER the 05, 04 and 03 rollback scripts and BEFORE the 01 rollback script.
-- DATA LOSS: this script does NOT delete the chat-attachments bucket and does NOT delete any
-- uploaded image. Attachment bytes stay in place so a re-applied policy set can read them again;
-- deleting the bucket or its objects is a separate, explicitly approved Storage decision.
-- This script never touches Chat V5 objects, profiles, user_roles, Auth, Realtime or other buckets.
BEGIN;
-- 1. Privileges: the upload gate function must not stay callable once its policies are gone.
REVOKE ALL ON FUNCTION public.yaarzo_can_upload_chat_attachment() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_can_upload_chat_attachment() FROM authenticated,service_role;
-- 2. Policies.
DROP POLICY IF EXISTS yaarzo_chat_attachment_upload ON storage.objects;
DROP POLICY IF EXISTS yaarzo_chat_attachment_read ON storage.objects;
-- 3. Function.
DROP FUNCTION IF EXISTS public.yaarzo_can_upload_chat_attachment();
COMMIT;
