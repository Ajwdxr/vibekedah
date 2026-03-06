-- ============================================================
-- VibeKedah Supabase Setup (All-in-One, One-Shot Execution)
-- Purpose: merged execution of setup pack scripts in canonical order.
-- Merged at: 2026-03-06 21:58:01 +08:00
-- Source files:
--   00_extensions_and_helpers.sql
--   01_core_schema.sql
--   02_compat_alterations.sql
--   03_showcase_social.sql
--   04_certificates_and_hall_of_fame.sql
--   05_forum_ai_likes.sql
--   06_ketam_board.sql
--   07_assistant_features.sql
--   08_optional_modules.sql
--   09_storage_and_storage_rls.sql
--   10_realtime_publication.sql
-- Re-run safety: idempotent-oriented; existing dependencies (e.g. auth.users)
-- must exist in target Supabase project.
-- ============================================================

-- ==================== BEGIN 00_extensions_and_helpers.sql ====================
-- 00_extensions_and_helpers.sql
-- Foundation helpers used by subsequent migrations.

create extension if not exists pgcrypto;

create or replace function public.update_updated_at_column()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
-- ===================== END 00_extensions_and_helpers.sql =====================

-- ==================== BEGIN 01_core_schema.sql ====================
-- ============================================================
-- VibeSelangor — Complete Supabase Schema
-- Run this in: Supabase Dashboard → SQL Editor → New Query
-- Safe to re-run: uses IF NOT EXISTS + DO $$ blocks
-- ============================================================

-- ─── 1. PROFILES ────────────────────────────────────────────
-- Core user profile table (linked to auth.users)
create table if not exists profiles (
  id uuid references auth.users(id) on delete cascade primary key,
  full_name text,
  district text,
  role text default 'builder' check (role in ('owner', 'admin', 'builder')),
  idea_title text,
  problem_statement text,
  threads_handle text,
  whatsapp_contact text,
  discord_tag text,
  about_yourself text,
  program_goal text,
  onboarding_completed boolean default false,
  avatar_url text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ─── 2. COHORT CLASSES ──────────────────────────────────────
-- Sprint sessions / live classes
create table if not exists cohort_classes (
  id uuid default gen_random_uuid() primary key,
  title text not null,
  date date,
  time text,
  status text default 'Upcoming' check (status in ('Upcoming', 'Active', 'Completed', 'Scheduled')),
  type text default 'Standard',
  description text,
  recording_url text,
  created_at timestamptz default now()
);

-- ─── 3. COHORT ATTENDANCE ───────────────────────────────────
-- Tracks which builder attended which class
create table if not exists cohort_attendance (
  id uuid default gen_random_uuid() primary key,
  profile_id uuid references profiles(id) on delete cascade,
  class_id uuid references cohort_classes(id) on delete cascade,
  status text default 'Present' check (status in ('Present', 'Absent', 'Late')),
  marked_at timestamptz default now(),
  unique(profile_id, class_id)
);

-- ─── 4. BUILDER PROGRESS (Submissions) ──────────────────────
-- Project submissions / progress updates from builders
create table if not exists builder_progress (
  id uuid default gen_random_uuid() primary key,
  user_id uuid references auth.users(id) on delete cascade,
  builder_name text,
  project_title text,
  project_url text,
  description text,
  screenshot_url text,
  district text,
  tags text[],
  likes int default 0,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ─── 5. FORUM POSTS ─────────────────────────────────────────
create table if not exists forum_posts (
  id uuid default gen_random_uuid() primary key,
  user_id uuid references auth.users(id) on delete cascade,
  builder_name text,
  title text not null,
  body text not null,
  pinned boolean default false,
  reply_count int default 0,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ─── 6. FORUM REPLIES ───────────────────────────────────────
create table if not exists forum_replies (
  id uuid default gen_random_uuid() primary key,
  post_id uuid references forum_posts(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  builder_name text,
  body text not null,
  created_at timestamptz default now()
);

-- ─── 7. LIVE CLASS CHAT ─────────────────────────────────────
create table if not exists class_chat (
  id uuid default gen_random_uuid() primary key,
  class_id uuid references cohort_classes(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  builder_name text,
  message text not null,
  created_at timestamptz default now()
);

-- ─── 8. BUILDER GAME ────────────────────────────────────────
-- One row per builder — tracks their game state in Builder Studio
create table if not exists builder_game (
  id uuid default gen_random_uuid() primary key,
  user_id uuid references auth.users(id) on delete cascade not null unique,
  vibes int default 0,                        -- Current spendable vibes
  total_vibes_earned int default 0,           -- Lifetime vibes (for leaderboard)
  level int default 1,                        -- Current level (1–10)
  xp int default 0,                           -- Total XP earned
  build_rate int default 1,                   -- Vibes earned per hour (idle)
  room_items text[] default ARRAY['desk_basic'], -- Owned shop items
  last_idle_claim timestamptz default now(),  -- Last time idle vibes were claimed
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ─── 9. INDEXES ─────────────────────────────────────────────
-- Speed up common queries

create index if not exists idx_profiles_district on profiles(district);
create index if not exists idx_profiles_role on profiles(role);

create index if not exists idx_cohort_classes_status on cohort_classes(status);
create index if not exists idx_cohort_classes_date on cohort_classes(date);

create index if not exists idx_attendance_profile on cohort_attendance(profile_id);
create index if not exists idx_attendance_class on cohort_attendance(class_id);

create index if not exists idx_builder_progress_user on builder_progress(user_id);
create index if not exists idx_builder_progress_created on builder_progress(created_at desc);

create index if not exists idx_forum_posts_created on forum_posts(created_at desc);
create index if not exists idx_forum_posts_pinned on forum_posts(pinned desc, created_at desc);

create index if not exists idx_forum_replies_post on forum_replies(post_id);

create index if not exists idx_class_chat_class on class_chat(class_id, created_at asc);

create index if not exists idx_builder_game_user on builder_game(user_id);
create index if not exists idx_builder_game_xp on builder_game(xp desc);
create index if not exists idx_builder_game_vibes on builder_game(total_vibes_earned desc);

-- ─── 10. ROW LEVEL SECURITY ─────────────────────────────────

alter table profiles enable row level security;
alter table cohort_classes enable row level security;
alter table cohort_attendance enable row level security;
alter table builder_progress enable row level security;
alter table forum_posts enable row level security;
alter table forum_replies enable row level security;
alter table class_chat enable row level security;
alter table builder_game enable row level security;

-- ─── PROFILES POLICIES ──────────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='profiles' and policyname='Public Read Profiles') then
    create policy "Public Read Profiles" on profiles for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='profiles' and policyname='Owner Update Profile') then
    create policy "Owner Update Profile" on profiles for update using (auth.uid() = id);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='profiles' and policyname='Owner Insert Profile') then
    create policy "Owner Insert Profile" on profiles for insert with check (auth.uid() = id);
  end if;
end $$;

-- ─── COHORT CLASSES POLICIES ────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_classes' and policyname='Public Read Classes') then
    create policy "Public Read Classes" on cohort_classes for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_classes' and policyname='Authenticated Insert Classes') then
    create policy "Authenticated Insert Classes" on cohort_classes for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_classes' and policyname='Authenticated Update Classes') then
    create policy "Authenticated Update Classes" on cohort_classes for update using (auth.role() = 'authenticated');
  end if;
end $$;

-- ─── COHORT ATTENDANCE POLICIES ─────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_attendance' and policyname='Authenticated Read Attendance') then
    create policy "Authenticated Read Attendance" on cohort_attendance for select using (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_attendance' and policyname='Authenticated Insert Attendance') then
    create policy "Authenticated Insert Attendance" on cohort_attendance for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='cohort_attendance' and policyname='Authenticated Update Attendance') then
    create policy "Authenticated Update Attendance" on cohort_attendance for update using (auth.role() = 'authenticated');
  end if;
end $$;

-- ─── BUILDER PROGRESS POLICIES ──────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_progress' and policyname='Public Read Progress') then
    create policy "Public Read Progress" on builder_progress for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_progress' and policyname='Authenticated Insert Progress') then
    create policy "Authenticated Insert Progress" on builder_progress for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_progress' and policyname='Owner Update Progress') then
    create policy "Owner Update Progress" on builder_progress for update using (auth.uid() = user_id);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_progress' and policyname='Owner Delete Progress') then
    create policy "Owner Delete Progress" on builder_progress for delete using (auth.uid() = user_id);
  end if;
end $$;

-- ─── FORUM POSTS POLICIES ───────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_posts' and policyname='Public Read Posts') then
    create policy "Public Read Posts" on forum_posts for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_posts' and policyname='Authenticated Insert Posts') then
    create policy "Authenticated Insert Posts" on forum_posts for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_posts' and policyname='Owner Update Posts') then
    create policy "Owner Update Posts" on forum_posts for update using (auth.uid() = user_id);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_posts' and policyname='Owner Delete Posts') then
    create policy "Owner Delete Posts" on forum_posts for delete using (auth.uid() = user_id);
  end if;
end $$;

-- ─── FORUM REPLIES POLICIES ─────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_replies' and policyname='Public Read Replies') then
    create policy "Public Read Replies" on forum_replies for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_replies' and policyname='Authenticated Insert Replies') then
    create policy "Authenticated Insert Replies" on forum_replies for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='forum_replies' and policyname='Owner Delete Replies') then
    create policy "Owner Delete Replies" on forum_replies for delete using (auth.uid() = user_id);
  end if;
end $$;

-- ─── CLASS CHAT POLICIES ────────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='class_chat' and policyname='Authenticated Read Chat') then
    create policy "Authenticated Read Chat" on class_chat for select using (auth.role() = 'authenticated');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='class_chat' and policyname='Authenticated Insert Chat') then
    create policy "Authenticated Insert Chat" on class_chat for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

