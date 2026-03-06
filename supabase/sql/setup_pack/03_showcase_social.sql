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
