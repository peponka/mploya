-- 071 — Recordatorios de primeros pasos (3/12/2026, Pedro).
--
-- Una vez por día (10 h de Paraguay) se avisa, UNA SOLA VEZ por cuenta, a
-- quien entre 1 y 7 días después de registrarse todavía no dio su primer paso:
--   • candidato / confidencial sin video  → "Te falta grabar tu video"
--   • empresa sin vacantes                → "Publicá tu primera vacante"
--   • headhunter sin búsquedas            → "Abrí tu primera búsqueda"
-- El aviso va a la campana (notifications) y de ahí al celular, como el resto.
-- No crea tablas: no hacen falta grants de tabla nuevos.

CREATE OR REPLACE FUNCTION public.enviar_recordatorios_primeros_pasos()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  r RECORD;
  n INTEGER := 0;
BEGIN
  FOR r IN
    SELECT u.id,
           lower(btrim(COALESCE(u.account_type::TEXT, ''))) AS tipo,
           NULLIF(btrim(COALESCE(u.video_url, '')), '') AS video
      FROM public.users u
     WHERE u.deleted_at IS NULL
       AND u.created_at <= now() - INTERVAL '1 day'
       AND u.created_at >= now() - INTERVAL '7 days'
  LOOP
    -- Candidato y confidencial: el video es lo que los distingue.
    IF r.tipo NOT IN ('empresa', 'company', 'headhunter') AND r.video IS NULL
       AND NOT EXISTS (
         SELECT 1 FROM public.notifications x
          WHERE x.user_id = r.id AND x.data->>'recordatorio' = 'grabar_video')
    THEN
      PERFORM public.insertar_aviso(
        r.id, 'reminder',
        'Te falta grabar tu video',
        'Tarda un minuto y es lo que más te destaca ante las empresas.',
        'Mploya',
        jsonb_build_object('recordatorio', 'grabar_video'));
      n := n + 1;

    ELSIF r.tipo IN ('empresa', 'company')
       AND NOT EXISTS (SELECT 1 FROM public.jobs j WHERE j.company_id = r.id)
       AND NOT EXISTS (
         SELECT 1 FROM public.notifications x
          WHERE x.user_id = r.id AND x.data->>'recordatorio' = 'primera_vacante')
    THEN
      PERFORM public.insertar_aviso(
        r.id, 'reminder',
        'Publicá tu primera vacante',
        'Es gratis y empezás a recibir candidatos con video.',
        'Mploya',
        jsonb_build_object('recordatorio', 'primera_vacante'));
      n := n + 1;

    ELSIF r.tipo = 'headhunter'
       AND NOT EXISTS (SELECT 1 FROM public.jobs j WHERE j.company_id = r.id)
       AND NOT EXISTS (
         SELECT 1 FROM public.notifications x
          WHERE x.user_id = r.id AND x.data->>'recordatorio' = 'primera_busqueda')
    THEN
      PERFORM public.insertar_aviso(
        r.id, 'reminder',
        'Abrí tu primera búsqueda',
        'Cargá un cliente y sumá candidatos con video al pipeline.',
        'Mploya',
        jsonb_build_object('recordatorio', 'primera_busqueda'));
      n := n + 1;
    END IF;
  END LOOP;
  RETURN n;
END;
$$;

ALTER FUNCTION public.enviar_recordatorios_primeros_pasos() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.enviar_recordatorios_primeros_pasos()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enviar_recordatorios_primeros_pasos() TO service_role;

-- Todos los días a las 13:07 UTC (10:07 en Paraguay).
DO $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job
   WHERE jobname = 'mploya-recordatorios-primeros-pasos';
  PERFORM cron.schedule('mploya-recordatorios-primeros-pasos', '7 13 * * *',
                        'select public.enviar_recordatorios_primeros_pasos()');
END $$;
