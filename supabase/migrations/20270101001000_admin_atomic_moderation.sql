-- Make hiding a reported listing and closing its report atomic.
-- This migration is staged for review; it is not applied to hosted Supabase.
create or replace function public.admin_hide_listing_and_review_report(
  p_report_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_listing_id uuid;
begin
  if not (select private.is_admin()) then
    raise exception 'Administrator access is required';
  end if;

  select r.listing_id
    into v_listing_id
    from public.listing_reports r
   where r.id = p_report_id
     and r.status = 'open'
   for update;

  if v_listing_id is null then
    raise exception 'Open listing report not found';
  end if;

  update public.listings
     set status = 'hidden_by_admin'
   where id = v_listing_id;

  if not found then
    raise exception 'Reported listing not found';
  end if;

  update public.listing_reports
     set status = 'reviewed',
         reviewed_by = (select auth.uid()),
         reviewed_at = now()
   where id = p_report_id
     and status = 'open';

  if not found then
    raise exception 'Listing report was already reviewed';
  end if;
end;
$fn$;

revoke all on function public.admin_hide_listing_and_review_report(uuid) from public;
grant execute on function public.admin_hide_listing_and_review_report(uuid) to authenticated;
