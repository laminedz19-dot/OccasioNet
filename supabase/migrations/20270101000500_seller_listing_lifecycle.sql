-- Safe seller lifecycle actions: pause, mark sold, and resume paused listings.
-- Staged for review only; not applied to hosted Supabase.
grant update (status) on public.listings to authenticated;

drop policy if exists listings_update_seller_lifecycle on public.listings;
create policy listings_update_seller_lifecycle
  on public.listings for update to authenticated
  using (
    seller_id = (select auth.uid())
    and status in ('published', 'paused')
  )
  with check (
    seller_id = (select auth.uid())
    and status in ('draft', 'published', 'paused', 'sold')
  );

create or replace function private.guard_seller_listing_lifecycle()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select private.is_admin()) then
    return new;
  end if;

  if old.seller_id = (select auth.uid())
     and old.status in ('published', 'paused') then
    if row(
      new.seller_id,
      new.title,
      new.description,
      new.price,
      new.price_dzd,
      new.category,
      new.category_id,
      new.wilaya_code,
      new.commune_id,
      new.condition,
      new.contact_phone,
      new.image_urls,
      new.payment_request_id
    ) is distinct from row(
      old.seller_id,
      old.title,
      old.description,
      old.price,
      old.price_dzd,
      old.category,
      old.category_id,
      old.wilaya_code,
      old.commune_id,
      old.condition,
      old.contact_phone,
      old.image_urls,
      old.payment_request_id
    ) then
      raise exception 'Published listing content must be edited through the draft workflow';
    end if;

    if old.status = 'published'
       and new.status not in ('draft', 'published', 'paused', 'sold') then
      raise exception 'Invalid seller listing status transition';
    end if;

    if old.status = 'paused'
       and new.status not in ('draft', 'paused', 'published', 'sold') then
      raise exception 'Invalid seller listing status transition';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function private.guard_seller_listing_lifecycle() from public;

drop trigger if exists guard_seller_listing_lifecycle_trigger on public.listings;
create trigger guard_seller_listing_lifecycle_trigger
  before update on public.listings
  for each row
  execute function private.guard_seller_listing_lifecycle();

-- Sellers can reopen a rejected listing as a draft for correction and resubmission.
drop policy if exists listings_update_seller_rejected_to_draft on public.listings;
create policy listings_update_seller_rejected_to_draft
  on public.listings for update to authenticated
  using (
    seller_id = (select auth.uid())
    and status = 'rejected'
  )
  with check (
    seller_id = (select auth.uid())
    and status = 'draft'
  );
