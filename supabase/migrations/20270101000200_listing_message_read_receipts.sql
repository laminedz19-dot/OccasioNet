-- Message read receipts. Staged for review; not applied to hosted Supabase.
alter table public.listing_messages
  add column if not exists read_at timestamptz;

create index if not exists listing_messages_unread_by_conversation_idx
  on public.listing_messages (conversation_id, created_at)
  where read_at is null;

-- Permit a participant to mark only incoming messages as read. Column-level
-- privileges prevent changing message content or sender identity.
grant update (read_at) on public.listing_messages to authenticated;

drop policy if exists listing_messages_mark_received_read on public.listing_messages;
create policy listing_messages_mark_received_read
  on public.listing_messages
  for update to authenticated
  using (
    sender_id <> (select auth.uid())
    and read_at is null
    and exists (
      select 1
      from public.listing_conversations c
      where c.id = listing_messages.conversation_id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  )
  with check (
    sender_id <> (select auth.uid())
    and read_at is not null
    and exists (
      select 1
      from public.listing_conversations c
      where c.id = listing_messages.conversation_id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  );
