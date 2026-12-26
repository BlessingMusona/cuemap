-- CueMap Phase 16 — team service flow / run sheet.
-- Run on the existing project after Phase 15. No existing data is reset.
begin;

do $$
begin
  if to_regclass('public.setlists') is null
     or to_regclass('public.cuemap_schedule_notifications') is null
     or to_regprocedure('public.team_access(uuid,integer)') is null then
    raise exception 'Install CueMap Phase 15 first';
  end if;
  if not exists(select 1 from information_schema.columns where table_schema='public'
    and table_name='setlists' and column_name='revision') then
    raise exception 'The existing revision-enabled service planner is required';
  end if;
end $$;

create table if not exists public.cuemap_service_flow (
  service_id uuid primary key,
  team_id uuid not null,
  start_minute integer check(start_minute between 0 and 1439),
  items jsonb not null check(jsonb_typeof(items)='array'),
  revision bigint not null default 1,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null,
  foreign key(service_id,team_id) references public.setlists(id,team_id) on delete cascade
);
create index if not exists cuemap_service_flow_team on public.cuemap_service_flow(team_id);
alter table public.cuemap_service_flow enable row level security;
revoke all on public.cuemap_service_flow from public,anon,authenticated;
grant select on public.cuemap_service_flow to authenticated;
drop policy if exists cuemap_service_flow_read on public.cuemap_service_flow;
create policy cuemap_service_flow_read on public.cuemap_service_flow for select to authenticated
  using(public.team_access(team_id,1));

-- A flow is a separate draft with a service revision + flow revision guard.
-- Reordering songs here updates the canonical song order atomically. Adding
-- or removing songs remains in the existing setlist editor. The RPC compares
-- the exact multiset of song occurrences, including repeated songs.
create or replace function public.cuemap_save_service_flow(
  p_service uuid,p_service_revision text,p_flow_revision bigint,
  p_start_minute integer,p_items jsonb
)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_service public.setlists%rowtype;
  v_flow public.cuemap_service_flow%rowtype;
  v_plan public.setlists%rowtype;
  v_item jsonb;
  v_flag boolean;
  v_songs jsonb;
  v_old_songs jsonb;
  v_new_sorted jsonb;
  v_old_sorted jsonb;
  v_current_revision bigint;
