-- REVIEW ONLY. Run BEFORE the proposal 08 rollback, in the same maintenance window, with no
-- competition writes in between. Copies the three proposal 08 tables into a private archive
-- schema that the rollback leaves alone. Fails if an archive already exists (never overwrites).
-- Not reachable through the API: no grant to anon or authenticated.
BEGIN;
SET LOCAL lock_timeout = '10s';
LOCK TABLE public.social_competition_settings,public.social_competition_results,public.social_user_badges IN SHARE MODE;
CREATE SCHEMA IF NOT EXISTS social_archive;
REVOKE ALL ON SCHEMA social_archive FROM PUBLIC;
CREATE TABLE social_archive.p08_competition_settings AS TABLE public.social_competition_settings;
CREATE TABLE social_archive.p08_competition_results AS TABLE public.social_competition_results;
CREATE TABLE social_archive.p08_user_badges AS TABLE public.social_user_badges;
COMMENT ON SCHEMA social_archive IS 'Proposal 08 history kept across a rollback. Restore after re-applying 08: INSERT INTO public.social_user_badges SELECT * FROM social_archive.p08_user_badges ON CONFLICT DO NOTHING (settings and results likewise, with triggers reviewed first).';
COMMIT;
