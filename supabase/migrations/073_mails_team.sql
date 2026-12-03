-- 073 — Mails desde team@mploya.ai (3/12/2026, Pedro).
--
-- Cada 15 minutos la base llama a la edge function `enviar-mails`, que manda:
--   • bienvenida   → cuentas nuevas (entre 10 minutos y 2 días)
--   • recordatorio → entre 2 y 7 días sin el primer paso (video / vacante)
--   • premio       → cuando "Invitá y ganá" entregó un premio (072)
-- Cada mail sale UNA sola vez: queda anotado en public.email_envios.
-- Quien responde BAJA se anota a mano con:
--   insert into public.email_envios (user_id, tipo)
--   select id, 'baja' from auth.users where email = 'persona@mail.com';
--
-- Mientras no esté cargada la contraseña de aplicación de Gmail, la función
-- responde "smtp_no_configurado" y no marca nada: los mails quedan pendientes.

-- ─── Registro de envíos (solo el servidor la usa) ──────────────────────────
CREATE TABLE IF NOT EXISTS public.email_envios (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id UUID NOT NULL,
  tipo TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, tipo)
);

ALTER TABLE public.email_envios ENABLE ROW LEVEL SECURITY;
-- Sin policies: ni anon ni authenticated pueden leerla ni escribirla.
REVOKE ALL ON public.email_envios FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.email_envios TO service_role;

-- ─── Lista de mails pendientes ─────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.mails_pendientes(p_limit INTEGER DEFAULT 40)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  WITH base AS (
    SELECT u.id, au.email::TEXT AS email, u.name::TEXT AS nombre,
           public._pago_rol(u.id) AS rol, u.country_code::TEXT AS pais,
           u.created_at
      FROM public.users u
      JOIN auth.users au ON au.id = u.id
     WHERE u.deleted_at IS NULL
       AND au.email IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM public.email_envios b
                        WHERE b.user_id = u.id AND b.tipo = 'baja')
  ),
  bienvenida AS (
    SELECT b.*, 'bienvenida'::TEXT AS tipo, NULL::TEXT AS premio
      FROM base b
     WHERE b.created_at <= now() - INTERVAL '10 minutes'
       AND b.created_at >= now() - INTERVAL '2 days'
       AND b.rol IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM public.email_envios e
                        WHERE e.user_id = b.id AND e.tipo = 'bienvenida')
  ),
  recordatorio AS (
    SELECT b.*, 'recordatorio'::TEXT AS tipo, NULL::TEXT AS premio
      FROM base b
     WHERE b.created_at <= now() - INTERVAL '2 days'
       AND b.created_at >= now() - INTERVAL '7 days'
       AND b.rol IS NOT NULL
       AND NOT public._dio_primer_paso(b.id)
       AND NOT EXISTS (SELECT 1 FROM public.email_envios e
                        WHERE e.user_id = b.id AND e.tipo = 'recordatorio')
  ),
  premiados AS (
    -- Persona invitada que ganó su premio.
    SELECT f.referred_id AS uid, 'premio_' || f.id::TEXT || '_i' AS tipo
      FROM public.referrals f
     WHERE f.invitado_premiado AND f.premiado_at >= now() - INTERVAL '3 days'
    UNION ALL
    -- Quien invitó, dentro del tope de 10 premios.
    SELECT x.referrer_id, 'premio_' || x.id::TEXT || '_r'
      FROM (
        SELECT f.*, row_number() OVER (PARTITION BY f.referrer_id
                                       ORDER BY f.premiado_at, f.id) AS n
          FROM public.referrals f
         WHERE f.reward_granted AND f.premiado_at IS NOT NULL
      ) x
     WHERE x.n <= 10 AND x.premiado_at >= now() - INTERVAL '3 days'
  ),
  premio AS (
    SELECT b.*, p.tipo,
           CASE WHEN b.rol IN ('empresa', 'headhunter') THEN 'creditos' ELSE 'boost' END AS premio
      FROM premiados p
      JOIN base b ON b.id = p.uid
     WHERE NOT EXISTS (SELECT 1 FROM public.email_envios e
                        WHERE e.user_id = b.id AND e.tipo = p.tipo)
  ),
  todo AS (
    SELECT * FROM premio
    UNION ALL SELECT * FROM bienvenida
    UNION ALL SELECT * FROM recordatorio
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'user_id', t.id, 'email', t.email, 'nombre', t.nombre,
           'rol', t.rol, 'pais', t.pais, 'tipo', t.tipo, 'premio', t.premio)), '[]'::JSONB)
    FROM (SELECT * FROM todo LIMIT LEAST(GREATEST(COALESCE(p_limit, 40), 1), 200)) t;
$$;

ALTER FUNCTION public.mails_pendientes(INTEGER) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.mails_pendientes(INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mails_pendientes(INTEGER) TO service_role;

CREATE OR REPLACE FUNCTION public.marcar_mail_enviado(p_user UUID, p_tipo TEXT)
RETURNS VOID
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  INSERT INTO public.email_envios (user_id, tipo) VALUES (p_user, left(p_tipo, 60))
  ON CONFLICT (user_id, tipo) DO NOTHING;
$$;

ALTER FUNCTION public.marcar_mail_enviado(UUID, TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.marcar_mail_enviado(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.marcar_mail_enviado(UUID, TEXT) TO service_role;

-- ─── Disparador: llama a la edge function cada 15 minutos ──────────────────
-- Usa la misma service key guardada en Vault que el push (015).
CREATE OR REPLACE FUNCTION public.disparar_envio_mails()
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
    url := 'https://qclipzefqndcefwwixdy.supabase.co/functions/v1/enviar-mails',
    headers := jsonb_build_object('Content-Type', 'application/json',
                                  'Authorization', 'Bearer ' || v_key),
    body := '{}'::JSONB,
    timeout_milliseconds := 60000
  );
END;
$$;

ALTER FUNCTION public.disparar_envio_mails() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.disparar_envio_mails() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.disparar_envio_mails() TO service_role;

DO $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job WHERE jobname = 'mploya-enviar-mails';
  PERFORM cron.schedule('mploya-enviar-mails', '3,18,33,48 * * * *',
                        'select public.disparar_envio_mails()');
END $$;
