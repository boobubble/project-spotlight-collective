-- REVIEW ONLY. Not applied to any hosted project. Requires proposal 01 (social platform).
-- Revision 4 (owner integrity: the owner row of a competition entry cannot be deleted). XP is the only currency; no coins, wallet or games.
--
-- Additive: four tables, fifteen functions, fifteen triggers. No existing function, table
-- definition, policy or grant is replaced; social_execute is left byte-for-byte unchanged.
--
-- PARTICIPANT IDENTITY (introduced in revision 3; delete and truncate protection added in revision 4)
--  The canonical participant of a competition entry is its social_entry_owners.user_id. For a
--  competition entry that owner must equal social_entries.author_id; the author can never be NULL
--  or change, and the owner row can never be reassigned or deleted (revision 4). A person has taken part once EITHER
--  column names them, so a NULL or mismatched author, an entry written without its owner row, and
--  a direct database write are all counted. Checks run under the competition row lock.
--
-- MAINTENANCE LOCK (introduced in revision 3, unchanged in revision 4)
--  social_competition_maintenance holds one row. While locked=true every insert, update, delete
--  and truncate on the three history tables, and every new competition entry, is refused with
--  competition_maintenance. The preserve script sets it in the transaction that copies the
--  history; only the release script clears it. It spans preserve and rollback across sessions.
--
-- RESULT MODEL (one finalization event, exactly once)
--  A competition is finalized when social_entries.winner_id changes from NULL to a user. That
--  happens once; the value can never change again. Each competition has one result mode:
--   * 'votes'  (default, and every competition without a settings row): the EXISTING admin
--     action social_execute('calculate-results') picks the top-voted entry exactly as today.
--     Proposal 08 only records the outcome: place 1 for the entry that action chose, and, for a
--     configured competition, places 2..winner_count by the same ordering, with the configured XP.
--   * 'manual': an administrator picks 1st-3rd with social_competition_finalize. The existing
--     'calculate-results' action is refused for that competition (manual_results_required).
--  Transition: competitions created before this proposal have no settings row, so they keep
--  today's behaviour and earn no competition XP. Rewards are opt-in per competition through
--  social_competition_configure, and only before the first entry arrives.
--
-- SETTINGS LOCK (enforced by trigger on the settings table, for every writer)
--  state                               | editable
--  draft / published, no entries       | everything
--  published, at least one entry       | featured; maxParticipants may be raised or removed
--  closed, no results yet              | featured
--  finalized (winner or results)       | nothing
--  Start/end dates and community stay on social_entries: unchanged once an entry exists.
--
-- ENTRY TYPES: 'text' and 'poetry' only. Both use the existing text submission
--  (social_execute('submit') -> a 'post' row under the competition). 'poetry' additionally needs
--  at least two non-empty lines. Image and audio entries do not exist and are rejected.
BEGIN;
SET LOCAL lock_timeout = '10s';

CREATE TABLE public.social_competition_settings(
 competition_id uuid PRIMARY KEY REFERENCES public.social_entries(id) ON DELETE CASCADE,
 entry_type text NOT NULL DEFAULT 'text' CHECK(entry_type IN('text','poetry')),
 result_mode text NOT NULL DEFAULT 'votes' CHECK(result_mode IN('votes','manual')),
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
 updated_by uuid REFERENCES public.profiles(id),
 CONSTRAINT social_competition_settings_reward_order CHECK(first_xp>=second_xp AND second_xp>=third_xp));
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
 method text NOT NULL CHECK(method IN('votes','manual')),
 finalized_by uuid REFERENCES public.profiles(id),
 finalized_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(competition_id,place),
 UNIQUE(competition_id,user_id),
 UNIQUE(submission_id));
CREATE INDEX social_competition_results_user ON public.social_competition_results(user_id);
GRANT SELECT ON public.social_competition_results TO authenticated;
GRANT ALL ON public.social_competition_results TO service_role;
ALTER TABLE public.social_competition_results ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_competition_results_read ON public.social_competition_results FOR SELECT TO authenticated USING(public.social_can_read_entry(competition_id));

-- Earned badges are history: rows are only ever inserted, once per user and badge.
CREATE TABLE public.social_user_badges(
 user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 badge text NOT NULL CHECK(badge IN('first-entry','rising-creator','poetry-master','competition-champion','three-time-winner','seven-day-streak','community-favourite')),
 earned_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(user_id,badge));
GRANT SELECT ON public.social_user_badges TO authenticated;
GRANT ALL ON public.social_user_badges TO service_role;
ALTER TABLE public.social_user_badges ENABLE ROW LEVEL SECURITY;
CREATE POLICY social_user_badges_read ON public.social_user_badges FOR SELECT TO authenticated USING(user_id=auth.uid());

