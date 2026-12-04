-- TRPH leadership and department announcements
-- Run once in Supabase SQL Editor after the existing TRPH schema is installed.

create table if not exists public.departments (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.leadership (
  id uuid primary key default gen_random_uuid(),
  title text not null unique,
  leader_name text,
  leader_email text,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  department_id uuid references public.departments(id) on delete set null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.notices add column if not exists department_id uuid references public.departments(id) on delete set null;

insert into public.departments(name,description,sort_order) values
('Praise & Worship Department','Leading the church in worship, music ministry and praise.',1),
('Youth Department','Discipleship, fellowship and activities for the youth.',2),
('Sunday School Department','Teaching and nurturing children in the Word of God.',3),
('Ushering Department','Welcoming, guiding and serving members and visitors.',4),
('Media Department','Church communications, photography, video and digital media.',5)
on conflict(name) do update set description=excluded.description,sort_order=excluded.sort_order;

insert into public.leadership(title,sort_order,department_id) values
('SENIOR PASTOR & FOUNDER',1,null),
('SENIOR PASTOR',2,null),
('PRAISE & WORSHIP DEPARTMENT',3,(select id from public.departments where name='Praise & Worship Department')),
('YOUTH DEPARTMENT',4,(select id from public.departments where name='Youth Department')),
('SUNDAY SCHOOL DEPARTMENT',5,(select id from public.departments where name='Sunday School Department')),
('USHERING DEPARTMENT',6,(select id from public.departments where name='Ushering Department')),
('MEDIA DEPARTMENT',7,(select id from public.departments where name='Media Department'))
on conflict(title) do update set sort_order=excluded.sort_order,department_id=excluded.department_id;

alter table public.departments enable row level security;
alter table public.leadership enable row level security;

drop policy if exists "Signed-in users can view departments" on public.departments;
create policy "Signed-in users can view departments" on public.departments
for select to authenticated using (true);

drop policy if exists "Signed-in users can view leadership" on public.leadership;
create policy "Signed-in users can view leadership" on public.leadership
for select to authenticated using (true);

drop policy if exists "Super admins manage departments" on public.departments;
create policy "Super admins manage departments" on public.departments
for all to authenticated using (public.is_super_admin()) with check (public.is_super_admin());

drop policy if exists "Super admins manage leadership" on public.leadership;
create policy "Super admins manage leadership" on public.leadership
for all to authenticated using (public.is_super_admin()) with check (public.is_super_admin());

create or replace function public.is_department_leader(target_department_id uuid)
returns boolean language sql stable security definer
set search_path=public
as $$
  select exists(select 1 from public.leadership
    where auth_user_id=auth.uid()
      and (
        department_id=target_department_id
        or title in ('SENIOR PASTOR & FOUNDER','SENIOR PASTOR')
      ));
$$;

create or replace function public.assign_leadership_by_email(target_email text,target_leadership_id uuid)
returns void language plpgsql security definer
set search_path=public,auth
as $$
declare target_user auth.users%rowtype;
begin
  if not public.is_super_admin() then
    raise exception 'Only the Super Admin can assign leadership positions.';
  end if;
  select * into target_user from auth.users where lower(email)=lower(trim(target_email)) limit 1;
  if target_user.id is null then
    raise exception 'No registered account found for that email. The person must sign in once before assignment.';
  end if;
  update public.leadership
  set auth_user_id=target_user.id,
      leader_email=target_user.email,
      leader_name=coalesce(nullif(target_user.raw_user_meta_data->>'full_name',''),split_part(target_user.email,'@',1)),
      updated_at=now()
  where id=target_leadership_id;
  if not found then raise exception 'Leadership position not found.'; end if;
end;
$$;

grant execute on function public.assign_leadership_by_email(text,uuid) to authenticated;
grant execute on function public.is_department_leader(uuid) to authenticated;

-- Department leaders can read published notices and manage only their own department's posts.
drop policy if exists "Anyone can read published notices" on public.notices;
drop policy if exists "Signed-in users can read published notices" on public.notices;
create policy "Signed-in users can read published notices" on public.notices
for select to authenticated using (published=true or public.is_admin() or (department_id is not null and public.is_department_leader(department_id)));

drop policy if exists "Department leaders can insert own department notices" on public.notices;
create policy "Department leaders can insert own department notices" on public.notices
for insert to authenticated with check (
  created_by=auth.uid() and department_id is not null and public.is_department_leader(department_id)
);

drop policy if exists "Department leaders can update own department notices" on public.notices;
create policy "Department leaders can update own department notices" on public.notices
for update to authenticated using (
  department_id is not null and public.is_department_leader(department_id)
) with check (
  department_id is not null and public.is_department_leader(department_id)
);

drop policy if exists "Department leaders can delete own department notices" on public.notices;
create policy "Department leaders can delete own department notices" on public.notices
for delete to authenticated using (
  department_id is not null and public.is_department_leader(department_id)
);

grant select on public.departments,public.leadership to authenticated;
grant select,insert,update,delete on public.notices to authenticated;
