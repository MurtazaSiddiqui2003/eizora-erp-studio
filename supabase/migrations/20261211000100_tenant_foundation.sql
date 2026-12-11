-- Eizora ERP Studio: tenant and identity foundation
-- Committed for review; this migration has NOT been applied to a Supabase project.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 160),
  country_code text not null default 'PK' check (country_code ~ '^[A-Z]{2}$'),
  base_currency text not null default 'PKR' check (base_currency ~ '^[A-Z]{3}$'),
  timezone text not null default 'Asia/Karachi',
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.company_memberships (
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member', 'viewer')),
  status text not null default 'active' check (status in ('invited', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  primary key (company_id, user_id)
);

create index if not exists company_memberships_user_status_idx
  on public.company_memberships (user_id, status, company_id);

create table if not exists public.audit_events (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists audit_events_company_created_idx
  on public.audit_events (company_id, created_at desc);

-- This trigger runs in a private schema. A new company and its first owner
-- membership are created atomically without exposing a SECURITY DEFINER RPC.
create or replace function private.on_company_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or new.created_by <> auth.uid() then
    raise exception 'Company creator must be the authenticated user' using errcode = '42501';
  end if;

  insert into public.company_memberships (company_id, user_id, role, status)
  values (new.id, new.created_by, 'owner', 'active');

  insert into public.audit_events (company_id, actor_user_id, action, entity_type, entity_id)
  values (new.id, new.created_by, 'company.created', 'company', new.id);

  return new;
end;
$$;

revoke all on function private.on_company_created() from public, anon, authenticated;

drop trigger if exists companies_after_insert on public.companies;
create trigger companies_after_insert
  after insert on public.companies
  for each row execute function private.on_company_created();

alter table public.profiles enable row level security;
alter table public.companies enable row level security;
alter table public.company_memberships enable row level security;
alter table public.audit_events enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.companies from anon, authenticated;
revoke all on table public.company_memberships from anon, authenticated;
revoke all on table public.audit_events from anon, authenticated;

grant select, insert, update on table public.profiles to authenticated;
grant select, insert on table public.companies to authenticated;
grant select on table public.company_memberships to authenticated;
grant select on table public.audit_events to authenticated;

create policy "Users can read their own profile"
  on public.profiles for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "Users can create their own profile"
  on public.profiles for insert
  to authenticated
  with check ((select auth.uid()) = id);

create policy "Users can update their own profile"
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "Users can create companies for themselves"
  on public.companies for insert
  to authenticated
  with check ((select auth.uid()) = created_by);

create policy "Company members can read their companies"
  on public.companies for select
  to authenticated
  using (
    exists (
      select 1
      from public.company_memberships m
      where m.company_id = companies.id
        and m.user_id = (select auth.uid())
        and m.status = 'active'
    )
  );

create policy "Users can read their own company memberships"
  on public.company_memberships for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "Company members can read company audit events"
  on public.audit_events for select
  to authenticated
  using (
    exists (
      select 1
      from public.company_memberships m
      where m.company_id = audit_events.company_id
        and m.user_id = (select auth.uid())
        and m.status = 'active'
    )
  );
