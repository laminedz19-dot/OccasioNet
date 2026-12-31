-- Marketplace listings and manual CCP / BaridiMob payment review.
-- This migration is committed for review only; it is not applied to the hosted project.

alter table public.communes
  add constraint communes_id_wilaya_code_unique unique (id, wilaya_code);

create table if not exists public.ads (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete restrict,
  wilaya_code text not null references public.wilayas(code) on update cascade on delete restrict,
  commune_id uuid not null references public.communes(id) on delete restrict,
  title text not null check (char_length(trim(title)) between 5 and 100),
  description text not null check (char_length(trim(description)) between 10 and 5000),
  price_dzd numeric(14,2) not null check (price_dzd >= 0),
  condition text not null check (condition in ('new','like_new','good','fair','for_parts')),
  status text not null default 'draft'
    check (status in ('draft','published','rejected','sold','archived')),
  rejection_reason text,
  published_at timestamptz,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint ads_commune_matches_wilaya
    foreign key (commune_id, wilaya_code)
    references public.communes(id, wilaya_code)
    deferrable initially immediate
);

create index if not exists ads_public_browse_idx
  on public.ads (created_at desc)
  where status = 'published';
create index if not exists ads_owner_created_idx
  on public.ads (owner_id, created_at desc);
create index if not exists ads_category_browse_idx
  on public.ads (category_id, created_at desc)
  where status = 'published';
create index if not exists ads_location_browse_idx
  on public.ads (wilaya_code, commune_id, created_at desc)
  where status = 'published';

create table if not exists public.ad_images (
  id uuid primary key default gen_random_uuid(),
  ad_id uuid not null references public.ads(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique check (storage_path like owner_id::text || '/%'),
  sort_order smallint not null default 0 check (sort_order between 0 and 9),
  created_at timestamptz not null default now(),
  unique (ad_id, sort_order)
);

create table if not exists public.ad_payment_submissions (
  id uuid primary key default gen_random_uuid(),
  ad_id uuid not null references public.ads(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  payment_method text not null check (payment_method in ('ccp','baridimob')),
  amount_dzd numeric(14,2) not null check (amount_dzd > 0),
  transaction_reference text,
  proof_storage_path text not null unique check (proof_storage_path like user_id::text || '/%'),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  admin_note text,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint payment_review_fields_consistent check (
    (status = 'pending' and reviewed_at is null)
    or (status in ('approved','rejected') and reviewed_at is not null)
  )
);

create unique index if not exists one_pending_payment_per_ad_idx
  on public.ad_payment_submissions (ad_id)
  where status = 'pending';
create index if not exists payment_submissions_review_queue_idx
  on public.ad_payment_submissions (created_at)
  where status = 'pending';
create index if not exists payment_submissions_user_idx
  on public.ad_payment_submissions (user_id, created_at desc);

alter table public.ads enable row level security;
alter table public.ad_images enable row level security;
alter table public.ad_payment_submissions enable row level security;

revoke all on public.ads, public.ad_images, public.ad_payment_submissions from anon, authenticated;
grant select on public.ads, public.ad_images to anon, authenticated;
grant insert, update, delete on public.ads, public.ad_images to authenticated;
grant select, insert on public.ad_payment_submissions to authenticated;

create policy "ads_public_read_published_or_owner"
  on public.ads for select to anon, authenticated
  using (status = 'published' or owner_id = (select auth.uid()) or (select private.is_admin()));

create policy "ads_owner_create_draft"
  on public.ads for insert to authenticated
  with check (owner_id = (select auth.uid()) and status = 'draft');

create policy "ads_owner_update_unpublished"
  on public.ads for update to authenticated
  using (
    owner_id = (select auth.uid())
    and status in ('draft','rejected')
  )
  with check (
    owner_id = (select auth.uid())
    and status in ('draft','rejected')
  );

create policy "ads_owner_delete_unpublished"
  on public.ads for delete to authenticated
  using (
    owner_id = (select auth.uid())
    and status in ('draft','rejected')
  );

create policy "ads_admin_manage"
  on public.ads for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

create policy "ad_images_public_read_published"
  on public.ad_images for select to anon, authenticated
  using (
    exists (
      select 1 from public.ads a
      where a.id = ad_images.ad_id
        and (a.status = 'published' or a.owner_id = (select auth.uid()) or (select private.is_admin()))
    )
  );

create policy "ad_images_owner_add_to_own_ad"
  on public.ad_images for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.ads a
      where a.id = ad_images.ad_id
        and a.owner_id = (select auth.uid())
        and a.status in ('draft','rejected')
    )
  );

create policy "ad_images_owner_manage_own"
  on public.ad_images for update to authenticated
  using (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.ads a
      where a.id = ad_images.ad_id and a.owner_id = (select auth.uid())
    )
  )
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.ads a
      where a.id = ad_images.ad_id
        and a.owner_id = (select auth.uid())
        and a.status in ('draft','rejected')
    )
  );

create policy "ad_images_owner_delete_own"
  on public.ad_images for delete to authenticated
  using (owner_id = (select auth.uid()));

create policy "ad_images_admin_manage"
  on public.ad_images for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

create policy "payment_submissions_owner_or_admin_read"
  on public.ad_payment_submissions for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

create policy "payment_submissions_owner_submit"
  on public.ad_payment_submissions for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'pending'
    and reviewed_at is null
    and reviewed_by is null
    and exists (
      select 1 from public.ads a
      where a.id = ad_payment_submissions.ad_id
        and a.owner_id = (select auth.uid())
        and a.status in ('draft','rejected')
    )
  );

create policy "payment_submissions_admin_review"
  on public.ad_payment_submissions for update to authenticated
  using ((select private.is_admin()))
  with check (
    (select private.is_admin())
    and (
      (status = 'pending' and reviewed_at is null)
      or (status in ('approved','rejected') and reviewed_at is not null)
    )
  );

create policy "payment_submissions_admin_delete"
  on public.ad_payment_submissions for delete to authenticated
  using ((select private.is_admin()));

-- A payment approval alone does not publish an ad. Publication remains an
-- explicit administrator action after checking the proof and listing content.


-- Public listing images: downloads are public, while writes remain owner-scoped.
-- The bucket is created by migration; this file is not applied to the hosted project.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ad-images',
  'ad-images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

create policy "ad_images_storage_upload_own_draft"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'ad-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1
      from public.ads a
      where a.id::text = (storage.foldername(name))[2]
        and a.owner_id = (select auth.uid())
        and a.status in ('draft', 'rejected')
    )
  );

create policy "ad_images_storage_delete_own_draft"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'ad-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1
      from public.ads a
      where a.id::text = (storage.foldername(name))[2]
        and a.owner_id = (select auth.uid())
        and a.status in ('draft', 'rejected')
    )
  );
