-- Expected: service_role_can_finalize = true; authenticated and anon = false.
select
  has_function_privilege('service_role','public.finalize_team_account(uuid,uuid,uuid,text)','EXECUTE') as service_role_can_finalize,
  has_function_privilege('authenticated','public.finalize_team_account(uuid,uuid,uuid,text)','EXECUTE') as authenticated_can_finalize,
  has_function_privilege('anon','public.finalize_team_account(uuid,uuid,uuid,text)','EXECUTE') as anon_can_finalize;
-- Existing account/profile trigger must remain enabled.
select tgname, tgenabled from pg_trigger
where tgrelid = 'auth.users'::regclass and not tgisinternal
order by tgname;
