-- CueMap Phase 17: connected live worship. Apply after Phase 16.
begin;
do $$
begin
  if to_regclass('public.setlists') is null
     or to_regclass('public.cuemap_service_assignments') is null
     or to_regprocedure('public.team_access(uuid,integer)') is null then
    raise exception 'Apply the earlier CueMap scheduling migrations first';
  end if;
end $$;

create table if not exists public.cuemap_live_snapshots (
  service_id uuid primary key,
  team_id uuid not null,
  session_id uuid not null,
  service_name text not null,
  songs jsonb not null check(jsonb_typeof(songs)='array'),
  created_at timestamptz not null default now(),
  foreign key(service_id,team_id) references public.setlists(id,team_id) on delete cascade
);
create table if not exists public.cuemap_live_sessions (
  service_id uuid primary key,
  team_id uuid not null,
  session_id uuid not null,
  controller_id uuid references public.profiles(id) on delete set null,
  active boolean not null default true,
  song_index integer not null check(song_index>=0),
  cue_index integer not null check(cue_index>=-1),
  revision bigint not null check(revision>=1),
  updated_at timestamptz not null default now(),
  foreign key(service_id,team_id) references public.setlists(id,team_id) on delete cascade
);
alter table public.cuemap_live_snapshots enable row level security;
alter table public.cuemap_live_sessions enable row level security;
revoke all on public.cuemap_live_snapshots,public.cuemap_live_sessions from public,anon,authenticated;
grant select on public.cuemap_live_snapshots,public.cuemap_live_sessions to authenticated;
drop policy if exists live_snapshot_read on public.cuemap_live_snapshots;
create policy live_snapshot_read on public.cuemap_live_snapshots for select to authenticated
  using(public.team_access(team_id,1));
drop policy if exists live_session_read on public.cuemap_live_sessions;
create policy live_session_read on public.cuemap_live_sessions for select to authenticated
  using(public.team_access(team_id,1));

