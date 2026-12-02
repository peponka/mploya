-- 068 — El confidencial es gratis (2/12/2026, Pedro).
-- Pagan la empresa y el headhunter con créditos para desbloquearlo.
-- Se apaga el Plan Confidencial; la prueba gratis queda solo para headhunter.
-- No crea tablas: no hacen falta grants nuevos.

UPDATE public.payment_products SET active = FALSE
WHERE product_key = 'plan_confidencial';

CREATE OR REPLACE FUNCTION public.my_plan()
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_rol TEXT;
  v_plan public.user_plans%ROWTYPE;
  v_plan_key TEXT;
  v_trial_days INTEGER := 0;
  v_activo BOOLEAN := FALSE;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('error', 'not_authenticated'); END IF;
  v_rol := public._pago_rol(v_uid);
  v_plan_key := CASE WHEN v_rol = 'headhunter' THEN 'plan_headhunter' ELSE NULL END;
  IF v_plan_key IS NOT NULL THEN
    SELECT p.trial_days INTO v_trial_days FROM public.payment_products p
    WHERE p.product_key = v_plan_key AND p.active IS TRUE;
  END IF;
  SELECT * INTO v_plan FROM public.user_plans WHERE user_id = v_uid;
  IF FOUND THEN
    v_activo := v_plan.plan_until > now();
    IF NOT v_activo THEN
      UPDATE public.users SET is_premium = FALSE WHERE id = v_uid AND is_premium IS TRUE;
    END IF;
  END IF;
  RETURN jsonb_build_object(
    'role', v_rol,
    'plan_key', COALESCE(v_plan.plan_key, v_plan_key),
    'active', v_activo,
    'source', v_plan.source,
    'plan_until', v_plan.plan_until,
    'trial_days', COALESCE(v_trial_days, 0),
    'trial_available', v_plan_key IS NOT NULL AND COALESCE(v_trial_days, 0) > 0
      AND v_plan.trial_used_at IS NULL AND NOT v_activo
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.start_plan_trial()
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_plan_key TEXT;
  v_trial_days INTEGER;
  v_plan public.user_plans%ROWTYPE;
  v_hasta TIMESTAMPTZ;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('error', 'not_authenticated'); END IF;
  IF public._pago_rol(v_uid) IS DISTINCT FROM 'headhunter' THEN
    RETURN jsonb_build_object('error', 'not_allowed');
  END IF;
  v_plan_key := 'plan_headhunter';
  SELECT p.trial_days INTO v_trial_days FROM public.payment_products p
  WHERE p.product_key = v_plan_key AND p.active IS TRUE;
  IF NOT FOUND OR COALESCE(v_trial_days, 0) <= 0 THEN
    RETURN jsonb_build_object('error', 'trial_unavailable');
  END IF;
  SELECT * INTO v_plan FROM public.user_plans WHERE user_id = v_uid FOR UPDATE;
  IF FOUND AND v_plan.trial_used_at IS NOT NULL THEN RETURN jsonb_build_object('error', 'trial_used'); END IF;
  IF FOUND AND v_plan.plan_until > now() THEN
    RETURN jsonb_build_object('error', 'already_active', 'plan_until', v_plan.plan_until);
  END IF;
  v_hasta := now() + make_interval(days => v_trial_days);
  INSERT INTO public.user_plans (user_id, plan_key, plan_until, source, trial_used_at, updated_at)
  VALUES (v_uid, v_plan_key, v_hasta, 'trial', now(), now())
  ON CONFLICT (user_id) DO UPDATE
    SET plan_key = EXCLUDED.plan_key, plan_until = EXCLUDED.plan_until,
        source = 'trial', trial_used_at = now(), updated_at = now();
  UPDATE public.users SET is_premium = TRUE WHERE id = v_uid;
  RETURN jsonb_build_object('status', 'success', 'plan_key', v_plan_key, 'plan_until', v_hasta);
END;
$$;
