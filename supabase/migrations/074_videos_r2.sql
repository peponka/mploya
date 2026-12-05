-- 074 — Videos a Cloudflare R2 (5/12/2026, Pedro).
--
-- Motivo: el tráfico de videos desde Supabase Storage ("Cached Egress") pasó
-- el límite gratis dos períodos seguidos; si sigue así, Supabase restringe el
-- proyecto desde el 30/12/2026. Desde R2 la salida de datos es gratis.
--
-- Qué hace:
--   1. reescribir_urls_r2(): cambia en todas las columnas de texto/jsonb del
--      schema public las direcciones del bucket "videos" de Supabase por las
--      de R2 (misma ruta). Devuelve cuántas filas cambió por columna.
--   2. terminar_migracion_r2(): apaga el cron de la migración.
--   3. disparar_migracion_r2() + cron 'mploya-migrar-r2' cada 2 minutos:
--      llama a la Edge Function r2-migrar, que copia los archivos a R2 y,
--      cuando terminó de copiar todo sin errores, llama a 1 y 2 sola.
--
-- No crea tablas, así que no hay grants de tablas que agregar.
-- Correr una sola vez en el SQL Editor, después de desplegar r2-migrar.

-- ── 1. Reescribir direcciones ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.reescribir_urls_r2()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_viejo CONSTANT TEXT := 'https://qclipzefqndcefwwixdy.supabase.co/storage/v1/object/public/videos/';
  v_nuevo CONSTANT TEXT := 'https://pub-73dda3b36e464aaab6f7f27fe72c5d58.r2.dev/';
  r RECORD;
  n BIGINT;
  v_resultado JSONB := '{}'::JSONB;
BEGIN
  FOR r IN
    SELECT c.table_name, c.column_name, c.data_type, c.udt_name
      FROM information_schema.columns c
      JOIN information_schema.tables t
        ON t.table_schema = c.table_schema AND t.table_name = c.table_name
     WHERE c.table_schema = 'public'
       AND t.table_type = 'BASE TABLE'
       AND (c.data_type IN ('text', 'character varying', 'jsonb')
            OR (c.data_type = 'ARRAY' AND c.udt_name IN ('_text', '_varchar')))
  LOOP
    IF r.data_type = 'jsonb' THEN
      EXECUTE format(
        'UPDATE public.%I SET %I = replace(%I::text, $1, $2)::jsonb WHERE %I::text LIKE $3',
        r.table_name, r.column_name, r.column_name, r.column_name)
        USING v_viejo, v_nuevo, '%' || v_viejo || '%';
    ELSIF r.data_type = 'ARRAY' THEN
      EXECUTE format(
        'UPDATE public.%I SET %I = replace(%I::text, $1, $2)::%s WHERE %I::text LIKE $3',
        r.table_name, r.column_name, r.column_name,
        CASE r.udt_name WHEN '_varchar' THEN 'varchar[]' ELSE 'text[]' END,
        r.column_name)
        USING v_viejo, v_nuevo, '%' || v_viejo || '%';
    ELSE
      EXECUTE format(
        'UPDATE public.%I SET %I = replace(%I, $1, $2) WHERE %I LIKE $3',
        r.table_name, r.column_name, r.column_name, r.column_name)
        USING v_viejo, v_nuevo, '%' || v_viejo || '%';
    END IF;
    GET DIAGNOSTICS n = ROW_COUNT;
    IF n > 0 THEN
      v_resultado := v_resultado || jsonb_build_object(r.table_name || '.' || r.column_name, n);
    END IF;
  END LOOP;
  RETURN v_resultado;
END;
$$;

ALTER FUNCTION public.reescribir_urls_r2() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.reescribir_urls_r2() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reescribir_urls_r2() TO service_role;

-- ── 2. Apagar el cron cuando terminó ────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.terminar_migracion_r2()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job WHERE jobname = 'mploya-migrar-r2';
END;
$$;

ALTER FUNCTION public.terminar_migracion_r2() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.terminar_migracion_r2() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.terminar_migracion_r2() TO service_role;

-- ── 3. Disparar la copia ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.disparar_migracion_r2()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, vault, pg_temp
AS $$
DECLARE
  v_key TEXT;
BEGIN
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets
   WHERE name = 'service_role_key' LIMIT 1;
  IF v_key IS NULL OR v_key = '' THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://qclipzefqndcefwwixdy.supabase.co/functions/v1/r2-migrar',
    headers := jsonb_build_object('Content-Type', 'application/json',
                                  'Authorization', 'Bearer ' || v_key),
    body := '{}'::JSONB,
    timeout_milliseconds := 150000
  );
END;
$$;

ALTER FUNCTION public.disparar_migracion_r2() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.disparar_migracion_r2() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.disparar_migracion_r2() TO service_role;

DO $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job WHERE jobname = 'mploya-migrar-r2';
  PERFORM cron.schedule('mploya-migrar-r2', '*/2 * * * *',
                        'select public.disparar_migracion_r2()');
END $$;

-- Para ver cómo va (la respuesta de cada corrida):
--   select id, status_code, content::jsonb, created
--     from net._http_response order by id desc limit 5;
