-- Private payment proof storage. Staged for review; not applied to hosted Supabase.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'payment-proofs',
  'payment-proofs',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = 5242880,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists payment_proofs_owner_upload on storage.objects;
create policy payment_proofs_owner_upload
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists payment_proofs_owner_or_admin_read on storage.objects;
create policy payment_proofs_owner_or_admin_read
  on storage.objects for select to authenticated
  using (
    bucket_id = 'payment-proofs'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or (select private.is_admin())
    )
  );

drop policy if exists payment_proofs_owner_cleanup_unsubmitted on storage.objects;
create policy payment_proofs_owner_cleanup_unsubmitted
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and not exists (
      select 1
      from public.payment_requests p
      where p.receipt_storage_path = storage.objects.name
        and p.user_id = (select auth.uid())
    )
  );
