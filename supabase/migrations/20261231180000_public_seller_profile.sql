-- Expose only a seller's public display name and published listing count.
-- Contact details and private profile fields are never returned by this function.
create or replace function public.get_public_seller_profile(p_seller_id uuid)
returns table (
  display_name text,
  published_listings_count bigint,
  member_since timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    p.display_name,
    count(l.id)::bigint,
    p.created_at
  from public.profiles p
  left join public.listings l
    on l.seller_id = p.id
   and l.status = 'published'
  where p.id = p_seller_id
  group by p.id, p.display_name, p.created_at;
$$;

revoke all on function public.get_public_seller_profile(uuid) from public;
grant execute on function public.get_public_seller_profile(uuid) to anon, authenticated;
