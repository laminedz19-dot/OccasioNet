-- Align listing draft creation with the deployed public.listings schema.
-- Sellers can create and edit drafts only. Publishing remains an admin-only
-- operation outside the public client. This migration is additive and does not
-- rewrite or delete listing data.

alter table public.listings
  alter column status set default 'draft';

alter table public.listings
  drop constraint if exists listings_status_check;

alter table public.listings
  add constraint listings_status_check
  check (
    status = any (
      array[
        'draft'::text,
        'published'::text,
        'sold'::text,
        'paused'::text,
        'hidden_by_admin'::text,
        'rejected'::text
      ]
    )
  );

drop policy if exists listings_insert_seller_draft on public.listings;
create policy listings_insert_seller_draft
  on public.listings for insert
  to authenticated
  with check (
    seller_id = (select auth.uid())
    and status = 'draft'
  );

drop policy if exists listings_update_seller_own on public.listings;
create policy listings_update_seller_draft
  on public.listings for update
  to authenticated
  using (
    seller_id = (select auth.uid())
    and status = 'draft'
  )
  with check (
    seller_id = (select auth.uid())
    and status = 'draft'
  );

drop policy if exists listings_delete_seller_own on public.listings;
create policy listings_delete_seller_draft
  on public.listings for delete
  to authenticated
  using (
    seller_id = (select auth.uid())
    and status = 'draft'
  );

-- Listing photos are public assets only after their URL is attached to a
-- published listing. Upload and delete operations remain scoped to the
-- authenticated seller and their own draft listing.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ad-images',
  'ad-images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists listing_images_upload_own_draft on storage.objects;
create policy listing_images_upload_own_draft
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'ad-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1
      from public.listings l
      where l.id::text = (storage.foldername(name))[2]
        and l.seller_id = (select auth.uid())
        and l.status = 'draft'
    )
  );

drop policy if exists listing_images_delete_own_draft on storage.objects;
create policy listing_images_delete_own_draft
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'ad-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1
      from public.listings l
      where l.id::text = (storage.foldername(name))[2]
        and l.seller_id = (select auth.uid())
        and l.status = 'draft'
    )
  );
