-- CueMap Phase 14: additive scheduling migration for the existing project.
-- Run in your dedicated CueMap Supabase SQL Editor as the project database owner.
-- No existing accounts, roadmaps, services, personal notes or access policies are replaced.
begin;

-- Fail atomically if the preceding service-planner migration is missing.
do $$
begin
  if to_regclass('public.setlists') is null or
     to_regclass('public.members') is null or
     to_regprocedure('public.team_access(uuid,integer)') is null then
    raise exception 'CueMap foundation and setlists must be installed before Phase 14';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='setlists' and column_name='id' and udt_name='uuid'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='setlists' and column_name='team_id' and udt_name='uuid'
  ) then
    raise exception 'Phase 14 expects UUID setlists.id and setlists.team_id; stop and inspect the service schema';
  end if;
end $$;

-- Composite foreign keys ensure an assignment/rehearsal cannot point to a
-- service belonging to another team, even if a client supplies mixed IDs.
create unique index if not exists cuemap_setlists_id_team_unique
  on public.setlists(id, team_id);

create table if not exists public.cuemap_service_assignments (
  id uuid primary key default gen_random_uuid(),
  service_id uuid not null,
  team_id uuid not null,
  user_id uuid not null,
  role text not null check (length(btrim(role)) between 1 and 80 and role = btrim(role)),
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  foreign key (service_id,team_id) references public.setlists(id,team_id) on delete cascade,
  foreign key (team_id,user_id) references public.members(team_id,user_id) on delete cascade,
  unique (service_id,user_id,role)
);
create index if not exists cuemap_assignments_team_user on public.cuemap_service_assignments(team_id,user_id);

create table if not exists public.cuemap_team_availability (
  team_id uuid not null,
  user_id uuid not null,
  availability_date date not null,
  status text not null check (status in ('available','tentative','unavailable')),
  primary key(team_id,user_id,availability_date),
  foreign key (team_id,user_id) references public.members(team_id,user_id) on delete cascade
);
create index if not exists cuemap_availability_team_date on public.cuemap_team_availability(team_id,availability_date);

create table if not exists public.cuemap_service_rehearsals (
  id uuid primary key default gen_random_uuid(),
  service_id uuid not null,
  team_id uuid not null,
  name text not null check (length(btrim(name)) between 1 and 120),
  rehearsal_date date not null,
  rehearsal_time time without time zone not null,
  location text not null default '' check (length(location) <= 200),
  revision bigint not null default 1,
  foreign key (service_id,team_id) references public.setlists(id,team_id) on delete cascade
);
create index if not exists cuemap_rehearsals_team_date on public.cuemap_service_rehearsals(team_id,rehearsal_date);

alter table public.cuemap_service_assignments enable row level security;
alter table public.cuemap_team_availability enable row level security;
alter table public.cuemap_service_rehearsals enable row level security;

-- Explicit grants keep direct client mutations constrained.
revoke all on public.cuemap_service_assignments, public.cuemap_team_availability,
  public.cuemap_service_rehearsals from public, anon, authenticated;
grant select on public.cuemap_service_assignments, public.cuemap_team_availability,
  public.cuemap_service_rehearsals to authenticated;
grant delete on public.cuemap_service_assignments, public.cuemap_service_rehearsals to authenticated;
grant insert(service_id,team_id,name,rehearsal_date,rehearsal_time,location)
  on public.cuemap_service_rehearsals to authenticated;
grant update(name,rehearsal_date,rehearsal_time,location)
  on public.cuemap_service_rehearsals to authenticated;

drop policy if exists cuemap_assignments_read on public.cuemap_service_assignments;
create policy cuemap_assignments_read on public.cuemap_service_assignments for select to authenticated
  using (public.team_access(team_id,1));
drop policy if exists cuemap_assignments_remove on public.cuemap_service_assignments;
create policy cuemap_assignments_remove on public.cuemap_service_assignments for delete to authenticated
  using (public.team_access(team_id,3));

drop policy if exists cuemap_availability_read on public.cuemap_team_availability;
create policy cuemap_availability_read on public.cuemap_team_availability for select to authenticated
  using (public.team_access(team_id,1) and (user_id=auth.uid() or public.team_access(team_id,3)));

drop policy if exists cuemap_rehearsals_read on public.cuemap_service_rehearsals;
create policy cuemap_rehearsals_read on public.cuemap_service_rehearsals for select to authenticated
  using (public.team_access(team_id,1));
