-- Consume an approved payment request only when its linked listing is published.
-- Staged for review only; not applied to hosted Supabase.
create or replace function private.consume_payment_request_on_listing_publish()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_already_consumed boolean := false;
begin
  if new.status <> 'published' then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.status = 'published' then
      return new;
    end if;
    if new.payment_request_id is null then
      if old.status in ('draft', 'rejected') then
        raise exception 'An approved payment request is required to publish this listing';
      end if;
      return new;
    end if;
  elsif new.payment_request_id is null then
    raise exception 'An approved payment request is required to publish this listing';
  end if;

  update public.payment_requests p
     set status = 'consumed',
         consumed_listing_id = new.id,
         consumed_at = coalesce(p.consumed_at, now()),
         updated_at = now()
   where p.id = new.payment_request_id
     and p.user_id = new.seller_id
     and p.status = 'approved'
     and p.consumed_listing_id is null
     and p.consumed_at is null;

  if not found then
    select exists (
      select 1
      from public.payment_requests p
      where p.id = new.payment_request_id
        and p.user_id = new.seller_id
        and p.status = 'consumed'
        and p.consumed_listing_id = new.id
    ) into v_already_consumed;

    if not v_already_consumed then
      raise exception 'An approved, unused payment request belonging to this seller is required';
    end if;
  end if;

  return new;
end;
$fn$;

revoke all on function private.consume_payment_request_on_listing_publish() from public;

drop trigger if exists consume_payment_request_on_listing_publish_trigger on public.listings;
create trigger consume_payment_request_on_listing_publish_trigger
  before insert or update of status on public.listings
  for each row
  execute function private.consume_payment_request_on_listing_publish();

create or replace function private.prevent_change_of_consumed_listing_payment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if old.payment_request_id is not null
     and new.payment_request_id is distinct from old.payment_request_id
     and exists (
       select 1
       from public.payment_requests p
       where p.id = old.payment_request_id
         and p.status = 'consumed'
         and p.consumed_listing_id = old.id
     ) then
    raise exception 'A consumed payment request cannot be detached from its listing';
  end if;
  return new;
end;
$fn$;

revoke all on function private.prevent_change_of_consumed_listing_payment() from public;

drop trigger if exists prevent_change_of_consumed_listing_payment_trigger on public.listings;
create trigger prevent_change_of_consumed_listing_payment_trigger
  before update of payment_request_id on public.listings
  for each row
  execute function private.prevent_change_of_consumed_listing_payment();
