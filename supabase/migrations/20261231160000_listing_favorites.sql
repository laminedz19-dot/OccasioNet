-- Per-user saved listings. A user can only read, add or remove their own favorites.
create table if not exists public.listing_favorites (
  user_id uuid not null references auth.users(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint listing_favorites_pkey primary key (user_id, listing_id)
);

create index if not exists listing_favorites_listing_id_idx
  on public.listing_favorites (listing_id);

alter table public.listing_favorites enable row level security;

revoke all on table public.listing_favorites from anon, authenticated;
grant select, insert, delete on table public.listing_favorites to authenticated;

drop policy if exists listing_favorites_select_own on public.listing_favorites;
create policy listing_favorites_select_own
  on public.listing_favorites
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists listing_favorites_insert_published on public.listing_favorites;
create policy listing_favorites_insert_published
  on public.listing_favorites
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.listings l
      where l.id = listing_id
        and l.status = 'published'
    )
  );

drop policy if exists listing_favorites_delete_own on public.listing_favorites;
create policy listing_favorites_delete_own
  on public.listing_favorites
  for delete to authenticated
  using (user_id = (select auth.uid()));
