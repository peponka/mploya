-- 060 (28/11/2026, Pedro): confidenciales.
--
-- 1. Vista previa antes de pagar. get_stealth_catalog() ahora devuelve, también
--    para los perfiles BLOQUEADOS, el puesto (headline), las habilidades (tags)
--    y el sueldo que busca (salary, columna nueva). Nombre, foto, empresa,
--    ubicación, "sobre mí" e id real siguen saliendo solo después de pagar.
--    Cambia el tipo de retorno → DROP + CREATE, con los mismos grants de 034.
--
-- 2. Fuga: la versión vieja get_recommended_users(uuid, float8, float8, int)
--    devolvía nombre y foto de TODOS los usuarios, confidenciales incluidos,
--    a cualquiera con sesión. La app no la usa: se le saca el permiso.
--
-- 3. Fuga: el aviso de nueva postulación (notify_job_application) le mandaba
--    al dueño de la búsqueda el nombre real del confidencial que se postulaba.
--
-- No se crean tablas: no hacen falta grants de tabla nuevos.

BEGIN;

-- ── 1. Catálogo con vista previa ────────────────────────────────────────────
DROP FUNCTION public.get_stealth_catalog();
CREATE FUNCTION public.get_stealth_catalog()
RETURNS TABLE(
  candidate_handle uuid,
  candidate_id uuid,
  is_unlocked boolean,
  unlocked_at timestamp with time zone,
  real_name text,
  headline text,
  about text,
  tags text[],
  salary text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor UUID := auth.uid();
  v_actor_type TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'get_stealth_catalog: catalogo no disponible' USING ERRCODE = '28000';
  END IF;

  v_actor_type := (
    SELECT lower(btrim(COALESCE(u.account_type::TEXT, '')))
      FROM public.users u
     WHERE u.id = v_actor AND u.deleted_at IS NULL
  );
  IF v_actor_type IS NULL OR v_actor_type NOT IN ('empresa', 'headhunter') THEN
    RAISE EXCEPTION 'get_stealth_catalog: catalogo no disponible' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.candidate_access_handles (actor_id, candidate_id)
  SELECT v_actor, u.id
    FROM public.users u
   WHERE u.id <> v_actor
     AND u.deleted_at IS NULL
     AND NOT public.candidate_blocked_actor(u.id, v_actor)
     AND (
       lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'stealth'
       OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidenc%'
       OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidential%'
     )
  ON CONFLICT ON CONSTRAINT candidate_access_handles_actor_candidate_uniq DO NOTHING;

  RETURN QUERY
  SELECT
    h.handle,
    CASE WHEN authorized.unlock_id IS NOT NULL THEN u.id ELSE NULL::UUID END,
    authorized.unlock_id IS NOT NULL,
    authorized.unlocked_at,
    CASE WHEN authorized.unlock_id IS NOT NULL THEN u.name::TEXT ELSE 'Confidencial'::TEXT END,
    -- Puesto, habilidades y sueldo: visibles siempre (no identifican).
    NULLIF(btrim(u.headline::TEXT), ''),
    CASE WHEN authorized.unlock_id IS NOT NULL THEN u.about::TEXT ELSE NULL::TEXT END,
    COALESCE(u.tags, '{}')::TEXT[],
    COALESCE(
      NULLIF(btrim(u.salary_expectation::TEXT), ''),
      NULLIF(btrim(substring(u.about::TEXT FROM 'Expectativa salarial: ([^\n]+)')), '')
    )
  FROM public.candidate_access_handles h
  JOIN public.users u ON u.id = h.candidate_id
  LEFT JOIN LATERAL (
    SELECT pu.id AS unlock_id, pu.unlocked_at
      FROM public.profile_unlocks pu
      JOIN public.candidate_unlock_ledger ledger
        ON ledger.id = pu.authorization_ledger_id
       AND ledger.actor_id = pu.company_id
       AND ledger.candidate_id = pu.candidate_id
       AND ledger.authorization_version = 1
     WHERE pu.company_id = v_actor
       AND pu.candidate_id = u.id
       AND pu.authorization_version = 1
     LIMIT 1
  ) authorized ON TRUE
  WHERE h.actor_id = v_actor
    AND NOT public.candidate_blocked_actor(u.id, v_actor)
    AND h.revoked_at IS NULL
    AND (h.expires_at IS NULL OR h.expires_at > now())
    AND u.deleted_at IS NULL
    AND (
      lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'stealth'
      OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidenc%'
      OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidential%'
    )
  ORDER BY (authorized.unlock_id IS NOT NULL) DESC, h.created_at;
END;
$function$;

ALTER FUNCTION public.get_stealth_catalog() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_stealth_catalog()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_stealth_catalog() TO authenticated;

-- ── 2. Versión vieja de recomendados: sin acceso desde la API ────────────────
REVOKE ALL ON FUNCTION public.get_recommended_users(uuid, double precision, double precision, integer)
  FROM PUBLIC, anon, authenticated;

-- ── 3. Aviso de postulación sin el nombre del confidencial ──────────────────
CREATE OR REPLACE FUNCTION public.notify_job_application()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_candidate_name TEXT;
  v_job_title TEXT;
  v_company_id UUID;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT CASE
             WHEN lower(btrim(COALESCE(u.account_type::TEXT, ''))) = 'stealth'
               OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidenc%'
               OR lower(btrim(COALESCE(u.account_type::TEXT, ''))) LIKE 'confidential%'
             THEN 'Un talento confidencial'
             ELSE u.name::TEXT
           END
      INTO v_candidate_name
      FROM public.users u
     WHERE u.id = NEW.candidate_id;

    SELECT j.title, j.company_id INTO v_job_title, v_company_id
      FROM public.jobs j WHERE j.id = NEW.job_id;

    IF v_company_id IS NULL THEN
      RAISE WARNING 'notify_job_application: la vacante % no tiene company_id; no se notifica. La postulación se creó igual.', NEW.job_id;
      RETURN NEW;
    END IF;

    INSERT INTO public.notifications (user_id, type, title, body, is_read, sender_name)
    VALUES (
      v_company_id,
      'jobAlert',
      '📩 Nueva postulación',
      COALESCE(v_candidate_name, 'Un candidato') || ' se postuló a "'
        || COALESCE(v_job_title, 'tu vacante') || '"',
      false,
      COALESCE(v_candidate_name, 'Un candidato')
    );
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Best-effort: un aviso no puede impedir que alguien se postule.
  RAISE WARNING 'notify_job_application: no se pudo notificar la postulación a la vacante % — % (%). La postulación NO se aborta.',
    NEW.job_id, SQLERRM, SQLSTATE;
  RETURN NEW;
END;
$function$;

COMMIT;
