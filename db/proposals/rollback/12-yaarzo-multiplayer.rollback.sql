-- REVIEW ONLY. Non-destructive rollback: refuse if any game state/history exists.
BEGIN;
LOCK TABLE public.yaarzo_game_rooms,public.yaarzo_game_commands,public.yaarzo_game_results,public.yaarzo_game_transports IN ACCESS EXCLUSIVE MODE;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.yaarzo_game_rooms) OR EXISTS(SELECT 1 FROM public.yaarzo_game_results) OR EXISTS(SELECT 1 FROM public.yaarzo_game_commands) OR EXISTS(SELECT 1 FROM public.yaarzo_game_transports) THEN RAISE EXCEPTION 'stored_game_data_requires_separately_reviewed_archive';END IF;END $$;
DROP FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer);
DROP FUNCTION IF EXISTS private.yaarzo_game_leaderboard(text,boolean,integer);
DROP FUNCTION public.yaarzo_game_commit(uuid,integer,uuid,uuid,uuid,jsonb,jsonb);
DROP TABLE public.yaarzo_game_results,public.yaarzo_game_commands,public.yaarzo_game_transports,public.yaarzo_game_rooms;
DROP FUNCTION public.yaarzo_game_touch();
COMMIT;
