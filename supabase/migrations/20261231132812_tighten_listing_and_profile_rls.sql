-- Tighten ownership policies and avoid per-row auth.uid() evaluation.
alter function public.sync_listings_price_and_category() set search_path = '';

drop policy if exists listings_delete_seller_own on public.listings;
create policy listings_delete_seller_own
  on public.listings for delete
  to authenticated
  using (seller_id = (select auth.uid()));

drop policy if exists listings_select_published_or_owner on public.listings;
create policy listings_select_published_or_owner
  on public.listings for select
  to anon, authenticated
  using (status = 'published' or seller_id = (select auth.uid()));

drop policy if exists listings_update_seller_own on public.listings;
create policy listings_update_seller_own
  on public.listings for update
  to authenticated
  using (seller_id = (select auth.uid()))
  with check (seller_id = (select auth.uid()));

create policy profiles_select_own
  on public.profiles for select
  to authenticated
  using (id = (select auth.uid()));

create policy profiles_update_own
  on public.profiles for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));
