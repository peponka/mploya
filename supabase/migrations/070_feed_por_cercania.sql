-- 070 — Feed por cercanía, como Tinder (2/12/2026, Pedro).
--
-- • Por defecto cada uno ve primero lo que tiene cerca (su GPS). Puede
--   "mudarse" a otra ciudad para mirar ahí (Passport): la app manda ese punto.
-- • Nadie queda escondido: primero lo cercano, después el resto del mundo.
-- • El Boost vale en todos lados: siempre entra en el grupo de "cerca".
-- • Las coordenadas nunca salen de la base: feed_cerca devuelve solo qué tan
--   cerca está cada perfil (cercania 0..4), no la distancia ni el punto.
--
-- No crea tablas: no hacen falta grants de tabla nuevos.

-- Boost en todos lados (deja de depender del país).
CREATE OR REPLACE VIEW public.feed_ranked
WITH (security_barrier = true, security_invoker = false)
AS
SELECT
  p.*,
  (CASE WHEN u.boost_ends_at > now() THEN 1000 ELSE 0 END)
    + (CASE WHEN u.is_premium THEN 100 ELSE 0 END) AS base_score,
  (yo.pais IS NOT NULL AND u.country_code IS NOT DISTINCT FROM yo.pais) AS mismo_pais
FROM public.accessible_user_profiles p
JOIN public.users u ON u.id = p.id
LEFT JOIN LATERAL (
  SELECT me.country_code AS pais FROM public.users me WHERE me.id = auth.uid()
) yo ON TRUE
WHERE p.video_url IS NOT NULL AND p.video_url <> '';

-- cercania: 0 = hasta 50 km (o con Boost), 1 = hasta 300 km, 2 = hasta
-- 1.500 km, 3 = más lejos, 4 = sin ubicación cargada.
CREATE OR REPLACE FUNCTION public.feed_cerca(
  p_lat DOUBLE PRECISION,
  p_lon DOUBLE PRECISION,
  p_tipos TEXT[],
  p_offset INTEGER DEFAULT 0,
  p_limit INTEGER DEFAULT 20
)
RETURNS SETOF JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_lat DOUBLE PRECISION := p_lat;
  v_lon DOUBLE PRECISION := p_lon;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'feed_cerca: sin sesión' USING ERRCODE = '28000';
  END IF;
  -- Sin punto elegido: el último punto guardado de quien mira.
  IF v_lat IS NULL OR v_lon IS NULL
     OR v_lat NOT BETWEEN -90 AND 90 OR v_lon NOT BETWEEN -180 AND 180 THEN
    SELECT u.latitude, u.longitude INTO v_lat, v_lon
      FROM public.users u WHERE u.id = v_uid;
  END IF;

  RETURN QUERY
  WITH base AS (
    -- feed_ranked ya aplica quién puede ver a quién (confidenciales, etc.).
    SELECT f AS fila, u.latitude AS la, u.longitude AS lo, f.base_score AS score,
           f.created_at AS creado
      FROM public.feed_ranked f
      JOIN public.users u ON u.id = f.id
     WHERE f.id <> v_uid
       AND (p_tipos IS NULL OR f.account_type = ANY (p_tipos))
  ), con_km AS (
    SELECT b.*,
      CASE WHEN v_lat IS NULL OR b.la IS NULL OR b.lo IS NULL THEN NULL
           ELSE 2 * 6371 * asin(sqrt(
             power(sin(radians(b.la - v_lat) / 2), 2)
             + cos(radians(v_lat)) * cos(radians(b.la))
               * power(sin(radians(b.lo - v_lon) / 2), 2)))
      END AS km
      FROM base b
  ), con_nivel AS (
    SELECT c.*,
      CASE WHEN c.score >= 1000 THEN 0
           WHEN c.km IS NULL THEN 4
           WHEN c.km < 50 THEN 0
           WHEN c.km < 300 THEN 1
           WHEN c.km < 1500 THEN 2
           ELSE 3 END AS nivel
      FROM con_km c
  )
  SELECT to_jsonb(n.fila) || jsonb_build_object('cercania', n.nivel)
    FROM con_nivel n
   ORDER BY n.nivel, n.km NULLS LAST, n.score DESC, n.creado DESC
  OFFSET GREATEST(COALESCE(p_offset, 0), 0)
   LIMIT LEAST(GREATEST(COALESCE(p_limit, 20), 1), 50);
END;
$$;

ALTER FUNCTION public.feed_cerca(DOUBLE PRECISION, DOUBLE PRECISION, TEXT[], INTEGER, INTEGER) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.feed_cerca(DOUBLE PRECISION, DOUBLE PRECISION, TEXT[], INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.feed_cerca(DOUBLE PRECISION, DOUBLE PRECISION, TEXT[], INTEGER, INTEGER)
  TO authenticated;
