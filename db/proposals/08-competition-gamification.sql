-- REVIEW ONLY. Not applied to any hosted project. Requires proposal 01 (social platform).
-- Additive: three new tables, five new functions, two triggers. No existing function, table
-- definition, policy or grant is replaced. XP is the only currency; no coins, wallet or games.
--
-- What it enables
--  * Per-competition settings chosen by administrators (entry type, participant cap, XP rewards,
--    featured flag, rules). XP amounts are read from this table, never from the caller.
--  * XP for an accepted entry, exactly once per user per competition (ledger event_key).
--  * Manual winner selection for 1st-3rd place by administrators, finalized exactly once,
--    winner XP written to the existing audited social_ledger.
--  * Badges earned from validated conditions, streaks and missions derived from real records.
--  * Caller-scoped progress and public results reads.
BEGIN;
SET LOCAL lock_timeout = '10s';

CREATE TABLE public.social_competition_settings(
 competition_id uuid PRIMARY KEY REFERENCES public.social_entries(id) ON DELETE CASCADE,
 entry_type text NOT NULL DEFAULT 'text' CHECK(entry_type IN('text','poem')),
 rules text NOT NULL DEFAULT '' CHECK(length(rules)<=2000),
 max_participants integer CHECK(max_participants BETWEEN 1 AND 100000),
 winner_count integer NOT NULL DEFAULT 3 CHECK(winner_count BETWEEN 1 AND 3),
 entry_xp integer NOT NULL DEFAULT 250 CHECK(entry_xp BETWEEN 0 AND 10000),
 first_xp integer NOT NULL DEFAULT 5000 CHECK(first_xp BETWEEN 0 AND 100000),
 second_xp integer NOT NULL DEFAULT 3000 CHECK(second_xp BETWEEN 0 AND 100000),
 third_xp integer NOT NULL DEFAULT 2000 CHECK(third_xp BETWEEN 0 AND 100000),
 likes_mission_xp integer NOT NULL DEFAULT 300 CHECK(likes_mission_xp BETWEEN 0 AND 10000),
 featured boolean NOT NULL DEFAULT false,
 updated_at timestamptz NOT NULL DEFAULT now(),
 updated_by uuid REFERENCES public.profiles(id));
GRANT SELECT ON public.social_competition_settings TO authenticated;
GRANT ALL ON public.social_competition_settings TO service_role;
ALTER TABLE public.social_competition_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_competition_settings_read ON public.social_competition_settings FOR SELECT TO authenticated USING(public.social_can_read_entry(competition_id));

CREATE TABLE public.social_competition_results(
 competition_id uuid NOT NULL REFERENCES public.social_entries(id),
 place integer NOT NULL CHECK(place BETWEEN 1 AND 3),
 submission_id uuid NOT NULL REFERENCES public.social_entries(id),
 user_id uuid NOT NULL REFERENCES public.profiles(id),
 awarded_xp integer NOT NULL CHECK(awarded_xp>=0),
 finalized_by uuid NOT NULL REFERENCES public.profiles(id),
 finalized_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(competition_id,place),
 UNIQUE(competition_id,user_id),
 UNIQUE(submission_id));
CREATE INDEX social_competition_results_user ON public.social_competition_results(user_id);
GRANT SELECT ON public.social_competition_results TO authenticated;
GRANT ALL ON public.social_competition_results TO service_role;
ALTER TABLE public.social_competition_results ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_competition_results_read ON public.social_competition_results FOR SELECT TO authenticated USING(public.social_can_read_entry(competition_id));

CREATE TABLE public.social_user_badges(
 user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 badge text NOT NULL CHECK(badge IN('first-entry','rising-creator','poetry-master','storyteller','competition-champion','three-time-winner','seven-day-streak','community-favourite')),
 earned_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(user_id,badge));
GRANT SELECT ON public.social_user_badges TO authenticated;
GRANT ALL ON public.social_user_badges TO service_role;
ALTER TABLE public.social_user_badges ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_user_badges_read ON public.social_user_badges FOR SELECT TO authenticated USING(user_id=auth.uid());

