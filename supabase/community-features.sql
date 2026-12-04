-- TRPH community features: private prayer requests, devotionals and audit history.
-- Run this once in the Supabase SQL Editor after the existing TRPH schema.

create table if not exists public.prayer_requests (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references auth.users(id) on delete cascade,
  requester_name text not null,
  request_text text not null check (char_length(request_text) between 5 and 3000),
  status text not null default 'Received' check (status in ('Received','Praying','Answered')),
  created_at timestamptz not null default now()
);

create table if not exists public.devotionals (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  scripture text not null,
  body text not null,
  published boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid,
  table_name text not null,
  record_id text,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz not null default now()
);

alter table public.prayer_requests enable row level security;
alter table public.devotionals enable row level security;
alter table public.audit_log enable row level security;

drop policy if exists "Members submit own prayer requests" on public.prayer_requests;
create policy "Members submit own prayer requests" on public.prayer_requests
for insert to authenticated with check (member_id = auth.uid());

drop policy if exists "Members and admins read prayer requests" on public.prayer_requests;
create policy "Members and admins read prayer requests" on public.prayer_requests
for select to authenticated using (member_id = auth.uid() or public.is_admin());

drop policy if exists "Admins update prayer request status" on public.prayer_requests;
create policy "Admins update prayer request status" on public.prayer_requests
for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Signed-in users read published devotionals" on public.devotionals;
create policy "Signed-in users read published devotionals" on public.devotionals
for select to authenticated using (published = true or public.is_admin());

drop policy if exists "Admins manage devotionals" on public.devotionals;
create policy "Admins manage devotionals" on public.devotionals
for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admins read audit history" on public.audit_log;
create policy "Admins read audit history" on public.audit_log
for select to authenticated using (public.is_admin());

grant select, insert, update on public.prayer_requests to authenticated;
grant select, insert, update, delete on public.devotionals to authenticated;
grant select on public.audit_log to authenticated;

create or replace function public.capture_trph_audit()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare
  old_row jsonb;
  new_row jsonb;
  row_id text;
begin
  if tg_op = 'INSERT' then
    new_row := to_jsonb(new);
    row_id := new_row->>'id';
  elsif tg_op = 'UPDATE' then
    old_row := to_jsonb(old);
    new_row := to_jsonb(new);
    row_id := new_row->>'id';
  else
    old_row := to_jsonb(old);
    row_id := old_row->>'id';
  end if;

  insert into public.audit_log(actor_id, table_name, record_id, action, old_data, new_data)
  values (auth.uid(), tg_table_name, row_id, tg_op, old_row, new_row);

  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$$;

drop trigger if exists trph_audit_notices on public.notices;
create trigger trph_audit_notices after insert or update or delete on public.notices
for each row execute function public.capture_trph_audit();

drop trigger if exists trph_audit_leadership on public.leadership;
create trigger trph_audit_leadership after insert or update or delete on public.leadership
for each row execute function public.capture_trph_audit();

drop trigger if exists trph_audit_departments on public.departments;
create trigger trph_audit_departments after insert or update or delete on public.departments
for each row execute function public.capture_trph_audit();
