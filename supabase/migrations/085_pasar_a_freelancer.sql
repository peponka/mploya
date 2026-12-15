-- 085 · Un candidato pasa a freelancer con el mismo mail y la misma cuenta
-- (15/12/2026). Correr DESPUÉS de 082, 083 y 084.
--
-- Reglas (Pedro, 15/12/2026):
--  - Mismo mail, misma cuenta. Conserva mensajes, contactos y postulaciones.
--  - Para pasar tiene que grabar un video NUEVO contando qué hace y llenar qué
--    hace y su primer servicio. No sirve el video de candidato.
--  - El rol cambia recién al final. Si abandona a la mitad, sigue candidato.
--
-- Por eso todo pasa en una sola función: cambia el rol, guarda qué hace, el
-- video nuevo y el primer servicio juntos. Si algo falla no cambia nada.
--
-- Pueden pasar: candidato y confidencial (también 'stealth', el nombre viejo
-- del confidencial). Empresa y headhunter no: son cuentas de otro tipo.
-- Los textos pasan por los mismos filtros de 083: se ocultan teléfonos, mails
-- y redes (los triggers de users y de freelancer_services).
--
-- No crea tablas ni cambia permisos de otras funciones.
-- Para volver atrás: DROP FUNCTION public.become_freelancer(TEXT, TEXT,
--   TEXT[], TEXT, TEXT, TEXT, TEXT, NUMERIC, INTEGER);