-- Internal: consecutive-day streak of competition entries (UTC days). Same-day repeats count once.
CREATE FUNCTION public.social_competition_streak(_user uuid) RETURNS TABLE(current_streak integer,best_streak integer) LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
 WITH days AS(SELECT DISTINCT (e.created_at AT TIME ZONE 'UTC')::date d FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE o.user_id=_user),
 runs AS(SELECT d,d-(row_number() OVER(ORDER BY d))::int g FROM days),
 islands AS(SELECT max(d) last_day,count(*)::int len FROM runs GROUP BY g)
 SELECT coalesce((SELECT len FROM islands WHERE last_day>=(now() AT TIME ZONE 'UTC')::date-1 ORDER BY last_day DESC LIMIT 1),0),coalesce((SELECT max(len) FROM islands),0)$$;
REVOKE ALL ON FUNCTION public.social_competition_streak(uuid) FROM PUBLIC,anon,authenticated;

-- Internal: grants every badge whose validated condition currently holds. Idempotent.
CREATE FUNCTION public.social_award_badges(_user uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _entries int;_poems int;_stories int;_firsts int;_best int;_fav boolean;
BEGIN
 SELECT count(*),count(*) FILTER(WHERE c.category ~* 'poe|shay'),count(*) FILTER(WHERE c.category ~* 'story') INTO _entries,_poems,_stories FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE o.user_id=_user;
 SELECT count(*) INTO _firsts FROM public.social_competition_results WHERE user_id=_user AND place=1;
 SELECT best_streak INTO _best FROM public.social_competition_streak(_user);
 _fav:=EXISTS(SELECT 1 FROM public.social_ledger WHERE event_key='competition_likes10:'||_user);
 INSERT INTO public.social_user_badges(user_id,badge)
  SELECT _user,b FROM (VALUES('first-entry',_entries>=1),('rising-creator',_entries>=3),('poetry-master',_poems>=5),('storyteller',_stories>=3),('competition-champion',_firsts>=1),('three-time-winner',_firsts>=3),('seven-day-streak',_best>=7),('community-favourite',_fav)) v(b,ok) WHERE ok
  ON CONFLICT DO NOTHING;
END$$;
REVOKE ALL ON FUNCTION public.social_award_badges(uuid) FROM PUBLIC,anon,authenticated;

-- Entry accepted by social_execute('submit'): enforce the cap, award entry XP once, refresh badges.
CREATE FUNCTION public.social_competition_on_entry() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _s public.social_competition_settings;_xp int;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.social_entries c JOIN public.social_entries e ON e.parent_id=c.id WHERE e.id=NEW.entry_id AND c.kind='competition') THEN RETURN NEW;END IF;
 SELECT s.* INTO _s FROM public.social_competition_settings s JOIN public.social_entries e ON e.parent_id=s.competition_id WHERE e.id=NEW.entry_id;
 IF _s.max_participants IS NOT NULL AND (SELECT count(*) FROM public.social_entries e WHERE e.parent_id=_s.competition_id)>_s.max_participants THEN RAISE EXCEPTION 'competition_full';END IF;
 _xp:=coalesce(_s.entry_xp,250);
 IF _xp>0 THEN
  INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key)
   SELECT NEW.user_id,NEW.user_id,_xp,'xp','Competition entry accepted',gen_random_uuid(),'competition_entry:'||e.parent_id||':'||NEW.user_id FROM public.social_entries e WHERE e.id=NEW.entry_id
   ON CONFLICT(event_key) DO NOTHING;
 END IF;
 PERFORM public.social_award_badges(NEW.user_id);
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_on_entry() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_entry_reward AFTER INSERT ON public.social_entry_owners FOR EACH ROW EXECUTE FUNCTION public.social_competition_on_entry();

-- Tenth like on a competition entry: mission XP once per user, ever.
CREATE FUNCTION public.social_competition_on_like() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _owner uuid;_competition uuid;_xp int;
BEGIN
 IF NEW.kind<>'like' THEN RETURN NEW;END IF;
 SELECT o.user_id,c.id INTO _owner,_competition FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.id=NEW.entry_id;
 IF _owner IS NULL OR (SELECT count(*) FROM public.social_interactions WHERE entry_id=NEW.entry_id AND kind='like' AND user_id<>_owner)<10 THEN RETURN NEW;END IF;
 _xp:=coalesce((SELECT likes_mission_xp FROM public.social_competition_settings WHERE competition_id=_competition),300);
 IF _xp>0 THEN
  INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key) VALUES(_owner,_owner,_xp,'xp','Mission: 10 likes on a competition entry',gen_random_uuid(),'competition_likes10:'||_owner) ON CONFLICT(event_key) DO NOTHING;
 END IF;
 PERFORM public.social_award_badges(_owner);
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_on_like() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_like_mission AFTER INSERT ON public.social_interactions FOR EACH ROW EXECUTE FUNCTION public.social_competition_on_like();

