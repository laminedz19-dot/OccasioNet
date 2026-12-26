begin;
select plan(13);

select ok((select relrowsecurity from pg_class where oid = 'public.profiles'::regclass), 'profiles has RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.user_roles'::regclass), 'user_roles has RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.wilayas'::regclass), 'wilayas has RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.communes'::regclass), 'communes has RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.categories'::regclass), 'categories has RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.app_settings'::regclass), 'app_settings has RLS enabled');

select ok(not has_table_privilege('anon', 'public.profiles', 'select'), 'anon cannot read private profiles');
select ok(has_table_privilege('authenticated', 'public.profiles', 'select'), 'authenticated has profile select grant for owner-scoped RLS');
select ok(not has_table_privilege('anon', 'public.user_roles', 'select'), 'anon cannot read role assignments');
select ok(not has_table_privilege('authenticated', 'public.user_roles', 'select'), 'authenticated cannot read role assignments directly');
select ok(has_table_privilege('anon', 'public.wilayas', 'select'), 'wilayas are publicly readable');
select ok(has_function_privilege('anon', 'private.is_admin()', 'execute'), 'anon can evaluate the safe admin predicate in public-read policies');
select is(private.is_admin(), false, 'a request without an authenticated user is not an administrator');

select * from finish();
rollback;
