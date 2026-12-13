-- Renumber existing TRPH members from TRPH/015 onward.
-- Preserve the three reserved leadership records (TRPH/001, /002, /003).
-- Run once in the Supabase SQL Editor. This is transactional: if validation or
-- any update fails, all membership-number changes are rolled back.

begin;

do $$
declare
  member_count bigint;
begin
  -- Safety check: if any of the three protected leadership accounts has an
  -- unexpected number, stop rather than changing or colliding with that record.
  if exists (
    select 1
    from public.members m
    where lower(coalesce(m.email, '')) in (
      'fjlanya@gmail.com',
      'libertyfg69@gmail.com',
      'tekaf1blessings@gmail.com'
    )
    and m.membership_number <> case lower(m.email)
      when 'fjlanya@gmail.com' then 'TRPH/001'
      when 'libertyfg69@gmail.com' then 'TRPH/002'
      when 'tekaf1blessings@gmail.com' then 'TRPH/003'
    end
  ) then
    raise exception 'A protected leadership account does not have its expected TRPH/001, TRPH/002 or TRPH/003 number. No records were changed.';
  end if;

  -- Move all non-protected numbers to unique temporary values first so the
  -- members table's unique constraint cannot cause collisions during renumbering.
  update public.members
  set membership_number = 'TRPH/TEMP/' || id::text
  where membership_number not in ('TRPH/001', 'TRPH/002', 'TRPH/003')
    and lower(coalesce(email, '')) not in (
      'fjlanya@gmail.com',
      'libertyfg69@gmail.com',
      'tekaf1blessings@gmail.com'
    );

  -- Assign TRPH/015, TRPH/016, TRPH/017... in original join-date order.
  with numbered_members as (
    select
      id,
      row_number() over (order by created_at asc, id asc) as row_number
    from public.members
    where membership_number like 'TRPH/TEMP/%'
  )
  update public.members as m
  set membership_number = 'TRPH/' || lpad((14 + n.row_number)::text, 3, '0')
  from numbered_members as n
  where m.id = n.id;

  select count(*)
  into member_count
  from public.members
  where membership_number not in ('TRPH/001', 'TRPH/002', 'TRPH/003')
    and lower(coalesce(email, '')) not in (
      'fjlanya@gmail.com',
      'libertyfg69@gmail.com',
      'tekaf1blessings@gmail.com'
    );

  -- Make the next registered member receive the number after the last
  -- renumbered member (or TRPH/015 if there are currently no other members).
  alter sequence public.member_number_seq minvalue 15;
  perform setval('public.member_number_seq', 15 + member_count, false);
end;
$$;

commit;

-- Verify the result:
select membership_number, full_name, email
from public.members
order by
  case membership_number
    when 'TRPH/001' then 1
    when 'TRPH/002' then 2
    when 'TRPH/003' then 3
    else 4
  end,
  membership_number;