-- Maintenance lock: one row, never deleted. No API role can read or write it (no policy, no grant).
CREATE TABLE public.social_competition_maintenance(
 id boolean PRIMARY KEY DEFAULT true CHECK(id),
 locked boolean NOT NULL DEFAULT false,
 locked_at timestamptz,
 note text NOT NULL DEFAULT '' CHECK(length(note)<=200));
INSERT INTO public.social_competition_maintenance(id) VALUES(true);
REVOKE ALL ON public.social_competition_maintenance FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.social_competition_maintenance TO service_role;
ALTER TABLE public.social_competition_maintenance ENABLE ROW LEVEL SECURITY;

-- Internal. FOR SHARE makes the check wait for a preserve in progress and, in a REPEATABLE READ or
-- SERIALIZABLE transaction whose snapshot predates the lock, fail with a serialization error
-- instead of reading the old value. A missing row counts as locked.
CREATE FUNCTION public.social_competition_maintenance_check() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _locked boolean;
BEGIN
 SELECT locked INTO _locked FROM public.social_competition_maintenance WHERE id FOR SHARE;
 IF _locked IS DISTINCT FROM false THEN RAISE EXCEPTION 'competition_maintenance';END IF;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_maintenance_check() FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.social_competition_maintenance_guard() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 PERFORM public.social_competition_maintenance_check();
 IF TG_LEVEL='STATEMENT' THEN RETURN NULL;END IF;
 IF TG_OP='DELETE' THEN RETURN OLD;END IF;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_maintenance_guard() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_maintenance_row BEFORE INSERT OR UPDATE OR DELETE ON public.social_competition_settings FOR EACH ROW EXECUTE FUNCTION public.social_competition_maintenance_guard();
CREATE TRIGGER social_competition_maintenance_truncate BEFORE TRUNCATE ON public.social_competition_settings FOR EACH STATEMENT EXECUTE FUNCTION public.social_competition_maintenance_guard();
CREATE TRIGGER social_competition_maintenance_row BEFORE INSERT OR UPDATE OR DELETE ON public.social_competition_results FOR EACH ROW EXECUTE FUNCTION public.social_competition_maintenance_guard();
CREATE TRIGGER social_competition_maintenance_truncate BEFORE TRUNCATE ON public.social_competition_results FOR EACH STATEMENT EXECUTE FUNCTION public.social_competition_maintenance_guard();
CREATE TRIGGER social_competition_maintenance_row BEFORE INSERT OR UPDATE OR DELETE ON public.social_user_badges FOR EACH ROW EXECUTE FUNCTION public.social_competition_maintenance_guard();
CREATE TRIGGER social_competition_maintenance_truncate BEFORE TRUNCATE ON public.social_user_badges FOR EACH STATEMENT EXECUTE FUNCTION public.social_competition_maintenance_guard();

-- Settings lock, for every writer including service_role. Takes the competition row lock so a
-- settings change and a submission can never interleave.
CREATE FUNCTION public.social_competition_settings_guard() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _c public.social_entries;_id uuid;_started boolean;
BEGIN
 IF TG_OP='DELETE' THEN _id:=OLD.competition_id;ELSE _id:=NEW.competition_id;END IF;
 SELECT * INTO _c FROM public.social_entries WHERE id=_id FOR UPDATE;
 IF NOT FOUND THEN IF TG_OP='DELETE' THEN RETURN OLD;END IF;RAISE EXCEPTION 'content_not_found';END IF;
 IF TG_OP<>'DELETE' AND _c.kind<>'competition' THEN RAISE EXCEPTION 'content_not_found';END IF;
 IF TG_OP='UPDATE' AND NEW.competition_id<>OLD.competition_id THEN RAISE EXCEPTION 'settings_locked';END IF;
 IF _c.winner_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_id) THEN RAISE EXCEPTION 'settled_content';END IF;
 _started:=EXISTS(SELECT 1 FROM public.social_entries WHERE parent_id=_id);
 IF NOT _started AND _c.status<>'closed' THEN IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;END IF;
 IF TG_OP IN('INSERT','DELETE') THEN RAISE EXCEPTION 'settings_locked';END IF;
 IF (NEW.entry_type,NEW.result_mode,NEW.rules,NEW.winner_count,NEW.entry_xp,NEW.first_xp,NEW.second_xp,NEW.third_xp,NEW.likes_mission_xp) IS DISTINCT FROM (OLD.entry_type,OLD.result_mode,OLD.rules,OLD.winner_count,OLD.entry_xp,OLD.first_xp,OLD.second_xp,OLD.third_xp,OLD.likes_mission_xp) THEN RAISE EXCEPTION 'settings_locked';END IF;
 IF NEW.max_participants IS DISTINCT FROM OLD.max_participants AND (_c.status='closed' OR OLD.max_participants IS NULL OR (NEW.max_participants IS NOT NULL AND NEW.max_participants<OLD.max_participants)) THEN RAISE EXCEPTION 'settings_locked';END IF;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_settings_guard() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_settings_lock BEFORE INSERT OR UPDATE OR DELETE ON public.social_competition_settings FOR EACH ROW EXECUTE FUNCTION public.social_competition_settings_guard();

