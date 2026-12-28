-- ============================================================================
-- Darul Falah Poster Studio — Production Supabase Schema, RBAC & RLS Policies
-- Run this ENTIRE script once in Supabase Dashboard -> SQL Editor -> New Query
-- ============================================================================

-- 1. Helper extension for UUID generation
create extension if not exists pgcrypto;

-- 2. Roles enum
do $$ begin
  create type public.app_role as enum ('user', 'admin', 'superadmin');
exception
  when duplicate_object then null;
end $$;

-- 3. Profiles table (linked 1:1 to auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  full_name text default '',
  role public.app_role not null default 'user',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 4. Events / Poster Campaigns table
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,60}$'),
  brand_title text not null check (char_length(brand_title) between 1 and 120),
  date_badge text default '' check (char_length(date_badge) <= 60),
  brand_sub text default '' check (char_length(brand_sub) <= 160),
  theme_accent text not null default '#f5ce24' check (theme_accent ~ '^#[0-9a-fA-F]{6}$'),
  share_caption text default '' check (char_length(share_caption) <= 1000),
  file_prefix text default 'event-poster' check (char_length(file_prefix) <= 60),
  frame_url text not null default '',
  frame_storage_path text default '',
  width int not null default 1440 check (width between 200 and 6000),
  height int not null default 2560 check (height between 200 and 6000),
  slot jsonb not null default '{"x":679,"y":875,"w":472,"h":646,"shape":"rect","radius":0}'::jsonb,
  text_config jsonb not null default '{}'::jsonb,
  permissions jsonb not null default '{}'::jsonb,
  status text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 5. Event Analytics Counters table (privacy-safe: NO visitor photos or names stored!)
create table if not exists public.event_stats (
  event_id uuid primary key references public.events(id) on delete cascade,
  generated_count bigint not null default 0,
  downloaded_count bigint not null default 0,
  shared_count bigint not null default 0,
  updated_at timestamptz not null default now()
);

-- 6. Audit Logs table (immutable trail for superadmin oversight)
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id) on delete set null,
  actor_email text default '',
  action text not null,
  target_type text not null,
  target_id text default '',
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- ============================================================================
-- INDEXES
-- ============================================================================
create index if not exists idx_events_status on public.events(status);
create index if not exists idx_events_created_by on public.events(created_by);
create index if not exists idx_audit_created_at on public.audit_logs(created_at desc);

-- ============================================================================
-- SECURITY DEFINER HELPERS (avoids recursive RLS lookups)
-- ============================================================================
create or replace function public.current_user_role()
returns public.app_role
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

create or replace function public.is_admin_or_super()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.current_user_role() in ('admin', 'superadmin'), false);
$$;

create or replace function public.is_superadmin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.current_user_role() = 'superadmin', false);
$$;

-- ============================================================================
-- TRIGGERS
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

drop trigger if exists trg_profiles_updated on public.profiles;
create trigger trg_profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();

drop trigger if exists trg_events_updated on public.events;
create trigger trg_events_updated before update on public.events
  for each row execute function public.set_updated_at();

-- Auto-create profile row when a new Auth user signs up (always starts as 'user'!)
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    'user'
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- HARD SECURITY GUARD: prevent non-superadmins from escalating their own role
create or replace function public.protect_profile_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.role is distinct from old.role then
    -- Allow direct SQL editor (no auth.uid()) or superadmin
    if auth.uid() is not null and not public.is_superadmin() then
      raise exception 'Only a superadmin can change user roles.';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_protect_role on public.profiles;
create trigger trg_protect_role before update on public.profiles
  for each row execute function public.protect_profile_role();

-- Auto-create stats row when an event is inserted
create or replace function public.init_event_stats()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.event_stats (event_id) values (new.id)
  on conflict (event_id) do nothing;
  return new;
end $$;

drop trigger if exists trg_init_event_stats on public.events;
create trigger trg_init_event_stats after insert on public.events
  for each row execute function public.init_event_stats();

-- ============================================================================
-- AUDIT LOGGING TRIGGER ON EVENTS
-- ============================================================================
create or replace function public.log_event_audit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := '';
begin
  if auth.uid() is not null then
    select email into v_email from public.profiles where id = auth.uid();
  end if;
  if (tg_op = 'DELETE') then
    insert into public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    values (auth.uid(), coalesce(v_email, ''), 'event.delete', 'event', old.id::text,
      jsonb_build_object('slug', old.slug, 'title', old.brand_title));
    return old;
  elsif (tg_op = 'INSERT') then
    insert into public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    values (auth.uid(), coalesce(v_email, ''), 'event.create', 'event', new.id::text,
      jsonb_build_object('slug', new.slug, 'title', new.brand_title, 'status', new.status));
    return new;
  else
    insert into public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    values (auth.uid(), coalesce(v_email, ''), 'event.update', 'event', new.id::text,
      jsonb_build_object('slug', new.slug, 'title', new.brand_title, 'status', new.status));
    return new;
  end if;
end $$;

drop trigger if exists trg_events_audit on public.events;
create trigger trg_events_audit
  after insert or update or delete on public.events
  for each row execute function public.log_event_audit();

-- ============================================================================
-- SECURE RPC FUNCTIONS
-- ============================================================================

