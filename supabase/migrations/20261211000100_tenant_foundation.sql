-- Eizora ERP Studio: tenant and identity foundation
-- This migration is committed for review. It has NOT been applied to a Supabase project.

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

-- Company creation is atomic: the caller becomes the first owner.
-- The function is intentionally narrow and checks auth.uid() itself.
create or replace function public.create_company(
  company_name text,
  company_country_code text default 'PK',
  company_currency text default 'PKR',
  company_timezone text default 'Asia/Karachi'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_company_id uuid;
  caller_id uuid := auth.uid();
begin
  if caller_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if company_name is null or length(trim(company_name)) not between 2 and 160 then
    raise exception 'Company name must be between 2 and 160 characters' using errcode = '22023';
  end if;

  if company_country_code !~ '^[A-Z]{2}$' then
    raise exception 'Country code must be a two-letter uppercase ISO code' using errcode = '22023';
  end if;

  if company_currency !~ '^[A-Z]{3}$' then
    raise exception 'Currency must be a three-letter uppercase code' using errcode = '22023';
  end if;

  insert into public.companies (name, country_code, base_currency, timezone, created_by)
  values (trim(company_name), company_country_code, company_currency, company_timezone, caller_id)
  returning id into new_company_id;

  insert into public.company_memberships (company_id, user_id, role, status)
  values (new_company_id, caller_id, 'owner', 'active');

  insert into public.audit_events (company_id, actor_user_id, action, entity_type, entity_id)
  values (new_company_id, caller_id, 'company.created', 'company', new_company_id);

  return new_company_id;
end;
$$;

revoke all on function public.create_company(text, text, text, text) from public;
revoke all on function public.create_company(text, text, text, text) from anon;
grant execute on function public.create_company(text, text, text, text) to authenticated;

-- RLS is enabled on every table in the exposed public schema.
alter table public.profiles enable row level security;
alter table public.companies enable row level security;
alter table public.company_memberships enable row level security;
alter table public.audit_events enable row level security;

-- Keep browser grants narrow. Row policies provide the tenant boundary.
revoke all on table public.profiles from anon, authenticated;
revoke all on table public.companies from anon, authenticated;
revoke all on table public.company_memberships from anon, authenticated;
revoke all on table public.audit_events from anon, authenticated;

grant select, insert, update on table public.profiles to authenticated;
grant select on table public.companies to authenticated;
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
