-- Proposal 12, revision 1. REVIEW ONLY. Never executed by application startup.
BEGIN;
CREATE TABLE public.yaarzo_game_rooms(id uuid PRIMARY KEY,version integer NOT NULL DEFAULT 0 CHECK(version>=0),snapshot jsonb NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now());
GRANT ALL ON public.yaarzo_game_rooms TO service_role;
ALTER TABLE public.yaarzo_game_rooms ENABLE ROW LEVEL SECURITY;
-- No browser policy: snapshots include private cards, RNG and hashed invitations.
CREATE INDEX yaarzo_game_lobbies ON public.yaarzo_game_rooms((snapshot->>'private'),(snapshot->>'status'),updated_at DESC);
CREATE TABLE public.yaarzo_game_commands(room_id uuid NOT NULL REFERENCES public.yaarzo_game_rooms(id),actor_id uuid NOT NULL REFERENCES public.profiles(id),request_id uuid NOT NULL,snapshot jsonb NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(room_id,actor_id,request_id));
GRANT ALL ON public.yaarzo_game_commands TO service_role;
ALTER TABLE public.yaarzo_game_commands ENABLE ROW LEVEL SECURITY;
CREATE INDEX yaarzo_game_command_actor ON public.yaarzo_game_commands(actor_id);
CREATE TABLE public.yaarzo_game_results(match_id uuid NOT NULL,room_id uuid NOT NULL REFERENCES public.yaarzo_game_rooms(id),user_id uuid NOT NULL REFERENCES public.profiles(id),game_type text NOT NULL CHECK(game_type IN('LUDO','UNO','MONOPOLY','SNAKES_LADDERS')),placement integer NOT NULL CHECK(placement BETWEEN 1 AND 6),score integer NOT NULL,outcome text NOT NULL CHECK(outcome IN('win','loss','draw')),completed_at timestamptz NOT NULL DEFAULT now(),created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(match_id,user_id));
GRANT SELECT ON public.yaarzo_game_results TO authenticated;
GRANT ALL ON public.yaarzo_game_results TO service_role;
ALTER TABLE public.yaarzo_game_results ENABLE ROW LEVEL SECURITY;
CREATE POLICY yaarzo_game_own_history ON public.yaarzo_game_results FOR SELECT TO authenticated USING(user_id=auth.uid());
CREATE INDEX yaarzo_game_history ON public.yaarzo_game_results(user_id,completed_at DESC);
CREATE INDEX yaarzo_game_result_room ON public.yaarzo_game_results(room_id);
CREATE INDEX yaarzo_game_result_type ON public.yaarzo_game_results(game_type,user_id);
CREATE TABLE public.yaarzo_game_transports(user_id uuid PRIMARY KEY REFERENCES public.profiles(id),transport_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now());
GRANT ALL ON public.yaarzo_game_transports TO service_role;
ALTER TABLE public.yaarzo_game_transports ENABLE ROW LEVEL SECURITY;
CREATE FUNCTION public.yaarzo_game_touch() RETURNS trigger LANGUAGE plpgsql SET search_path=public AS $$ BEGIN NEW.updated_at=now();RETURN NEW;END $$;
CREATE TRIGGER yaarzo_game_room_touch BEFORE UPDATE ON public.yaarzo_game_rooms FOR EACH ROW EXECUTE FUNCTION public.yaarzo_game_touch();
CREATE TRIGGER yaarzo_game_transport_touch BEFORE UPDATE ON public.yaarzo_game_transports FOR EACH ROW EXECUTE FUNCTION public.yaarzo_game_touch();
CREATE FUNCTION public.yaarzo_game_commit(_room uuid,_version integer,_actor uuid,_request uuid,_transport uuid,_snapshot jsonb,_results jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE oldrow public.yaarzo_game_rooms; prior jsonb; nextrow jsonb; r jsonb; match uuid;
BEGIN
 PERFORM 1 FROM public.yaarzo_game_transports WHERE user_id=_actor AND transport_id=_transport FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'transport_replaced';END IF;
 SELECT * INTO oldrow FROM public.yaarzo_game_rooms WHERE id=_room FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'room_unavailable';END IF;
 SELECT snapshot INTO prior FROM public.yaarzo_game_commands WHERE room_id=_room AND actor_id=_actor AND request_id=_request;
 IF FOUND THEN RETURN prior;END IF;
 IF oldrow.version<>_version THEN RAISE EXCEPTION 'version_conflict';END IF;
 IF oldrow.snapshot->>'status'='ENDED' THEN RAISE EXCEPTION 'match_immutable';END IF;
 IF _snapshot->>'id' IS DISTINCT FROM _room::text OR _snapshot->>'hostId' IS DISTINCT FROM oldrow.snapshot->>'hostId' OR _snapshot->>'gameType' IS DISTINCT FROM oldrow.snapshot->>'gameType' OR _snapshot->>'private' IS DISTINCT FROM oldrow.snapshot->>'private' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(_snapshot->'players') p WHERE p->>'id'=_actor::text AND p->>'isBot'='false') THEN RAISE EXCEPTION 'invalid_snapshot';END IF;
 IF oldrow.snapshot->>'matchId' IS NOT NULL AND _snapshot->>'matchId' IS DISTINCT FROM oldrow.snapshot->>'matchId' THEN RAISE EXCEPTION 'match_identity_changed';END IF;
 nextrow=jsonb_set(_snapshot,'{version}',to_jsonb(_version+1));
 IF nextrow->>'status'='ENDED' THEN
  match=(nextrow->>'matchId')::uuid;
  IF match IS NULL OR nextrow#>>'{state,status}' IS DISTINCT FROM 'GAME_OVER' OR jsonb_array_length(_results)<>(SELECT count(*) FROM jsonb_array_elements(nextrow->'players') p WHERE p->>'isBot'='false') THEN RAISE EXCEPTION 'invalid_results';END IF;
  FOR r IN SELECT * FROM jsonb_array_elements(_results) LOOP
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(nextrow->'players') p WHERE p->>'id'=r->>'user_id' AND p->>'isBot'='false') OR r->>'outcome' IS DISTINCT FROM (CASE WHEN nextrow#>>'{state,winnerId}' IS NULL THEN 'draw' WHEN nextrow#>>'{state,winnerId}'=r->>'user_id' THEN 'win' ELSE 'loss' END) THEN RAISE EXCEPTION 'invalid_result_player';END IF;
   INSERT INTO public.yaarzo_game_results(match_id,room_id,user_id,game_type,placement,score,outcome) VALUES(match,_room,(r->>'user_id')::uuid,nextrow->>'gameType',(r->>'placement')::integer,(r->>'score')::integer,r->>'outcome');
  END LOOP;
 ELSIF jsonb_array_length(_results)<>0 THEN RAISE EXCEPTION 'premature_results';END IF;
 UPDATE public.yaarzo_game_rooms SET version=_version+1,snapshot=nextrow WHERE id=_room;
 INSERT INTO public.yaarzo_game_commands(room_id,actor_id,request_id,snapshot) VALUES(_room,_actor,_request,nextrow);
 RETURN nextrow;
END $$;
REVOKE ALL ON FUNCTION public.yaarzo_game_commit(uuid,integer,uuid,uuid,uuid,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.yaarzo_game_commit(uuid,integer,uuid,uuid,uuid,jsonb,jsonb) TO service_role;
CREATE FUNCTION public.yaarzo_game_leaderboard(_game text DEFAULT NULL,_friends boolean DEFAULT false,_page integer DEFAULT 0) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE uid uuid=auth.uid(); output jsonb;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'authentication_required';END IF;
 IF _page<0 OR _page>1000 OR (_game IS NOT NULL AND _game NOT IN('LUDO','UNO','MONOPOLY','SNAKES_LADDERS')) THEN RAISE EXCEPTION 'invalid_filter';END IF;
 WITH totals AS (SELECT user_id,count(*)::integer played,count(*) FILTER(WHERE outcome='win')::integer wins,count(*) FILTER(WHERE outcome='loss')::integer losses,count(*) FILTER(WHERE outcome='draw')::integer draws FROM public.yaarzo_game_results WHERE (_game IS NULL OR game_type=_game) AND (NOT _friends OR user_id=uid OR EXISTS(SELECT 1 FROM public.social_friendships f WHERE status='accepted' AND ((requester_id=uid AND recipient_id=user_id) OR(recipient_id=uid AND requester_id=user_id)))) GROUP BY user_id), ranked AS(SELECT t.*,row_number() OVER(ORDER BY wins DESC,played ASC,user_id)::integer rank,coalesce(p.display_name,'Yaarzo member') name FROM totals t JOIN public.profiles p ON p.id=t.user_id), paged AS(SELECT * FROM ranked ORDER BY rank OFFSET _page*30 LIMIT 31)
 SELECT jsonb_build_object('rows',coalesce((SELECT jsonb_agg(to_jsonb(p) ORDER BY rank) FROM(SELECT * FROM paged ORDER BY rank LIMIT 30)p),'[]'::jsonb),'hasMore',(SELECT count(*)>30 FROM paged),'own',(SELECT to_jsonb(r) FROM ranked r WHERE user_id=uid)) INTO output;
 RETURN output;
END $$;
REVOKE ALL ON FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.yaarzo_game_leaderboard(text,boolean,integer) TO authenticated;
REVOKE ALL ON FUNCTION public.yaarzo_game_touch() FROM PUBLIC,anon,authenticated;
COMMIT;
