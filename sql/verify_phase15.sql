-- Read-only verification. Expected: 3 tables, all RLS=true.
select c.relname as table_name,c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('cuemap_role_requirements','cuemap_service_templates','cuemap_schedule_notifications')
order by c.relname;

-- Expected: all 5 false, last 2 true.
select
 has_table_privilege('anon','public.cuemap_schedule_notifications','SELECT') as anonymous_inbox,
 has_table_privilege('authenticated','public.cuemap_schedule_notifications','UPDATE') as direct_inbox_update,
 has_table_privilege('authenticated','public.cuemap_role_requirements','INSERT') as direct_requirement_insert,
 has_function_privilege('authenticated','public.cuemap_create_planned_service(uuid,text,date,jsonb,jsonb)','EXECUTE') as private_creation_helper,
 has_function_privilege('anon','public.cuemap_repeat_service(uuid,date,integer,boolean,boolean)','EXECUTE') as anonymous_repeat,
 has_function_privilege('authenticated','public.cuemap_repeat_service(uuid,date,integer,boolean,boolean)','EXECUTE') as authenticated_repeat,
 has_function_privilege('authenticated','public.cuemap_mark_schedule_notifications_read(uuid)','EXECUTE') as authenticated_mark_read;

select tablename,policyname,cmd,qual
from pg_policies where schemaname='public' and tablename in
 ('cuemap_role_requirements','cuemap_service_templates','cuemap_schedule_notifications')
order by tablename,policyname;
