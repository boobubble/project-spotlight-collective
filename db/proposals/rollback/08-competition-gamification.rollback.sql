-- REVIEW ONLY. Reverses proposal 08. XP already written to social_ledger is kept (audited history).
-- Export social_competition_results and social_user_badges first if their history must be preserved.
BEGIN;
SET LOCAL lock_timeout = '10s';
DROP TRIGGER IF EXISTS social_competition_like_mission ON public.social_interactions;
DROP TRIGGER IF EXISTS social_competition_entry_reward ON public.social_entry_owners;
DROP FUNCTION IF EXISTS public.social_competition_progress();
DROP FUNCTION IF EXISTS public.social_competition_finalize(uuid,uuid,uuid,uuid);
DROP FUNCTION IF EXISTS public.social_competition_configure(uuid,jsonb);
DROP FUNCTION IF EXISTS public.social_competition_on_like();
DROP FUNCTION IF EXISTS public.social_competition_on_entry();
DROP FUNCTION IF EXISTS public.social_award_badges(uuid);
DROP FUNCTION IF EXISTS public.social_competition_streak(uuid);
DROP TABLE IF EXISTS public.social_user_badges;
DROP TABLE IF EXISTS public.social_competition_results;
DROP TABLE IF EXISTS public.social_competition_settings;
COMMIT;
