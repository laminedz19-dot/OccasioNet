-- Permit a seller to clean up orphaned images under their own storage
-- namespace after a draft row has been deleted. Existing drafts remain
-- subject to the stricter ownership and draft-status check.

drop policy if exists listing_images_delete_own_draft on storage.objects;

create policy listing_images_delete_own_draft
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'ad-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (
      not exists (
        select 1
        from public.listings l
        where l.id::text = (storage.foldername(name))[2]
      )
      or exists (
        select 1
        from public.listings l
        where l.id::text = (storage.foldername(name))[2]
          and l.seller_id = (select auth.uid())
          and l.status = 'draft'
      )
    )
  );