-- Every competition entry, whoever writes it: lock the parent competition row, then check
-- entry type, participant identity, duplicate participation and the participant cap in that same
-- transaction. Every row ever submitted counts towards the cap, including one its author later
-- withdrew and one written without an owner row. An entry cannot be moved into or out of a
-- competition, and its author cannot change.
CREATE FUNCTION public.social_competition_submission_guard() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _c public.social_entries;_s public.social_competition_settings;
BEGIN
 IF TG_OP='UPDATE' AND NEW.parent_id IS DISTINCT FROM OLD.parent_id THEN
  IF EXISTS(SELECT 1 FROM public.social_entries WHERE id IN(OLD.parent_id,NEW.parent_id) AND kind='competition') THEN RAISE EXCEPTION 'submission_unavailable';END IF;
  RETURN NEW;
 END IF;
 IF NEW.parent_id IS NULL THEN RETURN NEW;END IF;
 SELECT * INTO _c FROM public.social_entries WHERE id=NEW.parent_id AND kind='competition' FOR UPDATE;
 IF NOT FOUND THEN RETURN NEW;END IF;
 SELECT * INTO _s FROM public.social_competition_settings WHERE competition_id=_c.id;
 IF NEW.kind<>'post' OR NEW.image_path IS NOT NULL THEN RAISE EXCEPTION 'unsupported_entry_type';END IF;
 IF _s.entry_type='poetry' AND (SELECT count(*) FROM regexp_split_to_table(NEW.body,E'\\r?\\n') l WHERE btrim(l)<>'')<2 THEN RAISE EXCEPTION 'unsupported_entry_type';END IF;
 IF TG_OP='UPDATE' THEN
  IF NEW.author_id IS DISTINCT FROM OLD.author_id THEN RAISE EXCEPTION 'submission_owner_locked';END IF;
  RETURN NEW;
 END IF;
 PERFORM public.social_competition_maintenance_check();
 IF _c.winner_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_c.id) THEN RAISE EXCEPTION 'submission_unavailable';END IF;
 IF NEW.author_id IS NULL THEN RAISE EXCEPTION 'invalid_submission_owner';END IF;
 IF EXISTS(SELECT 1 FROM public.social_entries e LEFT JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.parent_id=_c.id AND (e.author_id=NEW.author_id OR o.user_id=NEW.author_id)) THEN RAISE EXCEPTION 'submission_unavailable';END IF;
 IF _s.max_participants IS NOT NULL AND (SELECT count(*) FROM public.social_entries e WHERE e.parent_id=_c.id)>=_s.max_participants THEN RAISE EXCEPTION 'competition_full';END IF;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_submission_guard() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_submission_check BEFORE INSERT ON public.social_entries FOR EACH ROW WHEN (NEW.parent_id IS NOT NULL) EXECUTE FUNCTION public.social_competition_submission_guard();
CREATE TRIGGER social_competition_submission_change BEFORE UPDATE OF body,image_path,kind,parent_id,author_id ON public.social_entries FOR EACH ROW WHEN (OLD.parent_id IS NOT NULL OR NEW.parent_id IS NOT NULL) EXECUTE FUNCTION public.social_competition_submission_guard();

