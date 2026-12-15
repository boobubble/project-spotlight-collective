-- Proposal 08, Revision 4 set (unchanged since revision 3).
-- REVIEW ONLY. Use instead of the rollback to abandon a preserve, or before preserving again when
-- an archive from an earlier rollback still exists. Run as the database owner.
--
-- Clears the maintenance lock (when proposal 08 is applied) and renames each current archive
-- table to a dated name, e.g. social_archive.p08_user_badges_superseded_20270101T120000123456.
-- Nothing is dropped: an old archive is only ever renamed.
BEGIN;
SET LOCAL lock_timeout = '10s';
DO $$
DECLARE _t text;_suffix text:='_superseded_'||to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYYMMDD"T"HH24MISSUS');
BEGIN
 IF to_regclass('public.social_competition_maintenance') IS NOT NULL THEN
  LOCK TABLE public.social_competition_settings,public.social_competition_results,public.social_user_badges IN SHARE ROW EXCLUSIVE MODE;
  UPDATE public.social_competition_maintenance SET locked=false,locked_at=NULL,note='released' WHERE id;
 END IF;
 FOREACH _t IN ARRAY ARRAY['competition_settings','competition_results','user_badges'] LOOP
  IF to_regclass('social_archive.p08_'||_t) IS NOT NULL THEN
   EXECUTE format('ALTER TABLE social_archive.%I RENAME TO %I','p08_'||_t,'p08_'||_t||_suffix);
   RAISE NOTICE 'kept previous archive as social_archive.%',('p08_'||_t||_suffix);
  END IF;
 END LOOP;
END$$;
COMMIT;
