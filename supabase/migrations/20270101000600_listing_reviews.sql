-- Buyer reviews for completed marketplace transactions.
-- Staged for review only; not applied to hosted Supabase.
create table if not exists public.listing_reviews (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  reviewer_id uuid not null references auth.users(id) on delete cascade,
  seller_id uuid not null references auth.users(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or char_length(btrim(comment)) <= 500),
  created_at timestamptz not null default now(),
  constraint listing_reviews_one_per_buyer unique (listing_id, reviewer_id),
  constraint listing_reviews_not_self check (reviewer_id <> seller_id)
);

create index if not exists listing_reviews_seller_created_idx
  on public.listing_reviews (seller_id, created_at desc);
create index if not exists listing_reviews_listing_idx
  on public.listing_reviews (listing_id);

alter table public.listing_reviews enable row level security;
revoke all on public.listing_reviews from anon, authenticated;
grant select (listing_id, seller_id, rating, comment, created_at)
  on public.listing_reviews to anon, authenticated;
grant insert (listing_id, reviewer_id, seller_id, rating, comment)
  on public.listing_reviews to authenticated;


-- Conversation participants may read a sold listing's non-public status
-- so the buyer can unlock the one-time review action in the chat.

-- Expose only a boolean for the current caller's own review state. This keeps
-- reviewer_id unavailable through public table reads.
create or replace function public.has_current_user_reviewed_listing(
  p_listing_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select exists (
    select 1
    from public.listing_reviews r
    where r.listing_id = p_listing_id
      and r.reviewer_id = (select auth.uid())
  );
$fn$;

revoke all on function public.has_current_user_reviewed_listing(uuid) from public;
grant execute on function public.has_current_user_reviewed_listing(uuid) to authenticated;

drop policy if exists listings_select_sold_conversation_participants on public.listings;
create policy listings_select_sold_conversation_participants
  on public.listings for select to authenticated
  using (
    status = 'sold'
    and exists (
      select 1
      from public.listing_conversations c
      where c.listing_id = listings.id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  );

drop policy if exists listing_reviews_public_read on public.listing_reviews;
create policy listing_reviews_public_read
  on public.listing_reviews for select to anon, authenticated
  using (true);

drop policy if exists listing_reviews_buyer_insert_after_sale on public.listing_reviews;
create policy listing_reviews_buyer_insert_after_sale
  on public.listing_reviews for insert to authenticated
  with check (
    reviewer_id = (select auth.uid())
    and reviewer_id <> seller_id
    and exists (
      select 1
      from public.listings l
      where l.id = listing_reviews.listing_id
        and l.seller_id = listing_reviews.seller_id
        and l.status = 'sold'
    )
    and exists (
      select 1
      from public.listing_conversations c
      where c.listing_id = listing_reviews.listing_id
        and c.buyer_id = (select auth.uid())
        and c.seller_id = listing_reviews.seller_id
    )
  );