drop policy if exists cuemap_rehearsals_add on public.cuemap_service_rehearsals;
create policy cuemap_rehearsals_add on public.cuemap_service_rehearsals for insert to authenticated
  with check (public.team_access(team_id,3));
drop policy if exists cuemap_rehearsals_edit on public.cuemap_service_rehearsals;
create policy cuemap_rehearsals_edit on public.cuemap_service_rehearsals for update to authenticated
  using (public.team_access(team_id,3)) with check (public.team_access(team_id,3));
drop policy if exists cuemap_rehearsals_remove on public.cuemap_service_rehearsals;
create policy cuemap_rehearsals_remove on public.cuemap_service_rehearsals for delete to authenticated
  using (public.team_access(team_id,3));

create or replace function public.cuemap_rehearsal_revision()
returns trigger language plpgsql set search_path='' as $$
begin
  new.revision := old.revision + 1;
  return new;
end $$;
drop trigger if exists cuemap_rehearsal_revision_trigger on public.cuemap_service_rehearsals;
create trigger cuemap_rehearsal_revision_trigger before update on public.cuemap_service_rehearsals
  for each row execute function public.cuemap_rehearsal_revision();

-- Only administrators may invite approved, actual members of the service team.
-- The team ID is derived from the service and cannot be supplied by the client.
create or replace function public.cuemap_assign_service_member(p_service uuid,p_user uuid,p_role text)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  v_team uuid;
  v_id uuid;
  v_role text := btrim(p_role);
begin
  select team_id into v_team from public.setlists where id=p_service;
  if v_team is null or not public.team_access(v_team,3) then
    raise exception 'Scheduling administrator access required';
  end if;
  if v_role is null or length(v_role) not between 1 and 80 then
    raise exception 'Choose a valid role';
  end if;
  if not exists (
    select 1 from public.members m join public.profiles p on p.id=m.user_id
    where m.team_id=v_team and m.user_id=p_user and p.status='approved'
  ) then
    raise exception 'Choose an approved member of this team';
  end if;
  insert into public.cuemap_service_assignments(service_id,team_id,user_id,role)
  values(p_service,v_team,p_user,v_role)
  on conflict(service_id,user_id,role) do nothing
  returning id into v_id;
  if v_id is null then raise exception 'This member already has that role in this service'; end if;
  return v_id;
end $$;

-- No target user or team is accepted. Only the authenticated assignee can
-- respond, and the existing membership/account rules must still be satisfied.
create or replace function public.cuemap_respond_assignment(p_assignment uuid,p_response text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_response is null or p_response not in ('accepted','declined') then
    raise exception 'Invalid invitation response';
  end if;
  update public.cuemap_service_assignments
  set status=p_response, responded_at=now()
  where id=p_assignment and user_id=auth.uid() and public.team_access(team_id,1);
  if not found then raise exception 'Invitation unavailable or you are not its assignee'; end if;
end $$;

-- Availability changes affect only the caller. NULL clears a date.
create or replace function public.cuemap_set_availability(p_team uuid,p_date date,p_status text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_date is null or not public.team_access(p_team,1) or not exists (
    select 1 from public.members where team_id=p_team and user_id=auth.uid()
  ) then
    raise exception 'Active team membership required';
  end if;
  if p_status is null then
    delete from public.cuemap_team_availability
    where team_id=p_team and user_id=auth.uid() and availability_date=p_date;
  elsif p_status in ('available','tentative','unavailable') then
    insert into public.cuemap_team_availability(team_id,user_id,availability_date,status)
    values(p_team,auth.uid(),p_date,p_status)
    on conflict(team_id,user_id,availability_date) do update set status=excluded.status;
  else
    raise exception 'Invalid availability status';
  end if;
end $$;

revoke execute on function public.cuemap_rehearsal_revision() from public,anon,authenticated;
revoke execute on function public.cuemap_assign_service_member(uuid,uuid,text),
  public.cuemap_respond_assignment(uuid,text),public.cuemap_set_availability(uuid,date,text)
  from public,anon,authenticated;
grant execute on function public.cuemap_assign_service_member(uuid,uuid,text),
  public.cuemap_respond_assignment(uuid,text),public.cuemap_set_availability(uuid,date,text)
  to authenticated;

-- Ask PostgREST to refresh its schema cache after the migration commits.
notify pgrst, 'reload schema';
commit;

-- Expected: three rows, with row_security_enabled = true.
select c.relname as table_name, c.relrowsecurity as row_security_enabled
from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in
 ('cuemap_service_assignments','cuemap_team_availability','cuemap_service_rehearsals')
order by c.relname;