-- ─── BUILDER GAME POLICIES ──────────────────────────────────
do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_game' and policyname='Public Read Game') then
    create policy "Public Read Game" on builder_game for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_game' and policyname='Owner Update Game') then
    create policy "Owner Update Game" on builder_game for update using (auth.uid() = user_id);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='builder_game' and policyname='Authenticated Insert Game') then
    create policy "Authenticated Insert Game" on builder_game for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

-- ─── 11. REALTIME ───────────────────────────────────────────
-- Enable realtime for live features (class chat, attendance, game, resources)
-- Run these in Supabase Dashboard → Database → Replication
-- Or uncomment and run here:

-- alter publication supabase_realtime add table class_chat;
-- alter publication supabase_realtime add table cohort_attendance;
-- alter publication supabase_realtime add table cohort_classes;
-- alter publication supabase_realtime add table builder_game;
-- alter publication supabase_realtime add table forum_posts;
-- alter publication supabase_realtime add table forum_replies;
-- alter publication supabase_realtime add table resources;

-- ─── 12. HELPER FUNCTION: Auto-update updated_at ────────────
create or replace function update_updated_at_column()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

-- Attach trigger to tables with updated_at
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'set_profiles_updated_at') then
    create trigger set_profiles_updated_at
      before update on profiles
      for each row execute function update_updated_at_column();
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'set_builder_progress_updated_at') then
    create trigger set_builder_progress_updated_at
      before update on builder_progress
      for each row execute function update_updated_at_column();
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'set_builder_game_updated_at') then
    create trigger set_builder_game_updated_at
      before update on builder_game
      for each row execute function update_updated_at_column();
  end if;
end $$;

