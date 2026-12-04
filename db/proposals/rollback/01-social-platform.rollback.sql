-- ROLLBACK (REVIEW ONLY, NOT APPLIED). Removes ONLY objects created by 01-social-platform.sql.
-- Run AFTER the 05, 04, 03 and 02 rollback scripts: those depend on social_requests,
-- social_rate_windows and social_audit, which this script removes.
-- DATA LOSS: dropping these tables permanently deletes every social row (posts, friendships,
-- notifications, wallet and XP ledger, idempotency records, audit history). Export them first;
-- see README.md "Recovery / rollback".
-- This script never touches Chat V5 objects (chat_rooms, chat_room_members, chat_messages,
-- chat_attachments, chat_conversation_members), public.profiles, public.user_roles, the app_role
-- type, Auth, Realtime or Storage.
-- No statement uses CASCADE: each object is removed only after everything that depends on it,
-- so an unexpected dependency fails the transaction instead of silently dropping it.
BEGIN;
SET LOCAL lock_timeout='10s';
-- 1. Privileges first: no caller can reach the functions or tables while objects are removed.
REVOKE ALL ON FUNCTION public.social_page(text,text,int,text,uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_community_members(uuid,int) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_execute(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_visible_xp(uuid,timestamptz) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_entry_dto(public.social_entries) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_owns_entry(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_caller_banned() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_entry_self_visible(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_can_read_entry(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_is_community_member(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_flag(text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_touch_updated() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_validate_entry() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_validate_ledger() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.social_validate_interaction() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_configuration FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_rate_windows FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_audit FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_requests FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_ledger FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_preferences FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_notifications FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_friendships FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_community_roles FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_interactions FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_entry_owners FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON public.social_entries FROM PUBLIC,anon,authenticated,service_role;
-- 2. Policies before the helper functions they call (social_can_read_entry, social_is_community_member, current_user_has_role is preserved).
DROP POLICY IF EXISTS social_entry_read ON public.social_entries;
DROP POLICY IF EXISTS social_owner_private ON public.social_entry_owners;
DROP POLICY IF EXISTS social_interaction_read ON public.social_interactions;
DROP POLICY IF EXISTS social_community_roles_read ON public.social_community_roles;
DROP POLICY IF EXISTS social_friend_read ON public.social_friendships;
DROP POLICY IF EXISTS social_notification_read ON public.social_notifications;
DROP POLICY IF EXISTS social_preferences_read ON public.social_preferences;
DROP POLICY IF EXISTS social_ledger_read ON public.social_ledger;
DROP POLICY IF EXISTS social_request_private ON public.social_requests;
DROP POLICY IF EXISTS social_audit_admin ON public.social_audit;
DROP POLICY IF EXISTS social_rate_private ON public.social_rate_windows;
DROP POLICY IF EXISTS social_configuration_read ON public.social_configuration;
-- 3. Triggers before their trigger functions.
DROP TRIGGER IF EXISTS social_friendship_updated ON public.social_friendships;
DROP TRIGGER IF EXISTS social_preferences_updated ON public.social_preferences;
DROP TRIGGER IF EXISTS social_configuration_updated ON public.social_configuration;
DROP TRIGGER IF EXISTS social_community_role_updated ON public.social_community_roles;
DROP TRIGGER IF EXISTS social_entry_validation ON public.social_entries;
DROP TRIGGER IF EXISTS social_ledger_validation ON public.social_ledger;
DROP TRIGGER IF EXISTS social_interaction_validation ON public.social_interactions;
-- 4. Functions: callers before callees; social_entry_dto before the social_entries row type.
DROP FUNCTION IF EXISTS public.social_page(text,text,int,text,uuid,text,boolean);
DROP FUNCTION IF EXISTS public.social_community_members(uuid,int);
DROP FUNCTION IF EXISTS public.social_execute(text,jsonb);
DROP FUNCTION IF EXISTS public.social_visible_xp(uuid,timestamptz);
DROP FUNCTION IF EXISTS public.social_entry_dto(public.social_entries);
DROP FUNCTION IF EXISTS public.social_owns_entry(uuid);
DROP FUNCTION IF EXISTS public.social_caller_banned();
DROP FUNCTION IF EXISTS public.social_entry_self_visible(uuid);
DROP FUNCTION IF EXISTS public.social_can_read_entry(uuid);
DROP FUNCTION IF EXISTS public.social_is_community_member(uuid);
DROP FUNCTION IF EXISTS public.social_flag(text);
DROP FUNCTION IF EXISTS public.social_touch_updated();
DROP FUNCTION IF EXISTS public.social_validate_entry();
DROP FUNCTION IF EXISTS public.social_validate_ledger();
DROP FUNCTION IF EXISTS public.social_validate_interaction();
-- 5. Indexes.
DROP INDEX IF EXISTS public.social_entries_feed;
DROP INDEX IF EXISTS public.social_entries_parent;
DROP INDEX IF EXISTS public.social_entries_community;
DROP INDEX IF EXISTS public.social_interactions_entry;
DROP INDEX IF EXISTS public.social_notifications_owner;
DROP INDEX IF EXISTS public.social_ledger_owner;
DROP INDEX IF EXISTS public.social_unique_toggle;
DROP INDEX IF EXISTS public.social_unique_competition_vote;
DROP INDEX IF EXISTS public.social_unique_friend_pair;
-- 6. Tables in reverse foreign-key order: dependents of social_entries/social_interactions first.
DROP TABLE IF EXISTS public.social_configuration;
DROP TABLE IF EXISTS public.social_rate_windows;
DROP TABLE IF EXISTS public.social_audit;
DROP TABLE IF EXISTS public.social_requests;
DROP TABLE IF EXISTS public.social_ledger;
DROP TABLE IF EXISTS public.social_preferences;
DROP TABLE IF EXISTS public.social_notifications;
DROP TABLE IF EXISTS public.social_friendships;
DROP TABLE IF EXISTS public.social_community_roles;
DROP TABLE IF EXISTS public.social_interactions;
DROP TABLE IF EXISTS public.social_entry_owners;
DROP TABLE IF EXISTS public.social_entries;
COMMIT;
