-- 077 — Centro de administración (admin.mploya.ai), fase 1.
--
-- Qué hace:
--   * Roles de administrador sobre admin_memberships (columna nueva, la fila
--     existente del fundador queda como super_admin).
--   * Matriz de permisos y una sola puerta: admin_require(permiso), que exige
--     admin activo + doble factor (aal2) + permiso del rol.
--   * admin_audit_log: auditoría append-only (no se puede editar ni borrar).
--   * Funciones de lectura/acción para el panel. Todas SECURITY DEFINER, todas
--     pasan por admin_require y las acciones quedan auditadas.
--   * Planes Empresa Standard / Premium cargados APAGADOS (active = false).
--
-- Qué NO hace:
--   * No borra ni modifica tablas existentes (solo agrega una columna).
--   * No cambia nada de lo que ven los usuarios de la app.
--
-- Rollback: supabase/rollback/077_admin_center_down.sql

begin;

-- ---------------------------------------------------------------------------
-- 1) Roles de administrador
-- ---------------------------------------------------------------------------
alter table public.admin_memberships
  add column if not exists admin_role text not null default 'super_admin';

do $$ begin
  alter table public.admin_memberships
    add constraint admin_memberships_role_chk check (admin_role in
      ('super_admin','operaciones','finanzas','moderador','soporte','marketing','tecnico','analista'));
exception when duplicate_object then null; end $$;

-- Permisos por rol. Única fuente de verdad: el panel la lee de admin_whoami().
create or replace function public.admin_perms_for(p_role text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select case p_role
    when 'super_admin' then array[
      'dashboard','usuarios_ver','email_ver','confidencial_revelar','usuarios_suspender',
      'vacantes_ver','vacantes_retirar','contenido_ver','contenido_retirar','moderar',
      'finanzas_ver','creditos_ajustar','precios_editar','geo_ver','admins_gestionar','auditoria_ver']
    when 'operaciones' then array[
      'dashboard','usuarios_ver','email_ver','usuarios_suspender','vacantes_ver','vacantes_retirar',
      'contenido_ver','geo_ver']
    when 'finanzas' then array['dashboard','finanzas_ver','creditos_ajustar','precios_editar','geo_ver']
    when 'moderador' then array[
      'dashboard','usuarios_ver','usuarios_suspender','vacantes_ver','vacantes_retirar',
      'contenido_ver','contenido_retirar','moderar']
    when 'soporte' then array['dashboard','usuarios_ver','email_ver','vacantes_ver']
    when 'marketing' then array['dashboard','geo_ver']
    when 'tecnico' then array['dashboard','auditoria_ver']
    when 'analista' then array['dashboard','finanzas_ver','geo_ver','vacantes_ver']
    else array[]::text[]
  end;
$$;

create or replace function public.admin_my_role()
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select am.admin_role from public.admin_memberships am
  where am.user_id = auth.uid() and am.active is true;
$$;

-- La puerta única. Devuelve el uid del admin o corta con 42501.
create or replace function public.admin_require(p_perm text)
returns uuid language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_role text := public.admin_my_role();
begin
  if auth.uid() is null or v_role is null then
    raise exception 'admin: sin acceso' using errcode = '42501';
  end if;
  if coalesce(auth.jwt()->>'aal','aal1') <> 'aal2' then
    raise exception 'admin: falta el doble factor' using errcode = '42501';
  end if;
  if not (p_perm = any(public.admin_perms_for(v_role))) then
    raise exception 'admin: tu rol no tiene permiso para esto' using errcode = '42501';
  end if;
  return auth.uid();
end; $$;

-- Para la pantalla de entrada: no exige aal2 (la usa para saber si pedir el código).
create or replace function public.admin_whoami()
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'is_admin', public.admin_my_role() is not null,
    'role', public.admin_my_role(),
    'aal', coalesce(auth.jwt()->>'aal','aal1'),
    'perms', to_jsonb(public.admin_perms_for(public.admin_my_role())),
    'name', (select u.name from public.users u where u.id = auth.uid())
  );
$$;

-- ---------------------------------------------------------------------------
-- 2) Auditoría append-only
-- ---------------------------------------------------------------------------
create table if not exists public.admin_audit_log (
  id          bigint generated always as identity primary key,
  admin_id    uuid not null,
  admin_role  text,
  action      text not null,
  module      text not null,
  target_type text,
  target_id   text,
  old_value   jsonb,
  new_value   jsonb,
  reason      text,
  result      text not null default 'ok',
  created_at  timestamptz not null default now()
);
create index if not exists admin_audit_log_created_idx on public.admin_audit_log (created_at desc);
create index if not exists admin_audit_log_target_idx on public.admin_audit_log (target_type, target_id);

alter table public.admin_audit_log enable row level security;
drop policy if exists admin_audit_log_select on public.admin_audit_log;
create policy admin_audit_log_select on public.admin_audit_log
  for select to authenticated
  using ('auditoria_ver' = any(public.admin_perms_for(public.admin_my_role())));
-- Sin policies de insert/update/delete: solo escriben las funciones de abajo.
revoke all on public.admin_audit_log from anon, authenticated;
grant select on public.admin_audit_log to authenticated;
grant select, insert on public.admin_audit_log to service_role;

create or replace function public.admin_audit_inmutable()
returns trigger language plpgsql as $$
begin
  raise exception 'admin_audit_log es de solo agregado' using errcode = '42501';
end; $$;
drop trigger if exists admin_audit_log_no_update on public.admin_audit_log;
create trigger admin_audit_log_no_update before update or delete on public.admin_audit_log
  for each row execute function public.admin_audit_inmutable();

