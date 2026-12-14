-- 082 — Rol nuevo: freelancer (14/12/2026).
--
-- Va sola y antes que la 083 porque, si account_type es un enum, el valor
-- nuevo tiene que quedar guardado (commit) antes de que otra cosa lo use.
-- Correla, y recién después la 083.
--
-- Qué hace:
--  1) Acepta 'freelancer' en users.account_type, sea enum o texto con CHECK.
--     Si hay un CHECK, lo rearma con los valores de siempre, 'freelancer' y
--     cualquier otro valor que ya exista en la tabla (así no falla nunca).
--  2) set_my_initial_role (053) acepta 'freelancer'. El resto de la función
--     queda igual.
--
-- No crea tablas.

-- ── 1) account_type acepta 'freelancer' ────────────────────────────────────
do $$
declare
  v_tipo regtype;
  v_es_enum boolean;
  v_con record;
  v_valores text;
begin
  select a.atttypid::regtype, t.typtype = 'e'
    into v_tipo, v_es_enum
    from pg_attribute a
    join pg_type t on t.oid = a.atttypid
   where a.attrelid = 'public.users'::regclass
     and a.attname = 'account_type'
     and not a.attisdropped;

  if v_es_enum then
    execute format('alter type %s add value if not exists %L', v_tipo, 'freelancer');
    raise notice '082: agregado freelancer al enum %', v_tipo;
  end if;

  for v_con in
    select c.conname
      from pg_constraint c
     where c.conrelid = 'public.users'::regclass
       and c.contype = 'c'
       and pg_get_constraintdef(c.oid) ilike '%account_type%'
       and pg_get_constraintdef(c.oid) not ilike '%freelancer%'
  loop
    execute format('alter table public.users drop constraint %I', v_con.conname);
    raise notice '082: quitado el check % para rearmarlo con freelancer', v_con.conname;

    select string_agg(quote_literal(v), ', ' order by v)
      into v_valores
      from (
        select unnest(array['candidato','confidencial','stealth','empresa',
                            'company','headhunter','freelancer']) v
        union
        select distinct account_type::text from public.users where account_type is not null
      ) x;

    execute format(
      'alter table public.users add constraint %I check (account_type is null or account_type::text in (%s))',
      v_con.conname, v_valores);
  end loop;
end $$;

-- ── 2) set_my_initial_role acepta 'freelancer' ─────────────────────────────
-- Igual a la 053, cambia sólo la lista de roles permitidos.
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

  SELECT COALESCE(u.onboarding_step, 0)
  INTO v_existing_step
  FROM public.users u
  WHERE u.id = v_actor
  FOR UPDATE;
  v_user_exists := FOUND;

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
      SELECT COALESCE(u.onboarding_step, 0)
      INTO v_existing_step
      FROM public.users u
      WHERE u.id = v_actor
      FOR UPDATE;
      v_user_exists := FOUND;
    END IF;
  END IF;

  IF v_user_exists THEN
    UPDATE public.users u
    SET
      account_type = v_role_row.account_type,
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
  'Guarda el rol activo elegido por el usuario autenticado. Permite alternar entre Candidato, Empresa, Headhunter, Confidencial y Freelancer.';
