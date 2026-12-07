-- 078 — "Perfil completo" deja de exigir foto (solo 3 de 67 usuarios tienen avatar; el video hace de portada).
-- Solo redefine admin_dashboard; mismos permisos que en la 077.

create or replace function public.admin_dashboard(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public, auth, pg_temp as $$
declare
  v_days int := least(greatest(coalesce(p_days,30),7),365);
  v jsonb;
begin
  perform public.admin_require('dashboard');
  with u as (
    select x.*, public.admin_tipo(x.account_type::text) tipo,
      (coalesce(btrim(x.name),'') <> '' and
        case when public.admin_tipo(x.account_type::text) in ('candidato','confidencial')
             then x.video_url is not null else coalesce(btrim(x.about),'') <> '' end) completo
    from public.users x
  ), act as (
    select s.user_id, max(coalesce(s.refreshed_at, s.updated_at, s.created_at)) last_at,
           bool_or(s.user_agent ilike '%dart%') app, bool_or(s.user_agent not ilike '%dart%') web
    from auth.sessions s group by s.user_id
  ), paid as (
    select o.*, p.kind from public.payment_orders o
    join public.payment_products p on p.product_key = o.product_key
    where o.status = 'paid'
  )
  select jsonb_build_object(
    'generated_at', now(),
    'users', jsonb_build_object(
      'total', (select count(*) from u where deleted_at is null),
      'hoy', (select count(*) from u where created_at >= date_trunc('day', now())),
      'ayer', (select count(*) from u where created_at >= date_trunc('day', now()) - interval '1 day' and created_at < date_trunc('day', now())),
      'semana', (select count(*) from u where created_at >= now() - interval '7 days'),
      'mes', (select count(*) from u where created_at >= now() - interval '30 days'),
      'mes_anterior', (select count(*) from u where created_at >= now() - interval '60 days' and created_at < now() - interval '30 days'),
      'dau', (select count(*) from act where last_at >= now() - interval '1 day'),
      'wau', (select count(*) from act where last_at >= now() - interval '7 days'),
      'mau', (select count(*) from act where last_at >= now() - interval '30 days'),
      'inactivos_30d', (select count(*) from u where deleted_at is null and not exists (select 1 from act where act.user_id = u.id and act.last_at >= now() - interval '30 days')),
      'suspendidos', (select count(*) from public.suspended_users),
      'eliminados', (select count(*) from u where deleted_at is not null),
      'registro_abandonado', (select count(*) from auth.users au where not exists (select 1 from public.users pu where pu.id = au.id)) +
                             (select count(*) from u where tipo = 'sin_rol'),
      'completos', (select count(*) from u where deleted_at is null and completo),
      'incompletos', (select count(*) from u where deleted_at is null and not completo),
      'app_android_30d', (select count(*) from act where app and last_at >= now() - interval '30 days'),
      'web_30d', (select count(*) from act where web and last_at >= now() - interval '30 days')
    ),
    'roles', (select coalesce(jsonb_object_agg(tipo, n), '{}') from (select tipo, count(*) n from u where deleted_at is null group by tipo) r),
    'negocio', jsonb_build_object(
      'ingresos_hoy', (select coalesce(sum(amount_usd),0) from paid where paid_at >= date_trunc('day', now())),
      'ingresos_ayer', (select coalesce(sum(amount_usd),0) from paid where paid_at >= date_trunc('day', now()) - interval '1 day' and paid_at < date_trunc('day', now())),
      'ingresos_7d', (select coalesce(sum(amount_usd),0) from paid where paid_at >= now() - interval '7 days'),
      'ingresos_30d', (select coalesce(sum(amount_usd),0) from paid where paid_at >= now() - interval '30 days'),
      'ingresos_365d', (select coalesce(sum(amount_usd),0) from paid where paid_at >= now() - interval '365 days'),
      'ingresos_total', (select coalesce(sum(amount_usd),0) from paid),
      'por_tipo', (select coalesce(jsonb_object_agg(kind, s),'{}') from (select kind, sum(amount_usd) s from paid group by kind) k),
      'ordenes_pagas', (select count(*) from paid),
      'ordenes_pendientes', (select count(*) from public.payment_orders where status in ('created','pending','review')),
      'ordenes_rechazadas', (select count(*) from public.payment_orders where status = 'rejected'),
      'creditos_vendidos', (select coalesce(sum(p.credits),0) from paid join public.payment_products p using (product_key) where paid.kind = 'credits'),
      'boosts_vendidos', (select count(*) from paid where kind = 'boost'),
      'planes_activos_pagos', (select count(*) from public.user_plans where plan_until > now() and source = 'paid'),
      'planes_en_prueba', (select count(*) from public.user_plans where plan_until > now() and source = 'trial'),
      'mrr', (select coalesce(round(sum(p.amount_usd * 30.0 / p.days), 2), 0)
              from public.user_plans up join public.payment_products p on p.product_key = up.plan_key
              where up.plan_until > now() and up.source = 'paid'),
      'pagadores', (select count(distinct user_id) from paid),
      'boosts_activos', (select count(*) from u where boost_ends_at > now())
    ),
    'laboral', jsonb_build_object(
      'vacantes_activas', (select count(*) from public.jobs where is_active is not false),
      'vacantes_total', (select count(*) from public.jobs),
      'vacantes_hoy', (select count(*) from public.jobs where created_at >= date_trunc('day', now())),
      'vistas_vacantes_30d', (select count(*) from public.job_views where viewed_at >= now() - interval '30 days'),
      'postulaciones', (select count(*) from public.job_applications),
      'postulaciones_30d', (select count(*) from public.job_applications where created_at >= now() - interval '30 days'),
      'matches', (select count(*) from public.matches),
      'entrevistas_programadas', (select count(*) from public.scheduled_interviews where scheduled_at >= now()),
      'entrevistas_total', (select count(*) from public.scheduled_interviews),
      'ofertas', (select count(*) from public.job_offers),
      'contrataciones', (select count(*) from public.job_applications where hired_at is not null),
      'vacantes_cerradas', (select count(*) from public.jobs where is_active is false)
    ),
    'contenido', jsonb_build_object(
      'videos_perfil', (select count(*) from u where deleted_at is null and video_url is not null),
      'historias_activas', (select count(*) from public.stories where is_active is not false and (expires_at is null or expires_at > now())),
      'historias_hoy', (select count(*) from public.stories where created_at >= date_trunc('day', now())),
      'vistas_historias', (select count(*) from public.story_views),
      'reacciones_historias', (select count(*) from public.story_likes),
      'denuncias_pendientes', (select count(*) from public.user_reports where status = 'pending'),
      'denuncias_total', (select count(*) from public.user_reports)
    ),
    'serie', (select coalesce(jsonb_agg(jsonb_build_object(
                'dia', d::date,
                'registros', (select count(*) from u where created_at >= d and created_at < d + interval '1 day'),
                'ingresos', (select coalesce(sum(amount_usd),0) from paid where paid_at >= d and paid_at < d + interval '1 day'),
                'postulaciones', (select count(*) from public.job_applications ja where ja.created_at >= d and ja.created_at < d + interval '1 day')
              ) order by d), '[]')
              from generate_series(date_trunc('day', now()) - make_interval(days => v_days - 1), date_trunc('day', now()), interval '1 day') d),
    'paises', (select coalesce(jsonb_agg(jsonb_build_object('pais', pais, 'n', n) order by n desc), '[]')
               from (select coalesce(upper(country_code),'—') pais, count(*) n from u where deleted_at is null group by 1) p)
  ) into v;
  return v;
end; $$;

alter function public.admin_dashboard(int) owner to postgres;
revoke all on function public.admin_dashboard(int) from public, anon, authenticated;
grant execute on function public.admin_dashboard(int) to authenticated;
