-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY objects created by 04-admin-catalog.sql.
-- Run AFTER the 05 rollback script and BEFORE the 03, 02 and 01 rollback scripts:
-- this script's replay and rate-limit checks read social_requests and social_rate_windows,
-- which the 01 rollback removes.
-- DATA LOSS: yaarzo_admin_catalog_records holds every saved catalog row, including the rows
-- created by the game and live-stream configuration. Export it first; see README.md
-- "Recovery / rollback". After rollback the admin catalog screens have no data to show.
-- This script never touches chat_rooms, chat_room_members, profiles, user_roles, the app_role
-- type, Auth, Realtime or Storage.
BEGIN;
-- 1. Privileges first.
REVOKE ALL ON FUNCTION public.yaarzo_save_admin_catalog(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_save_admin_catalog(jsonb) FROM authenticated,service_role;
REVOKE ALL ON FUNCTION public.yaarzo_admin_catalog(text,text,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_admin_catalog(text,text,integer) FROM authenticated,service_role;
REVOKE ALL ON FUNCTION public.yaarzo_catalog_dto(public.yaarzo_admin_catalog_records) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_catalog_dto(public.yaarzo_admin_catalog_records) FROM authenticated,service_role;
-- 2. Trigger, then the function it calls.
DROP TRIGGER IF EXISTS yaarzo_admin_catalog_updated ON public.yaarzo_admin_catalog_records;
-- 3. Policies.
DROP POLICY IF EXISTS yaarzo_admin_catalog_read ON public.yaarzo_admin_catalog_records;
-- 4. Functions.
DROP FUNCTION IF EXISTS public.yaarzo_save_admin_catalog(jsonb);
DROP FUNCTION IF EXISTS public.yaarzo_admin_catalog(text,text,integer);
DROP FUNCTION IF EXISTS public.yaarzo_catalog_dto(public.yaarzo_admin_catalog_records);
-- 5. Table.
DROP TABLE IF EXISTS public.yaarzo_admin_catalog_records;
COMMIT;