-- 1. Safe anonymous analytics counter (cannot modify any event config!)
create or replace function public.increment_event_stat(p_event_id uuid, p_metric text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.events where id = p_event_id and status = 'published') then
    return;
  end if;
  insert into public.event_stats (event_id) values (p_event_id) on conflict (event_id) do nothing;
  if p_metric = 'generated' then
    update public.event_stats set generated_count = generated_count + 1, updated_at = now() where event_id = p_event_id;
  elsif p_metric = 'downloaded' then
    update public.event_stats set downloaded_count = downloaded_count + 1, updated_at = now() where event_id = p_event_id;
  elsif p_metric = 'shared' then
    update public.event_stats set shared_count = shared_count + 1, updated_at = now() where event_id = p_event_id;
  end if;
end $$;

grant execute on function public.increment_event_stat(uuid, text) to anon, authenticated;

-- 2. Superadmin-only role management RPC (with audit log entry!)
create or replace function public.superadmin_set_role(p_user_id uuid, p_role public.app_role)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_email text := '';
  v_target_email text := '';
begin
  if not public.is_superadmin() then
    raise exception 'Permission denied: superadmin role required.';
  end if;
  select email into v_actor_email from public.profiles where id = auth.uid();
  select email into v_target_email from public.profiles where id = p_user_id;
  update public.profiles set role = p_role where id = p_user_id;
  insert into public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
  values (auth.uid(), coalesce(v_actor_email, ''), 'user.role_change', 'profile', p_user_id::text,
    jsonb_build_object('target_email', v_target_email, 'new_role', p_role));
end $$;

grant execute on function public.superadmin_set_role(uuid, public.app_role) to authenticated;

-- ============================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================================
alter table public.profiles enable row level security;
alter table public.events enable row level security;
alter table public.event_stats enable row level security;
alter table public.audit_logs enable row level security;

-- PROFILES
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles
  for select using (id = auth.uid() or public.is_superadmin());

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update using (id = auth.uid() or public.is_superadmin())
  with check (id = auth.uid() or public.is_superadmin());

-- EVENTS
drop policy if exists events_public_read on public.events;
create policy events_public_read on public.events
  for select using (
    status = 'published'
    or public.is_superadmin()
    or (public.current_user_role() = 'admin' and created_by = auth.uid())
  );

drop policy if exists events_insert_admin on public.events;
create policy events_insert_admin on public.events
  for insert with check (
    public.is_admin_or_super() and created_by = auth.uid()
  );

drop policy if exists events_update_owner_or_super on public.events;
create policy events_update_owner_or_super on public.events
  for update using (
    public.is_superadmin()
    or (public.current_user_role() = 'admin' and created_by = auth.uid())
  )
  with check (
    public.is_superadmin()
    or (public.current_user_role() = 'admin' and created_by = auth.uid())
  );

drop policy if exists events_delete_owner_or_super on public.events;
create policy events_delete_owner_or_super on public.events
  for delete using (
    public.is_superadmin()
    or (public.current_user_role() = 'admin' and created_by = auth.uid())
  );

-- EVENT STATS
drop policy if exists stats_read_admin on public.event_stats;
create policy stats_read_admin on public.event_stats
  for select using (
    public.is_superadmin()
    or exists (
      select 1 from public.events e
      where e.id = event_stats.event_id and e.created_by = auth.uid() and public.current_user_role() = 'admin'
    )
  );

-- AUDIT LOGS (Superadmin read-only!)
drop policy if exists audit_read_superadmin on public.audit_logs;
create policy audit_read_superadmin on public.audit_logs
  for select using (public.is_superadmin());

-- ============================================================================
-- STORAGE BUCKET: frames (public read, admin/superadmin folder-scoped write)
-- ============================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'frames',
  'frames',
  true,
  10485760, -- 10 MB max per poster frame
  array['image/png', 'image/webp', 'image/jpeg']
)
on conflict (id) do update set
  public = true,
  file_size_limit = 10485760,
  allowed_mime_types = array['image/png', 'image/webp', 'image/jpeg'];

drop policy if exists frames_public_read on storage.objects;
create policy frames_public_read on storage.objects
  for select using (bucket_id = 'frames');

drop policy if exists frames_admin_insert on storage.objects;
create policy frames_admin_insert on storage.objects
  for insert with check (
    bucket_id = 'frames'
    and public.is_admin_or_super()
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists frames_admin_update on storage.objects;
create policy frames_admin_update on storage.objects
  for update using (
    bucket_id = 'frames'
    and (public.is_superadmin() or (public.current_user_role() = 'admin' and (storage.foldername(name))[1] = auth.uid()::text))
  );

drop policy if exists frames_admin_delete on storage.objects;
create policy frames_admin_delete on storage.objects
  for delete using (
    bucket_id = 'frames'
    and (public.is_superadmin() or (public.current_user_role() = 'admin' and (storage.foldername(name))[1] = auth.uid()::text))
  );

-- ============================================================================
-- FIRST SUPERADMIN PROMOTION (run this AFTER signing up with your email!)
-- Replace YOUR_EMAIL_HERE with your exact email, then run just this line:
--
--   update public.profiles set role = 'superadmin' where email = 'YOUR_EMAIL_HERE';
-- ============================================================================
