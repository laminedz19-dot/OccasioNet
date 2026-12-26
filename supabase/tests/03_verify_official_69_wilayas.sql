-- Verify the official geography dataset after migration 005.
DO $$
DECLARE
    v_wilayas INTEGER;
    v_communes INTEGER;
    v_distinct_ons INTEGER;
    v_invalid_wilaya INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_wilayas FROM public.wilayas;
    SELECT COUNT(*) INTO v_communes FROM public.communes WHERE ons_code IS NOT NULL;
    SELECT COUNT(DISTINCT ons_code) INTO v_distinct_ons FROM public.communes WHERE ons_code IS NOT NULL;
    SELECT COUNT(*) INTO v_invalid_wilaya
    FROM public.communes c
    LEFT JOIN public.wilayas w ON w.code = c.wilaya_code
    WHERE c.ons_code IS NOT NULL AND w.code IS NULL;

    IF v_wilayas <> 69 THEN
        RAISE EXCEPTION 'Expected 69 wilayas, found %', v_wilayas;
    END IF;
    IF v_communes <> 1541 OR v_distinct_ons <> 1541 THEN
        RAISE EXCEPTION 'Expected 1541 unique official communes, found % rows / % ONS codes',
            v_communes, v_distinct_ons;
    END IF;
    IF v_invalid_wilaya <> 0 THEN
        RAISE EXCEPTION 'Found % official communes with an invalid wilaya reference', v_invalid_wilaya;
    END IF;
END;
$$;

-- Every official wilaya must own at least one official commune.
SELECT w.code, w.name_ar, COUNT(c.id) AS official_commune_count
FROM public.wilayas w
LEFT JOIN public.communes c
  ON c.wilaya_code = w.code
 AND c.ons_code IS NOT NULL
GROUP BY w.code, w.name_ar
ORDER BY w.code;
