-- CueMap Pro: finalize a NEW admin-created account and its team membership.
-- Run in the existing CueMap project (after previous migrations).
-- Only the service_role may call this function. Never use this key in Flutter.
begin;

do $$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.members') is null
     or to_regclass('public.teams') is null
     or to_regclass('public.audit_log') is null
     or to_regprocedure('public.team_access(uuid,integer)') is null then
    raise exception 'Install the CueMap foundation before Phase 20';
  end if;
end $$;

create or replace function public.finalize_team_account(
  p_actor uuid, p_team uuid, p_target uuid, p_permission text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  actor_owner boolean;
  actor_status text;
  target_owner boolean;
  target_status text;
  actor_permission text;
  marker jsonb;
begin
  if p_actor is null or p_team is null or p_target is null
      or p_actor = p_target or p_permission is null
      or p_permission not in ('viewer','editor','admin') then
    raise exception 'Invalid account provisioning request';
  end if;

  -- Recheck live authorization and lock it for the transaction. This prevents
  -- a revoked/suspended administrator from finalizing a new team member.
  select p.is_owner, p.status into actor_owner, actor_status
    from public.profiles p where p.id = p_actor for share;
  if not found or actor_status is distinct from 'approved' then
    raise exception 'Approved administrator required';
  end if;
  perform 1 from public.teams where id = p_team for key share;
  if not found then raise exception 'Team unavailable'; end if;
  if actor_owner is distinct from true then
    select m.permission into actor_permission from public.members m
      where m.team_id = p_team and m.user_id = p_actor for share;
    if not found or actor_permission is distinct from 'admin' then
      raise exception 'Team administrator required';
    end if;
  end if;

  -- The authorization stamp comes from the server-side Auth Admin API.
  -- A client can modify user_metadata, not app_metadata.
  select u.raw_app_meta_data -> 'cuemap_provision'
    into marker from auth.users u
    where u.id = p_target and u.created_at > now() - interval '15 minutes'
    for share;
  if not found or marker is null or jsonb_typeof(marker) is distinct from 'object'
      or marker ->> 'actor' is distinct from p_actor::text
      or marker ->> 'team_id' is distinct from p_team::text
      or marker ->> 'permission' is distinct from p_permission then
    raise exception 'Account is not a new authorized provisioning target';
  end if;

  select p.is_owner, p.status into target_owner, target_status
    from public.profiles p where p.id = p_target for update;
  if not found or target_owner is distinct from false
      or target_status not in ('pending','approved') then
    raise exception 'New profile unavailable';
  end if;
  if exists(select 1 from public.members where user_id = p_target) then
    raise exception 'Account already belongs to a team';
  end if;

  update public.profiles set status = 'approved' where id = p_target;
  insert into public.members(team_id,user_id,permission,instruments)
    values(p_team,p_target,p_permission,'{}');
  insert into public.audit_log(actor,action,target)
    values(p_actor,'team_account_created',p_target::text);
end;
$$;

revoke all on function public.finalize_team_account(uuid,uuid,uuid,text)
  from public, anon, authenticated;
grant execute on function public.finalize_team_account(uuid,uuid,uuid,text)
  to service_role;
commit;