-- Administrators only: set rules and rewards. Locked once results exist.
CREATE FUNCTION public.social_competition_configure(_competition uuid,_settings jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();
BEGIN
 IF _uid IS NULL OR public.current_user_has_role('admin') IS NOT TRUE THEN RAISE EXCEPTION 'forbidden';END IF;
 IF _competition IS NULL OR jsonb_typeof(_settings) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(_settings) k WHERE k NOT IN('entryType','rules','maxParticipants','winnerCount','entryXp','firstXp','secondXp','thirdXp','likesMissionXp','featured')) THEN RAISE EXCEPTION 'invalid_payload';END IF;
 IF NOT EXISTS(SELECT 1 FROM public.social_entries WHERE id=_competition AND kind='competition') THEN RAISE EXCEPTION 'content_not_found';END IF;
 IF EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_competition) THEN RAISE EXCEPTION 'settled_content';END IF;
 INSERT INTO public.social_competition_settings AS s(competition_id,entry_type,rules,max_participants,winner_count,entry_xp,first_xp,second_xp,third_xp,likes_mission_xp,featured,updated_by)
  VALUES(_competition,coalesce(_settings->>'entryType','text'),coalesce(_settings->>'rules',''),(_settings->>'maxParticipants')::int,coalesce((_settings->>'winnerCount')::int,3),coalesce((_settings->>'entryXp')::int,250),coalesce((_settings->>'firstXp')::int,5000),coalesce((_settings->>'secondXp')::int,3000),coalesce((_settings->>'thirdXp')::int,2000),coalesce((_settings->>'likesMissionXp')::int,300),coalesce((_settings->>'featured')::boolean,false),_uid)
  ON CONFLICT(competition_id) DO UPDATE SET entry_type=EXCLUDED.entry_type,rules=EXCLUDED.rules,max_participants=EXCLUDED.max_participants,winner_count=EXCLUDED.winner_count,entry_xp=EXCLUDED.entry_xp,first_xp=EXCLUDED.first_xp,second_xp=EXCLUDED.second_xp,third_xp=EXCLUDED.third_xp,likes_mission_xp=EXCLUDED.likes_mission_xp,featured=EXCLUDED.featured,updated_at=now(),updated_by=_uid;
 RETURN jsonb_build_object('saved',true);
