CREATE FUNCTION public.game_check(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF ok IS NOT TRUE THEN RAISE EXCEPTION 'FAIL %',label;END IF;RAISE NOTICE 'PASS %',label;END $$;
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES('11111111-1111-4111-8111-111111111111','Host'),('22222222-2222-4222-8222-222222222222','Friend');
INSERT INTO public.yaarzo_game_transports(user_id,transport_id) VALUES('11111111-1111-4111-8111-111111111111','33333333-3333-4333-8333-333333333333');
INSERT INTO public.yaarzo_game_rooms(id,snapshot) VALUES('44444444-4444-4444-8444-444444444444','{"id":"44444444-4444-4444-8444-444444444444","version":0,"hostId":"11111111-1111-4111-8111-111111111111","gameType":"UNO","private":true,"status":"LOBBY","matchId":null,"players":[{"id":"11111111-1111-4111-8111-111111111111","isBot":false},{"id":"22222222-2222-4222-8222-222222222222","isBot":false}]}');
SELECT public.game_check(NOT has_function_privilege('authenticated','public.yaarzo_game_commit(uuid,integer,uuid,uuid,uuid,jsonb,jsonb)','EXECUTE'),'client cannot commit');
SELECT public.game_check(NOT has_table_privilege('authenticated','public.yaarzo_game_rooms','SELECT'),'client cannot read hidden snapshot');
SELECT public.game_check((SELECT NOT prosecdef FROM pg_proc WHERE oid='public.yaarzo_game_leaderboard(text,boolean,integer)'::regprocedure),'public leaderboard wrapper is not elevated');
SELECT public.game_check(NOT has_function_privilege('anon','public.yaarzo_game_leaderboard(text,boolean,integer)','EXECUTE'),'guest cannot call leaderboard');
SELECT public.game_check((SELECT count(*)=3 FROM pg_policies WHERE tablename IN('yaarzo_game_rooms','yaarzo_game_commands','yaarzo_game_transports') AND qual='false' AND with_check='false'),'server-only tables explicitly deny browser access');
SELECT public.game_check(NOT has_table_privilege('authenticated','public.yaarzo_game_results','INSERT'),'client cannot write results');
SELECT public.game_check((SELECT count(*)=4 FROM pg_class WHERE relname IN('yaarzo_game_rooms','yaarzo_game_commands','yaarzo_game_results','yaarzo_game_transports') AND relrowsecurity),'all four tables RLS enabled');
DO $$ BEGIN
 BEGIN PERFORM public.yaarzo_game_commit('44444444-4444-4444-8444-444444444444',0,'11111111-1111-4111-8111-111111111111',gen_random_uuid(),gen_random_uuid(),(SELECT snapshot FROM public.yaarzo_game_rooms LIMIT 1),'[]');RAISE EXCEPTION 'transport check missing';EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'transport_replaced' THEN RAISE;END IF;END;
 END $$;
SELECT public.yaarzo_game_commit('44444444-4444-4444-8444-444444444444',0,'11111111-1111-4111-8111-111111111111','55555555-5555-4555-8555-555555555555','33333333-3333-4333-8333-333333333333',jsonb_set(jsonb_set((SELECT snapshot FROM public.yaarzo_game_rooms LIMIT 1),'{status}','"PLAYING"'),'{matchId}','"66666666-6666-4666-8666-666666666666"'),'[]');
SELECT public.game_check((SELECT version=1 FROM public.yaarzo_game_rooms LIMIT 1),'one acknowledged version increment');
SELECT public.yaarzo_game_commit('44444444-4444-4444-8444-444444444444',0,'11111111-1111-4111-8111-111111111111','55555555-5555-4555-8555-555555555555','33333333-3333-4333-8333-333333333333','{}','[]');
SELECT public.game_check((SELECT count(*)=1 FROM public.yaarzo_game_commands),'actor retry does not duplicate');
DO $$ BEGIN BEGIN PERFORM public.yaarzo_game_commit('44444444-4444-4444-8444-444444444444',0,'11111111-1111-4111-8111-111111111111',gen_random_uuid(),'33333333-3333-4333-8333-333333333333','{}','[]');RAISE EXCEPTION 'version check missing';EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'version_conflict' THEN RAISE;END IF;END;END $$;
SELECT public.yaarzo_game_commit('44444444-4444-4444-8444-444444444444',1,'11111111-1111-4111-8111-111111111111','77777777-7777-4777-8777-777777777777','33333333-3333-4333-8333-333333333333',jsonb_set(jsonb_set((SELECT snapshot FROM public.yaarzo_game_rooms LIMIT 1),'{status}','"ENDED"'),'{state}','{"status":"GAME_OVER","winnerId":"22222222-2222-4222-8222-222222222222"}'),'[{"user_id":"11111111-1111-4111-8111-111111111111","placement":2,"score":4,"outcome":"loss"},{"user_id":"22222222-2222-4222-8222-222222222222","placement":1,"score":0,"outcome":"win"}]');
SELECT public.game_check((SELECT count(*)=2 FROM public.yaarzo_game_results),'atomic two-player results');
SELECT public.game_check((SELECT version=2 FROM public.yaarzo_game_rooms LIMIT 1),'final state and results commit together');
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
SELECT public.game_check(public.yaarzo_game_leaderboard(NULL,false,0)#>>'{rows,0,user_id}'='22222222-2222-4222-8222-222222222222','global wins ranking');
SELECT public.game_check(jsonb_array_length(public.yaarzo_game_leaderboard(NULL,true,0)->'rows')=1,'friends excludes unrelated players');
INSERT INTO public.social_friendships VALUES('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','accepted');
SELECT public.game_check(jsonb_array_length(public.yaarzo_game_leaderboard('UNO',true,0)->'rows')=2,'accepted friends included');
SELECT public.game_check(jsonb_array_length(public.yaarzo_game_leaderboard('LUDO',false,0)->'rows')=0,'game filter excludes other games');
SELECT public.game_check(public.yaarzo_game_leaderboard(NULL,false,1)->'rows'='[]'::jsonb,'bounded next page');
SET ROLE authenticated;
SELECT public.game_check((SELECT count(*)=1 FROM public.yaarzo_game_results),'own match history RLS');
RESET ROLE;
DO $$ BEGIN BEGIN EXECUTE 'LOCK TABLE public.yaarzo_game_rooms IN ACCESS EXCLUSIVE MODE';IF EXISTS(SELECT 1 FROM public.yaarzo_game_rooms) THEN RAISE EXCEPTION 'stored_game_data_requires_separately_reviewed_archive';END IF;RAISE EXCEPTION 'rollback refused incorrectly';EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'stored_game_data_requires_separately_reviewed_archive' THEN RAISE;END IF;END;END $$;
-- Roll back the test transaction itself so the proposed empty-only rollback can be tested safely in the shell fixture separately.

ROLLBACK;
