-- REVIEW ONLY. Reverses proposal 08 and nothing else.
--
-- Kept: every social_ledger row (XP already earned stays earned), social_entries.winner_id and
--       status (finalized competitions stay finalized under the pre-08 rules), notifications,
--       audit rows, and every pre-existing function, grant, policy and trigger (08 replaced none).
-- Lost unless preserved first: competition settings, places 1-3 history, earned badges.
-- Procedure: 1) run 08-competition-gamification.preserve.sql  2) run this file.
-- This file refuses to run while that history exists without a complete archive. To discard the
-- history on purpose, run `SET yaarzo.p08_discard_history='yes';` in the session first.
BEGIN;
SET LOCAL lock_timeout = '10s';
DO $$
DECLARE _t text;_missing bigint;
BEGIN
 FOREACH _t IN ARRAY ARRAY['competition_settings','competition_results','user_badges'] LOOP
  IF to_regclass('public.social_'||_t) IS NULL THEN CONTINUE;END IF;
  EXECUTE format('LOCK TABLE public.social_%s IN ACCESS EXCLUSIVE MODE',_t);
  IF coalesce(current_setting('yaarzo.p08_discard_history',true),'')='yes' THEN CONTINUE;END IF;
  EXECUTE format('SELECT count(*) FROM public.social_%s',_t) INTO _missing;
  IF _missing=0 THEN CONTINUE;END IF;
  IF to_regclass('social_archive.p08_'||_t) IS NULL THEN RAISE EXCEPTION 'proposal 08 history not preserved: social_% has % rows and no archive',_t,_missing;END IF;
  EXECUTE format('SELECT count(*) FROM (SELECT * FROM public.social_%1$s EXCEPT SELECT * FROM social_archive.p08_%1$s) d',_t) INTO _missing;
  IF _missing>0 THEN RAISE EXCEPTION 'proposal 08 archive is stale: % rows of social_% are not archived',_missing,_t;END IF;
 END LOOP;
END$$;
DROP TRIGGER IF EXISTS social_competition_result_record ON public.social_entries;
DROP TRIGGER IF EXISTS social_competition_integrity ON public.social_entries;
DROP TRIGGER IF EXISTS social_competition_submission_check ON public.social_entries;
DROP TRIGGER IF EXISTS social_competition_like_mission ON public.social_interactions;
DROP TRIGGER IF EXISTS social_competition_entry_reward ON public.social_entry_owners;
DROP FUNCTION IF EXISTS public.social_competition_progress();
DROP FUNCTION IF EXISTS public.social_competition_finalize(uuid,uuid,uuid,uuid);
DROP FUNCTION IF EXISTS public.social_competition_configure(uuid,jsonb);
DROP FUNCTION IF EXISTS public.social_competition_on_result();
DROP FUNCTION IF EXISTS public.social_competition_record_place(uuid,int,uuid,uuid,int,text,uuid,boolean);
DROP FUNCTION IF EXISTS public.social_competition_on_like();
DROP FUNCTION IF EXISTS public.social_competition_on_entry();
DROP FUNCTION IF EXISTS public.social_award_badges(uuid);
DROP FUNCTION IF EXISTS public.social_competition_streak(uuid);
DROP FUNCTION IF EXISTS public.social_competition_guard();
DROP FUNCTION IF EXISTS public.social_competition_submission_guard();
DROP TABLE IF EXISTS public.social_user_badges;
DROP TABLE IF EXISTS public.social_competition_results;
DROP TABLE IF EXISTS public.social_competition_settings;
DROP FUNCTION IF EXISTS public.social_competition_settings_guard();
COMMIT;