CREATE OR REPLACE FUNCTION public.become_freelancer(
  p_headline TEXT,
  p_about TEXT,
  p_tags TEXT[],
  p_city TEXT,
  p_video_url TEXT,
  p_service_title TEXT,
  p_service_description TEXT,
  p_service_price NUMERIC,
  p_service_days INTEGER
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
  v_video_actual TEXT;
  v_ciudad_actual TEXT;
  v_ciudad TEXT;
  v_tags TEXT[];
  v_row public.users%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'become_freelancer: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, ''))),
         u.video_url,
         u.city
  INTO v_role, v_video_actual, v_ciudad_actual
  FROM public.users u
  WHERE u.id = v_actor
    AND u.deleted_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'become_freelancer: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF v_role = 'freelancer' THEN
    RAISE EXCEPTION 'become_freelancer: ya es freelancer'
      USING ERRCODE = '42501';
  END IF;
  IF NOT (
    v_role = 'candidato'
    OR v_role = 'stealth'
    OR v_role LIKE 'confidenc%'
    OR v_role LIKE 'confidential%'
  ) THEN
    RAISE EXCEPTION 'become_freelancer: rol no permitido'
      USING ERRCODE = '42501';
  END IF;

  -- Qué hace
  IF char_length(btrim(COALESCE(p_headline, ''))) NOT BETWEEN 3 AND 80 THEN
    RAISE EXCEPTION 'become_freelancer: especialidad invalida'
      USING ERRCODE = '22023';
  END IF;
  IF char_length(btrim(COALESCE(p_about, ''))) NOT BETWEEN 40 AND 600 THEN
    RAISE EXCEPTION 'become_freelancer: descripcion invalida'
      USING ERRCODE = '22023';
  END IF;

  SELECT COALESCE(array_agg(t ORDER BY ord), ARRAY[]::TEXT[])
  INTO v_tags
  FROM (
    SELECT DISTINCT ON (lower(btrim(x.t))) btrim(x.t) AS t, x.ord
    FROM unnest(COALESCE(p_tags, ARRAY[]::TEXT[])) WITH ORDINALITY AS x(t, ord)
    WHERE btrim(COALESCE(x.t, '')) <> ''
    ORDER BY lower(btrim(x.t)), x.ord
  ) limpio;
  -- La app manda primero los rubros elegidos (1 a 3) y después las
  -- habilidades que ya tenía, para no perderlas en la búsqueda.
  IF cardinality(v_tags) NOT BETWEEN 1 AND 100
    OR EXISTS (SELECT 1 FROM unnest(v_tags) t WHERE char_length(t) > 80)
  THEN
    RAISE EXCEPTION 'become_freelancer: rubros invalidos'
      USING ERRCODE = '22023';
  END IF;

  v_ciudad := COALESCE(NULLIF(btrim(COALESCE(p_city, '')), ''),
                       NULLIF(btrim(COALESCE(v_ciudad_actual, '')), ''));
  IF v_ciudad IS NULL OR char_length(v_ciudad) > 120 THEN
    RAISE EXCEPTION 'become_freelancer: ciudad requerida'
      USING ERRCODE = '22023';
  END IF;

  -- Video nuevo: mismo control que set_my_profile_video y distinto al actual.
  IF p_video_url IS NULL
    OR length(p_video_url) > 2048
    OR p_video_url !~ '^https://'
    OR p_video_url !~ ('/storage/v1/object/public/videos/pitches/'
         || v_actor::TEXT || '_[0-9]+\.(mp4|webm)(\?.*)?$')
  THEN
    RAISE EXCEPTION 'become_freelancer: video invalido'
      USING ERRCODE = '22023';
  END IF;
  IF v_video_actual IS NOT NULL
    AND split_part(v_video_actual, '?', 1) = split_part(p_video_url, '?', 1)
  THEN
    RAISE EXCEPTION 'become_freelancer: falta el video nuevo'
      USING ERRCODE = '22023';
  END IF;

  -- Primer servicio (mismos límites que la tabla de 083)
  IF char_length(btrim(COALESCE(p_service_title, ''))) NOT BETWEEN 3 AND 80
    OR char_length(COALESCE(p_service_description, '')) > 600
    OR p_service_price IS NULL OR p_service_price <= 0 OR p_service_price > 1000000
    OR p_service_days IS NULL OR p_service_days NOT BETWEEN 1 AND 365
  THEN
    RAISE EXCEPTION 'become_freelancer: servicio invalido'
      USING ERRCODE = '22023';
  END IF;

  -- account_type puede ser enum o texto: lo convierte la propia tabla.
  SELECT * INTO v_row
  FROM jsonb_populate_record(
    NULL::public.users,
    jsonb_build_object('account_type', 'freelancer')
  );

  UPDATE public.users u
  SET
    account_type = v_row.account_type,
    headline = btrim(p_headline),
    about = btrim(p_about),
    tags = v_tags,
    city = v_ciudad,
    video_url = p_video_url,
    onboarding_step = GREATEST(COALESCE(u.onboarding_step, 0), 3)
  WHERE u.id = v_actor;

  INSERT INTO public.freelancer_services
    (freelancer_id, title, description, price_from_usd, delivery_days, sort, active)
  VALUES (
    v_actor,
    btrim(p_service_title),
    NULLIF(btrim(COALESCE(p_service_description, '')), ''),
    round(p_service_price, 2),
    p_service_days,
    0,
    TRUE
  );

  RETURN 'freelancer';
END;
$$;

ALTER FUNCTION public.become_freelancer(TEXT, TEXT, TEXT[], TEXT, TEXT, TEXT, TEXT, NUMERIC, INTEGER)
  OWNER TO postgres;
REVOKE ALL ON FUNCTION public.become_freelancer(TEXT, TEXT, TEXT[], TEXT, TEXT, TEXT, TEXT, NUMERIC, INTEGER)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.become_freelancer(TEXT, TEXT, TEXT[], TEXT, TEXT, TEXT, TEXT, NUMERIC, INTEGER)
  TO authenticated;

COMMENT ON FUNCTION public.become_freelancer(TEXT, TEXT, TEXT[], TEXT, TEXT, TEXT, TEXT, NUMERIC, INTEGER) IS
  'Pasa al usuario actual de candidato o confidencial a freelancer, con qué hace, un video nuevo y su primer servicio, todo junto.';
