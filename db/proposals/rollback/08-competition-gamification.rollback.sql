-- Proposal 08, Revision 4 set (also drops the revision 4 trigger social_competition_owner_truncate; revision 4 added no function).
-- REVIEW ONLY. Step 2 of 2. Reverses proposal 08 and nothing else. Run as the database owner.
--
-- Kept: every social_ledger row (XP already earned stays earned), social_entries.winner_id and
--       status (finalized competitions stay finalized under the pre-08 rules), notifications,
--       audit rows, and every pre-existing function, grant, policy and trigger (08 replaced none).
-- Lost unless preserved first: competition settings, places 1-3 history, earned badges.
-- Procedure: 1) run 08-competition-gamification.preserve.sql  2) run this file.
--
-- This file takes ACCESS EXCLUSIVE locks on the history tables and then refuses to continue unless
--  a) the maintenance lock set by the preserve file is held, and
--  b) for each of the three tables the archive exists and is identical to the live table in both
--     directions: no live row missing from the archive (an insert or update after preserve) and
--     no archived row missing from the live table (a delete or update after preserve).
-- Rows are compared whole, duplicates included (EXCEPT ALL). An empty table still needs its archive.
-- To discard the history on purpose, run `SET yaarzo.p08_discard_history='yes';` in the session
-- first; the row counts being discarded are then reported as warnings. It is never silent.
BEGIN;
SET LOCAL lock_timeout = '10s';
DO $$
DECLARE _t text;_n bigint;_discard boolean:=coalesce(current_setting('yaarzo.p08_discard_history',true),'')='yes';
BEGIN
 IF to_regclass('public.social_competition_maintenance') IS NULL THEN RETURN;END IF;
 LOCK TABLE public.social_competition_maintenance,public.social_competition_settings,public.social_competition_results,public.social_user_badges IN ACCESS EXCLUSIVE MODE;
 IF NOT _discard AND (SELECT locked FROM public.social_competition_maintenance WHERE id) IS NOT TRUE THEN RAISE EXCEPTION 'proposal 08 history not preserved: the maintenance lock is not held, run the preserve file first';END IF;
 FOREACH _t IN ARRAY ARRAY['competition_settings','competition_results','user_badges'] LOOP
  IF _discard THEN
   EXECUTE format('SELECT count(*) FROM public.social_%s',_t) INTO _n;
   RAISE WARNING 'proposal 08 rollback: discarding % rows of social_% on request',_n,_t;
   CONTINUE;
  END IF;
  IF to_regclass('social_archive.p08_'||_t) IS NULL THEN RAISE EXCEPTION 'proposal 08 history not preserved: no archive for social_%',_t;END IF;
  EXECUTE format('SELECT count(*) FROM (SELECT * FROM public.social_%1$s EXCEPT ALL SELECT * FROM social_archive.p08_%1$s) d',_t) INTO _n;
  IF _n>0 THEN RAISE EXCEPTION 'proposal 08 archive is stale: % live rows of social_% are missing from the archive',_n,_t;END IF;
  EXECUTE format('SELECT count(*) FROM (SELECT * FROM social_archive.p08_%1$s EXCEPT ALL SELECT * FROM public.social_%1$s) d',_t) INTO _n;
  IF _n>0 THEN RAISE EXCEPTION 'proposal 08 archive is stale: % archived rows of social_% are no longer in the live table',_n,_t;END IF;
 END LOOP;
END$$;
DROP TRIGGER IF EXISTS social_competition_owner_check ON public.social_entry_owners;
DROP TRIGGER IF EXISTS social_competition_owner_truncate ON public.social_entry_owners;
DROP TRIGGER IF EXISTS social_competition_submission_change ON public.social_entries;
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
DROP FUNCTION IF EXISTS public.social_competition_owner_guard();
DROP TABLE IF EXISTS public.social_user_badges;
DROP TABLE IF EXISTS public.social_competition_results;
DROP TABLE IF EXISTS public.social_competition_settings;
DROP FUNCTION IF EXISTS public.social_competition_settings_guard();
DROP FUNCTION IF EXISTS public.social_competition_maintenance_guard();
DROP FUNCTION IF EXISTS public.social_competition_maintenance_check();
DROP TABLE IF EXISTS public.social_competition_maintenance;
COMMIT;
