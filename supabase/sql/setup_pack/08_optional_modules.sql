-- 08_optional_modules.sql
-- Optional modules: ideas/projects, vshub, ijam research, ios widgets.


-- ---- supabase_ideas_projects_split.sql ----

-- ============================================================
-- VibeSelangor: Idea Submitted vs Project Submitted Split
-- Run in Supabase SQL Editor (safe/idempotent)
-- ============================================================

-- 1) Core tables
create table if not exists public.ideas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  problem_statement text,
  status text not null default 'submitted'
    check (status in ('draft', 'submitted', 'archived')),
  source text not null default 'manual',
  submitted_at timestamptz default now(),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  idea_id uuid references public.ideas(id) on delete set null,
  title text not null,
  one_liner text,
  final_url text,
  repo_url text,
  demo_url text,
  district text,
  source_progress_id uuid,
  status text not null default 'submitted'
    check (status in ('draft', 'in_progress', 'submitted', 'verified')),
  submitted_at timestamptz default now(),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create unique index if not exists idx_ideas_user_title_unique
  on public.ideas(user_id, lower(title));

create index if not exists idx_ideas_user_status_submitted_at
  on public.ideas(user_id, status, submitted_at desc);

create unique index if not exists idx_projects_source_progress_unique
  on public.projects(source_progress_id)
  where source_progress_id is not null;

create index if not exists idx_projects_user_status_submitted_at
  on public.projects(user_id, status, submitted_at desc);

-- 2) Updated-at trigger helper
create or replace function public.vs_set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'trg_ideas_updated_at') then
    create trigger trg_ideas_updated_at
      before update on public.ideas
      for each row execute function public.vs_set_updated_at();
  end if;
end $$;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'trg_projects_updated_at') then
    create trigger trg_projects_updated_at
      before update on public.projects
      for each row execute function public.vs_set_updated_at();
  end if;
end $$;

-- 3) Backfill ideas from profiles.idea_title
insert into public.ideas (user_id, title, problem_statement, status, source, submitted_at)
select
  p.id as user_id,
  trim(p.idea_title) as title,
  nullif(trim(p.problem_statement), '') as problem_statement,
  'submitted' as status,
  'profiles_backfill' as source,
  coalesce(p.updated_at, p.created_at, now()) as submitted_at
from public.profiles p
where coalesce(trim(p.idea_title), '') <> ''
  and not exists (
    select 1
    from public.ideas i
    where i.user_id = p.id
      and lower(i.title) = lower(trim(p.idea_title))
  );

-- 4) Backfill projects from builder_progress
-- Handles both project_url and submission_url schemas.
insert into public.projects (
  user_id,
  idea_id,
  title,
  one_liner,
  final_url,
  repo_url,
  demo_url,
  district,
  source_progress_id,
  status,
  submitted_at,
  created_at
)
select
  bp.user_id,
  (
    select i.id
    from public.ideas i
    where i.user_id = bp.user_id
    order by i.submitted_at desc nulls last, i.created_at desc
    limit 1
  ) as idea_id,
  coalesce(nullif(trim(bp.project_name), ''), nullif(trim(bp.project_title), ''), 'Untitled Project') as title,
  nullif(trim(coalesce(bp.one_liner, bp.description)), '') as one_liner,
  nullif(trim(coalesce(bp.submission_url, bp.project_url, bp.demo_url, bp.github_url)), '') as final_url,
  nullif(trim(bp.github_url), '') as repo_url,
  nullif(trim(bp.demo_url), '') as demo_url,
  bp.district,
  bp.id as source_progress_id,
  case
    when coalesce(trim(bp.submission_url), trim(bp.project_url), trim(bp.demo_url), trim(bp.github_url), '') <> ''
      then 'submitted'
    else 'in_progress'
  end as status,
  coalesce(bp.updated_at, bp.created_at, now()) as submitted_at,
  coalesce(bp.created_at, now()) as created_at