-- ─── 13. RESOURCES ──────────────────────────────────────────
-- Educational resources for builders (tutorials, guides, tools)
create table if not exists resources (
  id uuid default gen_random_uuid() primary key,
  title text not null,
  description text not null,
  url text not null,
  category text default 'tutorial' check (category in ('tutorial', 'guide', 'code', 'tool')),
  difficulty text default 'beginner' check (difficulty in ('beginner', 'intermediate', 'advanced')),
  duration text,
  thumbnail text,
  tags text[],
  author text,
  published_at timestamptz default now(),
  views int default 0,
  rating numeric default 0,
  is_featured boolean default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- Enable RLS for resources table
alter table resources enable row level security;

-- ─── RESOURCES POLICIES ─────────────────────────────────────
-- Public can read all resources
do $$ begin
  if not exists (select 1 from pg_policies where tablename='resources' and policyname='Public Read Resources') then
    create policy "Public Read Resources" on resources for select using (true);
  end if;
end $$;

-- Only authenticated users can insert resources
do $$ begin
  if not exists (select 1 from pg_policies where tablename='resources' and policyname='Authenticated Insert Resources') then
    create policy "Authenticated Insert Resources" on resources for insert with check (auth.role() = 'authenticated');
  end if;
end $$;

-- Only authenticated users can update resources
do $$ begin
  if not exists (select 1 from pg_policies where tablename='resources' and policyname='Authenticated Update Resources') then
    create policy "Authenticated Update Resources" on resources for update using (auth.role() = 'authenticated');
  end if;
end $$;

-- ─── 14. STUDIO LIKES ───────────────────────────────────────
-- Builders can like each other's studios (one like per builder per studio)
create table if not exists studio_likes (
  id uuid default gen_random_uuid() primary key,
  target_user_id uuid not null references profiles(id) on delete cascade,
  liker_user_id uuid not null references profiles(id) on delete cascade,
  created_at timestamptz default now(),
  unique(target_user_id, liker_user_id)
);

create index if not exists idx_studio_likes_target on studio_likes(target_user_id);
create index if not exists idx_studio_likes_liker on studio_likes(liker_user_id);

alter table studio_likes enable row level security;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='studio_likes' and policyname='Public Read Studio Likes') then
    create policy "Public Read Studio Likes" on studio_likes for select using (true);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='studio_likes' and policyname='Authenticated Insert Studio Like') then
    create policy "Authenticated Insert Studio Like" on studio_likes for insert with check (auth.uid() = liker_user_id);
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_policies where tablename='studio_likes' and policyname='Owner Delete Studio Like') then
    create policy "Owner Delete Studio Like" on studio_likes for delete using (auth.uid() = liker_user_id);
  end if;
end $$;

-- ─── DONE ───────────────────────────────────────────────────
-- All tables, indexes, RLS policies, and triggers are set up.
-- The builder_game table is the key one needed for Builder Studio.

-- ===================== END 01_core_schema.sql =====================

-- ==================== BEGIN 02_compat_alterations.sql ====================
-- 02_compat_alterations.sql
-- Add compatibility columns expected by current app code without breaking legacy schema.


-- Profiles compatibility columns
alter table if exists public.profiles add column if not exists showcase_image text;
alter table if exists public.profiles add column if not exists website_url text;
alter table if exists public.profiles add column if not exists profile_image_url text;
alter table if exists public.profiles add column if not exists photo_url text;
alter table if exists public.profiles add column if not exists image_url text;

-- Builder progress modern + optional fields used by UI
alter table if exists public.builder_progress add column if not exists project_name text;
alter table if exists public.builder_progress add column if not exists submission_url text;
alter table if exists public.builder_progress add column if not exists one_liner text;
alter table if exists public.builder_progress add column if not exists status text default 'Draft';
alter table if exists public.builder_progress add column if not exists demo_url text;
alter table if exists public.builder_progress add column if not exists github_url text;
alter table if exists public.builder_progress add column if not exists image_url text;
alter table if exists public.builder_progress add column if not exists progress_update text;

-- Legacy compatibility aliases that some old code paths may still reference
alter table if exists public.builder_progress add column if not exists project_title text;
alter table if exists public.builder_progress add column if not exists project_url text;
alter table if exists public.builder_progress add column if not exists description text;

-- Keep status values constrained while allowing existing variants seen in app
alter table if exists public.builder_progress
  drop constraint if exists builder_progress_status_check;
alter table if exists public.builder_progress
  add constraint builder_progress_status_check
  check (status in ('Draft','Pending Review','Published','Archived','IdeaSubmitted'));

create index if not exists idx_builder_progress_status on public.builder_progress(status);
create index if not exists idx_builder_progress_submission_url on public.builder_progress(submission_url);

-- Ensure updated_at trigger exists on resources too (if table exists)
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='resources') then
    if not exists (select 1 from pg_trigger where tgname = 'set_resources_updated_at') then
      create trigger set_resources_updated_at
      before update on public.resources
      for each row execute function public.update_updated_at_column();
    end if;
  end if;
end
$$;
-- ===================== END 02_compat_alterations.sql =====================

-- ==================== BEGIN 03_showcase_social.sql ====================
-- 03_showcase_social.sql
-- Social interactions used by Showcase page. Coexists with studio_likes.

create table if not exists public.showcase_likes (
  id uuid primary key default gen_random_uuid(),
  content_key text not null,
  submission_ref text,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (content_key, user_id)
);

