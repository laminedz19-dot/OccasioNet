begin;
select plan(4);
select is((select count(*)::int from public.wilayas), 69, 'exactly 69 wilayas are seeded');
select is((select count(*)::int from public.communes), 1541, 'exactly 1541 communes are seeded');
select is((select count(*)::int from public.wilayas where name_fr is not null), 0, 'French wilaya names remain empty when not supplied');
select is((select count(*)::int from public.communes where name_fr is not null), 0, 'French commune names remain empty when not supplied');
select * from finish();
rollback;
