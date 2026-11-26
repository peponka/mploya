-- 058 — Arreglo: guardar perfil de empresa y de headhunter.
--
-- public.users.location es geography (punto para búsquedas por distancia).
-- Las dos funciones asignaban ahí p_location, que es TEXT, dentro de un CASE.
-- Postgres valida los tipos del CASE al planificar la consulta, así que
-- fallaba SIEMPRE, aunque la rama no se usara:
--   "CASE types geography and text cannot be matched" (42804).
-- El texto libre no es un punto geográfico: no se puede guardar ahí.
-- Se deja la columna como está; la ciudad sigue guardándose en `city`.
-- Firmas iguales: CREATE OR REPLACE conserva los grants existentes.
-- No crea tablas, así que no aplica la regla de grants de tablas nuevas.

CREATE OR REPLACE FUNCTION public.update_my_company_profile(
  p_company TEXT,
  p_headline TEXT,
  p_about TEXT,
  p_tags TEXT[],
  p_location TEXT,
  p_is_hiring BOOLEAN,
  p_update_location BOOLEAN,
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
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'update_my_company_profile: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF p_is_hiring IS NULL
    OR p_update_location IS NULL
    OR p_complete_onboarding IS NULL
  THEN
    RAISE EXCEPTION 'update_my_company_profile: configuracion invalida'
      USING ERRCODE = '22023';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_role
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;

  IF NOT FOUND OR v_role <> 'empresa' THEN
    RAISE EXCEPTION 'update_my_company_profile: rol no permitido'
      USING ERRCODE = '42501';
  END IF;
  IF btrim(COALESCE(p_company, '')) = '' THEN
    RAISE EXCEPTION 'update_my_company_profile: empresa requerida'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.users u
  SET
    company = btrim(p_company),
    name = btrim(p_company),
    headline = p_headline,
    about = p_about,
    tags = p_tags,
    is_hiring = p_is_hiring,
    onboarding_step = CASE
      WHEN p_complete_onboarding THEN GREATEST(COALESCE(u.onboarding_step, 0), 2)
      ELSE u.onboarding_step
    END
  WHERE u.id = v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_headhunter_profile(
  p_name TEXT,
  p_headline TEXT,
  p_city TEXT,
  p_tags TEXT[],
  p_about TEXT,
  p_location TEXT,
  p_company TEXT,
  p_update_details BOOLEAN,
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
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'update_my_headhunter_profile: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF p_update_details IS NULL OR p_complete_onboarding IS NULL THEN
    RAISE EXCEPTION 'update_my_headhunter_profile: configuracion invalida'
      USING ERRCODE = '22023';
  END IF;

  SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_role
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;

  IF NOT FOUND OR v_role <> 'headhunter' THEN
    RAISE EXCEPTION 'update_my_headhunter_profile: rol no permitido'
      USING ERRCODE = '42501';
  END IF;
  IF btrim(COALESCE(p_name, '')) = ''
    OR btrim(COALESCE(p_headline, '')) = ''
  THEN
    RAISE EXCEPTION 'update_my_headhunter_profile: campos requeridos incompletos'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.users u
  SET
    name = btrim(p_name),
    headline = btrim(p_headline),
    city = CASE WHEN btrim(COALESCE(p_city, '')) = '' THEN u.city ELSE btrim(p_city) END,
    tags = p_tags,
    about = CASE WHEN p_update_details THEN p_about ELSE u.about END,
    company = CASE WHEN p_update_details THEN p_company ELSE u.company END,
    is_hiring = TRUE,
    onboarding_step = CASE
      WHEN p_complete_onboarding THEN GREATEST(COALESCE(u.onboarding_step, 0), 2)
      ELSE u.onboarding_step
    END
  WHERE u.id = v_actor;
END;
$$;