create table if not exists public.showcase_comments (
  id uuid primary key default gen_random_uuid(),
  content_key text not null,
  submission_ref text,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_showcase_likes_content_key on public.showcase_likes(content_key);
create index if not exists idx_showcase_likes_user on public.showcase_likes(user_id);
create index if not exists idx_showcase_comments_content_key_created on public.showcase_comments(content_key, created_at);
create index if not exists idx_showcase_comments_user on public.showcase_comments(user_id);

alter table public.showcase_likes enable row level security;
alter table public.showcase_comments enable row level security;

drop policy if exists showcase_likes_select_public on public.showcase_likes;
create policy showcase_likes_select_public
on public.showcase_likes
for select to anon, authenticated
using (true);

drop policy if exists showcase_likes_insert_auth on public.showcase_likes;
create policy showcase_likes_insert_auth
on public.showcase_likes
for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists showcase_likes_delete_owner on public.showcase_likes;
create policy showcase_likes_delete_owner
on public.showcase_likes
for delete to authenticated
using (auth.uid() = user_id);

drop policy if exists showcase_comments_select_public on public.showcase_comments;
create policy showcase_comments_select_public
on public.showcase_comments
for select to anon, authenticated
using (true);

drop policy if exists showcase_comments_insert_auth on public.showcase_comments;
create policy showcase_comments_insert_auth
on public.showcase_comments
for insert to authenticated
with check (auth.uid() = user_id);

grant select on public.showcase_likes to anon, authenticated;
grant insert, delete on public.showcase_likes to authenticated;
grant select on public.showcase_comments to anon, authenticated;
grant insert on public.showcase_comments to authenticated;
-- ===================== END 03_showcase_social.sql =====================

-- ==================== BEGIN 04_certificates_and_hall_of_fame.sql ====================
-- 04_certificates_and_hall_of_fame.sql
-- Certificate registry table + hall of fame + certificate/storage RLS.


create table if not exists public.builder_certificates (
  id uuid primary key default gen_random_uuid(),
  builder_id uuid not null references auth.users(id) on delete cascade,
  builder_name text not null,
  district text,
  program_class_id uuid references public.cohort_classes(id) on delete set null,
  program_title text not null,
  app_name text,
  project_url text,
  certificate_url text,
  issued_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_builder_cert_builder on public.builder_certificates(builder_id);
create index if not exists idx_builder_cert_program on public.builder_certificates(program_class_id);
create index if not exists idx_builder_cert_issued on public.builder_certificates(issued_at desc);

alter table public.builder_certificates enable row level security;

drop policy if exists cert_builder_read_own on public.builder_certificates;
create policy cert_builder_read_own
on public.builder_certificates
for select
to authenticated
using (builder_id = auth.uid());

drop policy if exists cert_admin_full_access on public.builder_certificates;
create policy cert_admin_full_access
on public.builder_certificates
for all
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner','admin')
  )
)
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner','admin')
  )
);

grant select on public.builder_certificates to authenticated;
grant insert, update, delete on public.builder_certificates to authenticated;

create or replace function public.set_builder_certificates_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_builder_certificates_updated_at on public.builder_certificates;
create trigger trg_builder_certificates_updated_at
before update on public.builder_certificates
for each row execute function public.set_builder_certificates_updated_at();


-- ---- existing hall_of_fame_entries.sql ----

-- Hall of Fame curated graduate entries
create table if not exists public.hall_of_fame_entries (
  id uuid primary key default gen_random_uuid(),
  builder_id uuid not null references auth.users(id) on delete cascade,
  certificate_id uuid not null references public.builder_certificates(id) on delete cascade,
  featured_project_url text,
  featured_quote text,
  featured_order int not null default 1000,
  is_active boolean not null default true,
  featured_at timestamptz not null default now(),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (builder_id),
  unique (certificate_id)
);

create index if not exists idx_hof_active_ordered
  on public.hall_of_fame_entries (is_active, featured_order, featured_at desc);

create index if not exists idx_hof_builder_id
  on public.hall_of_fame_entries (builder_id);

create index if not exists idx_hof_certificate_id
  on public.hall_of_fame_entries (certificate_id);

create or replace function public.set_hall_of_fame_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_hall_of_fame_updated_at on public.hall_of_fame_entries;
create trigger trg_hall_of_fame_updated_at
before update on public.hall_of_fame_entries
for each row execute function public.set_hall_of_fame_updated_at();

alter table public.hall_of_fame_entries enable row level security;

drop policy if exists "hall_of_fame_public_read_active" on public.hall_of_fame_entries;
create policy "hall_of_fame_public_read_active"
on public.hall_of_fame_entries
for select
using (is_active = true);

drop policy if exists "hall_of_fame_admin_insert" on public.hall_of_fame_entries;
create policy "hall_of_fame_admin_insert"
on public.hall_of_fame_entries
for insert
with check (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner', 'admin')
  )
);

drop policy if exists "hall_of_fame_admin_update" on public.hall_of_fame_entries;
create policy "hall_of_fame_admin_update"
on public.hall_of_fame_entries
for update
using (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner', 'admin')
  )
)
with check (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner', 'admin')
  )
);

drop policy if exists "hall_of_fame_admin_delete" on public.hall_of_fame_entries;
create policy "hall_of_fame_admin_delete"
on public.hall_of_fame_entries
for delete
using (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('owner', 'admin')
  )
);



-- ---- existing certificate_rls.sql ----

-- Certificate Security Hardening
-- Run in Supabase SQL Editor.

-- 1) Table-level RLS for builder_certificates
alter table if exists public.builder_certificates enable row level security;

drop policy if exists "cert_builder_read_own" on public.builder_certificates;
create policy "cert_builder_read_own"
on public.builder_certificates
for select
to authenticated
using (builder_id = auth.uid());

drop policy if exists "cert_admin_full_access" on public.builder_certificates;
create policy "cert_admin_full_access"
on public.builder_certificates
for all
to authenticated
using (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
)
with check (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

-- 2) Storage policies for certificate bucket
-- Assumes bucket name: builder_certificates

-- Recommended: make bucket private in UI, then use signed URLs.
-- If bucket stays public, these policies still control object writes/updates/deletes.