create or replace function public.admin_log(
  p_action text, p_module text, p_target_type text, p_target_id text,
  p_old jsonb, p_new jsonb, p_reason text)
returns void language sql security definer set search_path = public, pg_temp as $$
  insert into public.admin_audit_log
    (admin_id, admin_role, action, module, target_type, target_id, old_value, new_value, reason)
  values (auth.uid(), public.admin_my_role(), p_action, p_module, p_target_type, p_target_id,
          p_old, p_new, nullif(btrim(coalesce(p_reason,'')),''));
$$;

create or replace function public.admin_motivo(p_reason text)
returns text language plpgsql immutable as $$
begin
  if length(btrim(coalesce(p_reason,''))) < 5 then
    raise exception 'admin: escribí el motivo (mínimo 5 caracteres)' using errcode = '22023';
  end if;
  return btrim(p_reason);
end; $$;

-- Helpers de clasificación
create or replace function public.admin_tipo(p_account_type text)
returns text language sql immutable as $$
  select case
    when t in ('stealth') or t like 'confiden%' or t like 'confidential%' then 'confidencial'
    when t in ('empresa','company') then 'empresa'
    when t = 'headhunter' then 'headhunter'
    when t = '' then 'sin_rol'
    else 'candidato' end
  from (select lower(btrim(coalesce(p_account_type,''))) t) x;
$$;

-- ---------------------------------------------------------------------------
-- 3) Planes de empresa: cargados apagados
-- ---------------------------------------------------------------------------
insert into public.payment_products
  (product_key, kind, name, amount_usd, credits, days, boost_type, roles, trial_days, active, sort)
values
  ('plan_empresa_standard', 'plan', 'Empresa Standard (radio 50 km)', 99.00,  null, 30, null, array['empresa'], 0, false, 22),
  ('plan_empresa_premium',  'plan', 'Empresa Premium (global)',       150.00, null, 30, null, array['empresa'], 0, false, 23)
on conflict (product_key) do nothing;

-- ---------------------------------------------------------------------------
-- 4) Dashboard ejecutivo
-- ---------------------------------------------------------------------------
-- Definiciones (documentadas también en el panel):
--   activo  = usó su sesión (auth.sessions.refreshed_at/updated_at) en la ventana.
--   app     = sesión con user_agent de Dart (app Android); web = navegador.
--   completo= nombre + (video si es candidato/confidencial | descripción si empresa/headhunter). La foto no cuenta: casi nadie la sube porque el video hace de portada.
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