from public.builder_progress bp
where not exists (
  select 1 from public.projects p where p.source_progress_id = bp.id
);

-- 5) Views for metrics + compatibility
create or replace view public.vs_metrics_overview as
select
  (
    select count(*)
    from public.profiles p
    where coalesce(lower(p.role), 'builder') not in ('owner', 'admin')
  )::int as builders_count,
  (
    select count(*)
    from public.ideas i
    where i.status = 'submitted'
  )::int as ideas_submitted_count,
  (
    select count(*)
    from public.projects p
    where p.status in ('submitted', 'verified')
      and coalesce(trim(p.final_url), '') <> ''
  )::int as projects_submitted_count;

create or replace view public.vs_builder_pipeline as
select
  p.id as profile_id,
  p.full_name,
  p.district,
  i.id as idea_id,
  i.title as idea_title,
  i.status as idea_status,
  pr.id as project_id,
  pr.title as project_title,
  pr.status as project_status,
  pr.final_url,
  pr.submitted_at as project_submitted_at
from public.profiles p
left join lateral (
  select i1.*
  from public.ideas i1
  where i1.user_id = p.id
  order by i1.submitted_at desc nulls last, i1.created_at desc
  limit 1
) i on true
left join lateral (
  select pr1.*
  from public.projects pr1
  where pr1.user_id = p.id
  order by pr1.submitted_at desc nulls last, pr1.created_at desc
  limit 1
) pr on true;

-- 6) RLS
alter table public.ideas enable row level security;
alter table public.projects enable row level security;

do $$ begin
  if not exists (
    select 1 from pg_policies
    where tablename = 'ideas' and policyname = 'Public read submitted ideas'
  ) then
    create policy "Public read submitted ideas"
      on public.ideas for select
      using (status = 'submitted');
  end if;
end $$;

do $$ begin
  if not exists (
    select 1 from pg_policies
    where tablename = 'ideas' and policyname = 'Owner manage own ideas'
  ) then
    create policy "Owner manage own ideas"
      on public.ideas for all
      using (auth.uid() = user_id)
      with check (auth.uid() = user_id);
  end if;
end $$;

do $$ begin
  if not exists (
    select 1 from pg_policies
    where tablename = 'projects' and policyname = 'Public read submitted projects'
  ) then
    create policy "Public read submitted projects"
      on public.projects for select
      using (status in ('submitted', 'verified'));
  end if;
end $$;

do $$ begin
  if not exists (
    select 1 from pg_policies
    where tablename = 'projects' and policyname = 'Owner manage own projects'
  ) then
    create policy "Owner manage own projects"
      on public.projects for all
      using (auth.uid() = user_id)
      with check (auth.uid() = user_id);
  end if;
end $$;

-- 7) Quick verification output
select * from public.vs_metrics_overview;




-- ---- supabase_vshub.sql ----

-- VSHub App Store + Community Messaging schema
-- Run in Supabase SQL editor (once).

-- ─── VSHub App Store ──────────────────────────────────────────────────────────

