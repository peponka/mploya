-- 072 — Invitá y ganá + insignia de Fundador (3/12/2026, Pedro).
--
-- INVITÁ Y GANÁ
--   El canje del código ya existía (redeem_referral_code), pero nunca se daba
--   el premio. Ahora, cuando la persona invitada da su PRIMER PASO (graba su
--   video, o publica su primera vacante / búsqueda), ganan los dos:
--     • empresa / headhunter  → 5 créditos (= 1 desbloqueo)
--     • candidato / confidencial → 7 días de Boost
--   Se premia al dar el primer paso y no al registrarse, para que no sirva
--   crear cuentas vacías. Tope: 10 invitaciones premiadas por persona.
--
-- FUNDADOR
--   Las primeras 1000 cuentas llevan la insignia "Fundador #N".
--
-- No crea tablas: solo agrega dos columnas a `referrals` (que ya tiene RLS).

ALTER TABLE public.referrals
  ADD COLUMN IF NOT EXISTS invitado_premiado BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS premiado_at TIMESTAMPTZ;

-- ─── Premio según el rol ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._dar_premio_referido(p_user UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rol TEXT := public._pago_rol(p_user);
BEGIN
  IF v_rol IS NULL THEN RETURN NULL; END IF;
  IF v_rol IN ('empresa', 'headhunter') THEN
    INSERT INTO public.company_wallets (company_id, credits_balance, updated_at)
    VALUES (p_user, 5, now())
    ON CONFLICT (company_id) DO UPDATE
      SET credits_balance = public.company_wallets.credits_balance + 5,
          updated_at = now();
    RETURN 'creditos';
  END IF;
  UPDATE public.users
     SET boost_type = 'remoto',
         boost_started_at = CASE WHEN boost_ends_at > now() THEN boost_started_at ELSE now() END,
         boost_ends_at = GREATEST(COALESCE(boost_ends_at, now()), now()) + INTERVAL '7 days',
         boost_target_city = NULL
   WHERE id = p_user;
  RETURN 'boost';
END;
$$;

ALTER FUNCTION public._dar_premio_referido(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public._dar_premio_referido(UUID) FROM PUBLIC, anon, authenticated, service_role;

-- ¿La persona ya dio su primer paso?
CREATE OR REPLACE FUNCTION public._dio_primer_paso(p_user UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT CASE public._pago_rol(p_user)
    WHEN 'empresa' THEN EXISTS (SELECT 1 FROM public.jobs j WHERE j.company_id = p_user)
    WHEN 'headhunter' THEN EXISTS (SELECT 1 FROM public.jobs j WHERE j.company_id = p_user)
    ELSE EXISTS (SELECT 1 FROM public.users u WHERE u.id = p_user
                   AND NULLIF(btrim(COALESCE(u.video_url, '')), '') IS NOT NULL)
  END;
$$;

ALTER FUNCTION public._dio_primer_paso(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public._dio_primer_paso(UUID) FROM PUBLIC, anon, authenticated, service_role;

-- Texto del aviso según lo que ganó.
CREATE OR REPLACE FUNCTION public._texto_premio(p_tipo TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_tipo WHEN 'creditos' THEN '5 créditos (1 desbloqueo)'
                     ELSE '7 días de Boost: salís primero en el feed' END;
$$;

-- ─── Revisa y entrega premios (corre cada 30 minutos) ──────────────────────
CREATE OR REPLACE FUNCTION public.otorgar_premios_referidos()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  r RECORD;
  v_tipo TEXT;
  v_ya INTEGER;
  n INTEGER := 0;
BEGIN
  FOR r IN
    SELECT f.id, f.referrer_id, f.referred_id
      FROM public.referrals f
     WHERE NOT COALESCE(f.reward_granted, FALSE)
       AND f.referrer_id IS DISTINCT FROM f.referred_id
     LIMIT 500
  LOOP
    CONTINUE WHEN NOT public._dio_primer_paso(r.referred_id);

    -- Primero se marca: si algo falla después, no se paga dos veces.
    UPDATE public.referrals SET reward_granted = TRUE, premiado_at = now()
     WHERE id = r.id AND NOT COALESCE(reward_granted, FALSE);
    CONTINUE WHEN NOT FOUND;

    -- La persona invitada gana siempre.
    v_tipo := public._dar_premio_referido(r.referred_id);
    IF v_tipo IS NOT NULL THEN
      UPDATE public.referrals SET invitado_premiado = TRUE WHERE id = r.id;
      PERFORM public.insertar_aviso(r.referred_id, 'referral',
        '¡Ganaste tu premio de bienvenida! 🎁',
        'Por sumarte con una invitación: ' || public._texto_premio(v_tipo) || '.',
        'Mploya', jsonb_build_object('premio', v_tipo));
    END IF;

    -- Quien invitó gana mientras no pase el tope de 10.
    SELECT count(*) INTO v_ya FROM public.referrals x
     WHERE x.referrer_id = r.referrer_id AND x.reward_granted AND x.id <> r.id;
    IF v_ya < 10 THEN
      v_tipo := public._dar_premio_referido(r.referrer_id);
      IF v_tipo IS NOT NULL THEN
        PERFORM public.insertar_aviso(r.referrer_id, 'referral',
          'Tu invitación ya te dio premio 🎉',
          'Alguien que invitaste dio su primer paso. Ganaste ' || public._texto_premio(v_tipo) || '.',
          'Mploya', jsonb_build_object('premio', v_tipo));
      END IF;
    END IF;
    n := n + 1;
  END LOOP;
  RETURN n;
END;
$$;

ALTER FUNCTION public.otorgar_premios_referidos() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.otorgar_premios_referidos() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.otorgar_premios_referidos() TO service_role;

-- ─── Resumen para la pantalla "Invitá y ganá" ──────────────────────────────
CREATE OR REPLACE FUNCTION public.mi_resumen_referidos()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_me UUID := auth.uid();
  v_code TEXT;
BEGIN
  IF v_me IS NULL THEN RETURN NULL; END IF;
  SELECT code INTO v_code FROM public.referral_codes WHERE user_id = v_me LIMIT 1;
  IF v_code IS NULL THEN
    v_code := 'MPL-' || upper(substr(replace(v_me::TEXT, '-', ''), 1, 6));
    INSERT INTO public.referral_codes (user_id, code) VALUES (v_me, v_code)
    ON CONFLICT DO NOTHING;
    SELECT code INTO v_code FROM public.referral_codes WHERE user_id = v_me LIMIT 1;
  END IF;
  RETURN jsonb_build_object(
    'codigo', v_code,
    'rol', public._pago_rol(v_me),
    'invitados', (SELECT count(*) FROM public.referrals WHERE referrer_id = v_me),
    'premiados', (SELECT count(*) FROM public.referrals WHERE referrer_id = v_me AND reward_granted),
    'tope', 10,
    'fui_invitado', EXISTS (SELECT 1 FROM public.referrals WHERE referred_id = v_me),
    'puedo_canjear', NOT EXISTS (SELECT 1 FROM public.referrals WHERE referred_id = v_me)
      AND COALESCE((SELECT created_at FROM public.users WHERE id = v_me), now()) > now() - INTERVAL '14 days'
  );
END;
$$;

ALTER FUNCTION public.mi_resumen_referidos() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.mi_resumen_referidos() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mi_resumen_referidos() TO authenticated;

-- ─── Fundador: número de cuenta entre las primeras 1000 ────────────────────
-- Solo devuelve el número (o null). No expone nada más de la cuenta.
CREATE OR REPLACE FUNCTION public.numero_fundador(p_user UUID)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT CASE WHEN n <= 1000 THEN n END
    FROM (
      SELECT (SELECT count(*) FROM public.users x
               WHERE x.created_at < u.created_at
                  OR (x.created_at = u.created_at AND x.id <= u.id))::INTEGER AS n
        FROM public.users u
       WHERE u.id = p_user AND u.deleted_at IS NULL
    ) t;
$$;

ALTER FUNCTION public.numero_fundador(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.numero_fundador(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.numero_fundador(UUID) TO anon, authenticated;

-- ─── Cron cada 30 minutos ──────────────────────────────────────────────────
DO $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job
   WHERE jobname = 'mploya-premios-referidos';
  PERFORM cron.schedule('mploya-premios-referidos', '*/30 * * * *',
                        'select public.otorgar_premios_referidos()');
END $$;

NOTIFY pgrst, 'reload schema';
