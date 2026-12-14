-- TRPH Home Cell communication: in-app group chat + WhatsApp invitations
-- Run this once in Supabase SQL Editor after home-bible-church-cells.sql.

alter table public.home_cells
  add column if not exists whatsapp_invite_url text;

create table if not exists public.home_cell_messages (
  id uuid primary key default gen_random_uuid(),
  home_cell_id uuid not null references public.home_cells(id) on delete cascade,
  sender_member_id uuid not null references public.members(id) on delete cascade,
  sender_name text not null,
  message text not null check (char_length(trim(message)) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists home_cell_messages_cell_created_idx
  on public.home_cell_messages(home_cell_id, created_at);

alter table public.home_cell_messages enable row level security;

drop policy if exists "Home Cell members can read their group messages" on public.home_cell_messages;
create policy "Home Cell members can read their group messages"
  on public.home_cell_messages
  for select to authenticated
  using (
    exists (
      select 1 from public.members m
      where m.id = auth.uid()
        and m.home_cell_id = home_cell_messages.home_cell_id
    )
    or public.is_admin()
  );

drop policy if exists "Home Cell members can send group messages" on public.home_cell_messages;
create policy "Home Cell members can send group messages"
  on public.home_cell_messages
  for insert to authenticated
  with check (
    sender_member_id = auth.uid()
    and exists (
      select 1 from public.members m
      where m.id = auth.uid()
        and m.home_cell_id = home_cell_messages.home_cell_id
    )
  );

grant select, insert on public.home_cell_messages to authenticated;
grant select on public.home_cells to authenticated;
