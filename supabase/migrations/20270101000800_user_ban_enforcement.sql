-- Enforce account suspensions at the database boundary and protect admin-only profile fields.
-- Staged for review only; not applied to hosted Supabase.
create or replace function private.is_user_banned()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.is_banned = true
  );
$$;

revoke all on function private.is_user_banned() from public;
grant execute on function private.is_user_banned() to authenticated;

-- A user may edit their own public profile fields, but never their ban state
-- or the email-confirmation flag. Administrators can change those fields.
revoke update on public.profiles from authenticated;
grant update (
  full_name, phone, wilaya_code, commune_id, avatar_url, updated_at,
  is_banned, ban_reason, email_confirmed
) on public.profiles to authenticated;

create or replace function private.guard_profile_admin_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user not in ('postgres', 'service_role')
     and not (select private.is_admin())
     and row(new.is_banned, new.ban_reason, new.email_confirmed)
         is distinct from
         row(old.is_banned, old.ban_reason, old.email_confirmed) then
    raise exception 'Only administrators can change account moderation fields';
  end if;
  return new;
end;
$$;

revoke all on function private.guard_profile_admin_fields() from public;

drop trigger if exists guard_profile_admin_fields_trigger on public.profiles;
create trigger guard_profile_admin_fields_trigger
  before update on public.profiles
  for each row execute function private.guard_profile_admin_fields();

-- Banned accounts may still sign in and read public marketplace content, but
-- cannot create listings, favorites, conversations, messages, or payment requests.
drop policy if exists listings_insert_seller_draft on public.listings;
create policy listings_insert_seller_draft
  on public.listings for insert to authenticated
  with check (
    seller_id = (select auth.uid())
    and status = 'draft'
    and not (select private.is_user_banned())
  );

drop policy if exists listing_favorites_insert_published on public.listing_favorites;
create policy listing_favorites_insert_published
  on public.listing_favorites for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and not (select private.is_user_banned())
    and exists (
      select 1 from public.listings l
      where l.id = listing_id and l.status = 'published'
    )
  );

drop policy if exists listing_conversations_insert_buyer on public.listing_conversations;
create policy listing_conversations_insert_buyer
  on public.listing_conversations for insert to authenticated
  with check (
    buyer_id = (select auth.uid())
    and buyer_id <> seller_id
    and not (select private.is_user_banned())
    and exists (
      select 1 from public.listings l
      where l.id = listing_conversations.listing_id
        and l.seller_id = listing_conversations.seller_id
        and l.status = 'published'
    )
  );

drop policy if exists listing_messages_insert_participant on public.listing_messages;
create policy listing_messages_insert_participant
  on public.listing_messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and not (select private.is_user_banned())
    and exists (
      select 1 from public.listing_conversations c
      where c.id = conversation_id
        and (
          c.buyer_id = (select auth.uid())
          or c.seller_id = (select auth.uid())
        )
    )
  );

drop policy if exists payment_requests_insert_own_pending on public.payment_requests;
create policy payment_requests_insert_own_pending
  on public.payment_requests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and not (select private.is_user_banned())
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and consumed_listing_id is null
    and consumed_at is null
    and receipt_storage_path <> ''
    and (storage.foldername(receipt_storage_path))[1] = (select auth.uid())::text
  );

drop policy if exists listing_images_upload_own_draft on storage.objects;
create policy listing_images_upload_own_draft
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'ad-images'
    and not (select private.is_user_banned())
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1
      from public.listings l
      where l.id::text = (storage.foldername(name))[2]
        and l.seller_id = (select auth.uid())
        and l.status = 'draft'
    )
  );

drop policy if exists payment_proofs_owner_upload on storage.objects;
create policy payment_proofs_owner_upload
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'payment-proofs'
    and not (select private.is_user_banned())
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