-- ---------------------------------------------------------------------------
-- 5) Usuarios
-- ---------------------------------------------------------------------------
create or replace function public.admin_users(
  p_search text default null, p_tipo text default null, p_estado text default null,
  p_pais text default null, p_orden text default 'recientes',
  p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, auth, pg_temp as $$
declare
  v_email boolean;
  v_lim int := least(greatest(coalesce(p_limit,50),1),200);
  v jsonb;
begin
  perform public.admin_require('usuarios_ver');
  v_email := 'email_ver' = any(public.admin_perms_for(public.admin_my_role()));
  with base as (
    select u.id, u.name, u.email, u.avatar_url, u.city, upper(u.country_code) pais, u.created_at,
           u.deleted_at, u.is_verified, u.video_url is not null tiene_video, u.boost_ends_at,
           public.admin_tipo(u.account_type::text) tipo,
           (select max(coalesce(s.refreshed_at, s.updated_at, s.created_at)) from auth.sessions s where s.user_id = u.id) ultimo_uso,
           au.last_sign_in_at, coalesce(au.raw_app_meta_data->>'provider','email') proveedor,
           exists (select 1 from public.suspended_users su where su.user_id = u.id) suspendido,
           (select up.plan_key from public.user_plans up where up.user_id = u.id and up.plan_until > now()) plan,
           (select w.credits_balance from public.company_wallets w where w.company_id = u.id) creditos,
           (select count(*) from public.user_reports r where r.reported_id = u.id) denuncias
    from public.users u left join auth.users au on au.id = u.id
  ), f as (
    select * from base b
    where (p_tipo is null or b.tipo = p_tipo)
      and (p_pais is null or b.pais = upper(p_pais))
      and (p_estado is null
           or (p_estado = 'suspendido' and b.suspendido)
           or (p_estado = 'eliminado' and b.deleted_at is not null)
           or (p_estado = 'activo' and not b.suspendido and b.deleted_at is null)
           or (p_estado = 'boost' and b.boost_ends_at > now())
           or (p_estado = 'sin_video' and not b.tiene_video))
      and (p_search is null or btrim(p_search) = ''
           or b.id::text = btrim(p_search)
           or (b.tipo <> 'confidencial' and (b.name ilike '%'||btrim(p_search)||'%'
               or (v_email and b.email ilike '%'||btrim(p_search)||'%')))
           or b.city ilike '%'||btrim(p_search)||'%')
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((select jsonb_agg(r order by rn) from (
      select row_number() over (order by
               case when p_orden = 'ultimo_uso' then coalesce(ultimo_uso, last_sign_in_at) end desc nulls last,
               case when p_orden = 'denuncias' then denuncias end desc nulls last,
               created_at desc) rn,
        jsonb_build_object(
        'id', id, 'tipo', tipo,
        'name', case when tipo = 'confidencial' then 'Confidencial #'||left(id::text,6) else name end,
        'email', case when tipo = 'confidencial' or not v_email then null else email end,
        'avatar_url', case when tipo = 'confidencial' then null else avatar_url end,
        'city', city, 'pais', pais, 'created_at', created_at, 'ultimo_uso', coalesce(ultimo_uso, last_sign_in_at),
        'proveedor', proveedor, 'verificado', is_verified, 'tiene_video', tiene_video,
        'suspendido', suspendido, 'eliminado', deleted_at is not null, 'plan', plan,
        'boost_hasta', case when boost_ends_at > now() then boost_ends_at end,
        'creditos', creditos, 'denuncias', denuncias) r
      from f
      order by case when p_orden = 'ultimo_uso' then coalesce(ultimo_uso, last_sign_in_at) end desc nulls last,
               case when p_orden = 'denuncias' then denuncias end desc nulls last,
               created_at desc
      limit v_lim offset greatest(coalesce(p_offset,0),0)) x), '[]'::jsonb)
  ) into v;
  return v;
end; $$;

create or replace function public.admin_user_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, auth, pg_temp as $$
declare
  v_email boolean;
  v_tipo text;
  v jsonb;
begin
  perform public.admin_require('usuarios_ver');
  v_email := 'email_ver' = any(public.admin_perms_for(public.admin_my_role()));
  select public.admin_tipo(account_type::text) into v_tipo from public.users where id = p_user_id;
  if v_tipo is null then raise exception 'admin: usuario inexistente' using errcode = 'P0002'; end if;

  select jsonb_build_object(
    'id', u.id, 'tipo', v_tipo,
    'name', case when v_tipo = 'confidencial' then 'Confidencial #'||left(u.id::text,6) else u.name end,
    'email', case when v_tipo = 'confidencial' or not v_email then null else u.email end,
    'avatar_url', case when v_tipo = 'confidencial' then null else u.avatar_url end,
    'headline', u.headline, 'city', u.city, 'pais', upper(u.country_code),
    'company', case when v_tipo = 'confidencial' then null else u.company end,
    'about', case when v_tipo = 'confidencial' then null else u.about end,
    'video_url', case when v_tipo = 'confidencial' then null else u.video_url end,
    'tiene_video', u.video_url is not null,
    'created_at', u.created_at, 'deleted_at', u.deleted_at, 'verificado', u.is_verified,
    'onboarding_step', u.onboarding_step, 'push', u.push_enabled, 'fcm', u.fcm_token is not null,
    'boost', jsonb_build_object('tipo', u.boost_type, 'desde', u.boost_started_at, 'hasta', u.boost_ends_at, 'ciudad', u.boost_target_city),
    'auth', (select jsonb_build_object('proveedor', coalesce(au.raw_app_meta_data->>'provider','email'),
              'ultimo_login', au.last_sign_in_at, 'email_confirmado', au.email_confirmed_at is not null)
             from auth.users au where au.id = u.id),
    'sesiones', (select coalesce(jsonb_agg(jsonb_build_object(
                   'plataforma', case when s.user_agent ilike '%dart%' then 'App Android' else 'Web' end,
                   'ultimo_uso', coalesce(s.refreshed_at, s.updated_at, s.created_at)) order by coalesce(s.refreshed_at, s.updated_at, s.created_at) desc), '[]')
                 from auth.sessions s where s.user_id = u.id),
    'suspension', (select jsonb_build_object('motivo', su.reason, 'desde', su.created_at) from public.suspended_users su where su.user_id = u.id),
    'plan', (select jsonb_build_object('plan', up.plan_key, 'hasta', up.plan_until, 'origen', up.source) from public.user_plans up where up.user_id = u.id),
    'creditos', (select w.credits_balance from public.company_wallets w where w.company_id = u.id),
    'pagos', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'producto', o.product_key, 'monto', o.amount_usd,
                'estado', o.status, 'fecha', o.created_at, 'pagado', o.paid_at) order by o.created_at desc), '[]')
              from public.payment_orders o where o.user_id = u.id),
    'actividad', jsonb_build_object(
      'vacantes', (select count(*) from public.jobs j where j.company_id = u.id),
      'postulaciones', (select count(*) from public.job_applications ja where ja.candidate_id = u.id),
      'postulaciones_recibidas', (select count(*) from public.job_applications ja join public.jobs j on j.id = ja.job_id where j.company_id = u.id),
      'historias', (select count(*) from public.stories s where s.user_id = u.id),
      'vistas_perfil', (select count(*) from public.profile_views pv where pv.viewed_id = u.id),
      'desbloqueos_hechos', (select count(*) from public.profile_unlocks pu where pu.company_id = u.id),
      'desbloqueos_recibidos', (select count(*) from public.profile_unlocks pu where pu.candidate_id = u.id),
      'entrevistas', (select count(*) from public.scheduled_interviews si where si.candidate_id = u.id or si.company_id = u.id),
      'referidos', (select count(*) from public.referrals rf where rf.referrer_id = u.id)
    ),
    'denuncias_recibidas', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'motivo', r.reason, 'estado', r.status, 'fecha', r.created_at) order by r.created_at desc), '[]')
                            from public.user_reports r where r.reported_id = u.id),
    'denuncias_hechas', (select count(*) from public.user_reports r where r.reporter_id = u.id),
    'auditoria', (select coalesce(jsonb_agg(jsonb_build_object('accion', a.action, 'motivo', a.reason, 'fecha', a.created_at) order by a.created_at desc), '[]')
                  from (select * from public.admin_audit_log a where a.target_id = u.id::text order by created_at desc limit 30) a)
  ) into v
  from public.users u where u.id = p_user_id;
  return v;
end; $$;