-- Owner row of a competition entry, whoever writes it: under the competition row lock, the owner
-- must be the entry's author, the entry must be published, and that person must not already take
-- part through another entry of the same competition. The owner row can never be reassigned.
-- Revision 4: it can never be deleted on its own either. The check is a row trigger, so it holds
-- for every writer (service role, SQL editor, any future function), not only social_execute.
-- Unchanged on purpose: deleting the owner row of an entry that is not a competition entry, and
-- the ON DELETE CASCADE that removes an owner row together with its entry (the entry row is
-- already gone when the cascade reaches this trigger, so nothing is found and it passes).
-- Withdrawal never deletes anything: social_execute('delete') sets the entry to draft and keeps
-- both rows, see "Withdrawal flow" in 08-competition-gamification.changes.md.
CREATE FUNCTION public.social_competition_owner_guard() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _e public.social_entries;_competition uuid;
BEGIN
 IF TG_OP='TRUNCATE' THEN
  IF EXISTS(SELECT 1 FROM public.social_entry_owners o JOIN public.social_entries e ON e.id=o.entry_id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition') THEN RAISE EXCEPTION 'submission_owner_locked';END IF;
  RETURN NULL;
 END IF;
 IF TG_OP='DELETE' THEN
  IF EXISTS(SELECT 1 FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE e.id=OLD.entry_id) THEN RAISE EXCEPTION 'submission_owner_locked';END IF;
  RETURN OLD;
 END IF;
 IF TG_OP='UPDATE' THEN
  IF NEW.entry_id=OLD.entry_id AND NEW.user_id=OLD.user_id THEN RETURN NEW;END IF;
  IF EXISTS(SELECT 1 FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE e.id=OLD.entry_id) THEN RAISE EXCEPTION 'submission_owner_locked';END IF;
 END IF;
 SELECT c.id INTO _competition FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE e.id=NEW.entry_id;
 IF _competition IS NULL THEN RETURN NEW;END IF;
 PERFORM 1 FROM public.social_entries WHERE id=_competition FOR UPDATE;
 SELECT * INTO _e FROM public.social_entries WHERE id=NEW.entry_id;
 IF _e.kind<>'post' OR _e.author_id IS NULL OR _e.author_id<>NEW.user_id THEN RAISE EXCEPTION 'invalid_submission_owner';END IF;
 IF _e.status<>'published' THEN RAISE EXCEPTION 'submission_not_published';END IF;
 IF EXISTS(SELECT 1 FROM public.social_entries x LEFT JOIN public.social_entry_owners o ON o.entry_id=x.id WHERE x.parent_id=_competition AND x.id<>_e.id AND (x.author_id=NEW.user_id OR o.user_id=NEW.user_id)) THEN RAISE EXCEPTION 'submission_unavailable';END IF;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_owner_guard() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_owner_check BEFORE INSERT OR UPDATE OR DELETE ON public.social_entry_owners FOR EACH ROW EXECUTE FUNCTION public.social_competition_owner_guard();
-- TRUNCATE fires no row trigger, so the same function also guards it: refused while the table
-- holds the owner row of any competition entry, allowed otherwise.
CREATE TRIGGER social_competition_owner_truncate BEFORE TRUNCATE ON public.social_entry_owners FOR EACH STATEMENT EXECUTE FUNCTION public.social_competition_owner_guard();

-- Competition row: finalization is immutable, respects the result mode, and the winner must own
-- an eligible entry. Dates and community cannot move once an entry exists.
CREATE FUNCTION public.social_competition_guard() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF NEW.winner_id IS DISTINCT FROM OLD.winner_id THEN
  IF OLD.winner_id IS NOT NULL OR NEW.winner_id IS NULL THEN RAISE EXCEPTION 'results_unavailable';END IF;
  IF NOT EXISTS(SELECT 1 FROM public.social_entries s WHERE s.parent_id=NEW.id AND s.status='published' AND s.author_id=NEW.winner_id) THEN RAISE EXCEPTION 'invalid_winners';END IF;
  IF (SELECT result_mode FROM public.social_competition_settings WHERE competition_id=NEW.id)='manual' AND NOT EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=NEW.id) THEN RAISE EXCEPTION 'manual_results_required';END IF;
 END IF;
 IF (NEW.starts_at,NEW.ends_at,NEW.community_id) IS DISTINCT FROM (OLD.starts_at,OLD.ends_at,OLD.community_id) AND EXISTS(SELECT 1 FROM public.social_entries WHERE parent_id=NEW.id) THEN RAISE EXCEPTION 'competition_has_submissions';END IF;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_guard() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_integrity BEFORE UPDATE OF winner_id,starts_at,ends_at,community_id ON public.social_entries FOR EACH ROW WHEN (OLD.kind='competition') EXECUTE FUNCTION public.social_competition_guard();

-- Internal: consecutive-day streak of published competition entries (UTC days).
CREATE FUNCTION public.social_competition_streak(_user uuid) RETURNS TABLE(current_streak integer,best_streak integer) LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
 WITH days AS(SELECT DISTINCT (e.created_at AT TIME ZONE 'UTC')::date d FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE o.user_id=_user AND e.author_id=o.user_id AND e.status='published'),
 runs AS(SELECT d,d-(row_number() OVER(ORDER BY d))::int g FROM days),
 islands AS(SELECT max(d) last_day,count(*)::int len FROM runs GROUP BY g)
 SELECT coalesce((SELECT len FROM islands WHERE last_day>=(now() AT TIME ZONE 'UTC')::date-1 ORDER BY last_day DESC LIMIT 1),0),coalesce((SELECT max(len) FROM islands),0)$$;