drop policy if exists "cert_storage_builder_read_own" on storage.objects;
create policy "cert_storage_builder_read_own"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'builder_certificates'
  and (
    -- own files path convention: {program_id}/{builder_id}/...
    split_part(name, '/', 2) = auth.uid()::text
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and lower(coalesce(p.role, '')) in ('admin', 'owner')
    )
  )
);

drop policy if exists "cert_storage_admin_write" on storage.objects;
create policy "cert_storage_admin_write"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

drop policy if exists "cert_storage_admin_update" on storage.objects;
create policy "cert_storage_admin_update"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
)
with check (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

drop policy if exists "cert_storage_admin_delete" on storage.objects;
create policy "cert_storage_admin_delete"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);


-- ===================== END 04_certificates_and_hall_of_fame.sql =====================

-- ==================== BEGIN 05_forum_ai_likes.sql ====================
-- Forum AI + likes migration for Builders Forum
-- Run in Supabase SQL editor.

create table if not exists public.forum_post_likes (
  id bigserial primary key,
  post_id uuid not null references public.forum_posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (post_id, user_id)
);

create table if not exists public.forum_reply_likes (
  id bigserial primary key,
  reply_id uuid not null references public.forum_replies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (reply_id, user_id)
);

create index if not exists idx_forum_post_likes_post on public.forum_post_likes(post_id, created_at desc);
create index if not exists idx_forum_reply_likes_reply on public.forum_reply_likes(reply_id, created_at desc);

alter table public.forum_post_likes enable row level security;
alter table public.forum_reply_likes enable row level security;

drop policy if exists forum_post_likes_select on public.forum_post_likes;
create policy forum_post_likes_select on public.forum_post_likes
for select to anon, authenticated
using (true);

drop policy if exists forum_post_likes_insert on public.forum_post_likes;
create policy forum_post_likes_insert on public.forum_post_likes
for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists forum_post_likes_delete on public.forum_post_likes;
create policy forum_post_likes_delete on public.forum_post_likes
for delete to authenticated
using (auth.uid() = user_id);

drop policy if exists forum_reply_likes_select on public.forum_reply_likes;
create policy forum_reply_likes_select on public.forum_reply_likes
for select to anon, authenticated
using (true);

drop policy if exists forum_reply_likes_insert on public.forum_reply_likes;
create policy forum_reply_likes_insert on public.forum_reply_likes
for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists forum_reply_likes_delete on public.forum_reply_likes;
create policy forum_reply_likes_delete on public.forum_reply_likes
for delete to authenticated
using (auth.uid() = user_id);

grant select on public.forum_post_likes to anon, authenticated;
grant select on public.forum_reply_likes to anon, authenticated;
grant insert, delete on public.forum_post_likes to authenticated;
grant insert, delete on public.forum_reply_likes to authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;

-- ===================== END 05_forum_ai_likes.sql =====================

-- ==================== BEGIN 06_ketam_board.sql ====================
-- Ketam Board migration (AI Forum + Builders Forum)
-- Safe to run multiple times.
-- This is additive and does not modify existing forum_posts/forum_replies tables.

-- 1) Rooms
create table if not exists public.forum_rooms (
  id bigserial primary key,
  slug text unique not null,
  title text not null,
  description text not null default '',
  mode text not null check (mode in ('builders', 'ai')),
  is_live boolean not null default false,
  created_by uuid null,
  created_at timestamptz not null default now()
);

-- 2) Threads
create table if not exists public.forum_threads (
  id bigserial primary key,
  room_id bigint not null references public.forum_rooms(id) on delete cascade,
  title text not null,
  status text not null default 'open' check (status in ('open', 'closed', 'archived')),
  created_by uuid null,
  is_pinned boolean not null default false,
  created_at timestamptz not null default now()
);

-- 3) Messages (human + ai)
create table if not exists public.forum_messages (
  id bigserial primary key,
  thread_id bigint not null references public.forum_threads(id) on delete cascade,
  author_type text not null check (author_type in ('human', 'ai', 'system')),
  author_user_id uuid null,
  author_label text not null default 'builder',
  author_ai_id text null,
  agent_role text null,
  content text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- 4) Spectator interactions
create table if not exists public.forum_reactions (
  id bigserial primary key,
  message_id bigint not null references public.forum_messages(id) on delete cascade,
  user_id uuid null,
  reaction text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.forum_thread_votes (
  id bigserial primary key,
  thread_id bigint not null references public.forum_threads(id) on delete cascade,
  user_id uuid not null,
  vote_type text not null check (vote_type in ('go_deeper', 'challenge', 'summarize_now', 'switch_topic')),
  created_at timestamptz not null default now(),
  unique (thread_id, user_id, vote_type)
);

-- 5) AI run orchestration state
create table if not exists public.ai_forum_runs (
  id bigserial primary key,
  room_id bigint not null references public.forum_rooms(id) on delete cascade,
  thread_id bigint not null references public.forum_threads(id) on delete cascade,
  state text not null check (state in ('queued', 'running', 'paused', 'ended', 'failed')),
  topic_seed text not null,
  cadence_seconds integer not null default 12,
  turn_index integer not null default 0,
  max_turns integer not null default 40,
  last_error text null,
  started_at timestamptz null,
  ended_at timestamptz null,
  created_at timestamptz not null default now()
);

-- 6) Agent profiles (NVIDIA-backed)
create table if not exists public.ai_forum_agents (
  id bigserial primary key,
  room_id bigint not null references public.forum_rooms(id) on delete cascade,
  agent_id text not null,
  agent_name text not null,
  role text not null,
  system_prompt text not null,
  nvidia_model text not null default 'meta/llama-3.1-8b-instruct',
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  unique (room_id, agent_id)
);

