-- Applied 2026-12-17 after Proposal 12; retained for reproducible local validation.
BEGIN;
CREATE SCHEMA private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA private TO authenticated,service_role;
ALTER FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer) SET SCHEMA private;
CREATE FUNCTION public.yaarzo_game_leaderboard(_game text DEFAULT NULL,_friends boolean DEFAULT false,_page integer DEFAULT 0) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=public,private AS $$ SELECT private.yaarzo_game_leaderboard(_game,_friends,_page); $$;
REVOKE ALL ON FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer) TO authenticated;
CREATE POLICY yaarzo_game_rooms_server_only ON public.yaarzo_game_rooms FOR ALL TO anon,authenticated USING(false) WITH CHECK(false);
CREATE POLICY yaarzo_game_commands_server_only ON public.yaarzo_game_commands FOR ALL TO anon,authenticated USING(false) WITH CHECK(false);
CREATE POLICY yaarzo_game_transports_server_only ON public.yaarzo_game_transports FOR ALL TO anon,authenticated USING(false) WITH CHECK(false);
DROP POLICY yaarzo_game_own_history ON public.yaarzo_game_results;
CREATE POLICY yaarzo_game_own_history ON public.yaarzo_game_results FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()));
COMMIT;
