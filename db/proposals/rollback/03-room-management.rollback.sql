-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY objects created by 03-room-management.sql.
-- Run AFTER the 05 and 04 rollback scripts and BEFORE the 02 and 01 rollback scripts:
-- this script's idempotency and rate-limit checks read social_requests and social_rate_windows,
-- which the 01 rollback removes.
-- DATA LOSS: yaarzo_room_audit holds the room-management history. Export it first; see
-- README.md "Recovery / rollback". The audit rows are the only record of past room transfers.
-- This script never touches chat_rooms, chat_room_members, chat_messages, profiles, user_roles,
-- Auth, Realtime or Storage. Rolling back does NOT undo room changes already made: a room whose
-- owner was transferred stays with that owner until someone transfers it again.
BEGIN;
-- 1. Privileges first.
REVOKE ALL ON FUNCTION public.yaarzo_manage_room(text,jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_manage_room(text,jsonb) FROM authenticated,service_role;
-- 2. Policies.
DROP POLICY IF EXISTS yaarzo_room_audit_read ON public.yaarzo_room_audit;
-- 3. Indexes.
DROP INDEX IF EXISTS public.yaarzo_room_audit_room;
DROP INDEX IF EXISTS public.yaarzo_room_audit_request;
-- 4. Function.
DROP FUNCTION IF EXISTS public.yaarzo_manage_room(text,jsonb);
-- 5. Table.
DROP TABLE IF EXISTS public.yaarzo_room_audit;
COMMIT;