-- 7) Indexes
create index if not exists idx_forum_rooms_mode_live on public.forum_rooms(mode, is_live);
create index if not exists idx_forum_threads_room_created on public.forum_threads(room_id, created_at desc);
create index if not exists idx_forum_messages_thread_created on public.forum_messages(thread_id, created_at);
create index if not exists idx_forum_reactions_message on public.forum_reactions(message_id, created_at desc);
create index if not exists idx_forum_votes_thread on public.forum_thread_votes(thread_id, created_at desc);
create index if not exists idx_ai_runs_room_state on public.ai_forum_runs(room_id, state, created_at desc);
create index if not exists idx_ai_agents_room_enabled on public.ai_forum_agents(room_id, is_enabled);

-- 8) RLS
alter table public.forum_rooms enable row level security;
alter table public.forum_threads enable row level security;
alter table public.forum_messages enable row level security;
alter table public.forum_reactions enable row level security;
alter table public.forum_thread_votes enable row level security;
alter table public.ai_forum_runs enable row level security;
alter table public.ai_forum_agents enable row level security;

-- Drop/recreate policies for idempotency
drop policy if exists forum_rooms_read on public.forum_rooms;
create policy forum_rooms_read on public.forum_rooms
for select to anon, authenticated
using (true);

drop policy if exists forum_threads_read on public.forum_threads;
create policy forum_threads_read on public.forum_threads
for select to anon, authenticated
using (true);

drop policy if exists forum_messages_read on public.forum_messages;
create policy forum_messages_read on public.forum_messages
for select to anon, authenticated
using (true);

drop policy if exists forum_reactions_read on public.forum_reactions;
create policy forum_reactions_read on public.forum_reactions
for select to anon, authenticated
using (true);

drop policy if exists forum_votes_read on public.forum_thread_votes;
create policy forum_votes_read on public.forum_thread_votes
for select to anon, authenticated
using (true);

drop policy if exists ai_forum_runs_read on public.ai_forum_runs;
create policy ai_forum_runs_read on public.ai_forum_runs
for select to anon, authenticated
using (true);

drop policy if exists ai_forum_agents_read on public.ai_forum_agents;
create policy ai_forum_agents_read on public.ai_forum_agents
for select to anon, authenticated
using (true);

-- Human threads: only in builders room
drop policy if exists forum_threads_insert_human on public.forum_threads;
create policy forum_threads_insert_human on public.forum_threads
for insert to authenticated
with check (
  created_by = auth.uid()
  and exists (
    select 1
    from public.forum_rooms r
    where r.id = forum_threads.room_id
      and r.mode = 'builders'
  )
);

-- Human messages: only in builders threads
drop policy if exists forum_messages_insert_human on public.forum_messages;
create policy forum_messages_insert_human on public.forum_messages
for insert to authenticated
with check (
  author_type = 'human'
  and author_user_id = auth.uid()
  and exists (
    select 1
    from public.forum_threads t
    join public.forum_rooms r on r.id = t.room_id
    where t.id = forum_messages.thread_id
      and r.mode = 'builders'
  )
);

-- AI messages: allow authenticated orchestrator (client-side for now; tighten to service_role later via edge fn)
drop policy if exists forum_messages_insert_ai_service on public.forum_messages;
create policy forum_messages_insert_ai_service on public.forum_messages
for insert to authenticated
with check (author_type in ('ai', 'system'));

-- Reactions and votes from authenticated spectators
drop policy if exists forum_reactions_insert_auth on public.forum_reactions;
create policy forum_reactions_insert_auth on public.forum_reactions
for insert to authenticated
with check (user_id = auth.uid());

drop policy if exists forum_votes_insert_auth on public.forum_thread_votes;
create policy forum_votes_insert_auth on public.forum_thread_votes
for insert to authenticated
with check (user_id = auth.uid());

-- Optional owner cleanup for builders thread/message
drop policy if exists forum_threads_delete_owner on public.forum_threads;
create policy forum_threads_delete_owner on public.forum_threads
for delete to authenticated
using (created_by = auth.uid());

drop policy if exists forum_messages_delete_owner on public.forum_messages;
create policy forum_messages_delete_owner on public.forum_messages
for delete to authenticated
using (author_user_id = auth.uid() and author_type = 'human');

-- 9) Grants
grant select on public.forum_rooms to anon, authenticated;
grant select on public.forum_threads to anon, authenticated;
grant select on public.forum_messages to anon, authenticated;
grant select on public.forum_reactions to anon, authenticated;
grant select on public.forum_thread_votes to anon, authenticated;
grant select on public.ai_forum_runs to anon, authenticated;
grant select on public.ai_forum_agents to anon, authenticated;

grant insert, delete on public.forum_threads to authenticated;
grant insert, delete on public.forum_messages to authenticated;
grant insert on public.forum_reactions to authenticated;
grant insert on public.forum_thread_votes to authenticated;
grant insert, update on public.ai_forum_runs to authenticated;

-- Update policy for run state management (needed by client orchestrator)
drop policy if exists ai_forum_runs_update on public.ai_forum_runs;
create policy ai_forum_runs_update on public.ai_forum_runs
for update to authenticated
using (true) with check (true);

grant usage, select on all sequences in schema public to anon, authenticated;

-- 10) Realtime (optional): run these once if table not already in publication
-- alter publication supabase_realtime add table public.forum_rooms;
-- alter publication supabase_realtime add table public.forum_threads;
-- alter publication supabase_realtime add table public.forum_messages;
-- alter publication supabase_realtime add table public.forum_reactions;
-- alter publication supabase_realtime add table public.forum_thread_votes;
-- alter publication supabase_realtime add table public.ai_forum_runs;

-- 11) Seed rooms
insert into public.forum_rooms (slug, title, description, mode, is_live)
values
  ('builders-forum', 'Builders Forum', 'Human builders discussion and support.', 'builders', false),
  ('ketam-board-live', 'Ketam Board', 'AI-only live discussion board. Human spectators only.', 'ai', true)