END$$;
REVOKE ALL ON FUNCTION public.social_competition_configure(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.social_competition_configure(uuid,jsonb) TO authenticated,service_role;

-- Administrators only: record manually chosen winners after closing time, exactly once.
CREATE FUNCTION public.social_competition_finalize(_competition uuid,_first uuid,_second uuid DEFAULT NULL,_third uuid DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_c public.social_entries;_s public.social_competition_settings;_picks uuid[];_place int;_owner uuid;_xp int;_first_owner uuid;
BEGIN
 IF _uid IS NULL OR public.current_user_has_role('admin') IS NOT TRUE THEN RAISE EXCEPTION 'forbidden';END IF;
 SELECT * INTO _c FROM public.social_entries WHERE id=_competition AND kind='competition' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'content_not_found';END IF;
 IF _c.status NOT IN('published','closed') OR _c.ends_at IS NULL OR now()<_c.ends_at OR _c.winner_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_competition) THEN RAISE EXCEPTION 'results_unavailable';END IF;
 SELECT * INTO _s FROM public.social_competition_settings WHERE competition_id=_competition;
 IF _first IS NULL OR (_second IS NULL AND _third IS NOT NULL) THEN RAISE EXCEPTION 'invalid_winners';END IF;
 _picks:=array_remove(ARRAY[_first,_second,_third],NULL);
 IF cardinality(_picks)>coalesce(_s.winner_count,3) THEN RAISE EXCEPTION 'invalid_winners';END IF;
 FOR _place IN 1..cardinality(_picks) LOOP
  SELECT o.user_id INTO _owner FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.id=_picks[_place] AND e.parent_id=_competition AND e.status='published';
  IF _owner IS NULL THEN RAISE EXCEPTION 'invalid_winners';END IF;
  _xp:=CASE _place WHEN 1 THEN coalesce(_s.first_xp,5000) WHEN 2 THEN coalesce(_s.second_xp,3000) ELSE coalesce(_s.third_xp,2000) END;
  BEGIN
   INSERT INTO public.social_competition_results(competition_id,place,submission_id,user_id,awarded_xp,finalized_by) VALUES(_competition,_place,_picks[_place],_owner,_xp,_uid);
  EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'invalid_winners';END;
  IF _xp>0 THEN INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key) VALUES(_owner,_uid,_xp,'xp','Competition result: place '||_place,gen_random_uuid(),'competition_win:'||_competition||':'||_place);END IF;
  INSERT INTO public.social_notifications(user_id,title,body,link) VALUES(_owner,'Competition result','Your entry placed #'||_place||'.','/social/competitions?entry='||_competition);
  IF _place=1 THEN _first_owner:=_owner;END IF;
  PERFORM public.social_award_badges(_owner);
 END LOOP;
 UPDATE public.social_entries SET winner_id=_first_owner,status='closed' WHERE id=_competition;
 RETURN jsonb_build_object('saved',true,'places',cardinality(_picks));
END$$;
REVOKE ALL ON FUNCTION public.social_competition_finalize(uuid,uuid,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.social_competition_finalize(uuid,uuid,uuid,uuid) TO authenticated,service_role;

-- Caller-scoped progress: participations, wins, streaks, badges, missions and readable results.
CREATE FUNCTION public.social_competition_progress() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_joined uuid[];_wins int;_cur int;_best int;
BEGIN
 IF _uid IS NULL THEN RAISE EXCEPTION 'unauthorized';END IF;
 SELECT coalesce(array_agg(DISTINCT e.parent_id),'{}') INTO _joined FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE o.user_id=_uid;
 SELECT count(*) INTO _wins FROM public.social_competition_results WHERE user_id=_uid AND place=1;
 SELECT current_streak,best_streak INTO _cur,_best FROM public.social_competition_streak(_uid);
 RETURN jsonb_build_object(
  'participated',to_jsonb(_joined),'participations',cardinality(_joined),'wins',_wins,'streak',_cur,'bestStreak',_best,
  'badges',coalesce((SELECT jsonb_agg(jsonb_build_object('badge',badge,'earnedAt',earned_at) ORDER BY earned_at,badge) FROM public.social_user_badges WHERE user_id=_uid),'[]'),
  'missions',jsonb_build_object('entry',cardinality(_joined)>=1,'threeEntries',least(cardinality(_joined),3),'likes10',EXISTS(SELECT 1 FROM public.social_ledger WHERE event_key='competition_likes10:'||_uid),'firstWin',_wins>=1),
  'settings',coalesce((SELECT jsonb_agg(jsonb_build_object('competitionId',s.competition_id,'entryType',s.entry_type,'rules',s.rules,'maxParticipants',s.max_participants,'winnerCount',s.winner_count,'entryXp',s.entry_xp,'firstXp',s.first_xp,'secondXp',s.second_xp,'thirdXp',s.third_xp,'featured',s.featured,'participants',(SELECT count(*) FROM public.social_entries e WHERE e.parent_id=s.competition_id))) FROM public.social_competition_settings s WHERE public.social_can_read_entry(s.competition_id)),'[]'),
  'results',coalesce((SELECT jsonb_agg(jsonb_build_object('competitionId',r.competition_id,'place',r.place,'submissionId',r.submission_id,'userId',r.user_id,'name',(SELECT e.author_name FROM public.social_entries e WHERE e.id=r.submission_id),'xp',r.awarded_xp) ORDER BY r.finalized_at DESC,r.place) FROM public.social_competition_results r WHERE public.social_can_read_entry(r.competition_id)),'[]'));
END$$;
REVOKE ALL ON FUNCTION public.social_competition_progress() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.social_competition_progress() TO authenticated,service_role;
COMMIT;
