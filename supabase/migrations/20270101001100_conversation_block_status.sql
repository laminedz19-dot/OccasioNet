-- Expose conversation-scoped block status so the chat UI can explain
-- whether the current user blocked the other participant or was blocked.
-- Staged for review only; not applied to hosted Supabase.
create or replace function public.get_conversation_block_status(
  p_conversation_id uuid
)
returns table (
  blocked_by_me boolean,
  blocked_me boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_other_user_id uuid;
  v_current_user_id uuid := (select auth.uid());
begin
  if v_current_user_id is null then
    raise exception 'Authentication is required';
  end if;

  select case
           when c.buyer_id = v_current_user_id then c.seller_id
           else c.buyer_id
         end
    into v_other_user_id
    from public.listing_conversations c
   where c.id = p_conversation_id
     and v_current_user_id in (c.buyer_id, c.seller_id);

  if v_other_user_id is null then
    raise exception 'Conversation unavailable';
  end if;

  return query
  select
    exists (
      select 1 from public.user_blocks b
      where b.blocker_id = v_current_user_id
        and b.blocked_user_id = v_other_user_id
    ),
    exists (
      select 1 from public.user_blocks b
      where b.blocker_id = v_other_user_id
        and b.blocked_user_id = v_current_user_id
    );
end;
$fn$;

revoke all on function public.get_conversation_block_status(uuid) from public;
grant execute on function public.get_conversation_block_status(uuid) to authenticated;
