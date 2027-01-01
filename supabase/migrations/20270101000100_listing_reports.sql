-- Listing safety reports. This migration is staged for review and is NOT
-- applied to the hosted Supabase project by this workflow.
create table if not exists public.listing_reports (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check (
    reason in ('fraud', 'prohibited', 'misleading', 'duplicate', 'other')
  ),
  details text check (details is null or char_length(details) <= 500),
  status text not null default 'open' check (
    status in ('open', 'reviewed', 'dismissed')
  ),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint listing_reports_review_consistency check (
    (status = 'open' and reviewed_at is null and reviewed_by is null)
    or (status in ('reviewed', 'dismissed') and reviewed_at is not null and reviewed_by is not null)
  )
);

create index if not exists listing_reports_admin_queue_idx
  on public.listing_reports (created_at desc)
  where status = 'open';
create index if not exists listing_reports_listing_idx
  on public.listing_reports (listing_id, created_at desc);
create unique index if not exists listing_reports_one_open_per_user_idx
  on public.listing_reports (listing_id, reporter_id)
  where status = 'open';

alter table public.listing_reports enable row level security;
revoke all on public.listing_reports from anon, authenticated;
grant select, insert on public.listing_reports to authenticated;
grant update on public.listing_reports to authenticated;

drop policy if exists listing_reports_reporter_or_admin_read on public.listing_reports;
create policy listing_reports_reporter_or_admin_read
  on public.listing_reports for select to authenticated
  using (reporter_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists listing_reports_insert_own_published_listing on public.listing_reports;
create policy listing_reports_insert_own_published_listing
  on public.listing_reports for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and status = 'open'
    and reviewed_by is null
    and reviewed_at is null
    and exists (
      select 1
      from public.listings l
      where l.id = listing_reports.listing_id
        and l.status = 'published'
        and l.seller_id <> (select auth.uid())
    )
  );

drop policy if exists listing_reports_admin_review on public.listing_reports;
create policy listing_reports_admin_review
  on public.listing_reports for update to authenticated
  using ((select private.is_admin()))
  with check (
    (select private.is_admin())
    and (
      (status = 'open' and reviewed_by is null and reviewed_at is null)
      or (status in ('reviewed', 'dismissed')
          and reviewed_by = (select auth.uid())
          and reviewed_at is not null)
    )
  );
