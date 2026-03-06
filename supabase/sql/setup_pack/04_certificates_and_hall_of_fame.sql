-- 04_certificates_and_hall_of_fame.sql
-- Certificate registry table + hall of fame + certificate/storage RLS.

create extension if not exists pgcrypto;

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