REVOKE ALL ON FUNCTION public.social_competition_streak(uuid) FROM PUBLIC,anon,authenticated;

-- Internal: grants each badge whose condition holds right now. Conditions use only validated
-- records: published entries, the configured entry type (never the free-text category), recorded
-- results, entry days and real likes. Insert-only and idempotent; a badge is never taken back.
-- Only entries whose owner row matches their author count, and only a badge not yet held is
-- written, so activity that earns nothing new never touches the badge table.
CREATE FUNCTION public.social_award_badges(_user uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _entries int;_poems int;_firsts int;_best int;_fav boolean;
BEGIN
 SELECT count(*),count(*) FILTER(WHERE s.entry_type='poetry') INTO _entries,_poems FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' LEFT JOIN public.social_competition_settings s ON s.competition_id=c.id WHERE o.user_id=_user AND e.author_id=o.user_id AND e.status='published';
 SELECT count(*) INTO _firsts FROM public.social_competition_results WHERE user_id=_user AND place=1;
 SELECT best_streak INTO _best FROM public.social_competition_streak(_user);
 _fav:=EXISTS(SELECT 1 FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE o.user_id=_user AND e.author_id=o.user_id AND e.status='published' AND (SELECT count(*) FROM public.social_interactions i WHERE i.entry_id=e.id AND i.kind='like' AND i.user_id<>_user)>=10);
 INSERT INTO public.social_user_badges(user_id,badge)
  SELECT _user,b FROM (VALUES('first-entry',_entries>=1),('rising-creator',_entries>=3),('poetry-master',_poems>=5),('competition-champion',_firsts>=1),('three-time-winner',_firsts>=3),('seven-day-streak',_best>=7),('community-favourite',_fav)) v(b,ok) WHERE ok AND NOT EXISTS(SELECT 1 FROM public.social_user_badges h WHERE h.user_id=_user AND h.badge=v.b)
  ON CONFLICT DO NOTHING;
END$$;
REVOKE ALL ON FUNCTION public.social_award_badges(uuid) FROM PUBLIC,anon,authenticated;

-- Entry accepted: entry XP once per user per competition, amount read from the settings row.
-- A competition without settings awards nothing, as before this proposal. The trigger validates
-- the owner row itself and does not rely on the guard above: the entry must be a 'post' of this
-- competition, published, and authored by the owner being recorded. Anything else raises, so the
-- owner row is not stored and no XP or badge is issued.
CREATE FUNCTION public.social_competition_on_entry() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _e public.social_entries;_xp int;
BEGIN
 SELECT e.* INTO _e FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' WHERE e.id=NEW.entry_id;
 IF NOT FOUND THEN RETURN NEW;END IF;
 IF _e.kind<>'post' OR _e.author_id IS NULL OR _e.author_id<>NEW.user_id THEN RAISE EXCEPTION 'invalid_submission_owner';END IF;
 IF _e.status<>'published' THEN RAISE EXCEPTION 'submission_not_published';END IF;
 _xp:=coalesce((SELECT entry_xp FROM public.social_competition_settings WHERE competition_id=_e.parent_id),0);
 IF _xp>0 THEN
  INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key)
   VALUES(NEW.user_id,NEW.user_id,_xp,'xp','Competition entry accepted · competition '||_e.parent_id,gen_random_uuid(),'competition_entry:'||_e.parent_id||':'||NEW.user_id)
   ON CONFLICT(event_key) DO NOTHING;
 END IF;
 PERFORM public.social_award_badges(NEW.user_id);
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_on_entry() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_entry_reward AFTER INSERT ON public.social_entry_owners FOR EACH ROW EXECUTE FUNCTION public.social_competition_on_entry();

-- Tenth like from other people on a competition entry: mission XP once per user, ever.
CREATE FUNCTION public.social_competition_on_like() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _owner uuid;_competition uuid;_xp int;
BEGIN
 IF NEW.kind<>'like' THEN RETURN NEW;END IF;
 SELECT o.user_id,c.id INTO _owner,_competition FROM public.social_entries e JOIN public.social_entries c ON c.id=e.parent_id AND c.kind='competition' JOIN public.social_entry_owners o ON o.entry_id=e.id AND o.user_id=e.author_id WHERE e.id=NEW.entry_id AND e.status='published';
 IF _owner IS NULL OR (SELECT count(*) FROM public.social_interactions WHERE entry_id=NEW.entry_id AND kind='like' AND user_id<>_owner)<10 THEN RETURN NEW;END IF;
 _xp:=coalesce((SELECT likes_mission_xp FROM public.social_competition_settings WHERE competition_id=_competition),0);
 IF _xp>0 THEN
  INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key) VALUES(_owner,_owner,_xp,'xp','Mission: 10 likes on a competition entry · competition '||_competition,gen_random_uuid(),'competition_likes10:'||_owner) ON CONFLICT(event_key) DO NOTHING;
 END IF;
 PERFORM public.social_award_badges(_owner);
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_on_like() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_like_mission AFTER INSERT ON public.social_interactions FOR EACH ROW EXECUTE FUNCTION public.social_competition_on_like();

