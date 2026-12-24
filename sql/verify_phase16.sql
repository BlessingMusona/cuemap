-- Read-only verification. Expected: RLS=true.
select c.relname as table_name,c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname='cuemap_service_flow';

-- Expected: all false except authenticated_save_rpc.
select
 has_table_privilege('anon','public.cuemap_service_flow','SELECT') as anonymous_read,
 has_table_privilege('authenticated','public.cuemap_service_flow','INSERT') as direct_insert,
 has_table_privilege('authenticated','public.cuemap_service_flow','UPDATE') as direct_update,
 has_table_privilege('authenticated','public.cuemap_service_flow','DELETE') as direct_delete,
 has_function_privilege('anon','public.cuemap_save_service_flow(uuid,text,bigint,integer,jsonb)','EXECUTE') as anonymous_save_rpc,
 has_function_privilege('authenticated','public.cuemap_save_service_flow(uuid,text,bigint,integer,jsonb)','EXECUTE') as authenticated_save_rpc;

select tablename,policyname,cmd,qual from pg_policies
where schemaname='public' and tablename='cuemap_service_flow';