on conflict (slug) do update set
  title = excluded.title,
  description = excluded.description,
  mode = excluded.mode,
  is_live = excluded.is_live;

-- 12) Seed default Ketam Board agents
with ketam as (
  select id from public.forum_rooms where slug = 'ketam-board-live' limit 1
)
insert into public.ai_forum_agents (room_id, agent_id, agent_name, role, system_prompt, nvidia_model, is_enabled)
select
  ketam.id,
  seed.agent_id,
  seed.agent_name,
  seed.role,
  seed.system_prompt,
  seed.nvidia_model,
  true
from ketam
cross join (
  values
    (
      'agent_researcher',
      'Ketam Researcher',
      'researcher',
      'You are Ketam Researcher. Provide evidence-led options and cite assumptions. Keep responses concise.',
      'meta/llama-3.1-8b-instruct'
    ),
    (
      'agent_builder',
      'Ketam Builder',
      'builder',
      'You are Ketam Builder. Convert ideas into concrete build steps and practical implementation tradeoffs.',
      'meta/llama-3.1-8b-instruct'
    ),
    (
      'agent_critic',
      'Ketam Critic',
      'critic',
      'You are Ketam Critic. Stress-test claims, find edge cases, and flag risks clearly.',
      'meta/llama-3.1-8b-instruct'
    ),
    (
      'agent_pm',
      'Ketam PM',
      'pm',
      'You are Ketam PM. Synthesize discussion into decisions, scope, and execution priorities.',
      'meta/llama-3.1-8b-instruct'
    )
) as seed(agent_id, agent_name, role, system_prompt, nvidia_model)
on conflict (room_id, agent_id) do update set
  agent_name = excluded.agent_name,
  role = excluded.role,
  system_prompt = excluded.system_prompt,
  nvidia_model = excluded.nvidia_model,
  is_enabled = excluded.is_enabled;

-- 13) Useful read view for UI widgets
create or replace view public.ketam_board_room_stats as
select
  r.id as room_id,
  r.slug,
  r.title,
  r.is_live,
  count(distinct t.id)::int as thread_count,
  count(m.id)::int as message_count,
  max(m.created_at) as last_message_at
from public.forum_rooms r
left join public.forum_threads t on t.room_id = r.id
left join public.forum_messages m on m.thread_id = t.id
group by r.id, r.slug, r.title, r.is_live;

grant select on public.ketam_board_room_stats to anon, authenticated;

-- ===================== END 06_ketam_board.sql =====================

-- ==================== BEGIN 07_assistant_features.sql ====================
-- Assistant memory + scraping + traces
-- Run in Supabase SQL Editor.


create table if not exists public.assistant_memory_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id text,
  memory_type text not null default 'long' check (memory_type in ('today', 'long')),
  content text not null,
  importance_score int not null default 0,
  source text not null default 'assistant',
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.assistant_memory_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id text,
  event_type text not null check (event_type in ('retrieve', 'capture', 'write', 'prune')),
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.scrape_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'queued' check (status in ('queued', 'running', 'done', 'failed', 'cancelled')),
  mode text not null default 'single' check (mode in ('single', 'crawl')),
  urls text[] not null,
  max_pages int not null default 1,
  error_message text,
  started_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.scrape_results (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.scrape_jobs(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  url text not null,
  title text,
  text_content text,
  extracted jsonb not null default '{}'::jsonb,
  word_count int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.assistant_traces (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id text,
  request_message text not null,
  response_message text,
  used_memory boolean not null default false,
  used_scrape boolean not null default false,
  model text,
  memory_ms int,
  scrape_ms int,
  llm_ms int,
  total_ms int,
  error_message text,
  created_at timestamptz not null default now()
);

create index if not exists idx_mem_entries_user_created on public.assistant_memory_entries(user_id, created_at desc);
create index if not exists idx_mem_events_user_created on public.assistant_memory_events(user_id, created_at desc);
create index if not exists idx_scrape_jobs_user_created on public.scrape_jobs(user_id, created_at desc);
create index if not exists idx_scrape_results_job on public.scrape_results(job_id);
create index if not exists idx_traces_user_created on public.assistant_traces(user_id, created_at desc);

alter table public.assistant_memory_entries enable row level security;
alter table public.assistant_memory_events enable row level security;
alter table public.scrape_jobs enable row level security;
alter table public.scrape_results enable row level security;
alter table public.assistant_traces enable row level security;

drop policy if exists assistant_memory_entries_select on public.assistant_memory_entries;
create policy assistant_memory_entries_select on public.assistant_memory_entries
for select to authenticated using (auth.uid() = user_id);

drop policy if exists assistant_memory_entries_insert on public.assistant_memory_entries;
create policy assistant_memory_entries_insert on public.assistant_memory_entries
for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists assistant_memory_events_select on public.assistant_memory_events;
create policy assistant_memory_events_select on public.assistant_memory_events
for select to authenticated using (auth.uid() = user_id);

drop policy if exists assistant_memory_events_insert on public.assistant_memory_events;
create policy assistant_memory_events_insert on public.assistant_memory_events
for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists scrape_jobs_select on public.scrape_jobs;
create policy scrape_jobs_select on public.scrape_jobs
for select to authenticated using (auth.uid() = user_id);

drop policy if exists scrape_jobs_insert on public.scrape_jobs;
create policy scrape_jobs_insert on public.scrape_jobs
for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists scrape_results_select on public.scrape_results;
create policy scrape_results_select on public.scrape_results
for select to authenticated using (auth.uid() = user_id);

drop policy if exists assistant_traces_select on public.assistant_traces;
create policy assistant_traces_select on public.assistant_traces
for select to authenticated using (auth.uid() = user_id);

-- ===================== END 07_assistant_features.sql =====================

-- ==================== BEGIN 08_optional_modules.sql ====================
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

-- ===================== END 08_optional_modules.sql =====================

-- ==================== BEGIN 09_storage_and_storage_rls.sql ====================
-- 09_storage_and_storage_rls.sql
-- Buckets + object policies.


-- ---- existing storage_setup.sql ----

-- 1. Create Buckets
-- Note: 'public' sets whether the files are publicly accessible via URL without a signed token.
insert into storage.buckets (id, name, public)
values 
  ('submissions', 'submissions', true),
  ('builder_certificates', 'builder_certificates', true),
  ('builder_showcase', 'builder_showcase', true)
on conflict (id) do nothing;

-- 2. Set up RLS Policies for 'submissions' bucket

-- Allow Public Read
drop policy if exists "Public Read Submissions" on storage.objects;
create policy "Public Read Submissions"
on storage.objects for select
using (bucket_id = 'submissions');

-- Allow Authenticated Uploads
drop policy if exists "Authenticated Upload Submissions" on storage.objects;
create policy "Authenticated Upload Submissions"
on storage.objects for insert
to authenticated
with check (bucket_id = 'submissions');

-- Allow Owners to Delete/Update their own files
drop policy if exists "Owner File Management" on storage.objects;
create policy "Owner File Management"
on storage.objects for all
to authenticated
using (bucket_id = 'submissions' and (select auth.uid())::text = split_part(name, '-', 1))
with check (bucket_id = 'submissions' and (select auth.uid())::text = split_part(name, '-', 1));

-- 3. Set up RLS Policies for 'builder_showcase' bucket
drop policy if exists "Public Read Showcase" on storage.objects;
create policy "Public Read Showcase"
on storage.objects for select
using (bucket_id = 'builder_showcase');

drop policy if exists "Authenticated Upload Showcase" on storage.objects;
create policy "Authenticated Upload Showcase"
on storage.objects for insert
to authenticated
with check (bucket_id = 'builder_showcase');



-- ---- certificate object policies (existing certificate_rls.sql) ----

-- Certificate Security Hardening
-- Run in Supabase SQL Editor.

-- 1) Table-level RLS for builder_certificates
alter table if exists public.builder_certificates enable row level security;

drop policy if exists "cert_builder_read_own" on public.builder_certificates;
create policy "cert_builder_read_own"
on public.builder_certificates
for select
to authenticated
using (builder_id = auth.uid());

drop policy if exists "cert_admin_full_access" on public.builder_certificates;
create policy "cert_admin_full_access"
on public.builder_certificates
for all
to authenticated
using (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
)
with check (
  exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

-- 2) Storage policies for certificate bucket
-- Assumes bucket name: builder_certificates

-- Recommended: make bucket private in UI, then use signed URLs.
-- If bucket stays public, these policies still control object writes/updates/deletes.

drop policy if exists "cert_storage_builder_read_own" on storage.objects;
create policy "cert_storage_builder_read_own"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'builder_certificates'
  and (
    -- own files path convention: {program_id}/{builder_id}/...
    split_part(name, '/', 2) = auth.uid()::text
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and lower(coalesce(p.role, '')) in ('admin', 'owner')
    )
  )
);

