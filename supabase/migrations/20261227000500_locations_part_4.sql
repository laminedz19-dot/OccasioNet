-- Official Algeria location seed, part 4/4. Source: approved OccasioNet specification.
-- User-approved code resolution: Ouargla = 30; Touggourt = 55.
-- The source CSV duplicated code 30 and omitted code 55; this resolves that conflict without changing commune names.
do $seed$
declare
  location_data jsonb := $locations$[{"code":"53","name_ar":"عين صالح","name_fr":null,"communes":["عين غار","عين صالح","فقارة الزوى"]},{"code":"54","name_ar":"عين قزام","name_fr":null,"communes":["تين زواتين","عين قزام"]},{"code":"55","name_ar":"تقرت","name_fr":null,"communes":["تماسين","سيدي سليمان","المقارين","النزلة","بلدة اعمر","تبسبست","تقرت","الطيبات","العالية","الحجيرة","بن ناصر","المنقر","الزاوية العابدية"]},{"code":"56","name_ar":"جانت","name_fr":null,"communes":["جانت","برج الحواس"]},{"code":"57","name_ar":"المغير","name_fr":null,"communes":["أم الطيور","سيدي عمران","المرارة","جامعة","تندلة","المغير","سطيل","سيدي خليل"]},{"code":"58","name_ar":"المنيعة","name_fr":null,"communes":["المنيعة","حاسي القارة","حاسي الفحل"]},{"code":"59","name_ar":"أفلو","name_fr":null,"communes":["بريدة","الحاج مشري","تاويالة","الغيشة","سبقاق","سيدي بوزيد","وادي مرة","وادي مزي","أفلو"]},{"code":"60","name_ar":"بريكة","name_fr":null,"communes":["سقانة","تيلاطو","بريكة","بيطام","إمدوكل","عزيل عبد القادر","الجزار","أولاد عمار"]},{"code":"61","name_ar":"القنطرة","name_fr":null,"communes":["جمورة","برانيس","الوطاية","القنطرة","عين زعطوط"]},{"code":"62","name_ar":"بئر العاتر","name_fr":null,"communes":["فركان","نقرين","العقلة المالحة","بئر العاتر"]},{"code":"63","name_ar":"العريشة","name_fr":null,"communes":["سيدي الجيلالي","البويهي","سبدو","القور","العريشة","بني بهدل","بني سنوس","العزايل"]},{"code":"64","name_ar":"قصر الشلالة","name_fr":null,"communes":["قصر الشلالة","سرغين","زمالة الأمير عبد القادر","بوقرة","حمادية","الرشايقة"]},{"code":"65","name_ar":"عين وسارة","name_fr":null,"communes":["حد الصحاري","بويرة الأحداب","عين فقه","سيدي لعجال","حاسي فدول","الخميس","بيرين","قرنيني","عين وسارة","بنهار"]},{"code":"66","name_ar":"مسعد","name_fr":null,"communes":["سلمانة","سد الرحال","مسعد","قطارة","دلدول","أم العظام","فيض البطمة","عمورة"]},{"code":"67","name_ar":"قصر البخاري","name_fr":null,"communes":["السواقي","قصر البخاري","مفاتحة","السانق","بوعيش","بوغزول","الشهبونية","عزيز","دراق","أم الجليل","جواب","سيدي زهار","سيدي زيان"]},{"code":"68","name_ar":"بوسعادة","name_fr":null,"communes":["بوسعادة","بن زوه","أولاد سيدي ابراهيم","سيدي عامر","تامسة","بن سرور","محمد بوضياف","أولاد سليمان","زرزور","جبل مساعد","سليم","الحوامد","خبانة","مسيف"]},{"code":"69","name_ar":"الأبيض سيدي الشيخ","name_fr":null,"communes":["عين العراك","كراكدة","البنود","بريزينة","الغاسول","الأبيض سيدي الشيخ","بوسمغون","اربوات"]}]$locations$::jsonb;
begin
  insert into public.wilayas (code, name_ar, name_fr)
  select item.value->>'code', item.value->>'name_ar', nullif(item.value->>'name_fr', '')
  from jsonb_array_elements(location_data) as item(value)
  on conflict (code) do update set name_ar = excluded.name_ar, name_fr = excluded.name_fr;

  insert into public.communes (wilaya_code, name_ar, name_fr)
  select item.value->>'code', commune.name_ar, null
  from jsonb_array_elements(location_data) as item(value)
  cross join lateral jsonb_array_elements_text(item.value->'communes') as commune(name_ar)
  on conflict (wilaya_code, name_ar) do nothing;
end;
$seed$;

-- Seed integrity checks: expected official source totals.
do $$
declare
  wilaya_total integer;
  commune_total integer;
begin
  select count(*) into wilaya_total from public.wilayas;
  select count(*) into commune_total from public.communes;
  if wilaya_total <> 69 or commune_total <> 1541 then
    raise exception 'Algerian location seed mismatch: expected 69 wilayas and 1541 communes, got % and %', wilaya_total, commune_total;
  end if;
end;
$$;
