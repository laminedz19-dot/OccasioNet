-- OccasioNet phase 1 foundation. Safe to apply to a fresh project.
create extension if not exists pgcrypto;
create schema if not exists private;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  phone text,
  avatar_path text,
  preferred_locale text not null default 'ar' check (preferred_locale in ('ar','fr')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin','user')),
  created_at timestamptz not null default now(),
  primary key (user_id, role)
);

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_roles ur
    where ur.user_id = (select auth.uid()) and ur.role = 'admin'
  );
$$;
revoke all on function private.is_admin() from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.is_admin() to anon, authenticated;

create or replace function private.handle_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, nullif(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;

  if lower(coalesce(new.email, '')) = 'laminedz.19@gmail.com'
     and new.email_confirmed_at is not null then
    insert into public.user_roles (user_id, role) values (new.id, 'admin')
    on conflict (user_id, role) do nothing;
  else
    delete from public.user_roles where user_id = new.id and role = 'admin';
  end if;
  return new;
end;
$;
revoke all on function private.handle_auth_user() from public;
drop trigger if exists on_auth_user_created_or_changed on auth.users;
create trigger on_auth_user_created_or_changed
  after insert or update on auth.users
  for each row execute function private.handle_auth_user();

-- Backfill the configured administrator only when the email is already verified.
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users
where lower(coalesce(email, '')) = 'laminedz.19@gmail.com'
  and email_confirmed_at is not null
on conflict (user_id, role) do nothing;

create table if not exists public.wilayas (
  code text primary key check (code ~ '^[0-9]{2}$'),
  name_ar text not null unique,
  name_fr text,
  created_at timestamptz not null default now()
);

create table if not exists public.communes (
  id uuid primary key default gen_random_uuid(),
  wilaya_code text not null references public.wilayas(code) on update cascade on delete restrict,
  name_ar text not null,
  name_fr text,
  created_at timestamptz not null default now(),
  unique (wilaya_code, name_ar)
);
create index if not exists communes_wilaya_code_idx on public.communes(wilaya_code);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete restrict,
  slug text not null unique,
  name_ar text not null,
  name_fr text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.categories (slug, name_ar, name_fr, sort_order) values
  ('phones', 'هواتف', 'Téléphones', 1),
  ('computers', 'إعلام آلي', 'Informatique', 2),
  ('home-appliances', 'أجهزة كهرومنزلية', 'Électroménager', 3),
  ('furniture', 'أثاث', 'Meubles', 4),
  ('vehicles', 'سيارات ودراجات', 'Véhicules et motos', 5),
  ('spare-parts', 'قطع غيار', 'Pièces détachées', 6),
  ('clothing', 'ملابس', 'Vêtements', 7),
  ('toys', 'ألعاب', 'Jouets', 8),
  ('books', 'كتب', 'Livres', 9),
  ('sports', 'رياضة', 'Sport', 10),
  ('other', 'أخرى', 'Autres', 11)
on conflict (slug) do update set name_ar = excluded.name_ar, name_fr = excluded.name_fr, sort_order = excluded.sort_order;

create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null,
  is_public boolean not null default false,
  updated_at timestamptz not null default now()
);

insert into public.app_settings (key, value, is_public) values
  ('marketplace_name', '"OccasioNet"'::jsonb, true),
  ('supported_payment_methods', '["ccp","baridimob"]'::jsonb, true),
  ('default_locale', '"ar"'::jsonb, true)
on conflict (key) do update set value = excluded.value, is_public = excluded.is_public;

-- RLS is enabled on every exposed public table.
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.wilayas enable row level security;
alter table public.communes enable row level security;
alter table public.categories enable row level security;
alter table public.app_settings enable row level security;

revoke all on public.profiles, public.user_roles, public.wilayas, public.communes, public.categories, public.app_settings from anon, authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select on public.wilayas, public.communes, public.categories, public.app_settings to anon, authenticated;
grant insert, update, delete on public.wilayas, public.communes, public.categories, public.app_settings to authenticated;

create policy "profiles_select_own_or_admin" on public.profiles for select to authenticated using ((select auth.uid()) = id or (select private.is_admin()));
create policy "profiles_insert_self" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "profiles_update_self_or_admin" on public.profiles for update to authenticated using ((select auth.uid()) = id or (select private.is_admin())) with check ((select auth.uid()) = id or (select private.is_admin()));

create policy "wilayas_public_read" on public.wilayas for select to anon, authenticated using (true);
create policy "wilayas_admin_insert" on public.wilayas for insert to authenticated with check ((select private.is_admin()));
create policy "wilayas_admin_update" on public.wilayas for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "wilayas_admin_delete" on public.wilayas for delete to authenticated using ((select private.is_admin()));
create policy "communes_public_read" on public.communes for select to anon, authenticated using (true);
create policy "communes_admin_insert" on public.communes for insert to authenticated with check ((select private.is_admin()));
create policy "communes_admin_update" on public.communes for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "communes_admin_delete" on public.communes for delete to authenticated using ((select private.is_admin()));
create policy "categories_active_public_read" on public.categories for select to anon, authenticated using (is_active or (select private.is_admin()));
create policy "categories_admin_insert" on public.categories for insert to authenticated with check ((select private.is_admin()));
create policy "categories_admin_update" on public.categories for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "categories_admin_delete" on public.categories for delete to authenticated using ((select private.is_admin()));
create policy "app_settings_public_read" on public.app_settings for select to anon, authenticated using (is_public or (select private.is_admin()));
create policy "app_settings_admin_insert" on public.app_settings for insert to authenticated with check ((select private.is_admin()));
create policy "app_settings_admin_update" on public.app_settings for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "app_settings_admin_delete" on public.app_settings for delete to authenticated using ((select private.is_admin()));

-- No direct client access to role assignments; only the auth trigger manages the initial admin grant.
revoke all on public.user_roles from anon, authenticated;

-- Storage: listing images are public; payment proofs remain private.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('ad-images', 'ad-images', true, 8388608, array['image/jpeg','image/png','image/webp']),
  ('payment-proofs', 'payment-proofs', false, 8388608, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy "ad_images_public_read" on storage.objects for select to anon, authenticated using (bucket_id = 'ad-images');
create policy "ad_images_owner_upload" on storage.objects for insert to authenticated with check (bucket_id = 'ad-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "ad_images_owner_update" on storage.objects for update to authenticated using (bucket_id = 'ad-images' and (storage.foldername(name))[1] = (select auth.uid())::text) with check (bucket_id = 'ad-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "ad_images_owner_delete" on storage.objects for delete to authenticated using (bucket_id = 'ad-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "payment_proofs_owner_or_admin_read" on storage.objects for select to authenticated using (bucket_id = 'payment-proofs' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select private.is_admin())));
create policy "payment_proofs_owner_upload" on storage.objects for insert to authenticated with check (bucket_id = 'payment-proofs' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "payment_proofs_owner_delete_pending" on storage.objects for delete to authenticated using (bucket_id = 'payment-proofs' and (storage.foldername(name))[1] = (select auth.uid())::text);