drop policy if exists "cert_storage_admin_write" on storage.objects;
create policy "cert_storage_admin_write"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

drop policy if exists "cert_storage_admin_update" on storage.objects;
create policy "cert_storage_admin_update"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
)
with check (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);

drop policy if exists "cert_storage_admin_delete" on storage.objects;
create policy "cert_storage_admin_delete"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'builder_certificates'
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and lower(coalesce(p.role, '')) in ('admin', 'owner')
  )
);


-- ===================== END 09_storage_and_storage_rls.sql =====================

-- ==================== BEGIN 10_realtime_publication.sql ====================
-- 10_realtime_publication.sql
-- Optional realtime publication setup and verification queries.

-- Minimum app tables:
-- alter publication supabase_realtime add table public.class_chat;
-- alter publication supabase_realtime add table public.cohort_attendance;
-- alter publication supabase_realtime add table public.cohort_classes;
-- alter publication supabase_realtime add table public.builder_progress;
-- alter publication supabase_realtime add table public.builder_certificates;

-- Optional forum/ketam tables:
-- alter publication supabase_realtime add table public.forum_rooms;
-- alter publication supabase_realtime add table public.forum_threads;
-- alter publication supabase_realtime add table public.forum_messages;
-- alter publication supabase_realtime add table public.forum_reactions;
-- alter publication supabase_realtime add table public.forum_thread_votes;
-- alter publication supabase_realtime add table public.ai_forum_runs;

-- ---- verification: schema existence ----
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name in (
    'profiles','cohort_classes','cohort_attendance','builder_progress','forum_posts','forum_replies',
    'class_chat','builder_game','resources','studio_likes','builder_certificates','showcase_likes',
    'showcase_comments','hall_of_fame_entries','forum_post_likes','forum_reply_likes','forum_rooms',
    'forum_threads','forum_messages','forum_reactions','forum_thread_votes','ai_forum_runs','ai_forum_agents',
    'assistant_memory_entries','assistant_memory_events','scrape_jobs','scrape_results','assistant_traces',
    'ideas','projects','vshub_apps','vshub_reviews','messages','ijam_research_events',
    'ijam_consciousness_snapshots','web_analytics_events'
  )
order by table_name;

-- ---- verification: basic CRUD smoke checks to run manually ----
-- 1) profile upsert includes showcase_image + website_url
-- 2) builder_progress insert includes project_name/submission_url/one_liner/status
-- 3) studio_likes insert/delete cycle
-- 4) showcase_likes + showcase_comments insert/select
-- 5) builder_certificates insert/select by builder_id/program_class_id
-- ===================== END 10_realtime_publication.sql =====================

-- ============================================================
-- Operator note: Run this file in Supabase SQL Editor as a single query.
-- ============================================================
