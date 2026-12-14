-- 084 · El freelancer puede completar su perfil y aparece en Buscar talento
-- (14/12/2026).
--
-- Correr DESPUÉS de 082 y 083. Sin esta migración el registro del freelancer
-- se corta en el paso de datos: estas funciones sólo dejaban pasar a
-- candidato y confidencial.
--
-- Son las mismas funciones de 032 y 035, copiadas tal cual. El único cambio en
-- cada una es sumar 'freelancer' a la lista de roles permitidos:
--   * update_my_candidate_profile   (datos del registro y "Editar perfil";
--                                    la ciudad es obligatoria, como candidato)
--   * update_my_candidate_preferences (preferencias de trabajo)
--   * set_my_profile_video          (el video de 60 segundos)
--   * search_accessible_talent      (Buscar talento de empresa y headhunter)
--
-- No cambian dueños, permisos ni firmas (CREATE OR REPLACE los conserva).
-- Para volver atrás: correr de nuevo esas cuatro funciones desde 032 y 035.

CREATE OR REPLACE FUNCTION public.update_my_candidate_profile(
  p_name TEXT,
  p_headline TEXT,
  p_city TEXT,
  p_about TEXT,
  p_tags TEXT[],
  p_skills JSONB,
  p_experience JSONB,
  p_education JSONB,
  p_salary_expectation TEXT,
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION,
  p_complete_onboarding BOOLEAN,
  p_company TEXT,
  p_update_company BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'update_my_candidate_profile: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF p_complete_onboarding IS NULL OR p_update_company IS NULL THEN
    RAISE EXCEPTION 'update_my_candidate_profile: progreso invalido'
      USING ERRCODE = '22023';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_role
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;

  IF NOT FOUND OR NOT (
    v_role = 'candidato'
    OR v_role = 'freelancer'
    OR v_role = 'stealth'
    OR v_role LIKE 'confidenc%'
    OR v_role LIKE 'confidential%'
  ) THEN
    RAISE EXCEPTION 'update_my_candidate_profile: rol no permitido'
      USING ERRCODE = '42501';
  END IF;
  IF btrim(COALESCE(p_name, '')) = ''
    OR btrim(COALESCE(p_headline, '')) = ''
    OR (v_role IN ('candidato', 'freelancer') AND btrim(COALESCE(p_city, '')) = '')
  THEN
    RAISE EXCEPTION 'update_my_candidate_profile: campos requeridos incompletos'
      USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(COALESCE(p_skills, '[]'::JSONB)) <> 'array'
    OR jsonb_typeof(COALESCE(p_experience, '[]'::JSONB)) <> 'array'
    OR jsonb_typeof(COALESCE(p_education, '[]'::JSONB)) <> 'array'
  THEN
    RAISE EXCEPTION 'update_my_candidate_profile: listas invalidas'
      USING ERRCODE = '22023';
  END IF;
  IF (p_latitude IS NULL) <> (p_longitude IS NULL)
    OR (p_latitude IS NOT NULL AND (p_latitude < -90 OR p_latitude > 90))
    OR (p_longitude IS NOT NULL AND (p_longitude < -180 OR p_longitude > 180))
  THEN
    RAISE EXCEPTION 'update_my_candidate_profile: coordenadas invalidas'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.users u
  SET
    name = btrim(p_name),
    headline = btrim(p_headline),
    city = CASE WHEN btrim(COALESCE(p_city, '')) = '' THEN u.city ELSE btrim(p_city) END,
    company = CASE WHEN p_update_company THEN p_company ELSE u.company END,
    about = p_about,
    tags = p_tags,
    skills = p_skills,
    experience = p_experience,
    education = p_education,
    salary_expectation = p_salary_expectation,
    latitude = CASE WHEN p_latitude IS NULL THEN u.latitude ELSE p_latitude END,
    longitude = CASE WHEN p_longitude IS NULL THEN u.longitude ELSE p_longitude END,
    onboarding_step = CASE
      WHEN p_complete_onboarding THEN GREATEST(COALESCE(u.onboarding_step, 0), 2)
      ELSE u.onboarding_step
    END
  WHERE u.id = v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_candidate_preferences(
  p_about TEXT,
  p_city TEXT,
  p_salary_expectation TEXT,
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'update_my_candidate_preferences: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_role
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;

  IF NOT FOUND OR NOT (
    v_role = 'candidato'
    OR v_role = 'freelancer'
    OR v_role = 'stealth'
    OR v_role LIKE 'confidenc%'
    OR v_role LIKE 'confidential%'
  ) THEN
    RAISE EXCEPTION 'update_my_candidate_preferences: rol no permitido'
      USING ERRCODE = '42501';
  END IF;
  IF length(COALESCE(p_about, '')) > 20000
    OR length(COALESCE(p_city, '')) > 200
    OR length(COALESCE(p_salary_expectation, '')) > 120
    OR (p_latitude IS NULL) <> (p_longitude IS NULL)
    OR (p_latitude IS NOT NULL AND (p_latitude < -90 OR p_latitude > 90))
    OR (p_longitude IS NOT NULL AND (p_longitude < -180 OR p_longitude > 180))
  THEN
    RAISE EXCEPTION 'update_my_candidate_preferences: valores invalidos'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.users u
  SET
    about = p_about,
    city = p_city,
    salary_expectation = p_salary_expectation,
    latitude = CASE WHEN p_latitude IS NULL THEN u.latitude ELSE p_latitude END,
    longitude = CASE WHEN p_longitude IS NULL THEN u.longitude ELSE p_longitude END
  WHERE u.id = v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_my_profile_video(
  p_video_url TEXT,
  p_tags TEXT[],
  p_complete_onboarding BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
  v_expected_pattern TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'set_my_profile_video: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF p_complete_onboarding IS NULL THEN
    RAISE EXCEPTION 'set_my_profile_video: progreso invalido'
      USING ERRCODE = '22023';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_role
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;

  IF NOT FOUND OR NOT (
    v_role IN ('candidato', 'freelancer', 'empresa', 'headhunter', 'stealth')
    OR v_role LIKE 'confidenc%'
    OR v_role LIKE 'confidential%'
  ) THEN
    RAISE EXCEPTION 'set_my_profile_video: rol no permitido'
      USING ERRCODE = '42501';
  END IF;

  v_expected_pattern := '/storage/v1/object/public/videos/pitches/'
    || v_actor::TEXT || '_[0-9]+\.(mp4|webm)(\?.*)?$';
  IF p_video_url IS NOT NULL AND (
    length(p_video_url) > 2048
    OR btrim(p_video_url) = ''
    OR p_video_url !~ '^https://'
    OR p_video_url !~ v_expected_pattern
  ) THEN
    RAISE EXCEPTION 'set_my_profile_video: origen de storage no permitido'
      USING ERRCODE = '22023';
  END IF;
  IF p_tags IS NOT NULL AND (
    cardinality(p_tags) > 100
    OR EXISTS (SELECT 1 FROM unnest(p_tags) tag WHERE length(tag) > 80)
  ) THEN
    RAISE EXCEPTION 'set_my_profile_video: tags invalidos'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.users u
  SET
    video_url = p_video_url,
    tags = CASE WHEN p_tags IS NULL THEN u.tags ELSE p_tags END,
    onboarding_step = CASE
      WHEN p_complete_onboarding THEN GREATEST(COALESCE(u.onboarding_step, 0), 3)
      ELSE u.onboarding_step
    END
  WHERE u.id = v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.search_accessible_talent(
  p_text TEXT DEFAULT '',
  p_skills TEXT[] DEFAULT '{}',
  p_city TEXT DEFAULT '',
  p_radius_km INTEGER DEFAULT NULL,
  p_only_available BOOLEAN DEFAULT FALSE,
  p_only_verified BOOLEAN DEFAULT FALSE,
  p_with_salary BOOLEAN DEFAULT FALSE,
  p_limit INTEGER DEFAULT 60
)
RETURNS TABLE (
  id UUID,
  name TEXT,
  headline TEXT,
  avatar_url TEXT,
  city TEXT,
  tags TEXT[],
  is_verified BOOLEAN,
  open_to_work BOOLEAN,
  salary_expectation TEXT,
  distance_km DOUBLE PRECISION,
  actor_has_coordinates BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_latitude DOUBLE PRECISION;
  v_longitude DOUBLE PRECISION;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'search_accessible_talent: resultados no disponibles'
      USING ERRCODE = '28000';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, ''))), u.latitude, u.longitude
    INTO v_actor_role, v_latitude, v_longitude
  FROM public.users u
  WHERE u.id = v_actor AND u.deleted_at IS NULL;
  IF NOT FOUND OR v_actor_role NOT IN ('empresa', 'headhunter') THEN
    RAISE EXCEPTION 'search_accessible_talent: resultados no disponibles'
      USING ERRCODE = '42501';
  END IF;
  IF p_radius_km IS NOT NULL AND (p_radius_km < 1 OR p_radius_km > 500) THEN
    RAISE EXCEPTION 'search_accessible_talent: radio invalido'
      USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  WITH candidates AS (
    SELECT
      u.*,
      CASE
        WHEN v_latitude IS NULL OR v_longitude IS NULL
          OR u.latitude IS NULL OR u.longitude IS NULL THEN NULL
        ELSE 6371.0 * 2.0 * asin(sqrt(
          power(sin(radians(u.latitude - v_latitude) / 2.0), 2)
          + cos(radians(v_latitude)) * cos(radians(u.latitude))
          * power(sin(radians(u.longitude - v_longitude) / 2.0), 2)
        ))
      END AS computed_distance
    FROM public.users u
    WHERE u.deleted_at IS NULL
      AND (
        lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'candidato'
        OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'freelancer'
        OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'stealth'
        OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidenc%'
        OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidential%'
      )
      AND (
        (
          lower(btrim(COALESCE(u.account_type::TEXT, ''))) <> 'stealth'
          AND lower(btrim(COALESCE(u.account_type::TEXT, ''))) NOT LIKE 'confidenc%'
          AND lower(btrim(COALESCE(u.account_type::TEXT, ''))) NOT LIKE 'confidential%'
        )
        OR EXISTS (
          SELECT 1
          FROM public.profile_unlocks pu
          JOIN public.candidate_unlock_ledger ledger
            ON ledger.id = pu.authorization_ledger_id
           AND ledger.actor_id = pu.company_id
           AND ledger.candidate_id = pu.candidate_id
           AND ledger.authorization_version = 1
          WHERE pu.company_id = v_actor
            AND pu.candidate_id = u.id
            AND pu.authorization_version = 1
        )
      )
      AND (btrim(COALESCE(p_text, '')) = '' OR u.headline ILIKE '%' || btrim(p_text) || '%')
      AND (btrim(COALESCE(p_city, '')) = '' OR u.city ILIKE '%' || btrim(p_city) || '%')
      AND (COALESCE(cardinality(p_skills), 0) = 0 OR u.tags && p_skills)
      AND (NOT COALESCE(p_only_available, FALSE) OR u.open_to_work IS TRUE)
      AND (NOT COALESCE(p_only_verified, FALSE) OR u.is_verified IS TRUE)
      AND (NOT COALESCE(p_with_salary, FALSE) OR u.salary_expectation IS NOT NULL)
  )
  SELECT c.id, c.name::TEXT, c.headline::TEXT, c.avatar_url, c.city::TEXT,
    COALESCE(c.tags, '{}')::TEXT[], c.is_verified, c.open_to_work,
    c.salary_expectation::TEXT, c.computed_distance,
    (v_latitude IS NOT NULL AND v_longitude IS NOT NULL)
  FROM candidates c
  WHERE p_radius_km IS NULL
    OR v_latitude IS NULL OR v_longitude IS NULL
    OR (c.computed_distance IS NOT NULL AND c.computed_distance <= p_radius_km)
  ORDER BY
    CASE WHEN p_radius_km IS NOT NULL THEN c.computed_distance END NULLS LAST,
    c.created_at DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
END;
$$;
