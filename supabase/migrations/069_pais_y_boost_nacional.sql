-- 069 — País de cada usuario, feed por país y Boost nacional (2/12/2026, Pedro).
--
-- • users.country_code (ISO de 2 letras, 'ZZ' = otro país). La app lo pregunta
--   una vez; se guarda con set_my_country().
-- • feed_ranked:
--     - mismo_pais: el perfil es del mismo país que quien mira. La app ordena
--       primero por esto: cada uno navega primero su país.
--     - El Boost (base_score >= 1000) cuenta solo ante gente del mismo país.
--       Si alguno de los dos no cargó su país, cuenta como antes.
-- • Los Boost pasan a llamarse por tiempo: 1 semana, 2 semanas, 1 mes.
--
-- No crea tablas: no hacen falta grants de tabla nuevos. CREATE OR REPLACE
-- VIEW conserva los grants de feed_ranked.

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS country_code TEXT
  CHECK (country_code IS NULL OR country_code ~ '^[A-Z]{2}$');

CREATE OR REPLACE FUNCTION public.set_my_country(p_code TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_code TEXT := upper(btrim(COALESCE(p_code, '')));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '28000';
  END IF;
  IF v_code !~ '^[A-Z]{2}$' THEN
    RAISE EXCEPTION 'invalid_country' USING ERRCODE = '22023';
  END IF;
  UPDATE public.users SET country_code = v_code WHERE id = auth.uid();
END;
$$;
ALTER FUNCTION public.set_my_country(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_my_country(TEXT) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.set_my_country(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.my_country()
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp
AS $$
  SELECT u.country_code FROM public.users u WHERE u.id = auth.uid();
$$;
ALTER FUNCTION public.my_country() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.my_country() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.my_country() TO authenticated;

CREATE OR REPLACE VIEW public.feed_ranked
WITH (security_barrier = true, security_invoker = false)
AS
SELECT
  p.*,
  (CASE WHEN u.boost_ends_at > now()
             AND (yo.pais IS NULL OR u.country_code IS NULL OR u.country_code = yo.pais)
        THEN 1000 ELSE 0 END)
    + (CASE WHEN u.is_premium THEN 100 ELSE 0 END) AS base_score,
  (yo.pais IS NOT NULL AND u.country_code IS NOT DISTINCT FROM yo.pais) AS mismo_pais
FROM public.accessible_user_profiles p
JOIN public.users u ON u.id = p.id
LEFT JOIN LATERAL (
  SELECT me.country_code AS pais FROM public.users me WHERE me.id = auth.uid()
) yo ON TRUE
WHERE p.video_url IS NOT NULL AND p.video_url <> '';

UPDATE public.payment_products SET name = 'Boost 1 semana'
  WHERE product_key IN ('boost_local', 'boost_local_empresa');
UPDATE public.payment_products SET name = 'Boost 2 semanas'
  WHERE product_key IN ('boost_remoto', 'boost_remoto_empresa');
UPDATE public.payment_products SET name = 'Boost 1 mes'
  WHERE product_key IN ('boost_passport', 'boost_passport_empresa');
