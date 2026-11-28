-- 061 (28/11/2026): "infinite recursion detected in policy for relation users".
--
-- La policy de SELECT users_select_visible, para saber si quien mira ya
-- desbloqueó a un confidencial, hacía JOIN otra vez con public.users (para
-- revisar que el que mira sea empresa/headhunter). Leer users dispara la misma
-- policy, que vuelve a leer users… y Postgres corta con 42P17. Resultado:
-- cualquier SELECT directo a public.users desde la API daba error 500.
--
-- Arreglo: el chequeo pasa a una función SECURITY DEFINER (no aplica RLS
-- adentro, así que no hay vuelta). La regla es exactamente la misma:
--   * te ves a vos mismo,
--   * ves a los que no son confidenciales,
--   * ves a un confidencial solo si tu cuenta (empresa o headhunter, activa)
--     lo desbloqueó con un desbloqueo respaldado por el ledger.
-- La función solo responde sobre la cuenta que llama (auth.uid()): no expone
-- nada de otros.
-- No se crean tablas: no hacen falta grants de tabla nuevos.

BEGIN;

CREATE OR REPLACE FUNCTION public.yo_desbloquee_candidato(p_candidate_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.profile_unlocks pu
      JOIN public.candidate_unlock_ledger ledger
        ON ledger.id = pu.authorization_ledger_id
       AND ledger.actor_id = pu.company_id
       AND ledger.candidate_id = pu.candidate_id
       AND ledger.authorization_version = 1
      JOIN public.users actor
        ON actor.id = pu.company_id
     WHERE pu.company_id = auth.uid()
       AND pu.candidate_id = p_candidate_id
       AND pu.authorization_version = 1
       AND actor.deleted_at IS NULL
       AND lower(btrim(COALESCE(actor.account_type::text, '')))
           = ANY (ARRAY['empresa', 'headhunter'])
  );
$function$;

ALTER FUNCTION public.yo_desbloquee_candidato(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.yo_desbloquee_candidato(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.yo_desbloquee_candidato(uuid) TO authenticated, service_role;

DROP POLICY IF EXISTS users_select_visible ON public.users;
CREATE POLICY users_select_visible
ON public.users
FOR SELECT
TO authenticated
USING (
  deleted_at IS NULL
  AND (
    id = auth.uid()
    OR (
      lower(btrim(COALESCE(account_type::text, ''))) <> 'stealth'
      AND lower(btrim(COALESCE(account_type::text, ''))) NOT LIKE 'confidenc%'
      AND lower(btrim(COALESCE(account_type::text, ''))) NOT LIKE 'confidential%'
    )
    OR public.yo_desbloquee_candidato(id)
  )
);

COMMIT;
