-- Phase 15: planning, requirements, reusable templates, in-app notifications.
-- Run after Phase 14 and Phase 14B in the existing CueMap project.
begin;
do $$
begin
  if to_regprocedure('public.cuemap_confirm_assignment(uuid)') is null or
     to_regprocedure('public.cuemap_assign_service_member_with_confirmation(uuid,uuid,text,boolean)') is null then
    raise exception 'Install Phase 14 and 14B first';
  end if;
end $$;

create table if not exists public.cuemap_role_requirements (
  service_id uuid not null,
  team_id uuid not null,
  role text not null check (length(btrim(role)) between 1 and 80 and role=btrim(role)),
  needed integer not null check (needed between 1 and 30),
  primary key(service_id,role),
  foreign key(service_id,team_id) references public.setlists(id,team_id) on delete cascade
);
create index if not exists cuemap_requirements_team on public.cuemap_role_requirements(team_id);

create table if not exists public.cuemap_service_templates (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 120),
  service_name text not null,
  song_ids jsonb not null check(jsonb_typeof(song_ids)='array'),
  roles jsonb not null check(jsonb_typeof(roles)='object'),
  created_at timestamptz not null default now()
);
create index if not exists cuemap_templates_team on public.cuemap_service_templates(team_id);
create table if not exists public.cuemap_schedule_notifications (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null,
  user_id uuid not null,
  service_id uuid not null,
  kind text not null check(kind in ('assignment','confirmed','assignment_removed','service_change','rehearsal_change')),
  assignment_id uuid,
  title text not null,
  detail text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  foreign key(team_id,user_id) references public.members(team_id,user_id) on delete cascade,
  unique(assignment_id)
);
create index if not exists cuemap_notifications_inbox on public.cuemap_schedule_notifications(team_id,user_id,created_at desc);

alter table public.cuemap_role_requirements enable row level security;
alter table public.cuemap_service_templates enable row level security;
alter table public.cuemap_schedule_notifications enable row level security;
revoke all on public.cuemap_role_requirements,public.cuemap_service_templates,public.cuemap_schedule_notifications from public,anon,authenticated;
grant select on public.cuemap_role_requirements,public.cuemap_service_templates,public.cuemap_schedule_notifications to authenticated;
drop policy if exists cuemap_requirements_read on public.cuemap_role_requirements;
create policy cuemap_requirements_read on public.cuemap_role_requirements for select to authenticated using(public.team_access(team_id,1));
drop policy if exists cuemap_templates_read on public.cuemap_service_templates;
create policy cuemap_templates_read on public.cuemap_service_templates for select to authenticated using(public.team_access(team_id,3));
drop policy if exists cuemap_notifications_read on public.cuemap_schedule_notifications;
create policy cuemap_notifications_read on public.cuemap_schedule_notifications for select to authenticated
  using(user_id=auth.uid() and public.team_access(team_id,1));

-- Readiness slots are set explicitly by a team admin; zero removes a role.
create or replace function public.cuemap_set_required_role(p_service uuid,p_role text,p_needed integer)
returns void language plpgsql security definer set search_path='' as $$
declare v_team uuid; v_role text:=btrim(p_role);
begin
  select team_id into v_team from public.setlists where id=p_service;
  if v_team is null or not public.team_access(v_team,3) then raise exception 'Scheduling administrator access required';end if;
  if v_role is null or length(v_role) not between 1 and 80 or p_needed is null or p_needed not between 0 and 30 then
    raise exception 'Enter a role and a number from 0 to 30';
  end if;
  if p_needed=0 then
    delete from public.cuemap_role_requirements where service_id=p_service and role=v_role;
  else
    insert into public.cuemap_role_requirements(service_id,team_id,role,needed)
    values(p_service,v_team,v_role,p_needed)
    on conflict(service_id,role) do update set needed=excluded.needed;
  end if;
end $$;

