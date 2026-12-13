-- TRPH Home Bible Church: Home Cell groups and automatic location allocation
-- Run once in Supabase SQL Editor after the membership and leadership schemas.

create table if not exists public.home_cells (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  area_keywords text[] not null default '{}',
  leader_member_id uuid references public.members(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.members
  add column if not exists home_cell_id uuid references public.home_cells(id) on delete set null;

alter table public.home_cells enable row level security;

drop policy if exists "Signed-in members can view home cells" on public.home_cells;
create policy "Signed-in members can view home cells" on public.home_cells
  for select to authenticated using (true);

drop policy if exists "Super admins manage home cells" on public.home_cells;
create policy "Super admins manage home cells" on public.home_cells
  for all to authenticated
  using (public.is_super_admin())
  with check (public.is_super_admin());

drop policy if exists "Members can view their own record and home cell leaders" on public.members;
create policy "Members can view their own record and home cell leaders" on public.members
  for select to authenticated
  using (
    id = auth.uid()
    or public.is_admin()
    or exists (
      select 1 from public.home_cells hc
      where hc.leader_member_id = members.id
    )
  );

create or replace function public.assign_member_home_cell_by_location()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  matched_cell_id uuid;
begin
  select hc.id
    into matched_cell_id
  from public.home_cells hc
  where exists (
    select 1
    from unnest(hc.area_keywords) as keyword
    where length(trim(keyword)) > 0
      and lower(coalesce(new.address, '')) like '%' || lower(trim(keyword)) || '%'
  )
  order by (
    select coalesce(max(length(trim(keyword))), 0)
    from unnest(hc.area_keywords) as keyword
    where length(trim(keyword)) > 0
      and lower(coalesce(new.address, '')) like '%' || lower(trim(keyword)) || '%'
  ) desc
  limit 1;

  new.home_cell_id := matched_cell_id;
  return new;
end;
$$;

drop trigger if exists assign_member_home_cell_on_location_change on public.members;
create trigger assign_member_home_cell_on_location_change
before insert or update of address on public.members
for each row execute function public.assign_member_home_cell_by_location();

grant select on public.home_cells to authenticated;
grant insert, update, delete on public.home_cells to authenticated;
grant select on public.members to authenticated;

-- Re-evaluate existing members whenever a Home Cell's location keywords change.
create or replace function public.refresh_home_cell_member_allocations()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.members
  set address = address
  where address is not null;
  return new;
end;
$$;

drop trigger if exists refresh_home_cell_allocations on public.home_cells;
create trigger refresh_home_cell_allocations
after insert or update of area_keywords on public.home_cells
for each statement execute function public.refresh_home_cell_member_allocations();