-- Ver la identidad de un confidencial: solo con permiso, con motivo, y queda auditado.
create or replace function public.admin_reveal_confidential(p_user_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_reason text := public.admin_motivo(p_reason); v jsonb;
begin
  perform public.admin_require('confidencial_revelar');
  select jsonb_build_object('name', u.name, 'email', u.email, 'company', u.company,
                            'avatar_url', u.avatar_url, 'about', u.about)
    into v from public.users u
   where u.id = p_user_id and public.admin_tipo(u.account_type::text) = 'confidencial';
  if v is null then raise exception 'admin: no es un candidato confidencial' using errcode = 'P0002'; end if;
  perform public.admin_log('revelar_identidad', 'confidenciales', 'user', p_user_id::text, null, null, v_reason);
  return v;
end; $$;

create or replace function public.admin_set_suspension(p_user_id uuid, p_suspender boolean, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_admin uuid := public.admin_require('usuarios_suspender'); v_reason text := public.admin_motivo(p_reason);
begin
  if p_user_id = v_admin then raise exception 'admin: no podés suspenderte a vos mismo' using errcode = '22023'; end if;
  if exists (select 1 from public.admin_memberships am where am.user_id = p_user_id and am.active) then
    raise exception 'admin: primero quitale el rol de administrador' using errcode = '22023';
  end if;
  if p_suspender then
    insert into public.suspended_users (user_id, reason, suspended_by) values (p_user_id, v_reason, v_admin)
    on conflict (user_id) do update set reason = excluded.reason, suspended_by = excluded.suspended_by, created_at = now();
  else
    delete from public.suspended_users where user_id = p_user_id;
  end if;
  perform public.admin_log(case when p_suspender then 'suspender' else 'reactivar' end, 'usuarios', 'user', p_user_id::text,
    null, jsonb_build_object('suspendido', p_suspender), v_reason);
  return jsonb_build_object('ok', true);
end; $$;

-- ---------------------------------------------------------------------------
-- 6) Vacantes y embudo
-- ---------------------------------------------------------------------------
create or replace function public.admin_jobs(p_search text default null, p_estado text default null,
  p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_lim int := least(greatest(coalesce(p_limit,50),1),200);
begin
  perform public.admin_require('vacantes_ver');
  with f as (
    select j.*, coalesce(nullif(j.company_name,''), cu.company, cu.name) empresa,
           public.admin_tipo(cu.account_type::text) tipo_autor,
           (select count(*) from public.job_applications ja where ja.job_id = j.id) postulaciones,
           (select count(*) from public.job_applications ja where ja.job_id = j.id and ja.hired_at is not null) contratados,
           (select count(*) from public.job_views jv where jv.job_id = j.id) vistas,
           (select count(*) from public.scheduled_interviews si where si.job_id = j.id) entrevistas
    from public.jobs j left join public.users cu on cu.id = j.company_id
    where (p_estado is null or (p_estado = 'activa' and j.is_active is not false) or (p_estado = 'cerrada' and j.is_active is false))
      and (p_search is null or btrim(p_search) = '' or j.title ilike '%'||btrim(p_search)||'%'
           or coalesce(j.company_name, cu.company, cu.name, '') ilike '%'||btrim(p_search)||'%')
  )
  select jsonb_build_object('total', (select count(*) from f),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'id', id, 'titulo', title, 'empresa', empresa, 'empresa_id', company_id, 'tipo_autor', tipo_autor,
      'ubicacion', location, 'modalidad', coalesce(modality, case when is_remote then 'remoto' end),
      'salario_min', salary_min, 'salario_max', salary_max, 'moneda', salary_currency,
      'activa', is_active is not false, 'creada', created_at, 'vistas', vistas,
      'postulaciones', postulaciones, 'entrevistas', entrevistas, 'contratados', contratados) order by created_at desc)
      from (select * from f order by created_at desc limit v_lim offset greatest(coalesce(p_offset,0),0)) x), '[]'))
  into v;
  return v;
end; $$;

create or replace function public.admin_set_job_active(p_job_id uuid, p_activa boolean, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_reason text := public.admin_motivo(p_reason); v_old boolean;
begin
  perform public.admin_require('vacantes_retirar');
  select is_active into v_old from public.jobs where id = p_job_id for update;
  if not found then raise exception 'admin: vacante inexistente' using errcode = 'P0002'; end if;
  update public.jobs set is_active = p_activa, updated_at = now() where id = p_job_id;
  perform public.admin_log(case when p_activa then 'reactivar_vacante' else 'retirar_vacante' end, 'vacantes', 'job',
    p_job_id::text, jsonb_build_object('activa', v_old), jsonb_build_object('activa', p_activa), v_reason);
  return jsonb_build_object('ok', true);
end; $$;

create or replace function public.admin_funnel(p_days int default 90)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_desde timestamptz := now() - make_interval(days => least(greatest(coalesce(p_days,90),7),3650));
begin
  perform public.admin_require('vacantes_ver');
  select jsonb_build_object(
    'vistas', (select count(*) from public.job_views where viewed_at >= v_desde),
    'postulaciones', (select count(*) from public.job_applications where created_at >= v_desde),
    'por_estado', (select coalesce(jsonb_object_agg(coalesce(status,'—'), n), '{}') from
                   (select status, count(*) n from public.job_applications where created_at >= v_desde group by status) s),
    'entrevistas', (select count(*) from public.scheduled_interviews where created_at >= v_desde),
    'ofertas', (select count(*) from public.job_offers where created_at >= v_desde),
    'ofertas_aceptadas', (select count(*) from public.job_offers where created_at >= v_desde and status = 'accepted'),
    'contrataciones', (select count(*) from public.job_applications where hired_at >= v_desde),
    'dias_promedio_contratacion', (select round(avg(extract(epoch from hired_at - created_at)/86400)::numeric, 1)
                                   from public.job_applications where hired_at >= v_desde),
    'top_vacantes', (select coalesce(jsonb_agg(jsonb_build_object('titulo', title, 'n', n) order by n desc), '[]') from
                     (select j.title, count(*) n from public.job_applications ja join public.jobs j on j.id = ja.job_id
                      where ja.created_at >= v_desde group by j.title order by n desc limit 8) t),
    'placements_headhunter', (select count(*) from public.headhunter_placements where created_at >= v_desde)
  ) into v;
  return v;
end; $$;

-- ---------------------------------------------------------------------------
-- 7) Contenido: videos de perfil e historias
-- ---------------------------------------------------------------------------
create or replace function public.admin_stories(p_estado text default 'activas', p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_lim int := least(greatest(coalesce(p_limit,50),1),200);
begin
  perform public.admin_require('contenido_ver');
  with f as (
    select s.*, public.admin_tipo(u.account_type::text) tipo, u.name,
           (s.is_active is not false and (s.expires_at is null or s.expires_at > now())) vigente
    from public.stories s join public.users u on u.id = s.user_id
  ), g as (
    select * from f where p_estado is null or (p_estado = 'activas' and vigente) or (p_estado = 'vencidas' and not vigente)
  )
  select jsonb_build_object('total', (select count(*) from g),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'id', id, 'autor_id', user_id, 'tipo', tipo,
      'autor', case when tipo = 'confidencial' then 'Confidencial #'||left(user_id::text,6) else name end,
      'video_url', case when tipo = 'confidencial' then null else video_url end,
      'caption', caption, 'creada', created_at, 'vence', expires_at, 'vigente', vigente,
      'vistas', (select count(*) from public.story_views sv where sv.story_id = g2.id),
      'reacciones', (select count(*) from public.story_likes sl where sl.story_id = g2.id)) order by created_at desc)
      from (select * from g order by created_at desc limit v_lim offset greatest(coalesce(p_offset,0),0)) g2), '[]'))
  into v;
  return v;
