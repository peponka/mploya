-- 075 — Los videos vuelven a Supabase Storage (5/12/2026, Pedro).
--
-- Pedro pasó la organización a Supabase Pro (250 GB de tráfico cacheado).
-- La dirección de prueba de Cloudflare R2 (pub-…r2.dev) está limitada en
-- velocidad: con varios videos a la vez se cortaban y la boca quedaba atrasada.
-- Los archivos nunca se borraron de Supabase, así que alcanza con volver a
-- poner las direcciones de antes. Sólo se cambian las que existen en Supabase
-- (las copiadas por la 074); un video subido directo a R2 después queda como
-- está y se sigue viendo.
--
-- No crea tablas: no hay grants que agregar.

DO $$
DECLARE
  v_r2 CONSTANT TEXT := 'https://pub-73dda3b36e464aaab6f7f27fe72c5d58.r2.dev/';
  v_supa CONSTANT TEXT := 'https://qclipzefqndcefwwixdy.supabase.co/storage/v1/object/public/videos/';
  r RECORD;
  n BIGINT;
BEGIN
  -- Rutas que existen en el bucket "videos" de Supabase.
  CREATE TEMP TABLE _rutas ON COMMIT DROP AS
    SELECT name AS ruta FROM storage.objects WHERE bucket_id = 'videos';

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
    IF r.data_type IN ('text', 'character varying') THEN
      -- Columna con una sola dirección: se cambia sólo si el archivo está en Supabase.
      EXECUTE format(
        'UPDATE public.%I SET %I = $2 || substr(%I, length($1) + 1)
          WHERE %I LIKE $1 || ''%%''
            AND substr(%I, length($1) + 1) IN (SELECT ruta FROM _rutas)',
        r.table_name, r.column_name, r.column_name, r.column_name, r.column_name)
        USING v_r2, v_supa;
      GET DIAGNOSTICS n = ROW_COUNT;
      IF n > 0 THEN RAISE NOTICE '%.%: % filas', r.table_name, r.column_name, n; END IF;
    END IF;
  END LOOP;

  -- jsonb / arrays / textos con la dirección en el medio (mensajes): reemplazo directo.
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
      EXECUTE format('UPDATE public.%I SET %I = replace(%I::text, $1, $2)::jsonb WHERE %I::text LIKE ''%%'' || $1 || ''%%''',
        r.table_name, r.column_name, r.column_name, r.column_name) USING v_r2, v_supa;
    ELSIF r.data_type = 'ARRAY' THEN
      EXECUTE format('UPDATE public.%I SET %I = replace(%I::text, $1, $2)::%s WHERE %I::text LIKE ''%%'' || $1 || ''%%''',
        r.table_name, r.column_name, r.column_name,
        CASE r.udt_name WHEN '_varchar' THEN 'varchar[]' ELSE 'text[]' END, r.column_name) USING v_r2, v_supa;
    ELSE
      -- Texto que no empieza con la dirección pero la contiene (ej. cuerpo de un mensaje).
      EXECUTE format('UPDATE public.%I SET %I = replace(%I, $1, $2) WHERE %I LIKE ''%%_'' || $1 || ''%%''',
        r.table_name, r.column_name, r.column_name, r.column_name) USING v_r2, v_supa;
    END IF;
  END LOOP;
END $$;

-- Para revisar: cuántas direcciones siguen en R2 (sólo videos subidos directo ahí).
--   select count(*) from users where video_url like '%r2.dev%';
