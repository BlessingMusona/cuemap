-- Read-only structural verification. This does not simulate logged-in users.
select c.relname as table_name,c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in
 ('cuemap_service_assignments','cuemap_team_availability','cuemap_service_rehearsals')
order by c.relname;

select tablename,policyname,cmd,qual,with_check
from pg_policies
where schemaname='public' and tablename in
 ('cuemap_service_assignments','cuemap_team_availability','cuemap_service_rehearsals')
order by tablename,policyname;

-- Expected: every value below is false except authenticated_response_rpc.
select
 has_table_privilege('anon','public.cuemap_service_assignments','SELECT') as anonymous_assignments,
 has_table_privilege('authenticated','public.cuemap_service_assignments','INSERT') as direct_assignment_insert,
 has_table_privilege('authenticated','public.cuemap_service_assignments','UPDATE') as direct_assignment_update,
 has_table_privilege('authenticated','public.cuemap_team_availability','INSERT') as direct_availability_insert,
 has_table_privilege('authenticated','public.cuemap_team_availability','UPDATE') as direct_availability_update,
 has_column_privilege('authenticated','public.cuemap_service_rehearsals','team_id','UPDATE') as change_rehearsal_team,
 has_function_privilege('anon','public.cuemap_respond_assignment(uuid,text)','EXECUTE') as anonymous_response_rpc,
 has_function_privilege('authenticated','public.cuemap_respond_assignment(uuid,text)','EXECUTE') as authenticated_response_rpc;
