-- Message read receipts. Staged for review; not applied to hosted Supabase.
alter table public.listing_messages
  add column if not exists read_at timestamptz;

create index if not exists listing_messages_unread_by_conversation_idx
  on public.listing_messages (conversation_id, created_at)
  where read_at is null;

create or replace function public.mark_listing_conversation_read(
  p_conversation_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_updated integer := 0;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  if not exists (
    select 1
    from public.listing_conversations c
    where c.id = p_conversation_id
      and (c.buyer_id = v_user_id or c.seller_id = v_user_id)
  ) then
    raise exception 'Conversation not found or access denied';
  end if;

  update public.listing_messages m
  set read_at = now()
  where m.conversation_id = p_conversation_id
    and m.sender_id <> v_user_id
    and m.read_at is null;

  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;

revoke all on function public.mark_listing_conversation_read(uuid) from public;
grant execute on function public.mark_listing_conversation_read(uuid) to authenticated;
