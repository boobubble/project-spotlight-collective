-- Proposal 08, Revision 4 set (unchanged since revision 3).
-- REVIEW ONLY. Step 1 of 2 of the proposal 08 rollback. Run as the database owner.
--
-- In ONE transaction this file: waits for every in-flight write to the three history tables to
-- finish, sets the maintenance lock, and copies the tables into the private schema
-- social_archive. From the commit until the rollback (or the release file) every write to those
-- tables and every new competition entry is refused with competition_maintenance, so the archive
-- cannot go stale. The lock is a stored row: it survives across sessions and restarts.
--
-- Refuses to run when the lock is already held or an archive already exists; it never overwrites
-- or drops an archive. To abandon a preserve, or to preserve again after an earlier rollback, run
-- 08-competition-gamification.release.sql first (it keeps the old archive under a dated name).
-- Not reachable through the API: no grant to anon or authenticated.
BEGIN;
SET LOCAL lock_timeout = '10s';
LOCK TABLE public.social_competition_settings,public.social_competition_results,public.social_user_badges IN SHARE ROW EXCLUSIVE MODE;
DO $$
DECLARE _t text;
BEGIN
 IF (SELECT locked FROM public.social_competition_maintenance WHERE id FOR UPDATE) IS DISTINCT FROM false THEN RAISE EXCEPTION 'proposal 08 maintenance lock is already held: run the release file before preserving again';END IF;
 FOREACH _t IN ARRAY ARRAY['competition_settings','competition_results','user_badges'] LOOP
  IF to_regclass('social_archive.p08_'||_t) IS NOT NULL THEN RAISE EXCEPTION 'proposal 08 archive already exists (social_archive.p08_%): run the release file first, it keeps the old archive under a dated name',_t;END IF;
 END LOOP;
END$$;
UPDATE public.social_competition_maintenance SET locked=true,locked_at=now(),note='preserve before proposal 08 rollback' WHERE id;
CREATE SCHEMA IF NOT EXISTS social_archive;
REVOKE ALL ON SCHEMA social_archive FROM PUBLIC;
CREATE TABLE social_archive.p08_competition_settings AS TABLE public.social_competition_settings;
CREATE TABLE social_archive.p08_competition_results AS TABLE public.social_competition_results;
CREATE TABLE social_archive.p08_user_badges AS TABLE public.social_user_badges;
COMMENT ON SCHEMA social_archive IS 'Proposal 08 history kept across a rollback. Restore after re-applying 08: INSERT INTO public.social_user_badges SELECT * FROM social_archive.p08_user_badges ON CONFLICT DO NOTHING (settings and results likewise, with triggers reviewed first).';
COMMIT;
