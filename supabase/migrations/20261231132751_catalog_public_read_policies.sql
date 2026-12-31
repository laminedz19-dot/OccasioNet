-- Allow public clients to read the marketplace's public reference catalog.
-- These tables contain categories and Algerian geographic reference data only.
create policy "categories_public_read_active"
  on public.categories for select
  to anon, authenticated
  using (is_active = true);

create policy "wilayas_public_read"
  on public.wilayas for select
  to anon, authenticated
  using (true);

create policy "communes_public_read"
  on public.communes for select
  to anon, authenticated
  using (true);
