-- TRPH public new-member applications
-- Run once in Supabase SQL Editor. Applications remain separate from the members table
-- until the Super Admin reviews them and sends an account invitation.

create table if not exists public.member_applications (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text not null,
  email text not null,
  address text,
  notes text,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create unique index if not exists member_applications_email_lower_uidx
  on public.member_applications (lower(email));

alter table public.member_applications enable row level security;

drop policy if exists "Anyone can submit a member application" on public.member_applications;
create policy "Anyone can submit a member application"
  on public.member_applications
  for insert to anon, authenticated
  with check (
    status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and length(trim(full_name)) between 2 and 160
    and length(trim(phone)) between 5 and 40
    and length(trim(email)) between 5 and 254
  );

drop policy if exists "Super Admins can read member applications" on public.member_applications;
create policy "Super Admins can read member applications"
  on public.member_applications
  for select to authenticated
  using (public.is_super_admin());

drop policy if exists "Super Admins can review member applications" on public.member_applications;
create policy "Super Admins can review member applications"
  on public.member_applications
  for update to authenticated
  using (public.is_super_admin())
  with check (
    public.is_super_admin()
    and status in ('pending','approved','rejected')
    and (reviewed_by is null or reviewed_by = auth.uid())
  );

grant insert on public.member_applications to anon, authenticated;
grant select, update on public.member_applications to authenticated;


-- Invitation tracking for automatic account creation after approval.
alter table public.member_applications
  add column if not exists invitation_sent_at timestamptz,
  add column if not exists invited_by uuid references auth.users(id),
  add column if not exists invited_user_id uuid references auth.users(id);
