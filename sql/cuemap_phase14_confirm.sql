-- CueMap Phase 14B: administrator-confirmed scheduling.
-- Run only after cuemap_phase14.sql succeeds, in the existing CueMap project.
begin;

do $$
begin
  if to_regclass('public.cuemap_service_assignments') is null or
     to_regprocedure('public.cuemap_assign_service_member(uuid,uuid,text)') is null or
     to_regprocedure('public.cuemap_respond_assignment(uuid,text)') is null then
    raise exception 'Install CueMap Phase 14 scheduling first';
  end if;
end $$;

alter table public.cuemap_service_assignments
  add column if not exists confirmed_by uuid references public.profiles(id) on delete set null,
  add column if not exists confirmed_at timestamptz;
alter table public.cuemap_service_assignments
  drop constraint if exists cuemap_service_assignments_status_check;
alter table public.cuemap_service_assignments
  add constraint cuemap_service_assignments_status_check
  check (status in ('pending','accepted','declined','confirmed'));

-- Administrative scheduling is distinct from a musician's own response.
-- Never overwrite a musician who has already accepted or declined.
-- The update predicate also protects against concurrent member responses.
create or replace function public.cuemap_confirm_assignment(p_assignment uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  update public.cuemap_service_assignments as a
  set status='confirmed', confirmed_by=auth.uid(), confirmed_at=now()
  where id=p_assignment
    and status='pending'
    and public.team_access(a.team_id,3)
    and exists (select 1 from public.profiles p where p.id=a.user_id and p.status='approved');
  if not found then
    raise exception 'Pending assignment unavailable, member not approved, or administrator access required';
  end if;
end $$;

-- Create and confirm in one transaction; reuse Phase 14 member/role/team checks.
create or replace function public.cuemap_assign_service_member_with_confirmation(
  p_service uuid,p_user uuid,p_role text,p_confirm boolean
)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  v_id uuid;
begin
  v_id:=public.cuemap_assign_service_member(p_service,p_user,p_role);
  if p_confirm is true then
    perform public.cuemap_confirm_assignment(v_id);
  end if;
  return v_id;
end $$;

revoke execute on function public.cuemap_confirm_assignment(uuid),
  public.cuemap_assign_service_member_with_confirmation(uuid,uuid,text,boolean)
  from public,anon,authenticated;
grant execute on function public.cuemap_confirm_assignment(uuid),
  public.cuemap_assign_service_member_with_confirmation(uuid,uuid,text,boolean)
  to authenticated;

-- Existing RLS and assignee-only response RPC remain unchanged.
-- The member may subsequently accept/decline; confirmation provenance remains.
notify pgrst,'reload schema';
commit;

-- Expected: anonymous/direct write grants false, authenticated RPCs true.
select
 has_function_privilege('anon','public.cuemap_confirm_assignment(uuid)','EXECUTE') as anonymous_confirm,
 has_function_privilege('authenticated','public.cuemap_confirm_assignment(uuid)','EXECUTE') as authenticated_confirm,
 has_function_privilege('anon','public.cuemap_assign_service_member_with_confirmation(uuid,uuid,text,boolean)','EXECUTE') as anonymous_create_confirm,
 has_function_privilege('authenticated','public.cuemap_assign_service_member_with_confirmation(uuid,uuid,text,boolean)','EXECUTE') as authenticated_create_confirm,
 has_table_privilege('authenticated','public.cuemap_service_assignments','UPDATE') as direct_assignment_update;