end; $$;

create or replace function public.admin_hide_story(p_story_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_reason text := public.admin_motivo(p_reason);
begin
  perform public.admin_require('contenido_retirar');
  update public.stories set is_active = false where id = p_story_id;
  if not found then raise exception 'admin: historia inexistente' using errcode = 'P0002'; end if;
  perform public.admin_log('retirar_historia', 'historias', 'story', p_story_id::text, null, jsonb_build_object('activa', false), v_reason);
  return jsonb_build_object('ok', true);
end; $$;

create or replace function public.admin_videos(p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_lim int := least(greatest(coalesce(p_limit,50),1),200);
begin
  perform public.admin_require('contenido_ver');
  with f as (
    select u.id, u.name, u.video_url, u.created_at, public.admin_tipo(u.account_type::text) tipo,
           a.overall_score, a.analyzed_at,
           (select count(*) from public.user_reports r where r.reported_id = u.id) denuncias,
           (select count(*) from public.profile_views pv where pv.viewed_id = u.id) vistas_perfil
    from public.users u left join public.video_pitch_analyses a on a.user_id = u.id
    where u.video_url is not null and u.deleted_at is null
  )
  select jsonb_build_object('total', (select count(*) from f),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', id, 'tipo', tipo,
      'autor', case when tipo = 'confidencial' then 'Confidencial #'||left(id::text,6) else name end,
      'video_url', case when tipo = 'confidencial' then null else video_url end,
      'almacenamiento', case when video_url ilike '%supabase.co%' then 'Supabase' when video_url ilike '%r2.dev%' then 'Cloudflare R2' else 'Otro' end,
      'puntaje_ia', overall_score, 'analizado', analyzed_at, 'denuncias', denuncias, 'vistas_perfil', vistas_perfil) order by created_at desc)
      from (select * from f order by created_at desc limit v_lim offset greatest(coalesce(p_offset,0),0)) x), '[]'))
  into v;
  return v;
end; $$;

-- ---------------------------------------------------------------------------
-- 8) Moderación (reutiliza admin_moderate de la 057, sumando permiso y auditoría)
-- ---------------------------------------------------------------------------
create or replace function public.admin_reports(p_estado text default 'pending', p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_lim int := least(greatest(coalesce(p_limit,50),1),200);
begin
  perform public.admin_require('moderar');
  with f as (
    select r.*, public.admin_tipo(ru.account_type::text) tipo_denunciado, ru.name nombre_denunciado,
           rp.name nombre_denunciante,
           exists (select 1 from public.suspended_users su where su.user_id = r.reported_id) suspendido
    from public.user_reports r
    left join public.users ru on ru.id = r.reported_id
    left join public.users rp on rp.id = r.reporter_id
    where p_estado is null or r.status = p_estado
  )
  select jsonb_build_object('total', (select count(*) from f),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'id', id, 'caso', 'D-'||upper(left(id::text,6)), 'fecha', created_at, 'motivo', reason, 'detalle', details,
      'tipo_contenido', content_type, 'estado', status, 'accion', action_taken,
      'denunciado_id', reported_id, 'tipo_denunciado', tipo_denunciado,
      'denunciado', case when tipo_denunciado = 'confidencial' then 'Confidencial #'||left(reported_id::text,6) else nombre_denunciado end,
      'denunciante', nombre_denunciante, 'suspendido', suspendido,
      'video_oculto', hidden_video_url is not null,
      'previas', (select count(*) from public.user_reports r2 where r2.reported_id = x.reported_id)) order by created_at desc)
      from (select * from f order by created_at desc limit v_lim offset greatest(coalesce(p_offset,0),0)) x), '[]'))
  into v;
  return v;
end; $$;