-- Internal: one placement = one result row + one ledger row under a deterministic key. A second
-- attempt for the same place, user, entry or key raises, which rolls the whole finalization back.
CREATE FUNCTION public.social_competition_record_place(_competition uuid,_place int,_submission uuid,_owner uuid,_xp int,_method text,_actor uuid,_notify boolean) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 INSERT INTO public.social_competition_results(competition_id,place,submission_id,user_id,awarded_xp,method,finalized_by) VALUES(_competition,_place,_submission,_owner,_xp,_method,_actor);
 IF _xp>0 THEN INSERT INTO public.social_ledger(user_id,actor_id,amount,currency,reason,request_id,event_key) VALUES(_owner,coalesce(_actor,_owner),_xp,'xp','Competition result: place '||_place||' · competition '||_competition,gen_random_uuid(),'competition_win:'||_competition||':'||_place);END IF;
 IF _notify THEN INSERT INTO public.social_notifications(user_id,title,body,link) VALUES(_owner,'Competition result','Your entry placed #'||_place||'.','/social/competitions?entry='||_competition);END IF;
 PERFORM public.social_award_badges(_owner);
END$$;
REVOKE ALL ON FUNCTION public.social_competition_record_place(uuid,int,uuid,uuid,int,text,uuid,boolean) FROM PUBLIC,anon,authenticated;

-- Fires once, when the existing 'calculate-results' action sets the winner. Records what that
-- action decided; it never changes who won. Skipped when a manual finalization already recorded
-- its own places in the same transaction.
CREATE FUNCTION public.social_competition_on_result() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _s public.social_competition_settings;_r record;_place int:=0;_count int;_top uuid;
BEGIN
 IF EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=NEW.id) THEN RETURN NEW;END IF;
 SELECT * INTO _s FROM public.social_competition_settings WHERE competition_id=NEW.id;
 _count:=coalesce(_s.winner_count,1);
 SELECT s.author_id INTO _top FROM public.social_entries s LEFT JOIN public.social_interactions v ON v.entry_id=s.id AND v.kind='vote' WHERE s.parent_id=NEW.id AND s.status='published' GROUP BY s.id,s.author_id,s.created_at ORDER BY count(v.id) DESC,s.created_at,s.id LIMIT 1;
 IF _top IS DISTINCT FROM NEW.winner_id THEN _count:=1;END IF;
 FOR _r IN SELECT s.id,s.author_id FROM public.social_entries s LEFT JOIN public.social_interactions v ON v.entry_id=s.id AND v.kind='vote' WHERE s.parent_id=NEW.id AND s.status='published' AND s.author_id IS NOT NULL AND (_count>1 OR s.author_id=NEW.winner_id) GROUP BY s.id,s.author_id,s.created_at ORDER BY count(v.id) DESC,s.created_at,s.id LIMIT _count LOOP
  _place:=_place+1;
  PERFORM public.social_competition_record_place(NEW.id,_place,_r.id,_r.author_id,CASE WHEN _s.competition_id IS NULL THEN 0 WHEN _place=1 THEN _s.first_xp WHEN _place=2 THEN _s.second_xp ELSE _s.third_xp END,'votes',auth.uid(),_place>1);
 END LOOP;
 RETURN NEW;
END$$;
REVOKE ALL ON FUNCTION public.social_competition_on_result() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER social_competition_result_record AFTER UPDATE OF winner_id ON public.social_entries FOR EACH ROW WHEN (OLD.kind='competition' AND OLD.winner_id IS NULL AND NEW.winner_id IS NOT NULL) EXECUTE FUNCTION public.social_competition_on_result();

