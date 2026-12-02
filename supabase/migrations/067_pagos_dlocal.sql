-- 067 — Pagos con dLocal Go (2/12/2026, Pedro).
--
-- Qué cobra Mploya (todo en dólares):
--   • Créditos para desbloquear confidenciales (empresa y headhunter):
--       10 por US$9 · 30 por US$25 · 100 por US$75. Desbloquear = 5 créditos.
--   • Plan Confidencial US$3,99 por 30 días y Plan Headhunter US$99 por 30 días,
--     con 15 días de prueba gratis sin tarjeta (una sola vez por cuenta).
--   • Boost: Local 1 semana, Remoto 2 semanas, Passport 1 mes
--     (candidato 2,99 / 4,99 / 8,99 · empresa 3,99 / 6,99 / 11,99).
--
-- Los planes NO se renuevan solos: se paga el mes con cualquier medio local
-- (tarjeta, transferencia, efectivo, PIX…) y la app avisa antes de que venza.
--
-- Quién escribe qué:
--   • La app solo LEE el catálogo, sus órdenes y su plan.
--   • La prueba gratis se activa con start_plan_trial() (security definer).
--   • Las órdenes las crea la edge function crear-pago (service_role) y las
--     acredita pago-aviso (service_role) con apply_payment_order(), después de
--     confirmar el pago contra la API de dLocal Go. Nunca desde el navegador.
--
-- Regla del proyecto: RLS + grants explícitos y mínimos en cada tabla nueva.

-- ─── Catálogo ──────────────────────────────────────────────────────────────
CREATE TABLE public.payment_products (
  product_key TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('credits', 'plan', 'boost')),
  name TEXT NOT NULL,
  amount_usd NUMERIC(10, 2) NOT NULL CHECK (amount_usd > 0),
  credits INTEGER CHECK (credits IS NULL OR credits > 0),
  days INTEGER CHECK (days IS NULL OR days > 0),
  boost_type TEXT CHECK (boost_type IS NULL OR boost_type IN ('local', 'remote', 'passport')),
  roles TEXT[] NOT NULL,
  trial_days INTEGER NOT NULL DEFAULT 0 CHECK (trial_days >= 0),
  active BOOLEAN NOT NULL DEFAULT TRUE,
  sort INTEGER NOT NULL DEFAULT 0,
  CONSTRAINT payment_products_shape CHECK (
    (kind = 'credits' AND credits IS NOT NULL)
    OR (kind = 'plan' AND days IS NOT NULL)
    OR (kind = 'boost' AND days IS NOT NULL AND boost_type IS NOT NULL)
  )
);

ALTER TABLE public.payment_products OWNER TO postgres;
ALTER TABLE public.payment_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.payment_products FROM PUBLIC, anon, authenticated, service_role;
-- Precios públicos: se pueden ver sin login.
GRANT SELECT ON TABLE public.payment_products TO anon, authenticated;
GRANT SELECT ON TABLE public.payment_products TO service_role;

CREATE POLICY payment_products_select_active ON public.payment_products
  FOR SELECT TO anon, authenticated
  USING (active IS TRUE);

INSERT INTO public.payment_products
  (product_key, kind, name, amount_usd, credits, days, boost_type, roles, trial_days, sort)
VALUES
  ('creditos_10',  'credits', '10 créditos',  9.00,  10, NULL, NULL, ARRAY['empresa','headhunter'], 0, 10),
  ('creditos_30',  'credits', '30 créditos',  25.00, 30, NULL, NULL, ARRAY['empresa','headhunter'], 0, 11),
  ('creditos_100', 'credits', '100 créditos', 75.00, 100, NULL, NULL, ARRAY['empresa','headhunter'], 0, 12),
  ('plan_confidencial', 'plan', 'Plan Confidencial', 3.99, NULL, 30, NULL, ARRAY['confidencial'], 15, 20),
  ('plan_headhunter',   'plan', 'Plan Headhunter',  99.00, NULL, 30, NULL, ARRAY['headhunter'],   15, 21),
  ('boost_local',    'boost', 'Boost Local',    2.99, NULL, 7,  'local',    ARRAY['candidato','confidencial'], 0, 30),
  ('boost_remoto',   'boost', 'Boost Remoto',   4.99, NULL, 14, 'remote',   ARRAY['candidato','confidencial'], 0, 31),
  ('boost_passport', 'boost', 'Passport',       8.99, NULL, 30, 'passport', ARRAY['candidato','confidencial'], 0, 32),
  ('boost_local_empresa',    'boost', 'Boost Local',   3.99,  NULL, 7,  'local',    ARRAY['empresa'], 0, 33),
  ('boost_remoto_empresa',   'boost', 'Boost Remoto',  6.99,  NULL, 14, 'remote',   ARRAY['empresa'], 0, 34),
  ('boost_passport_empresa', 'boost', 'Passport',      11.99, NULL, 30, 'passport', ARRAY['empresa'], 0, 35);