create or replace function public.admin_report_action(p_report_id uuid, p_action text, p_note text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v jsonb; v_target uuid;
begin
  perform public.admin_require('moderar');
  if p_action <> 'dismiss' then perform public.admin_motivo(p_note); end if;
  select reported_id into v_target from public.user_reports where id = p_report_id;
  if p_action = 'restore_video' then
    v := public.admin_restore_video(p_report_id);
  else
    v := public.admin_moderate(p_report_id, p_action, p_note);
  end if;
  perform public.admin_log('denuncia_'||p_action, 'moderacion', 'report', p_report_id::text, null,
    jsonb_build_object('denunciado', v_target), p_note);
  return v;
end; $$;

-- ---------------------------------------------------------------------------
-- 9) Finanzas: pagos, créditos, boosts, productos
-- ---------------------------------------------------------------------------
create or replace function public.admin_payments(p_estado text default null, p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb; v_lim int := least(greatest(coalesce(p_limit,50),1),200);
begin
  perform public.admin_require('finanzas_ver');
  with f as (
    select o.*, p.kind, p.name producto, u.name, public.admin_tipo(u.account_type::text) tipo, upper(u.country_code) pais
    from public.payment_orders o
    join public.payment_products p on p.product_key = o.product_key
    left join public.users u on u.id = o.user_id
    where p_estado is null or o.status = p_estado
  )
  select jsonb_build_object('total', (select count(*) from f),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'id', id, 'fecha', created_at, 'pagado', paid_at, 'aplicado', applied_at,
      'usuario_id', user_id, 'tipo', tipo, 'pais', pais,
      'usuario', case when tipo = 'confidencial' then 'Confidencial #'||left(user_id::text,6) else name end,
      'producto', producto, 'clase', kind, 'monto', amount_usd, 'moneda', currency,
      'estado', status, 'proveedor', provider, 'id_externo', provider_payment_id, 'estado_proveedor', provider_status) order by created_at desc)
      from (select * from f order by created_at desc limit v_lim offset greatest(coalesce(p_offset,0),0)) x), '[]'))
  into v;
  return v;
end; $$;

create or replace function public.admin_finance()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb;
begin
  perform public.admin_require('finanzas_ver');
  with paid as (
    select o.*, p.kind, public.admin_tipo(u.account_type::text) tipo, upper(u.country_code) pais
    from public.payment_orders o join public.payment_products p on p.product_key = o.product_key
    left join public.users u on u.id = o.user_id
    where o.status = 'paid'
  )
  select jsonb_build_object(
    'bruto_total', (select coalesce(sum(amount_usd),0) from paid),
    'bruto_30d', (select coalesce(sum(amount_usd),0) from paid where paid_at >= now() - interval '30 days'),
    'por_producto', (select coalesce(jsonb_agg(jsonb_build_object('producto', product_key, 'n', n, 'monto', s) order by s desc), '[]')
                     from (select product_key, count(*) n, sum(amount_usd) s from paid group by 1) x),
    'por_clase', (select coalesce(jsonb_object_agg(kind, s), '{}') from (select kind, sum(amount_usd) s from paid group by 1) x),
    'por_rol', (select coalesce(jsonb_object_agg(tipo, s), '{}') from (select coalesce(tipo,'—') tipo, sum(amount_usd) s from paid group by 1) x),
    'por_pais', (select coalesce(jsonb_object_agg(pais, s), '{}') from (select coalesce(pais,'—') pais, sum(amount_usd) s from paid group by 1) x),
    'por_mes', (select coalesce(jsonb_agg(jsonb_build_object('mes', m, 'monto', s) order by m), '[]')
                from (select to_char(date_trunc('month', paid_at),'YYYY-MM') m, sum(amount_usd) s from paid group by 1) x),
    'recurrente', (select coalesce(sum(amount_usd),0) from paid where kind = 'plan'),
    'no_recurrente', (select coalesce(sum(amount_usd),0) from paid where kind <> 'plan'),
    'mrr', (select coalesce(round(sum(p.amount_usd * 30.0 / p.days), 2), 0)
            from public.user_plans up join public.payment_products p on p.product_key = up.plan_key
            where up.plan_until > now() and up.source = 'paid'),
    'pagadores', (select count(distinct user_id) from paid),
    'usuarios', (select count(*) from public.users where deleted_at is null),
    'planes_vencidos_30d', (select count(*) from public.user_plans where plan_until between now() - interval '30 days' and now()),
    'planes_activos_pagos', (select count(*) from public.user_plans where plan_until > now() and source = 'paid'),
    'ordenes_por_estado', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.payment_orders group by 1) x)
  ) into v;
  return v;
end; $$;

create or replace function public.admin_credits(p_limit int default 100)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb;
begin
  perform public.admin_require('finanzas_ver');
  select jsonb_build_object(
    'saldo_total', (select coalesce(sum(credits_balance),0) from public.company_wallets),
    'consumidos', (select coalesce(sum(credit_cost),0) from public.candidate_unlock_ledger),
    'vendidos', (select coalesce(sum(p.credits),0) from public.payment_orders o join public.payment_products p using (product_key) where o.status = 'paid' and p.kind = 'credits'),
    'precio_desbloqueo', (select jsonb_object_agg(product_key, credit_cost) from public.candidate_unlock_pricing),
    'billeteras', (select coalesce(jsonb_agg(jsonb_build_object('id', w.company_id, 'nombre', coalesce(u.company, u.name),
                     'tipo', public.admin_tipo(u.account_type::text), 'saldo', w.credits_balance, 'actualizado', w.updated_at) order by w.credits_balance desc), '[]')
                   from public.company_wallets w left join public.users u on u.id = w.company_id),
    'movimientos', (select coalesce(jsonb_agg(m order by (m->>'fecha') desc), '[]') from (
                      (select jsonb_build_object('fecha', l.created_at, 'tipo', 'consumo', 'actor', coalesce(u.company, u.name),
                              'detalle', 'Desbloqueo de confidencial', 'creditos', -l.credit_cost, 'saldo', l.balance_after) m
                       from public.candidate_unlock_ledger l left join public.users u on u.id = l.actor_id
                       order by l.created_at desc limit p_limit)
                      union all
                      (select jsonb_build_object('fecha', a.created_at, 'tipo', 'ajuste_admin', 'actor', coalesce(u.company, u.name),
                              'detalle', a.reason, 'creditos', (a.new_value->>'delta')::int, 'saldo', (a.new_value->>'saldo')::int)
                       from public.admin_audit_log a left join public.users u on u.id::text = a.target_id
                       where a.action = 'ajustar_creditos' order by a.created_at desc limit p_limit)) z)
  ) into v;
  return v;
