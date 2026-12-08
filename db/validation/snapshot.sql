-- Proposal 08, Revision 4 validation set. Local disposable database only.
-- Fixture only. Captures every public function, trigger, table grant, column and policy so a
-- rollback can be compared with the state before a proposal. Usage: psql -v name=before -f snapshot.sql
CREATE TABLE public.fixture_snapshot_:name AS
 SELECT 'function' k,p.oid::regprocedure::text n,md5(pg_get_functiondef(p.oid))||' '||coalesce(p.proacl::text,'') v FROM pg_proc p JOIN pg_namespace s ON s.oid=p.pronamespace WHERE s.nspname='public' AND p.prokind='f'
 UNION ALL SELECT 'trigger',t.tgrelid::regclass||'.'||t.tgname,pg_get_triggerdef(t.oid) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace s ON s.oid=c.relnamespace WHERE NOT t.tgisinternal AND s.nspname='public'
 UNION ALL SELECT 'table',c.oid::regclass::text,coalesce(c.relacl::text,'')||' rls='||c.relrowsecurity FROM pg_class c JOIN pg_namespace s ON s.oid=c.relnamespace WHERE s.nspname='public' AND c.relkind IN('r','v','i') AND c.relname !~ '^fixture_(snapshot|p08)_'
 UNION ALL SELECT 'column',table_name||'.'||column_name,data_type||' '||is_nullable||' '||coalesce(column_default,'') FROM information_schema.columns WHERE table_schema='public' AND table_name !~ '^fixture_(snapshot|p08)_'
 UNION ALL SELECT 'policy',tablename||'.'||policyname,cmd||' '||roles::text||' '||coalesce(qual,'')||' '||coalesce(with_check,'') FROM pg_policies WHERE schemaname='public';
