-- Read-only structural verification (run in Supabase SQL Editor).
select relname as table_name,relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and relname in ('cuemap_live_sessions','cuemap_live_snapshots');

select tablename,policyname,cmd,qual from pg_policies
where schemaname='public' and tablename in ('cuemap_live_sessions','cuemap_live_snapshots');

select table_name,grantee,privilege_type from information_schema.role_table_grants
where table_schema='public' and table_name in ('cuemap_live_sessions','cuemap_live_snapshots')
  and grantee in ('anon','authenticated','PUBLIC') order by table_name,grantee,privilege_type;

select routine_name,grantee,privilege_type from information_schema.routine_privileges
where routine_schema='public' and routine_name in (
 'cuemap_live_can_control','cuemap_start_live_session','cuemap_set_live_cursor',
 'cuemap_take_live_control','cuemap_end_live_session')
 and grantee in ('anon','authenticated','PUBLIC') order by routine_name,grantee;

select pubname,schemaname,tablename from pg_publication_tables
where pubname='supabase_realtime' and schemaname='public' and tablename='cuemap_live_sessions';
