-- TRPH Editor permission hardening
-- Run once in Supabase SQL Editor. This migration preserves existing records and
-- keeps content publishing available to Editors while protecting sensitive data.

-- Membership records: members can read their own record; only Super Admins
-- can read the full register.
drop policy if exists "Members can read their own membership" on public.members;
create policy "Members and Super Admins can read membership"
on public.members
for select to authenticated
using (id = auth.uid() or public.is_super_admin());

-- Prayer requests are confidential. Editors must not read or update them.
drop policy if exists "Members and admins read prayer requests" on public.prayer_requests;
create policy "Members and Super Admins read prayer requests"
on public.prayer_requests
for select to authenticated
using (member_id = auth.uid() or public.is_super_admin());

drop policy if exists "Admins update prayer request status" on public.prayer_requests;
create policy "Super Admins update prayer request status"
on public.prayer_requests
for update to authenticated
using (public.is_super_admin())
with check (public.is_super_admin());

-- Administrative audit history is Super Admin only.
drop policy if exists "Admins read audit history" on public.audit_log;
create policy "Super Admins read audit history"
on public.audit_log
for select to authenticated
using (public.is_super_admin());

-- Editors can publish/manage devotionals and notices using the existing
-- is_admin() checks. Department leaders retain their assigned-department policies.
-- Church settings (including branding and configuration) are Super Admin only.
drop policy if exists "Admins manage settings" on public.church_settings;
create policy "Super Admins manage settings"
on public.church_settings
for all to authenticated
using (public.is_super_admin())
with check (public.is_super_admin());

-- Storage: retain public read access, allow Super Admins to manage all church
-- assets, and limit Editors to announcement poster files only.
drop policy if exists "Admins can upload church branding" on storage.objects;
drop policy if exists "Admins can update church branding" on storage.objects;
drop policy if exists "Admins can delete church branding" on storage.objects;

drop policy if exists "Super Admins manage church assets" on storage.objects;
create policy "Super Admins manage church assets"
on storage.objects
for all to authenticated
using (bucket_id = 'church-assets' and public.is_super_admin())
with check (bucket_id = 'church-assets' and public.is_super_admin());

drop policy if exists "Editors upload announcement assets" on storage.objects;
create policy "Editors upload announcement assets"
on storage.objects
for insert to authenticated
with check (
  bucket_id = 'church-assets'
  and name like 'announcements/%'
  and public.is_admin()
);

drop policy if exists "Editors update announcement assets" on storage.objects;
create policy "Editors update announcement assets"
on storage.objects
for update to authenticated
using (
  bucket_id = 'church-assets'
  and name like 'announcements/%'
  and public.is_admin()
)
with check (
  bucket_id = 'church-assets'
  and name like 'announcements/%'
  and public.is_admin()
);

drop policy if exists "Editors delete announcement assets" on storage.objects;
create policy "Editors delete announcement assets"
on storage.objects
for delete to authenticated
using (
  bucket_id = 'church-assets'
  and name like 'announcements/%'
  and public.is_admin()
);

-- Explicit grants remain role-neutral; Row Level Security is the authority.
grant select, update on public.members to authenticated;
grant select, insert, update on public.prayer_requests to authenticated;
grant select on public.audit_log to authenticated;
grant select, insert, update, delete on public.devotionals to authenticated;
grant select, insert, update, delete on public.notices to authenticated;
