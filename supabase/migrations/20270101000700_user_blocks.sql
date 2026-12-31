-- User blocking and server-side enforcement for marketplace conversations.
-- Staged for review only; not applied to hosted Supabase.
create table if not exists public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_user_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_user_id)
);

create index if not exists user_blocks_blocked_user_idx
  on public.user_blocks (blocked_user_id, blocker_id);

alter table public.user_blocks enable row level security;
revoke all on public.user_blocks from anon, authenticated;
grant select, insert, delete on public.user_blocks to authenticated;

drop policy if exists user_blocks_select_own on public.user_blocks;
create policy user_blocks_select_own
  on public.user_blocks for select to authenticated
  using (blocker_id = (select auth.uid()));

drop policy if exists user_blocks_insert_own on public.user_blocks;
create policy user_blocks_insert_own
  on public.user_blocks for insert to authenticated
  with check (
    blocker_id = (select auth.uid())
    and blocker_id <> blocked_user_id
  );

drop policy if exists user_blocks_delete_own on public.user_blocks;
create policy user_blocks_delete_own
  on public.user_blocks for delete to authenticated
  using (blocker_id = (select auth.uid()));

-- Trigger-only SECURITY DEFINER checks can see blocks in either direction
-- without exposing another user's private block list through the Data API.
create or replace function private.reject_blocked_conversation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = new.buyer_id and b.blocked_user_id = new.seller_id)
       or (b.blocker_id = new.seller_id and b.blocked_user_id = new.buyer_id)
  ) then
    raise exception 'Conversation cannot be created because one participant has blocked the other';
  end if;
  return new;
end;
$$;

revoke all on function private.reject_blocked_conversation() from public;

drop trigger if exists reject_blocked_conversation_trigger on public.listing_conversations;
create trigger reject_blocked_conversation_trigger
  before insert on public.listing_conversations
  for each row execute function private.reject_blocked_conversation();

create or replace function private.reject_blocked_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_buyer uuid;
  v_seller uuid;
begin
  select c.buyer_id, c.seller_id
    into v_buyer, v_seller
  from public.listing_conversations c
  where c.id = new.conversation_id;

  if v_buyer is null or new.sender_id not in (v_buyer, v_seller) then
    raise exception 'Conversation unavailable';
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = v_buyer and b.blocked_user_id = v_seller)
       or (b.blocker_id = v_seller and b.blocked_user_id = v_buyer)
  ) then
    raise exception 'Message cannot be sent because one participant has blocked the other';
  end if;

  return new;
end;
$$;

revoke all on function private.reject_blocked_message() from public;

drop trigger if exists reject_blocked_message_trigger on public.listing_messages;
create trigger reject_blocked_message_trigger
  before insert on public.listing_messages
  for each row execute function private.reject_blocked_message();
