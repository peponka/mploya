-- 086 · Una cuenta, un rol (15/12/2026). Correr DESPUÉS de 082 a 085.
--
-- Regla de Pedro: una cuenta de empresa no puede pasar a candidato ni a
-- freelancer con el mismo mail. Ya era la regla de la app desde el 26/11
-- ("una cuenta, un rol"), pero set_my_initial_role (053, 082) dejaba cambiar
-- de rol en cualquier momento, y una app vieja o una llamada directa podía
-- hacerlo.
--
-- Qué cambia en set_my_initial_role (el resto queda igual que en 082):
--  - Mientras no eligió rol (paso 0 o sin rol) puede elegir cualquiera.
--  - Con el rol ya elegido (paso 1 o más) sólo acepta el mismo rol. Otro rol
--    da error 'la cuenta ya tiene rol' y no cambia nada.
--  - Candidato y confidencial cuentan como lo mismo (se cambian con
--    set_my_candidate_privacy). Empresa y 'company' también.
--  - De candidato o confidencial a freelancer: sólo con become_freelancer (085),
--    que pide video nuevo y primer servicio.
--
-- No toca tablas, datos ni permisos. Se puede correr más de una vez.
-- Para volver atrás: correr de nuevo la parte 2 de la 082.

CREATE OR REPLACE FUNCTION public._familia_de_rol(p_rol TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
SET search_path = public, pg_temp
AS $$
  SELECT CASE
    WHEN r IN ('candidato', 'stealth') OR r LIKE 'confidenc%' OR r LIKE 'confidential%'
      THEN 'candidato'
    WHEN r IN ('empresa', 'company') THEN 'empresa'
    WHEN r = '' THEN NULL
    ELSE r
  END
  FROM (SELECT lower(btrim(COALESCE(p_rol, ''))) AS r) x;
$$;
ALTER FUNCTION public._familia_de_rol(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public._familia_de_rol(TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.set_my_initial_role(
  p_role TEXT,
  p_complete_selection BOOLEAN DEFAULT TRUE
)
RETURNS TABLE (selected_role TEXT, selected_onboarding_step INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT := lower(btrim(COALESCE(p_role, '')));
  v_email TEXT;
  v_name TEXT;
  v_existing_step INTEGER;
  v_actual TEXT;
  v_user_exists BOOLEAN;
  v_inserted BOOLEAN := FALSE;
  v_role_row public.users%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'set_my_initial_role: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;
  IF p_complete_selection IS NULL THEN
    RAISE EXCEPTION 'set_my_initial_role: progreso invalido'
      USING ERRCODE = '22023';
  END IF;
  IF v_role NOT IN ('candidato', 'confidencial', 'empresa', 'headhunter', 'freelancer') THEN
    RAISE EXCEPTION 'set_my_initial_role: rol no permitido'
      USING ERRCODE = '22023';
  END IF;
  SELECT
    au.email::TEXT,
    COALESCE(
      NULLIF(btrim(au.raw_user_meta_data ->> 'name'), ''),
      NULLIF(btrim(au.raw_user_meta_data ->> 'full_name'), ''),
      NULLIF(split_part(COALESCE(au.email, ''), '@', 1), ''),
      'Usuario'
    )
  INTO v_email, v_name
  FROM auth.users au
  WHERE au.id = v_actor;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'set_my_initial_role: sesion no disponible'
      USING ERRCODE = '28000';
  END IF;

  SELECT COALESCE(u.onboarding_step, 0),
         lower(btrim(COALESCE(u.account_type::TEXT, '')))
  INTO v_existing_step, v_actual
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;
  v_user_exists := FOUND;

  -- Una cuenta, un rol (Pedro, 26/11 y 15/12/2026): una vez elegido el rol
  -- (paso 1 o más) no se cambia por acá. Candidato y confidencial son la misma
  -- persona y se cambian con set_my_candidate_privacy; de candidato a
  -- freelancer sólo con become_freelancer (085). Empresa y headhunter nunca
  -- pasan a otro rol con el mismo mail.
  IF v_user_exists
    AND v_existing_step >= 1
    AND v_actual <> ''
    AND public._familia_de_rol(v_actual) IS DISTINCT FROM public._familia_de_rol(v_role)
  THEN
    RAISE EXCEPTION 'set_my_initial_role: la cuenta ya tiene rol'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_role_row
  FROM jsonb_populate_record(
    NULL::public.users,
    jsonb_build_object('account_type', v_role)
  );

  IF NOT v_user_exists THEN
    INSERT INTO public.users (id, email, name, account_type, onboarding_step)
    VALUES (
      v_actor,
      v_email,
      v_name,
      v_role_row.account_type,
      CASE WHEN p_complete_selection THEN 1 ELSE 0 END
    )
    ON CONFLICT (id) DO NOTHING;
    v_inserted := FOUND;

    IF NOT v_inserted THEN
      SELECT COALESCE(u.onboarding_step, 0),
             lower(btrim(COALESCE(u.account_type::TEXT, '')))
      INTO v_existing_step, v_actual
      FROM public.users u
      WHERE u.id = v_actor
      FOR UPDATE;
      v_user_exists := FOUND;
      IF v_user_exists
        AND v_existing_step >= 1
        AND v_actual <> ''
        AND public._familia_de_rol(v_actual) IS DISTINCT FROM public._familia_de_rol(v_role)
      THEN
        RAISE EXCEPTION 'set_my_initial_role: la cuenta ya tiene rol'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  IF v_user_exists THEN
    UPDATE public.users u
    SET
      -- Con el rol ya elegido queda el que tiene (confidencial sigue
      -- confidencial aunque la app mande "candidato").
      account_type = CASE
        WHEN v_existing_step >= 1 AND v_actual <> '' THEN u.account_type
        ELSE v_role_row.account_type
      END,
      onboarding_step = CASE
        WHEN p_complete_selection THEN GREATEST(v_existing_step, 1)
        ELSE v_existing_step
      END,
      email = v_email,
      name = COALESCE(NULLIF(btrim(u.name::TEXT), ''), v_name)
    WHERE u.id = v_actor;
  END IF;

  RETURN QUERY
  SELECT u.account_type::TEXT, COALESCE(u.onboarding_step, 0)
  FROM public.users u
  WHERE u.id = v_actor;
END;
$$;

REVOKE ALL ON FUNCTION public.set_my_initial_role(TEXT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_my_initial_role(TEXT, BOOLEAN) TO authenticated;

COMMENT ON FUNCTION public.set_my_initial_role(TEXT, BOOLEAN) IS
  'Guarda el rol que elige el usuario al registrarse. Una vez elegido no se cambia: una cuenta, un rol (086).';