-- ─── Órdenes ───────────────────────────────────────────────────────────────
CREATE TABLE public.payment_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  product_key TEXT NOT NULL REFERENCES public.payment_products(product_key),
  amount_usd NUMERIC(10, 2) NOT NULL CHECK (amount_usd > 0),
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency = 'USD'),
  status TEXT NOT NULL DEFAULT 'created'
    CHECK (status IN ('created', 'pending', 'paid', 'rejected', 'cancelled', 'expired', 'review')),
  provider TEXT NOT NULL DEFAULT 'dlocalgo',
  provider_payment_id TEXT UNIQUE,
  provider_status TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  paid_at TIMESTAMPTZ,
  applied_at TIMESTAMPTZ
);

CREATE INDEX payment_orders_user_idx ON public.payment_orders (user_id, created_at DESC);

ALTER TABLE public.payment_orders OWNER TO postgres;
ALTER TABLE public.payment_orders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.payment_orders FROM PUBLIC, anon, authenticated, service_role;
-- Cada usuario ve sus compras; crear y acreditar es solo del backend.
GRANT SELECT ON TABLE public.payment_orders TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.payment_orders TO service_role;

CREATE POLICY payment_orders_select_own ON public.payment_orders
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ─── Plan vigente y prueba gratis ──────────────────────────────────────────
CREATE TABLE public.user_plans (
  user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  plan_key TEXT NOT NULL REFERENCES public.payment_products(product_key),
  plan_until TIMESTAMPTZ NOT NULL,
  source TEXT NOT NULL CHECK (source IN ('trial', 'paid')),
  trial_used_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.user_plans OWNER TO postgres;
ALTER TABLE public.user_plans ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.user_plans FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.user_plans TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.user_plans TO service_role;

CREATE POLICY user_plans_select_own ON public.user_plans
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ─── Rol normalizado de un usuario ─────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._pago_rol(p_uid UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT CASE
    WHEN t = 'stealth' OR t LIKE 'confidenc%' OR t LIKE 'confidential%' THEN 'confidencial'
    WHEN t IN ('empresa', 'company') THEN 'empresa'
    WHEN t = 'headhunter' THEN 'headhunter'
    WHEN t = '' THEN NULL
    ELSE 'candidato'
  END
  FROM (
    SELECT lower(btrim(COALESCE(u.account_type::TEXT, ''))) AS t
    FROM public.users u
    WHERE u.id = p_uid AND u.deleted_at IS NULL
  ) x;
$$;

ALTER FUNCTION public._pago_rol(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public._pago_rol(UUID) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public._pago_rol(UUID) TO service_role;

-- ─── Mi plan (y vence el propio si ya pasó la fecha) ───────────────────────
CREATE OR REPLACE FUNCTION public.my_plan()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_rol TEXT;
  v_plan public.user_plans%ROWTYPE;
  v_plan_key TEXT;
  v_trial_days INTEGER := 0;
  v_activo BOOLEAN := FALSE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('error', 'not_authenticated');
  END IF;

  v_rol := public._pago_rol(v_uid);
  v_plan_key := CASE v_rol
    WHEN 'confidencial' THEN 'plan_confidencial'
    WHEN 'headhunter' THEN 'plan_headhunter'
    ELSE NULL
  END;
  IF v_plan_key IS NOT NULL THEN
    SELECT p.trial_days INTO v_trial_days
    FROM public.payment_products p WHERE p.product_key = v_plan_key;
  END IF;

  SELECT * INTO v_plan FROM public.user_plans WHERE user_id = v_uid;
  IF FOUND THEN
    v_activo := v_plan.plan_until > now();
    IF NOT v_activo THEN
      UPDATE public.users SET is_premium = FALSE
      WHERE id = v_uid AND is_premium IS TRUE;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'role', v_rol,
    'plan_key', COALESCE(v_plan.plan_key, v_plan_key),
    'active', v_activo,
    'source', v_plan.source,
    'plan_until', v_plan.plan_until,
    'trial_days', COALESCE(v_trial_days, 0),
    'trial_available', v_plan_key IS NOT NULL
      AND COALESCE(v_trial_days, 0) > 0
      AND v_plan.trial_used_at IS NULL
      AND NOT v_activo
  );
END;
$$;

ALTER FUNCTION public.my_plan() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.my_plan() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.my_plan() TO authenticated;

-- ─── Activar los 15 días gratis (una vez por cuenta, sin tarjeta) ──────────
CREATE OR REPLACE FUNCTION public.start_plan_trial()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_rol TEXT;
  v_plan_key TEXT;
  v_trial_days INTEGER;
  v_plan public.user_plans%ROWTYPE;
  v_hasta TIMESTAMPTZ;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('error', 'not_authenticated');
  END IF;

  v_rol := public._pago_rol(v_uid);
  v_plan_key := CASE v_rol
    WHEN 'confidencial' THEN 'plan_confidencial'
    WHEN 'headhunter' THEN 'plan_headhunter'
    ELSE NULL
  END;
  IF v_plan_key IS NULL THEN
    RETURN jsonb_build_object('error', 'not_allowed');
  END IF;

  SELECT p.trial_days INTO v_trial_days
  FROM public.payment_products p
  WHERE p.product_key = v_plan_key AND p.active IS TRUE;
  IF NOT FOUND OR COALESCE(v_trial_days, 0) <= 0 THEN
    RETURN jsonb_build_object('error', 'trial_unavailable');
  END IF;

  SELECT * INTO v_plan FROM public.user_plans WHERE user_id = v_uid FOR UPDATE;
  IF FOUND AND v_plan.trial_used_at IS NOT NULL THEN
    RETURN jsonb_build_object('error', 'trial_used');
  END IF;
  IF FOUND AND v_plan.plan_until > now() THEN
    RETURN jsonb_build_object('error', 'already_active', 'plan_until', v_plan.plan_until);
  END IF;

  v_hasta := now() + make_interval(days => v_trial_days);
  INSERT INTO public.user_plans (user_id, plan_key, plan_until, source, trial_used_at, updated_at)
  VALUES (v_uid, v_plan_key, v_hasta, 'trial', now(), now())
  ON CONFLICT (user_id) DO UPDATE
    SET plan_key = EXCLUDED.plan_key,
        plan_until = EXCLUDED.plan_until,
        source = 'trial',
        trial_used_at = now(),
        updated_at = now();

  UPDATE public.users SET is_premium = TRUE WHERE id = v_uid;

  RETURN jsonb_build_object('status', 'success', 'plan_key', v_plan_key, 'plan_until', v_hasta);
END;
$$;

ALTER FUNCTION public.start_plan_trial() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.start_plan_trial() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.start_plan_trial() TO authenticated;

-- ─── Vencer planes de todos (cron) ─────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.expire_lapsed_plans()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_n INTEGER;
BEGIN
  UPDATE public.users u
  SET is_premium = FALSE
  FROM public.user_plans p
  WHERE p.user_id = u.id
    AND p.plan_until <= now()
    AND u.is_premium IS TRUE;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END;
$$;

ALTER FUNCTION public.expire_lapsed_plans() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.expire_lapsed_plans() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.expire_lapsed_plans() TO service_role;

-- ─── Acreditar una orden pagada (solo backend, idempotente) ────────────────
CREATE OR REPLACE FUNCTION public.apply_payment_order(
  p_order_id UUID,
  p_provider_payment_id TEXT,
  p_amount NUMERIC,
  p_currency TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_order public.payment_orders%ROWTYPE;
  v_prod public.payment_products%ROWTYPE;
  v_rol TEXT;
  v_desde TIMESTAMPTZ;
  v_city TEXT;
BEGIN
  SELECT * INTO v_order FROM public.payment_orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'order_not_found');
  END IF;
  IF v_order.applied_at IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'already_applied');
  END IF;
  IF v_order.provider_payment_id IS NOT NULL
     AND v_order.provider_payment_id IS DISTINCT FROM p_provider_payment_id THEN
    RETURN jsonb_build_object('error', 'payment_mismatch');
  END IF;

  -- El monto y la moneda tienen que coincidir con lo que cobramos.
  IF upper(COALESCE(p_currency, '')) <> v_order.currency
     OR abs(COALESCE(p_amount, 0) - v_order.amount_usd) > 0.01 THEN
    UPDATE public.payment_orders
    SET status = 'review', provider_payment_id = p_provider_payment_id, updated_at = now()
    WHERE id = v_order.id;
    RETURN jsonb_build_object('error', 'amount_mismatch');
  END IF;

  SELECT * INTO v_prod FROM public.payment_products WHERE product_key = v_order.product_key;
  v_rol := public._pago_rol(v_order.user_id);
  IF v_rol IS NULL THEN
    UPDATE public.payment_orders
    SET status = 'review', provider_payment_id = p_provider_payment_id, updated_at = now()
    WHERE id = v_order.id;
    RETURN jsonb_build_object('error', 'user_unavailable');
  END IF;

  IF v_prod.kind = 'credits' THEN
    INSERT INTO public.company_wallets (company_id, credits_balance, updated_at)
    VALUES (v_order.user_id, v_prod.credits, now())
    ON CONFLICT (company_id) DO UPDATE
      SET credits_balance = public.company_wallets.credits_balance + EXCLUDED.credits_balance,
          updated_at = now();

  ELSIF v_prod.kind = 'plan' THEN
    -- Si paga antes de que termine la prueba o el mes, se suma a lo que le queda.
    INSERT INTO public.user_plans (user_id, plan_key, plan_until, source, updated_at)
    VALUES (v_order.user_id, v_prod.product_key,
            now() + make_interval(days => v_prod.days), 'paid', now())
    ON CONFLICT (user_id) DO UPDATE
      SET plan_until = GREATEST(public.user_plans.plan_until, now())
                       + make_interval(days => v_prod.days),
          plan_key = EXCLUDED.plan_key,
          source = 'paid',
          updated_at = now();
    UPDATE public.users SET is_premium = TRUE WHERE id = v_order.user_id;

  ELSIF v_prod.kind = 'boost' THEN
    SELECT u.boost_ends_at, NULLIF(btrim(COALESCE(u.city::TEXT, '')), '')
      INTO v_desde, v_city
    FROM public.users u WHERE u.id = v_order.user_id;
    v_desde := GREATEST(COALESCE(v_desde, now()), now());
    UPDATE public.users
    SET boost_type = v_prod.boost_type,
        boost_started_at = CASE WHEN boost_ends_at > now() THEN boost_started_at ELSE now() END,
        boost_ends_at = v_desde + make_interval(days => v_prod.days),
        boost_target_city = CASE WHEN v_prod.boost_type = 'local' THEN v_city ELSE NULL END
    WHERE id = v_order.user_id;
  END IF;

  UPDATE public.payment_orders
  SET status = 'paid',
      provider_payment_id = p_provider_payment_id,
      paid_at = COALESCE(paid_at, now()),
      applied_at = now(),
      updated_at = now()
  WHERE id = v_order.id;

  RETURN jsonb_build_object('status', 'success', 'kind', v_prod.kind);
END;
$$;

ALTER FUNCTION public.apply_payment_order(UUID, TEXT, NUMERIC, TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.apply_payment_order(UUID, TEXT, NUMERIC, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.apply_payment_order(UUID, TEXT, NUMERIC, TEXT) TO service_role;

-- ─── Desbloquear un confidencial pasa a costar 5 créditos (US$5) ──────────
UPDATE public.candidate_unlock_pricing
SET credit_cost = 5, updated_at = now()
WHERE product_key = 'stealth_profile';

-- ─── Vencimiento automático cada hora (si pg_cron está activado) ──────────
-- Si no está, no pasa nada: my_plan() vence el plan de cada uno al abrir la app.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule(
      'mploya-vencer-planes', '7 * * * *', 'select public.expire_lapsed_plans()'
    );
  END IF;
END;
$$;
