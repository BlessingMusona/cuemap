-- CueMap Pro Owner Studio. Additive migration; retains existing policies.
begin;

create table if not exists public.cuemap_owner_config (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  lock_enabled boolean not null default true,
  lock_minutes integer not null default 10 check(lock_minutes in (5,10,30)),
  updated_at timestamptz not null default now()
);
create table if not exists public.cuemap_owner_unlock (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  token_hash text not null check(length(token_hash)=64),
  expires_at timestamptz not null
);
create table if not exists public.cuemap_studio_audit (
  id bigint generated always as identity primary key,
  actor uuid references auth.users(id) on delete set null,
  action text not null check(length(action)<=80),
  target text check(length(target)<=160),
  created_at timestamptz not null default now()
);
create table if not exists public.cuemap_operational_events (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users(id) on delete set null,
  event_type text not null check(event_type in ('copy_link','copy_invite','client_error')),
  platform text not null check(platform in ('web','linux','windows','android','ios','macos','fuchsia','unknown')),
  app_version text not null check(length(app_version)<=32),
  error_code text check(length(error_code)<=80),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create index if not exists cuemap_events_user_event_time on public.cuemap_operational_events(user_id,event_type,created_at desc);
create index if not exists cuemap_events_type_time on public.cuemap_operational_events(event_type,created_at desc);
create index if not exists cuemap_studio_audit_time on public.cuemap_studio_audit(created_at desc);

-- There are no direct client table grants, not even for the owner.
alter table public.cuemap_owner_config enable row level security;
alter table public.cuemap_owner_unlock enable row level security;
alter table public.cuemap_studio_audit enable row level security;
alter table public.cuemap_operational_events enable row level security;
revoke all on public.cuemap_owner_config,public.cuemap_owner_unlock,
  public.cuemap_studio_audit,public.cuemap_operational_events from anon,authenticated,public;
grant select,insert,update,delete on public.cuemap_owner_config,public.cuemap_owner_unlock,
  public.cuemap_studio_audit,public.cuemap_operational_events to service_role;
grant usage,select on sequence public.cuemap_studio_audit_id_seq,
  public.cuemap_operational_events_id_seq to service_role;

-- The client can record an anonymous-to-the-dashboard operational event
-- for its own approved account only. No free-text log/stack, URLs, notes,
-- device ID, password, or token is accepted. Server-side limits prevent floods.
create or replace function public.cuemap_record_operational_event(
  p_event text,p_platform text,p_version text,p_code text default null
) returns boolean language plpgsql security definer set search_path='' as $$
declare actor uuid := auth.uid();
recent bigint;
begin
  if actor is null or not exists (select 1 from public.profiles p
      where p.id=actor and p.status::text='approved') then
    return false;
  end if;
  if p_event is null or p_event not in ('copy_link','copy_invite','client_error')
     or p_platform is null or p_platform not in ('web','linux','windows','android','ios','macos','fuchsia','unknown')
     or p_version is null or p_version !~ '^[A-Za-z0-9.+_-]{1,32}$' then
    return false;
  end if;
  if p_event='client_error' then
    if p_code is null or p_code not in ('flutter_framework','uncaught_runtime') then return false; end if;
  else
    p_code := null;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(actor::text || ':' || p_event,0));
  select count(*) into recent from public.cuemap_operational_events
    where user_id=actor and event_type=p_event and created_at>now()-interval '1 hour';
  if recent >= (case when p_event='client_error' then 20 else 120 end) then return false; end if;
  insert into public.cuemap_operational_events(user_id,event_type,platform,app_version,error_code)
    values(actor,p_event,p_platform,p_version,p_code);
  return true;
end;
$$;
revoke all on function public.cuemap_record_operational_event(text,text,text,text) from public,anon;
grant execute on function public.cuemap_record_operational_event(text,text,text,text) to authenticated;

-- Count team members without returning private content or loading every membership.
create or replace function public.cuemap_studio_team_summary(p_offset integer default 0)
returns table(id uuid,name text,creator uuid,member_count bigint)
language sql stable security definer set search_path='' as $$
  select t.id,t.name::text,t.creator,count(m.user_id)
    from public.teams t left join public.members m on m.team_id=t.id
    group by t.id,t.name,t.creator order by t.name,t.id
    limit 50 offset greatest(0,least(coalesce(p_offset,0),100000));
$$;
revoke all on function public.cuemap_studio_team_summary(integer) from public,anon,authenticated;
grant execute on function public.cuemap_studio_team_summary(integer) to service_role;

-- Reauthentication attempt limiting, independent from Supabase Auth limits.
create table if not exists public.cuemap_studio_attempts (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  window_start timestamptz not null default now(),
  attempts integer not null default 0
);
alter table public.cuemap_studio_attempts enable row level security;
revoke all on public.cuemap_studio_attempts from public,anon,authenticated;
grant select,insert,update,delete on public.cuemap_studio_attempts to service_role;
create or replace function public.cuemap_studio_allow_attempt(p_owner uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare n integer;
begin
  if p_owner is null or not exists(select 1 from public.profiles where id=p_owner and is_owner=true and status::text='approved') then return false; end if;
  insert into public.cuemap_studio_attempts(owner_id,window_start,attempts)
    values(p_owner,now(),1)
    on conflict(owner_id) do update
    set attempts=case when public.cuemap_studio_attempts.window_start<now()-interval '15 minutes' then 1
        else least(public.cuemap_studio_attempts.attempts+1,1000) end,
      window_start=case when public.cuemap_studio_attempts.window_start<now()-interval '15 minutes'
        then now() else public.cuemap_studio_attempts.window_start end
  returning attempts into n;
  return n<=8;
end;
$$;
revoke all on function public.cuemap_studio_allow_attempt(uuid) from public,anon,authenticated;
grant execute on function public.cuemap_studio_allow_attempt(uuid) to service_role;
commit;