begin
  select * into v_service from public.setlists where id=p_service;
  if not found or not public.team_access(v_service.team_id,2) then
    raise exception 'Service editing access required';
  end if;
  -- Serialize concurrent edits, also with the legacy setlist editor.
  select * into v_service from public.setlists where id=p_service for update;
  if not found or not public.team_access(v_service.team_id,2) then
    raise exception 'Service editing access required';
  end if;
  if p_service_revision is null or v_service.revision::text is distinct from p_service_revision then
    raise exception 'This service changed. Copy your flow and reopen the latest service.';
  end if;
  select * into v_flow from public.cuemap_service_flow where service_id=p_service for update;
  v_flag:=found;
  if (v_flag and v_flow.revision is distinct from p_flow_revision)
     or (not v_flag and p_flow_revision is not null) then
    raise exception 'This flow changed. Copy your draft and reopen the latest service.';
  end if;
  if p_start_minute is not null and p_start_minute not between 0 and 1439 then
    raise exception 'Select a valid start time';
  end if;
  if p_items is null or jsonb_typeof(p_items)<>'array' then raise exception 'Invalid service flow';end if;
  if jsonb_array_length(p_items)>150 or pg_column_size(p_items)>160000 then
    raise exception 'A flow supports up to 150 items and limited text';
  end if;
  for v_item in select value from jsonb_array_elements(p_items)
  loop
    if jsonb_typeof(v_item)<>'object'
      or (v_item - array['id','kind','song_id','title','lead','cue','duration_minutes']) <> '{}'::jsonb
      or coalesce(jsonb_typeof(v_item->'id'),'')<>'string'
      or length(btrim(coalesce(v_item->>'id',''))) not between 1 and 80
      or coalesce(v_item->>'kind','') not in
        ('song','welcome','prayer','reading','message','announcement','offering','communion','transition','other')
      or coalesce(jsonb_typeof(v_item->'title'),'')<>'string'
      or coalesce(jsonb_typeof(v_item->'lead'),'')<>'string'
      or coalesce(jsonb_typeof(v_item->'cue'),'')<>'string'
      or length(v_item->>'title')>120
      or length(v_item->>'lead')>80
      or length(v_item->>'cue')>300 then
      raise exception 'Invalid service flow item';
    end if;
    if v_item->>'kind'='song' then
      if coalesce(jsonb_typeof(v_item->'song_id'),'')<>'string' or length(v_item->>'song_id') not between 1 and 80 then
        raise exception 'Invalid song occurrence';
      end if;
    elsif nullif(btrim(v_item->>'title'),'') is null or v_item->>'song_id' is not null then
      raise exception 'A non-song moment needs a title and cannot contain a song reference';
    end if;
    if v_item->>'duration_minutes' is not null then
      if jsonb_typeof(v_item->'duration_minutes')<>'number' or (v_item->>'duration_minutes') !~ '^[0-9]{1,3}$' then
        raise exception 'Use a whole-number duration';
      end if;
      if (v_item->>'duration_minutes')::integer not between 0 and 360 then
        raise exception 'Duration must be between 0 and 360 minutes';
      end if;
    end if;
  end loop;
  if exists(select 1 from jsonb_array_elements(p_items) as f(item) group by item->>'id' having count(*)>1) then
    raise exception 'Flow item IDs must be unique';
  end if;
  select coalesce(jsonb_agg(to_jsonb(item->>'song_id') order by ord),'[]'::jsonb) into v_songs
    from jsonb_array_elements(p_items) with ordinality f(item,ord) where item->>'kind'='song';
  v_old_songs:=coalesce(to_jsonb(v_service.song_ids),'[]'::jsonb);
  if jsonb_typeof(v_old_songs)<>'array' then raise exception 'Invalid current song order';end if;
  select coalesce(jsonb_agg(value order by value),'[]'::jsonb) into v_new_sorted from jsonb_array_elements(v_songs);
  select coalesce(jsonb_agg(value order by value),'[]'::jsonb) into v_old_sorted from jsonb_array_elements(v_old_songs);
  if v_new_sorted is distinct from v_old_sorted then
    raise exception 'Add or remove songs in the saved setlist first. This flow must include every song occurrence.';
  end if;

  if v_songs is distinct from v_old_songs then
    -- Match the installed column type; no assumptions about uuid[] vs jsonb.
    v_plan:=jsonb_populate_record(null::public.setlists,jsonb_build_object('song_ids',v_songs));
    update public.setlists set song_ids=v_plan.song_ids where id=p_service
      returning * into v_service;
  else
    -- Phase 15 already notifies members when the canonical song order changes.
    -- Send one alert here only for flow-only changes.
    if not v_flag or v_flow.items is distinct from p_items or v_flow.start_minute is distinct from p_start_minute then
      insert into public.cuemap_schedule_notifications(team_id,user_id,service_id,kind,title,detail)
      select distinct v_service.team_id,a.user_id,p_service,'service_change','Service flow updated',
        coalesce(v_service.name,'Service')||' · '||coalesce(left(v_service.service_date::text,10),'Date unavailable')
      from public.cuemap_service_assignments a
      where a.service_id=p_service and a.team_id=v_service.team_id and a.status<>'declined';
    end if;
  end if;
  insert into public.cuemap_service_flow as existing(service_id,team_id,start_minute,items,revision,updated_at,updated_by)
    values(p_service,v_service.team_id,p_start_minute,p_items,1,now(),auth.uid())
  on conflict(service_id) do update set
    start_minute=excluded.start_minute,items=excluded.items,
    revision=existing.revision+1,updated_at=now(),updated_by=auth.uid()
  returning revision into v_current_revision;
  return jsonb_build_object('service_revision',v_service.revision::text,'flow_revision',v_current_revision);
end $$;

revoke execute on function public.cuemap_save_service_flow(uuid,text,bigint,integer,jsonb) from public,anon,authenticated;
grant execute on function public.cuemap_save_service_flow(uuid,text,bigint,integer,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;

select c.relname as table_name,c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname='cuemap_service_flow';