create table if not exists public.vshub_apps (
  id uuid primary key default gen_random_uuid(),
  builder_id uuid references auth.users on delete set null,
  title text not null,
  description text,
  url text,
  tags text[] default '{}',
  likes int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.vshub_reviews (
  id uuid primary key default gen_random_uuid(),
  app_id uuid references public.vshub_apps(id) on delete cascade,
  reviewer_id uuid references auth.users on delete set null,
  rating int check (rating between 1 and 5),
  body text,
  created_at timestamptz not null default now()
);

-- Indexes
create index if not exists idx_vshub_apps_created on public.vshub_apps (created_at desc);
create index if not exists idx_vshub_reviews_app on public.vshub_reviews (app_id);

-- RLS
alter table public.vshub_apps enable row level security;
alter table public.vshub_reviews enable row level security;

drop policy if exists vshub_apps_select on public.vshub_apps;
create policy vshub_apps_select on public.vshub_apps for select to anon, authenticated using (true);

drop policy if exists vshub_apps_insert on public.vshub_apps;
create policy vshub_apps_insert on public.vshub_apps for insert to anon, authenticated with check (true);

drop policy if exists vshub_apps_update_likes on public.vshub_apps;
create policy vshub_apps_update_likes on public.vshub_apps for update to anon, authenticated using (true) with check (true);

drop policy if exists vshub_reviews_select on public.vshub_reviews;
create policy vshub_reviews_select on public.vshub_reviews for select to anon, authenticated using (true);

drop policy if exists vshub_reviews_insert on public.vshub_reviews;
create policy vshub_reviews_insert on public.vshub_reviews for insert to anon, authenticated with check (true);

grant select, insert, update on public.vshub_apps to anon, authenticated;
grant select, insert on public.vshub_reviews to anon, authenticated;

-- ─── Community Messaging ──────────────────────────────────────────────────────

create table if not exists public.messages (
  id bigserial primary key,
  channel text not null default 'general',
  sender_id uuid references auth.users on delete set null,
  content text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_messages_channel_created on public.messages (channel, created_at desc);

alter table public.messages enable row level security;

drop policy if exists messages_select on public.messages;
create policy messages_select on public.messages for select to anon, authenticated using (true);

drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages for insert to anon, authenticated with check (true);

grant select, insert on public.messages to anon, authenticated;

-- Enable realtime for messages
-- Run this separately in the Supabase dashboard under Database → Replication:
--   alter publication supabase_realtime add table public.messages;



-- ---- supabase_ijam_research.sql ----

-- IJAM_BOT research telemetry schema
-- Run this in Supabase SQL editor.

create table if not exists public.ijam_research_events (
  id bigserial primary key,
  event_type text not null,
  runtime_mode text not null default 'offline',
  page text not null default 'landing',
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_ijam_research_events_created_at
  on public.ijam_research_events (created_at desc);

create index if not exists idx_ijam_research_events_type
  on public.ijam_research_events (event_type);

alter table public.ijam_research_events enable row level security;

create table if not exists public.ijam_consciousness_snapshots (
  id bigserial primary key,
  runtime_mode text not null default 'offline',
  source text not null default 'landing',
  readiness int not null default 0,
  prompt_text text not null,
  snapshot jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_ijam_consciousness_snapshots_created_at
  on public.ijam_consciousness_snapshots (created_at desc);

alter table public.ijam_consciousness_snapshots enable row level security;

-- Public insert/select for browser telemetry (adjust if you want stricter auth).
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'ijam_research_events'
      and policyname = 'ijam_research_events_insert_public'
  ) then
    create policy ijam_research_events_insert_public
      on public.ijam_research_events
      for insert
      to anon, authenticated
      with check (true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'ijam_research_events'
      and policyname = 'ijam_research_events_select_public'
  ) then
    create policy ijam_research_events_select_public
      on public.ijam_research_events
      for select
      to anon, authenticated
      using (true);
  end if;
end $$;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'ijam_consciousness_snapshots'
      and policyname = 'ijam_consciousness_snapshots_insert_public'
  ) then
    create policy ijam_consciousness_snapshots_insert_public
      on public.ijam_consciousness_snapshots
      for insert
      to anon, authenticated
      with check (true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'ijam_consciousness_snapshots'
      and policyname = 'ijam_consciousness_snapshots_select_public'
  ) then
    create policy ijam_consciousness_snapshots_select_public
      on public.ijam_consciousness_snapshots
      for select
      to anon, authenticated
      using (true);
  end if;
end $$;

create or replace view public.website_analytics_summary as
select
  count(*) filter (where event_type = 'page_view')::int as page_views,
  count(*)::int as total_events,
  count(*) filter (where event_type = 'chat_user_message')::int as chat_messages,
  count(*) filter (where event_type = 'chat_ai_response')::int as ai_calls,
  count(*) filter (where event_type = 'chat_local_response')::int as local_responses,
  count(*) filter (
    where event_type in ('segmented_intent_router', 'segmented_knowledge_base')
  )::int as segmented_calls,
  (
    count(*) filter (where event_type = 'chat_local_response') * 350
    + count(*) filter (
      where event_type in ('segmented_intent_router', 'segmented_knowledge_base')
    ) * 180
  )::int as token_saved_estimate,
  (
    select count(*)::int
    from public.ijam_consciousness_snapshots s
    where s.created_at >= now() - interval '30 days'
  ) as consciousness_uploads
from public.ijam_research_events
where created_at >= now() - interval '30 days';

grant select on public.website_analytics_summary to anon, authenticated;
grant insert, select on public.ijam_consciousness_snapshots to anon, authenticated;



-- ---- supabase_ios_widgets.sql ----

-- Apple-style iPad widget analytics for LandingPage terminal
-- Run in Supabase SQL editor.

create table if not exists public.web_analytics_events (
  id bigserial primary key,
  event_type text not null default 'page_view',
  session_id text not null,
  source text not null default 'direct',
  device_type text not null default 'desktop',
  os_name text not null default 'other',
  country_guess text not null default 'UN',
  path text not null default '/',
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_web_analytics_events_created_at
  on public.web_analytics_events (created_at desc);

create index if not exists idx_web_analytics_events_session
  on public.web_analytics_events (session_id);

alter table public.web_analytics_events enable row level security;

drop policy if exists web_analytics_events_insert_public on public.web_analytics_events;
create policy web_analytics_events_insert_public
  on public.web_analytics_events
  for insert
  to anon, authenticated
  with check (true);

drop policy if exists web_analytics_events_select_public on public.web_analytics_events;
create policy web_analytics_events_select_public
  on public.web_analytics_events
  for select
  to anon, authenticated
  using (true);

create or replace view public.website_analytics_widgets as
with recent as (
  select *
  from public.web_analytics_events
  where created_at >= now() - interval '30 days'
),
sessions as (
  select
    session_id,
    count(*) as events_in_session
  from recent
  group by session_id
),
bounce as (
  select
    case
      when count(*) = 0 then 0
      else round((count(*) filter (where events_in_session = 1)::numeric / count(*)::numeric) * 100, 1)
    end as bounce_rate
  from sessions
),
top_country as (
  select country_guess
  from recent
  group by country_guess
  order by count(*) desc
  limit 1
),
device_mix as (
  select string_agg(device_type || ':' || pct || '%', ' | ' order by cnt desc) as mix
  from (
    select
      device_type,
      count(*) as cnt,
      round((count(*)::numeric / nullif((select count(*) from recent), 0)::numeric) * 100, 1) as pct
    from recent
    group by device_type
  ) d
),
os_mix as (
  select string_agg(os_name || ':' || pct || '%', ' | ' order by cnt desc) as mix
  from (
    select
      os_name,
      count(*) as cnt,
      round((count(*)::numeric / nullif((select count(*) from recent), 0)::numeric) * 100, 1) as pct
    from recent
    group by os_name
  ) o
),
top_source as (
  select source
  from recent
  group by source
  order by count(*) desc
  limit 1
)
select
  (select count(*) from sessions)::int as visitors,
  (select count(*) from recent)::int as page_views,
  coalesce((select bounce_rate from bounce), 0)::numeric as bounce_rate,
  coalesce((select country_guess from top_country), '--')::text as top_country,
  coalesce((select mix from device_mix), '--')::text as device_mix,
  coalesce((select mix from os_mix), '--')::text as os_mix,
  coalesce((select source from top_source), '--')::text as top_source;

grant insert, select on public.web_analytics_events to anon, authenticated;
grant select on public.website_analytics_widgets to anon, authenticated;

