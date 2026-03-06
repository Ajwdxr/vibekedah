-- 02_compat_alterations.sql
-- Add compatibility columns expected by current app code without breaking legacy schema.

create extension if not exists pgcrypto;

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
