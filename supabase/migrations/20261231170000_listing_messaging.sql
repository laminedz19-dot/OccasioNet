-- Buyer/seller conversations are scoped to one published listing.
create table if not exists public.listing_conversations (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  buyer_id uuid not null references auth.users(id) on delete cascade,
  seller_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint listing_conversations_buyer_seller_check check (buyer_id <> seller_id),
  constraint listing_conversations_listing_buyer_key unique (listing_id, buyer_id)
);

create index if not exists listing_conversations_buyer_created_idx
  on public.listing_conversations (buyer_id, created_at desc);
create index if not exists listing_conversations_seller_created_idx
  on public.listing_conversations (seller_id, created_at desc);

create table if not exists public.listing_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.listing_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  constraint listing_messages_body_length check (
    char_length(btrim(body)) between 1 and 2000
  )
);

create index if not exists listing_messages_conversation_created_idx
  on public.listing_messages (conversation_id, created_at);

alter table public.listing_conversations enable row level security;
alter table public.listing_messages enable row level security;

revoke all on table public.listing_conversations from anon, authenticated;
revoke all on table public.listing_messages from anon, authenticated;
grant select, insert on table public.listing_conversations to authenticated;
grant select, insert on table public.listing_messages to authenticated;

drop policy if exists listing_conversations_select_participant on public.listing_conversations;
create policy listing_conversations_select_participant
  on public.listing_conversations
  for select to authenticated
  using (
    buyer_id = (select auth.uid())
    or seller_id = (select auth.uid())
  );

drop policy if exists listing_conversations_insert_buyer on public.listing_conversations;
create policy listing_conversations_insert_buyer
  on public.listing_conversations
  for insert to authenticated
  with check (
    buyer_id = (select auth.uid())
    and buyer_id <> seller_id
    and exists (
      select 1
      from public.listings l
      where l.id = listing_conversations.listing_id
        and l.seller_id = listing_conversations.seller_id
        and l.status = 'published'
    )
  );

drop policy if exists listing_messages_select_participant on public.listing_messages;
create policy listing_messages_select_participant
  on public.listing_messages
  for select to authenticated
  using (
    exists (
      select 1
      from public.listing_conversations c
      where c.id = conversation_id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  );

drop policy if exists listing_messages_insert_participant on public.listing_messages;
create policy listing_messages_insert_participant
  on public.listing_messages
  for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.listing_conversations c
      where c.id = conversation_id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  );

-- Enable Supabase Realtime delivery for new messages when the standard
-- Supabase publication is present. This is idempotent and leaves other
-- publication settings untouched.
do $$
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) and not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'listing_messages'
  ) then
    execute 'alter publication supabase_realtime add table public.listing_messages';
  end if;
end
$$;
