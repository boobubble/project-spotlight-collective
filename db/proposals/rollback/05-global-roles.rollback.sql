-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY the object created by 05-global-roles.sql.
-- Run FIRST in the rollback order: it is the only script that changes who holds a global role,
-- and the other rollbacks assume the role-management entry point is already closed.
-- DATA LOSS: none. This script does NOT delete public.user_roles and does NOT delete the
-- app_role type, so every role row that exists after rollback keeps its current value.
-- The roles granted through yaarzo_set_global_role stay granted: revoking them is a separate
-- explicit decision, because removing an admin's row can leave the platform unmanaged.
-- This script never touches chat_rooms, chat_room_members, profiles, Auth, Realtime or Storage.
BEGIN;
-- 1. Privileges first: the entry point is closed before anything else is removed.
REVOKE ALL ON FUNCTION public.yaarzo_set_global_role(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.yaarzo_set_global_role(jsonb) FROM authenticated,service_role;
-- 2. Function.
DROP FUNCTION IF EXISTS public.yaarzo_set_global_role(jsonb);
COMMIT;