-- Snapshot the structure, not anyone's personal response/availability/notes.
create or replace function public.cuemap_save_service_template(p_service uuid,p_name text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_source public.setlists%rowtype; v_id uuid;
begin
  select * into v_source from public.setlists where id=p_service;
  if not found or not public.team_access(v_source.team_id,3) then raise exception 'Scheduling administrator access required';end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 120 then raise exception 'Enter a template name';end if;
  insert into public.cuemap_service_templates(team_id,name,service_name,song_ids,roles)
  values(v_source.team_id,btrim(p_name),v_source.name,coalesce(to_jsonb(v_source.song_ids),'[]'::jsonb),
     coalesce((select jsonb_object_agg(role,needed) from public.cuemap_role_requirements where service_id=p_service),'{}'::jsonb))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.cuemap_remove_service_template(p_template uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  delete from public.cuemap_service_templates where id=p_template and public.team_access(team_id,3);
  if not found then raise exception 'Template unavailable or administrator access required';end if;
end $$;

-- Internal helper: type-safe conversion into the actual existing setlists
-- column types, preserving song order and repeated songs, dropping deleted or
-- other-team references. This helper is NOT callable from a client.
create or replace function public.cuemap_create_planned_service(p_team uuid,p_name text,p_day date,p_songs jsonb,p_roles jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid; v_plan public.setlists%rowtype; v_songs jsonb;
begin
  if not public.team_access(p_team,3) then raise exception 'Scheduling administrator access required';end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 120 or p_day is null or p_day not between date '2000-01-01' and date '2200-12-31' then
    raise exception 'Choose a valid service name and date';
  end if;
  -- Serialize creation through this planner per team.
  perform pg_advisory_xact_lock(hashtextextended(p_team::text,15015));
  if exists(select 1 from public.setlists where team_id=p_team and lower(btrim(name))=lower(btrim(p_name))
    and left(service_date::text,10)=p_day::text) then
    raise exception 'A service with this name already exists on %',p_day;
  end if;
  select coalesce(jsonb_agg(to_jsonb(s.value) order by s.ordinality),'[]'::jsonb) into v_songs
    from jsonb_array_elements_text(coalesce(p_songs,'[]'::jsonb)) with ordinality s(value,ordinality)
    where exists(select 1 from public.roadmaps r where r.team_id=p_team and r.id::text=s.value);
  v_plan:=jsonb_populate_record(null::public.setlists,jsonb_build_object('name',btrim(p_name),'service_date',p_day,'song_ids',v_songs));
  insert into public.setlists(team_id,name,service_date,song_ids)
    values(p_team,v_plan.name,v_plan.service_date,v_plan.song_ids) returning id into v_id;
  insert into public.cuemap_role_requirements(service_id,team_id,role,needed)
    select v_id,p_team,key,value::integer from jsonb_each_text(coalesce(p_roles,'{}'::jsonb));
  return v_id;
end $$;

create or replace function public.cuemap_use_service_template(p_template uuid,p_name text,p_day date)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_template public.cuemap_service_templates%rowtype;
begin
  select * into v_template from public.cuemap_service_templates where id=p_template;
  if not found or not public.team_access(v_template.team_id,3) then raise exception 'Template unavailable or administrator access required';end if;
  return public.cuemap_create_planned_service(v_template.team_id,p_name,p_day,v_template.song_ids,v_template.roles);
end $$;

-- Entire series is atomic (one conflict aborts all dates). Fresh invitations
-- never copy personal acceptance. Optional admin confirmation is explicit.
create or replace function public.cuemap_repeat_service(p_service uuid,p_first date,p_count integer,p_copy_people boolean,p_confirm boolean)
returns uuid[] language plpgsql security definer set search_path='' as $$
declare v_source public.setlists%rowtype; v_roles jsonb; v_ids uuid[]:='{}'; v_id uuid; v_day date; i integer; a record;
begin
  select * into v_source from public.setlists where id=p_service;
  if not found or not public.team_access(v_source.team_id,3) then raise exception 'Scheduling administrator access required';end if;
  if p_first is null or p_count is null or p_count not between 1 and 12 then raise exception 'Choose 1–12 weekly services';end if;
  select coalesce(jsonb_object_agg(role,needed),'{}'::jsonb) into v_roles from public.cuemap_role_requirements where service_id=p_service;
  for i in 0..p_count-1 loop
    v_day:=p_first+i*7;
    v_id:=public.cuemap_create_planned_service(v_source.team_id,v_source.name,v_day,coalesce(to_jsonb(v_source.song_ids),'[]'::jsonb),v_roles);
    v_ids:=array_append(v_ids,v_id);
    if p_copy_people is true then
      for a in select x.user_id,x.role from public.cuemap_service_assignments x
        join public.profiles p on p.id=x.user_id and p.status='approved'
        where x.service_id=p_service and x.status<>'declined'
      loop
        -- Explicitly unavailable musicians are not assigned by bulk copies.
        if not exists(select 1 from public.cuemap_team_availability where team_id=v_source.team_id and user_id=a.user_id and availability_date=v_day and status='unavailable') then
          perform public.cuemap_assign_service_member_with_confirmation(v_id,a.user_id,a.role,p_confirm is true);
        end if;
      end loop;
    end if;
  end loop;
  return v_ids;
end $$;

-- Only the recipient can mark their inbox read.
create or replace function public.cuemap_mark_schedule_notifications_read(p_team uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.team_access(p_team,1) then raise exception 'Team access required';end if;
  update public.cuemap_schedule_notifications set read_at=now() where team_id=p_team and user_id=auth.uid() and read_at is null;
end $$;

-- One notification per invitation; immediate admin confirmation replaces its
-- pending notification rather than manufacturing a duplicate.
create or replace function public.cuemap_notify_assignment()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_name text;
begin
  if TG_OP='DELETE' then
    select name into v_name from public.setlists where id=old.service_id and team_id=old.team_id;
    -- Parent deletes can cascade here: do not emit an event for a deleted member/service.
    if v_name is not null and exists(select 1 from public.members where team_id=old.team_id and user_id=old.user_id) then
      insert into public.cuemap_schedule_notifications(team_id,user_id,service_id,kind,assignment_id,title,detail)
      values(old.team_id,old.user_id,old.service_id,'assignment_removed',old.id,'Assignment removed',v_name||' · '||old.role)
      on conflict(assignment_id) do update set kind=excluded.kind,title=excluded.title,detail=excluded.detail,created_at=now(),read_at=null;
    end if;
    return old;
  end if;
  if TG_OP='UPDATE' then
    if new.status<>'confirmed' or old.status='confirmed' then return new;end if;
  end if;
  select name into v_name from public.setlists where id=new.service_id and team_id=new.team_id;
  if v_name is null then return new;end if;
  insert into public.cuemap_schedule_notifications(team_id,user_id,service_id,kind,assignment_id,title,detail)
  values(new.team_id,new.user_id,new.service_id,case when new.status='confirmed' then 'confirmed' else 'assignment' end,
    new.id,case when new.status='confirmed' then 'Assignment confirmed by admin' else 'New service invitation' end,
    v_name||' · '||new.role)
  on conflict(assignment_id) do update set kind=excluded.kind,title=excluded.title,detail=excluded.detail,created_at=now(),read_at=null;
  return new;
end $$;
drop trigger if exists cuemap_notify_assignment_trigger on public.cuemap_service_assignments;
create trigger cuemap_notify_assignment_trigger after insert or update of status or delete on public.cuemap_service_assignments
  for each row execute function public.cuemap_notify_assignment();

create or replace function public.cuemap_notify_service_change()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if old.name is not distinct from new.name and old.service_date is not distinct from new.service_date
     and to_jsonb(old.song_ids) is not distinct from to_jsonb(new.song_ids) then return new;end if;
  insert into public.cuemap_schedule_notifications(team_id,user_id,service_id,kind,title,detail)
  select distinct new.team_id,a.user_id,new.id,'service_change','Service plan updated',coalesce(new.name,'Service')||' · '||coalesce(left(new.service_date::text,10),'Date unavailable')
  from public.cuemap_service_assignments a where a.service_id=new.id and a.team_id=new.team_id and a.status<>'declined';
  return new;
end $$;
drop trigger if exists cuemap_notify_service_trigger on public.setlists;
create trigger cuemap_notify_service_trigger after update of name,service_date,song_ids on public.setlists
  for each row execute function public.cuemap_notify_service_change();

create or replace function public.cuemap_notify_rehearsal_change()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_service uuid; v_team uuid; v_name text; v_date date; v_title text;
begin
  if TG_OP='UPDATE' then
    if old.name is not distinct from new.name and old.rehearsal_date is not distinct from new.rehearsal_date
       and old.rehearsal_time is not distinct from new.rehearsal_time and old.location is not distinct from new.location then
      return new;
    end if;
  end if;
  if TG_OP='DELETE' then
    v_service:=old.service_id;v_team:=old.team_id;v_name:=old.name;v_date:=old.rehearsal_date;v_title:='Rehearsal removed';
  else
    v_service:=new.service_id;v_team:=new.team_id;v_name:=new.name;v_date:=new.rehearsal_date;
    v_title:=case when TG_OP='INSERT' then 'Rehearsal scheduled' else 'Rehearsal updated' end;
  end if;
  if exists(select 1 from public.setlists where id=v_service and team_id=v_team) then
    insert into public.cuemap_schedule_notifications(team_id,user_id,service_id,kind,title,detail)
      select distinct v_team,a.user_id,v_service,'rehearsal_change',v_title,v_name||' · '||v_date::text
      from public.cuemap_service_assignments a join public.members m on m.team_id=a.team_id and m.user_id=a.user_id
      where a.service_id=v_service and a.team_id=v_team and a.status<>'declined';
  end if;
  if TG_OP='DELETE' then return old;else return new;end if;
end $$;
drop trigger if exists cuemap_notify_rehearsal_trigger on public.cuemap_service_rehearsals;
create trigger cuemap_notify_rehearsal_trigger after insert or update or delete on public.cuemap_service_rehearsals
  for each row execute function public.cuemap_notify_rehearsal_change();

revoke execute on function public.cuemap_create_planned_service(uuid,text,date,jsonb,jsonb),
  public.cuemap_notify_assignment(),public.cuemap_notify_service_change(),public.cuemap_notify_rehearsal_change()
  from public,anon,authenticated;
revoke execute on function public.cuemap_set_required_role(uuid,text,integer),public.cuemap_save_service_template(uuid,text),
  public.cuemap_remove_service_template(uuid),public.cuemap_use_service_template(uuid,text,date),
  public.cuemap_repeat_service(uuid,date,integer,boolean,boolean),public.cuemap_mark_schedule_notifications_read(uuid)
  from public,anon,authenticated;
grant execute on function public.cuemap_set_required_role(uuid,text,integer),public.cuemap_save_service_template(uuid,text),
  public.cuemap_remove_service_template(uuid),public.cuemap_use_service_template(uuid,text,date),
  public.cuemap_repeat_service(uuid,date,integer,boolean,boolean),public.cuemap_mark_schedule_notifications_read(uuid)
  to authenticated;
notify pgrst,'reload schema';
commit;

select c.relname as table_name,c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('cuemap_role_requirements','cuemap_service_templates','cuemap_schedule_notifications')
order by c.relname;