create or replace function public.cuemap_live_can_control(p_service uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(
    select 1 from public.setlists s where s.id=p_service and (
      public.team_access(s.team_id,3) or (
        public.team_access(s.team_id,1) and exists (
          select 1 from public.cuemap_service_assignments a
          where a.service_id=s.id and a.team_id=s.team_id and a.user_id=auth.uid()
            and lower(btrim(a.role)) in ('worship leader','music director')
            and a.status in ('accepted','confirmed')
        )
      )
    )
  );
$$;

create or replace function public.cuemap_start_live_session(p_service uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_service public.setlists%rowtype;
  v_row public.cuemap_live_sessions%rowtype;
  v_songs jsonb;
  v_ids jsonb;
  v_session uuid := gen_random_uuid();
begin
  if not public.cuemap_live_can_control(p_service) then raise exception 'Live leader access required'; end if;
  select * into v_service from public.setlists where id=p_service for update;
  if not found or not public.cuemap_live_can_control(p_service) then raise exception 'Service unavailable'; end if;
  select * into v_row from public.cuemap_live_sessions where service_id=p_service for update;
  if found and v_row.active then raise exception 'A live session is already active'; end if;
  v_ids:=coalesce(to_jsonb(v_service.song_ids),'[]'::jsonb);
  if jsonb_typeof(v_ids)<>'array' then raise exception 'Invalid song order'; end if;
  if jsonb_array_length(v_ids) not between 1 and 200 then raise exception 'Live sessions require 1 to 200 songs'; end if;

  -- Build one immutable, ordered snapshot on the server. Whitelist shared cues only.
  select jsonb_agg(jsonb_build_object(
    'roadmap_id',coalesce(s.value,'unavailable'),
    'available',r.id is not null,
    'title',case when r.id is null then 'Unavailable song' else coalesce(r.data->>'title','Untitled song') end,
    'artist',coalesce(r.data->>'artist',''),
    'key',coalesce(r.data->>'key',''),
    'time',coalesce(r.data->>'time',''),
    'sections',coalesce((
      select jsonb_agg(jsonb_build_object(
        'type',coalesce(c.value->>'type','Section'),
        'cue',coalesce(c.value->>'cue',''),
        'section_id',c.value->>'section_id',
        'bars',coalesce(c.value->>'bars','')
      ) order by c.ordinality)
      from jsonb_array_elements(case when jsonb_typeof(r.data->'sections')='array'
        then r.data->'sections' else '[]'::jsonb end) with ordinality c(value,ordinality)
      where jsonb_typeof(c.value)='object'
    ),'[]'::jsonb)
  ) order by s.ordinality) into v_songs
  from jsonb_array_elements_text(v_ids) with ordinality s(value,ordinality)
  left join public.roadmaps r on r.id::text=s.value and r.team_id=v_service.team_id;
  if octet_length(v_songs::text)>2000000 then raise exception 'Live snapshot exceeds 2 MB; shorten the service'; end if;

  insert into public.cuemap_live_snapshots(service_id,team_id,session_id,service_name,songs)
  values(p_service,v_service.team_id,v_session,coalesce(v_service.name,'Untitled service'),v_songs)
  on conflict(service_id) do update set team_id=excluded.team_id,session_id=excluded.session_id,
    service_name=excluded.service_name,songs=excluded.songs,created_at=now();
  insert into public.cuemap_live_sessions(service_id,team_id,session_id,controller_id,active,song_index,cue_index,revision)
  values(p_service,v_service.team_id,v_session,auth.uid(),true,0,
    case when jsonb_array_length(v_songs->0->'sections')=0 then -1 else 0 end,1)
  on conflict(service_id) do update set team_id=excluded.team_id,session_id=excluded.session_id,
    controller_id=excluded.controller_id,active=true,song_index=excluded.song_index,
    cue_index=excluded.cue_index,revision=1,updated_at=now()
  returning * into v_row;
  return to_jsonb(v_row);
end $$;

create or replace function public.cuemap_set_live_cursor(p_service uuid,p_session uuid,p_revision bigint,p_song integer,p_cue integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_row public.cuemap_live_sessions%rowtype; v_songs jsonb; v_count integer;
begin
  if not public.cuemap_live_can_control(p_service) then raise exception 'Live leader access required'; end if;
  select * into v_row from public.cuemap_live_sessions where service_id=p_service for update;
  if not found or not v_row.active or v_row.session_id is distinct from p_session or
     v_row.revision is distinct from p_revision or v_row.controller_id is distinct from auth.uid()
     or not public.cuemap_live_can_control(p_service) then
    raise exception 'Live session changed or control was lost; reconnect';
  end if;
  select songs into v_songs from public.cuemap_live_snapshots where service_id=p_service and session_id=p_session;
  if not found or p_song is null or p_cue is null or p_song<0 or p_song>=jsonb_array_length(v_songs) then
    raise exception 'Invalid song position';
  end if;
  v_count:=jsonb_array_length(v_songs->p_song->'sections');
  if (v_count=0 and p_cue<>-1) or (v_count>0 and (p_cue<0 or p_cue>=v_count)) then
    raise exception 'Invalid cue position';
  end if;
  update public.cuemap_live_sessions set song_index=p_song,cue_index=p_cue,revision=revision+1,updated_at=now()
    where service_id=p_service returning * into v_row;
  return to_jsonb(v_row);
end $$;

create or replace function public.cuemap_take_live_control(p_service uuid,p_session uuid,p_revision bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_row public.cuemap_live_sessions%rowtype;
begin
  if not public.cuemap_live_can_control(p_service) then raise exception 'Live leader access required'; end if;
  select * into v_row from public.cuemap_live_sessions where service_id=p_service for update;
  if not found or not v_row.active or v_row.session_id is distinct from p_session
     or v_row.revision is distinct from p_revision or not public.cuemap_live_can_control(p_service) then
    raise exception 'Live session changed; refresh and try again';
  end if;
  update public.cuemap_live_sessions set controller_id=auth.uid(),revision=revision+1,updated_at=now()
    where service_id=p_service returning * into v_row;
  return to_jsonb(v_row);
end $$;

create or replace function public.cuemap_end_live_session(p_service uuid,p_session uuid,p_revision bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_row public.cuemap_live_sessions%rowtype;
begin
  if not public.cuemap_live_can_control(p_service) then raise exception 'Live leader access required'; end if;
  select * into v_row from public.cuemap_live_sessions where service_id=p_service for update;
  if not found or not v_row.active or v_row.session_id is distinct from p_session or
     v_row.revision is distinct from p_revision or v_row.controller_id is distinct from auth.uid()
     or not public.cuemap_live_can_control(p_service) then raise exception 'Live session changed or control was lost'; end if;
  update public.cuemap_live_sessions set active=false,revision=revision+1,updated_at=now()
    where service_id=p_service returning * into v_row;
  return to_jsonb(v_row);
end $$;

revoke execute on function public.cuemap_live_can_control(uuid),
  public.cuemap_start_live_session(uuid),public.cuemap_set_live_cursor(uuid,uuid,bigint,integer,integer),
  public.cuemap_take_live_control(uuid,uuid,bigint),public.cuemap_end_live_session(uuid,uuid,bigint)
  from public,anon,authenticated;
grant execute on function public.cuemap_live_can_control(uuid),
  public.cuemap_start_live_session(uuid),public.cuemap_set_live_cursor(uuid,uuid,bigint,integer,integer),
  public.cuemap_take_live_control(uuid,uuid,bigint),public.cuemap_end_live_session(uuid,uuid,bigint)
  to authenticated;

do $$
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime')
    and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='cuemap_live_sessions') then
    alter publication supabase_realtime add table public.cuemap_live_sessions;
  end if;
end $$;
notify pgrst,'reload schema';
commit;