end; $$;

create or replace function public.admin_adjust_credits(p_company_id uuid, p_delta int, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_reason text := public.admin_motivo(p_reason); v_old int; v_new int;
begin
  perform public.admin_require('creditos_ajustar');
  if p_delta = 0 or abs(p_delta) > 1000 then raise exception 'admin: el ajuste tiene que estar entre -1000 y 1000 y no ser 0' using errcode = '22023'; end if;
  if public.admin_tipo((select account_type::text from public.users where id = p_company_id)) not in ('empresa','headhunter') then
    raise exception 'admin: solo empresas o headhunters tienen créditos' using errcode = '22023';
  end if;
  insert into public.company_wallets (company_id, credits_balance) values (p_company_id, 0) on conflict (company_id) do nothing;
  select credits_balance into v_old from public.company_wallets where company_id = p_company_id for update;
  v_new := v_old + p_delta;
  if v_new < 0 then raise exception 'admin: el saldo no puede quedar negativo' using errcode = '22023'; end if;
  update public.company_wallets set credits_balance = v_new, updated_at = now() where company_id = p_company_id;
  perform public.admin_log('ajustar_creditos', 'creditos', 'user', p_company_id::text,
    jsonb_build_object('saldo', v_old), jsonb_build_object('saldo', v_new, 'delta', p_delta), v_reason);
  return jsonb_build_object('ok', true, 'saldo', v_new);
end; $$;

create or replace function public.admin_boosts()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb;
begin
  perform public.admin_require('finanzas_ver');
  select jsonb_build_object(
    'activos', (select count(*) from public.users where boost_ends_at > now()),
    'vencidos', (select count(*) from public.users where boost_ends_at <= now()),
    'vendidos', (select count(*) from public.payment_orders o join public.payment_products p using (product_key) where o.status = 'paid' and p.kind = 'boost'),
    'ingresos', (select coalesce(sum(o.amount_usd),0) from public.payment_orders o join public.payment_products p using (product_key) where o.status = 'paid' and p.kind = 'boost'),
    'lista', (select coalesce(jsonb_agg(jsonb_build_object(
                'user_id', u.id, 'tipo', public.admin_tipo(u.account_type::text),
                'nombre', case when public.admin_tipo(u.account_type::text) = 'confidencial' then 'Confidencial #'||left(u.id::text,6) else coalesce(u.company, u.name) end,
                'boost', u.boost_type, 'ciudad', u.boost_target_city, 'pais', upper(u.country_code),
                'desde', u.boost_started_at, 'hasta', u.boost_ends_at, 'activo', u.boost_ends_at > now(),
                'vistas_perfil_durante', (select count(*) from public.profile_views pv where pv.viewed_id = u.id
                                          and pv.created_at >= coalesce(u.boost_started_at, u.boost_ends_at - interval '7 days')
                                          and pv.created_at <= least(u.boost_ends_at, now()))) order by u.boost_ends_at desc), '[]')
              from public.users u where u.boost_ends_at is not null)
  ) into v;
  return v;
end; $$;

create or replace function public.admin_products()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform public.admin_require('finanzas_ver');
  return (select coalesce(jsonb_agg(to_jsonb(p) order by p.sort), '[]') from public.payment_products p);
end; $$;

create or replace function public.admin_update_product(p_key text, p_amount numeric, p_days int, p_credits int,
  p_trial_days int, p_active boolean, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_reason text := public.admin_motivo(p_reason); v_old public.payment_products%rowtype; v_new public.payment_products%rowtype;
begin
  perform public.admin_require('precios_editar');
  select * into v_old from public.payment_products where product_key = p_key for update;
  if not found then raise exception 'admin: producto inexistente' using errcode = 'P0002'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 10000 then raise exception 'admin: precio inválido' using errcode = '22023'; end if;
  update public.payment_products set
    amount_usd = round(p_amount, 2),
    days = case when kind in ('plan','boost') then coalesce(p_days, days) else days end,
    credits = case when kind = 'credits' then coalesce(p_credits, credits) else credits end,
    trial_days = coalesce(p_trial_days, trial_days),
    active = coalesce(p_active, active)
  where product_key = p_key returning * into v_new;
  perform public.admin_log('editar_producto', 'precios', 'product', p_key, to_jsonb(v_old), to_jsonb(v_new), v_reason);
  return to_jsonb(v_new);
end; $$;

-- ---------------------------------------------------------------------------
-- 10) Geografía (agregada; nunca coordenadas exactas)
-- ---------------------------------------------------------------------------
create or replace function public.admin_geo()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v jsonb;
begin
  perform public.admin_require('geo_ver');
  select jsonb_build_object(
    'paises', (select coalesce(jsonb_agg(jsonb_build_object('pais', pais, 'total', total, 'empresas', emp, 'candidatos', cand,
                 'confidenciales', conf, 'headhunters', hh) order by total desc), '[]') from (
                 select coalesce(upper(country_code),'—') pais, count(*) total,
                   count(*) filter (where public.admin_tipo(account_type::text) = 'empresa') emp,
                   count(*) filter (where public.admin_tipo(account_type::text) = 'candidato') cand,
                   count(*) filter (where public.admin_tipo(account_type::text) = 'confidencial') conf,
                   count(*) filter (where public.admin_tipo(account_type::text) = 'headhunter') hh
                 from public.users where deleted_at is null group by 1) p),
    'ciudades', (select coalesce(jsonb_agg(jsonb_build_object('ciudad', ciudad, 'pais', pais, 'n', n) order by n desc), '[]') from (
                 select initcap(btrim(city)) ciudad, upper(country_code) pais, count(*) n from public.users
                 where deleted_at is null and coalesce(btrim(city),'') <> '' group by 1,2 order by n desc limit 30) c),
    'vacantes_por_ciudad', (select coalesce(jsonb_agg(jsonb_build_object('ciudad', l, 'n', n) order by n desc), '[]') from (
                 select coalesce(nullif(btrim(location),''),'Sin ubicación') l, count(*) n from public.jobs where is_active is not false
                 group by 1 order by n desc limit 20) j)
  ) into v;
  return v;
end; $$;

-- ---------------------------------------------------------------------------
-- 11) Administradores y auditoría
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_admins()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform public.admin_require('admins_gestionar');
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', am.user_id, 'nombre', u.name, 'email', u.email,
            'rol', am.admin_role, 'activo', am.active, 'motivo', am.reason, 'desde', am.created_at,
            'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = am.user_id and f.status = 'verified'))
            order by am.created_at), '[]')
          from public.admin_memberships am left join public.users u on u.id = am.user_id);
