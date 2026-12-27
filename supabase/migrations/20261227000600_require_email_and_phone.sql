-- Require a contact phone on every newly registered email account.
-- Phone numbers are stored in normalized international format (+213...).
alter table public.profiles
  add column if not exists phone text;

create unique index if not exists profiles_phone_unique_idx
  on public.profiles (phone)
  where phone is not null;

create or replace function private.handle_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  normalized_phone text;
begin
  normalized_phone := nullif(trim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');

  if tg_op = 'INSERT' and normalized_phone is null then
    raise exception 'A phone number is required to create an account';
  end if;

  if (normalized_phone is not null and normalized_phone !~ '^[+][1-9][0-9]{7,14}$') then
    raise exception 'Phone number must be in international E.164 format';
  end if;

  insert into public.profiles (id, display_name, phone)
  values (
    new.id,
    nullif(new.raw_user_meta_data ->> 'full_name', ''),
    normalized_phone
  )
  on conflict (id) do update
    set phone = coalesce(excluded.phone, public.profiles.phone),
        display_name = coalesce(excluded.display_name, public.profiles.display_name);

  if lower(coalesce(new.email, '')) = 'laminedz.19@gmail.com'
     and new.email_confirmed_at is not null then
    insert into public.user_roles (user_id, role) values (new.id, 'admin')
    on conflict (user_id, role) do nothing;
  else
    delete from public.user_roles where user_id = new.id and role = 'admin';
  end if;

  return new;
end;
$$;