-- Administrators only. Partial update: only the keys sent change. XP amounts are bounded by the
-- table constraints; what may change in each state is decided by the settings lock trigger.
CREATE FUNCTION public.social_competition_configure(_competition uuid,_settings jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_o public.social_competition_settings;_k text;_v jsonb;_had boolean;
BEGIN
 IF _uid IS NULL OR public.current_user_has_role('admin') IS NOT TRUE THEN RAISE EXCEPTION 'forbidden';END IF;
 IF _competition IS NULL OR jsonb_typeof(_settings) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'invalid_payload';END IF;
 FOR _k,_v IN SELECT * FROM jsonb_each(_settings) LOOP
  IF _k IN('entryType','resultMode','rules') THEN IF jsonb_typeof(_v)<>'string' THEN RAISE EXCEPTION 'invalid_payload';END IF;
  ELSIF _k='featured' THEN IF jsonb_typeof(_v)<>'boolean' THEN RAISE EXCEPTION 'invalid_payload';END IF;
  ELSIF _k IN('maxParticipants','winnerCount','entryXp','firstXp','secondXp','thirdXp','likesMissionXp') THEN
   IF NOT (jsonb_typeof(_v)='number' AND _v::text ~ '^[0-9]{1,9}$') AND NOT (_k='maxParticipants' AND jsonb_typeof(_v)='null') THEN RAISE EXCEPTION 'invalid_payload';END IF;
  ELSE RAISE EXCEPTION 'invalid_payload';END IF;
 END LOOP;
 IF _settings ? 'entryType' AND _settings->>'entryType' NOT IN('text','poetry') THEN RAISE EXCEPTION 'unsupported_entry_type';END IF;
 IF _settings ? 'resultMode' AND _settings->>'resultMode' NOT IN('votes','manual') THEN RAISE EXCEPTION 'invalid_settings';END IF;
 PERFORM 1 FROM public.social_entries WHERE id=_competition AND kind='competition' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'content_not_found';END IF;
 SELECT * INTO _o FROM public.social_competition_settings WHERE competition_id=_competition;
 _had:=FOUND;
 IF NOT _had THEN SELECT (jsonb_populate_record(NULL::public.social_competition_settings,jsonb_build_object('competition_id',_competition,'entry_type','text','result_mode','votes','rules','','winner_count',3,'entry_xp',250,'first_xp',5000,'second_xp',3000,'third_xp',2000,'likes_mission_xp',300,'featured',false))).* INTO _o;END IF;
 IF _settings ? 'entryType' THEN _o.entry_type:=_settings->>'entryType';END IF;
 IF _settings ? 'resultMode' THEN _o.result_mode:=_settings->>'resultMode';END IF;
 IF _settings ? 'rules' THEN _o.rules:=_settings->>'rules';END IF;
 IF _settings ? 'maxParticipants' THEN _o.max_participants:=(_settings->>'maxParticipants')::int;END IF;
 IF _settings ? 'winnerCount' THEN _o.winner_count:=(_settings->>'winnerCount')::int;END IF;
 IF _settings ? 'entryXp' THEN _o.entry_xp:=(_settings->>'entryXp')::int;END IF;
 IF _settings ? 'firstXp' THEN _o.first_xp:=(_settings->>'firstXp')::int;END IF;
 IF _settings ? 'secondXp' THEN _o.second_xp:=(_settings->>'secondXp')::int;END IF;
 IF _settings ? 'thirdXp' THEN _o.third_xp:=(_settings->>'thirdXp')::int;END IF;
 IF _settings ? 'likesMissionXp' THEN _o.likes_mission_xp:=(_settings->>'likesMissionXp')::int;END IF;
 IF _settings ? 'featured' THEN _o.featured:=(_settings->>'featured')::boolean;END IF;
 BEGIN
  IF _had THEN
   UPDATE public.social_competition_settings SET entry_type=_o.entry_type,result_mode=_o.result_mode,rules=_o.rules,max_participants=_o.max_participants,winner_count=_o.winner_count,entry_xp=_o.entry_xp,first_xp=_o.first_xp,second_xp=_o.second_xp,third_xp=_o.third_xp,likes_mission_xp=_o.likes_mission_xp,featured=_o.featured,updated_at=now(),updated_by=_uid WHERE competition_id=_competition;
  ELSE
   INSERT INTO public.social_competition_settings(competition_id,entry_type,result_mode,rules,max_participants,winner_count,entry_xp,first_xp,second_xp,third_xp,likes_mission_xp,featured,updated_by) VALUES(_competition,_o.entry_type,_o.result_mode,_o.rules,_o.max_participants,_o.winner_count,_o.entry_xp,_o.first_xp,_o.second_xp,_o.third_xp,_o.likes_mission_xp,_o.featured,_uid);
  END IF;
 EXCEPTION WHEN check_violation THEN RAISE EXCEPTION 'invalid_settings';END;
 INSERT INTO public.social_audit(actor_id,action,target_id,details) VALUES(_uid,'competition-configure',_competition,jsonb_build_object('keys',(SELECT jsonb_agg(k ORDER BY k) FROM jsonb_object_keys(_settings) k)));
 RETURN jsonb_build_object('saved',true);
END$$;
REVOKE ALL ON FUNCTION public.social_competition_configure(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.social_competition_configure(uuid,jsonb) TO authenticated,service_role;

-- Administrators only, 'manual' competitions only, after closing time, exactly once.
-- Each pick must be a published entry of this competition; one place per person.
CREATE FUNCTION public.social_competition_finalize(_competition uuid,_first uuid,_second uuid DEFAULT NULL,_third uuid DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE _uid uuid:=auth.uid();_c public.social_entries;_s public.social_competition_settings;_picks uuid[];_place int;_owner uuid;_first_owner uuid;
BEGIN
 IF _uid IS NULL OR public.current_user_has_role('admin') IS NOT TRUE THEN RAISE EXCEPTION 'forbidden';END IF;
 SELECT * INTO _c FROM public.social_entries WHERE id=_competition AND kind='competition' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'content_not_found';END IF;
 IF _c.status NOT IN('published','closed') OR _c.ends_at IS NULL OR now()<_c.ends_at OR _c.winner_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_competition) THEN RAISE EXCEPTION 'results_unavailable';END IF;
 SELECT * INTO _s FROM public.social_competition_settings WHERE competition_id=_competition;
 IF _s.result_mode IS DISTINCT FROM 'manual' THEN RAISE EXCEPTION 'automatic_results_required';END IF;
 IF _first IS NULL OR (_second IS NULL AND _third IS NOT NULL) THEN RAISE EXCEPTION 'invalid_winners';END IF;
 _picks:=array_remove(ARRAY[_first,_second,_third],NULL);
 IF cardinality(_picks)>_s.winner_count OR (SELECT count(DISTINCT p) FROM unnest(_picks) p)<>cardinality(_picks) THEN RAISE EXCEPTION 'invalid_winners';END IF;
 FOR _place IN 1..cardinality(_picks) LOOP
  _owner:=NULL;
  SELECT o.user_id INTO _owner FROM public.social_entries e JOIN public.social_entry_owners o ON o.entry_id=e.id WHERE e.id=_picks[_place] AND e.parent_id=_competition AND e.kind='post' AND e.status='published' AND e.author_id=o.user_id;
  IF _owner IS NULL OR EXISTS(SELECT 1 FROM public.social_competition_results WHERE competition_id=_competition AND user_id=_owner) THEN RAISE EXCEPTION 'invalid_winners';END IF;
  PERFORM public.social_competition_record_place(_competition,_place,_picks[_place],_owner,CASE _place WHEN 1 THEN _s.first_xp WHEN 2 THEN _s.second_xp ELSE _s.third_xp END,'manual',_uid,true);
  IF _place=1 THEN _first_owner:=_owner;END IF;
 END LOOP;
 UPDATE public.social_entries SET winner_id=_first_owner,status='closed' WHERE id=_competition;
 INSERT INTO public.social_audit(actor_id,action,target_id,details) VALUES(_uid,'competition-finalize',_competition,jsonb_build_object('places',cardinality(_picks)));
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
  'missions',jsonb_build_object('entry',cardinality(_joined)>=1,'threeEntries',least(cardinality(_joined),3),'likes10',EXISTS(SELECT 1 FROM public.social_user_badges WHERE user_id=_uid AND badge='community-favourite'),'firstWin',_wins>=1),
  'settings',coalesce((SELECT jsonb_agg(jsonb_build_object('competitionId',s.competition_id,'entryType',s.entry_type,'resultMode',s.result_mode,'rules',s.rules,'maxParticipants',s.max_participants,'winnerCount',s.winner_count,'entryXp',s.entry_xp,'firstXp',s.first_xp,'secondXp',s.second_xp,'thirdXp',s.third_xp,'likesMissionXp',s.likes_mission_xp,'featured',s.featured,'participants',(SELECT count(*) FROM public.social_entries e WHERE e.parent_id=s.competition_id))) FROM public.social_competition_settings s WHERE public.social_can_read_entry(s.competition_id)),'[]'),
  'results',coalesce((SELECT jsonb_agg(jsonb_build_object('competitionId',r.competition_id,'place',r.place,'submissionId',r.submission_id,'userId',r.user_id,'name',(SELECT e.author_name FROM public.social_entries e WHERE e.id=r.submission_id),'xp',r.awarded_xp,'method',r.method) ORDER BY r.finalized_at DESC,r.place) FROM public.social_competition_results r WHERE public.social_can_read_entry(r.competition_id)),'[]'));
END$$;
REVOKE ALL ON FUNCTION public.social_competition_progress() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.social_competition_progress() TO authenticated,service_role;
COMMIT;