end; $$;

create or replace function public.admin_set_admin(p_email text, p_role text, p_active boolean, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_admin uuid := public.admin_require('admins_gestionar'); v_reason text := public.admin_motivo(p_reason);
        v_uid uuid; v_old jsonb;
begin
  select id into v_uid from public.users where lower(email) = lower(btrim(p_email)) and deleted_at is null;
  if v_uid is null then raise exception 'admin: no hay una cuenta de Mploya con ese email' using errcode = 'P0002'; end if;
  if v_uid = v_admin then raise exception 'admin: no podés cambiar tu propio rol' using errcode = '22023'; end if;
  if p_role not in ('super_admin','operaciones','finanzas','moderador','soporte','marketing','tecnico','analista') then
    raise exception 'admin: rol inválido' using errcode = '22023';
  end if;
  select to_jsonb(am) into v_old from public.admin_memberships am where am.user_id = v_uid;
  insert into public.admin_memberships (user_id, active, granted_by, reason, admin_role)
  values (v_uid, p_active, v_admin, v_reason, p_role)
  on conflict (user_id) do update set active = excluded.active, granted_by = excluded.granted_by,
    reason = excluded.reason, admin_role = excluded.admin_role, updated_at = now();
  perform public.admin_log('cambiar_admin', 'administradores', 'user', v_uid::text, v_old,
    jsonb_build_object('rol', p_role, 'activo', p_active), v_reason);
  return jsonb_build_object('ok', true);
end; $$;

create or replace function public.admin_audit(p_modulo text default null, p_limit int default 100, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform public.admin_require('auditoria_ver');
  return jsonb_build_object(
    'total', (select count(*) from public.admin_audit_log where p_modulo is null or module = p_modulo),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'fecha', a.created_at, 'admin', u.name, 'rol', a.admin_role,
              'accion', a.action, 'modulo', a.module, 'objetivo', a.target_type, 'objetivo_id', a.target_id,
              'antes', a.old_value, 'despues', a.new_value, 'motivo', a.reason, 'resultado', a.result) order by a.id desc), '[]')
             from (select * from public.admin_audit_log where p_modulo is null or module = p_modulo
                   order by id desc limit least(greatest(coalesce(p_limit,100),1),500) offset greatest(coalesce(p_offset,0),0)) a
             left join public.users u on u.id = a.admin_id));
end; $$;

-- Registro de exportaciones (el panel lo llama antes de bajar un CSV).
create or replace function public.admin_log_export(p_module text, p_rows int)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform public.admin_require('dashboard');
  perform public.admin_log('exportar', p_module, null, null, null, jsonb_build_object('filas', p_rows), null);
end; $$;

-- ---------------------------------------------------------------------------
-- 12) Dueño y permisos de ejecución
-- ---------------------------------------------------------------------------
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'admin_perms_for','admin_my_role','admin_require','admin_whoami','admin_log','admin_motivo','admin_tipo',
      'admin_dashboard','admin_users','admin_user_detail','admin_reveal_confidential','admin_set_suspension',
      'admin_jobs','admin_set_job_active','admin_funnel','admin_stories','admin_hide_story','admin_videos',
      'admin_reports','admin_report_action','admin_payments','admin_finance','admin_credits','admin_adjust_credits',
      'admin_boosts','admin_products','admin_update_product','admin_geo','admin_list_admins','admin_set_admin',
      'admin_audit','admin_log_export','admin_audit_inmutable')
  loop
    execute format('alter function %s owner to postgres', f.sig);
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    -- Internas: nadie las llama desde la API.
    if f.proname not in ('admin_log','admin_audit_inmutable','admin_require','admin_motivo') then
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;

commit;
