-- Reconcile the deployed marketplace schema with the Flutter app.
-- This migration is staged for review and is NOT applied to hosted Supabase.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- Admin assignments are stored outside user-editable metadata and are not
-- readable or writable through the public Data API.
create table if not exists public.user_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin', 'user')),
  created_at timestamptz not null default now(),
  primary key (user_id, role)
);

alter table public.user_roles enable row level security;
revoke all on public.user_roles from anon, authenticated;
grant select on public.user_roles to authenticated;

drop policy if exists user_roles_select_own on public.user_roles;
create policy user_roles_select_own
  on public.user_roles for select to authenticated
  using (user_id = (select auth.uid()));

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_roles ur
    where ur.user_id = (select auth.uid())
      and ur.role = 'admin'
  );
$$;

revoke all on function private.is_admin() from public;
grant execute on function private.is_admin() to authenticated;

-- Keep the existing live profile column names: full_name and phone.
-- The trigger creates/refreshes a profile after signup and confirmation.
create or replace function private.sync_auth_user_profile_and_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_full_name text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '');
  v_phone text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
begin
  insert into public.profiles (
    id, email, full_name, phone, email_confirmed, created_at, updated_at
  )
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(v_full_name, ''),
    coalesce(v_phone, ''),
    new.email_confirmed_at is not null,
    now(),
    now()
  )
  on conflict (id) do update
    set email = excluded.email,
        email_confirmed = excluded.email_confirmed,
        updated_at = now();

  -- Preserve the administrator bootstrap rule already documented in the
  -- original project foundation migration; never trust user-editable metadata.
  if lower(coalesce(new.email, '')) = 'laminedz.19@gmail.com'
     and new.email_confirmed_at is not null then
    insert into public.user_roles (user_id, role)
    values (new.id, 'admin')
    on conflict (user_id, role) do nothing;
  else
    delete from public.user_roles
    where user_id = new.id and role = 'admin';
  end if;

  return new;
end;
$$;

revoke all on function private.sync_auth_user_profile_and_admin() from public;

drop trigger if exists occasionet_auth_user_profile_sync on auth.users;
create trigger occasionet_auth_user_profile_sync
  after insert or update of email, email_confirmed_at, raw_user_meta_data
  on auth.users
  for each row
  execute function private.sync_auth_user_profile_and_admin();

-- Backfill existing auth users as well as future signups so profile
-- reads and updates work immediately after this migration is approved.
insert into public.profiles (
  id, email, full_name, phone, email_confirmed, created_at, updated_at
)
select
  u.id,
  coalesce(u.email, ''),
  coalesce(nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''), ''),
  coalesce(nullif(btrim(u.raw_user_meta_data ->> 'phone'), ''), ''),
  u.email_confirmed_at is not null,
  coalesce(u.created_at, now()),
  now()
from auth.users u
on conflict (id) do update
  set email = excluded.email,
      full_name = case
        when public.profiles.full_name = '' then excluded.full_name
        else public.profiles.full_name
      end,
      phone = case
        when public.profiles.phone = '' then excluded.phone
        else public.profiles.phone
      end,
      email_confirmed = excluded.email_confirmed,
      updated_at = now();

-- Backfill the configured administrator only when the email is verified.
insert into public.user_roles (user_id, role)
select id, 'admin'
from auth.users
where lower(coalesce(email, '')) = 'laminedz.19@gmail.com'
  and email_confirmed_at is not null
on conflict (user_id, role) do nothing;

-- Cover foreign-key lookups flagged by the Supabase performance advisor.
create index if not exists listings_commune_id_idx
  on public.listings (commune_id);
create index if not exists payment_requests_reviewed_by_idx
  on public.payment_requests (reviewed_by);
create index if not exists payment_requests_user_id_idx
  on public.payment_requests (user_id);

-- Profiles remain private to their owner and administrators.
drop policy if exists profiles_select_own on public.profiles;
drop policy if exists profiles_select_own_or_admin on public.profiles;
create policy profiles_select_own_or_admin
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists profiles_update_own on public.profiles;
drop policy if exists profiles_update_own_or_admin on public.profiles;
create policy profiles_update_own_or_admin
  on public.profiles for update to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()))
  with check (id = (select auth.uid()) or (select private.is_admin()));

-- Administrators can moderate listings; sellers remain restricted by the
-- draft-only owner policies created by the preceding secure-drafts migration.
grant select, insert, update, delete on public.listings to authenticated;
drop policy if exists listings_admin_manage on public.listings;
create policy listings_admin_manage
  on public.listings for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

-- Payment requests are private to the owner, with review access for admins.
grant select, insert on public.payment_requests to authenticated;
revoke update on public.payment_requests from authenticated;
grant update (
  status, rejection_reason, reviewed_by, reviewed_at,
  consumed_listing_id, consumed_at, updated_at
) on public.payment_requests to authenticated;

drop policy if exists payment_requests_select_owner_or_admin on public.payment_requests;
create policy payment_requests_select_owner_or_admin
  on public.payment_requests for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists payment_requests_insert_own_pending on public.payment_requests;
create policy payment_requests_insert_own_pending
  on public.payment_requests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and consumed_listing_id is null
    and consumed_at is null
    and receipt_storage_path <> ''
    and (storage.foldername(receipt_storage_path))[1] = (select auth.uid())::text
  );

drop policy if exists payment_requests_admin_review on public.payment_requests;
create policy payment_requests_admin_review
  on public.payment_requests for update to authenticated
  using ((select private.is_admin()))
  with check (
    (select private.is_admin())
    and (
      (status = 'pending' and reviewed_by is null and reviewed_at is null)
      or (status in ('approved', 'rejected')
          and reviewed_by = (select auth.uid())
          and reviewed_at is not null)
      or (status = 'consumed'
          and reviewed_by is not null
          and reviewed_at is not null
          and consumed_listing_id is not null
          and consumed_at is not null)
    )
  );
