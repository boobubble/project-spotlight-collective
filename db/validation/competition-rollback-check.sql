-- Proposal 08, Revision 4 validation set. Local disposable database only.
-- Fixture only. Run after preserve + rollback of proposal 08, with snapshots 'before' and 'after'.
DO $$
DECLARE _d text;_n bigint;
BEGIN
 SELECT string_agg(k||' '||n,', ') INTO _d FROM ((SELECT * FROM public.fixture_snapshot_before EXCEPT SELECT * FROM public.fixture_snapshot_after) UNION ALL (SELECT * FROM public.fixture_snapshot_after EXCEPT SELECT * FROM public.fixture_snapshot_before)) x;
 IF _d IS NOT NULL THEN RAISE EXCEPTION 'FAILED: rollback did not restore the pre-08 state: %',_d;END IF;
 RAISE NOTICE 'PASS: rollback restored every pre-existing function, grant, trigger, column and policy';
 IF EXISTS(SELECT 1 FROM pg_proc WHERE proname LIKE 'social\_competition\_%' OR proname='social_award_badges') OR to_regclass('public.social_competition_settings') IS NOT NULL OR to_regclass('public.social_competition_results') IS NOT NULL OR to_regclass('public.social_user_badges') IS NOT NULL THEN RAISE EXCEPTION 'FAILED: rollback left proposal 08 objects';END IF;
 RAISE NOTICE 'PASS: rollback removed every proposal 08 object';
 SELECT count(*) INTO _n FROM public.social_ledger WHERE event_key LIKE 'competition\_%';
 IF _n<>(SELECT v FROM public.fixture_p08_counts WHERE k='ledger') OR _n=0 THEN RAISE EXCEPTION 'FAILED: rollback changed XP ledger rows (% left)',_n;END IF;
 RAISE NOTICE 'PASS: rollback kept all % competition XP ledger rows',_n;
 IF (SELECT count(*) FROM social_archive.p08_competition_results)<>(SELECT v FROM public.fixture_p08_counts WHERE k='results') OR (SELECT count(*) FROM social_archive.p08_user_badges)<>(SELECT v FROM public.fixture_p08_counts WHERE k='badges') OR (SELECT count(*) FROM social_archive.p08_competition_settings)<>(SELECT v FROM public.fixture_p08_counts WHERE k='settings') OR (SELECT v FROM public.fixture_p08_counts WHERE k='results')=0 OR (SELECT v FROM public.fixture_p08_counts WHERE k='badges')=0 THEN RAISE EXCEPTION 'FAILED: archive does not hold the full history';END IF;
 RAISE NOTICE 'PASS: results, badges and settings history preserved in the archive';
 IF (SELECT count(*) FROM public.social_entries WHERE winner_id IS NOT NULL)<>(SELECT v FROM public.fixture_p08_counts WHERE k='winners') THEN RAISE EXCEPTION 'FAILED: rollback changed finalized competitions';END IF;
 RAISE NOTICE 'PASS: finalized competitions keep their winner after rollback';
END$$;
-- The pre-08 workflow must work again exactly as before: submit, close, automatic result.
BEGIN;
INSERT INTO public.profiles(id,display_name) VALUES('31000000-0000-4000-8000-000000000001','Admin R'),('31000000-0000-4000-8000-000000000002','Entrant R');
INSERT INTO public.fixture_roles VALUES('31000000-0000-4000-8000-000000000001','admin');
CREATE TEMP TABLE rb(c uuid) ON COMMIT DROP;GRANT ALL ON rb TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
INSERT INTO rb VALUES((public.social_execute('create',jsonb_build_object('requestId',gen_random_uuid(),'kind','competition','title','After rollback','body','Rules','startsAt',now()-interval '1 hour','endsAt',now()+interval '1 day'))->>'id')::uuid);
SELECT set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000002',true);
SELECT public.social_execute('submit',jsonb_build_object('requestId',gen_random_uuid(),'id',(SELECT c FROM rb),'body','one line'));
RESET ROLE;
UPDATE public.social_entries SET ends_at=now()-interval '1 minute' WHERE id=(SELECT c FROM rb);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
SELECT public.social_execute('calculate-results',jsonb_build_object('requestId',gen_random_uuid(),'id',(SELECT c FROM rb)));
RESET ROLE;
DO $$BEGIN IF NOT EXISTS(SELECT 1 FROM public.social_entries WHERE id=(SELECT c FROM rb) AND winner_id='31000000-0000-4000-8000-000000000002' AND status='closed') THEN RAISE EXCEPTION 'FAILED: pre-08 workflow broken after rollback';END IF;RAISE NOTICE 'PASS: pre-08 submit and automatic results work after rollback';END$$;
ROLLBACK;
