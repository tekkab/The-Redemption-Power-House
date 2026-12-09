-- Fix invitation Edge Function access to approved member applications.
-- Run this in the Supabase SQL Editor for project xqumsjzazdiadobjkhag.
-- The function verifies the caller is a Super Admin before using the service-role client.
-- This grants only the table operations the function needs; service_role bypasses RLS.

grant select, update on table public.member_applications to service_role;
