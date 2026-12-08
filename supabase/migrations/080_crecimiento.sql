-- 080 — Crecimiento: medir, reenganchar y ganar confianza (8/12/2026).
--
--   A. Analytics: admin_analytics() lee app_events (que la app empieza a
--      llenar en esta versión) y arma uso diario, embudo, retención y pantallas.
--   B. Mails: baja en un clic con link firmado; tipos nuevos en mails_pendientes:
--      recordatorio2 (día 10-30 sin primer paso), semanal (lunes a la mañana,
--      solo si hay algo para contar) y alertas (vacantes nuevas que coinciden,
--      una vez por día como máximo).
--   C. Alertas de vacantes: el trigger de jobs ahora respeta "alertas de
--      empleo", mira ubicación y palabras del titular, guarda el job_id y no
--      manda más de 3 por persona por día.
--   D. Verificación de empresas: la empresa sube documentos a un bucket
--      privado y pide la revisión por RPC; el admin aprueba o rechaza y la
--      empresa recibe la respuesta. Se cierra el insert directo a la tabla.
--   E. Vacantes públicas para Google: public_jobs / public_job (solo lectura,
--      anon) para las páginas mploya.ai/empleos.
--
-- No crea tablas nuevas en public. El único objeto nuevo con datos es el
-- bucket privado "verificaciones" (storage), con sus policies.

begin;

-- ════════════════════════════════════════════════════════════════════════════
-- 0. Permisos de admin nuevos: analytics_ver y verificar
-- ════════════════════════════════════════════════════════════════════════════
create or replace function public.admin_perms_for(p_role text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select case p_role
    when 'super_admin' then array[
      'dashboard','usuarios_ver','email_ver','confidencial_revelar','usuarios_suspender',
      'vacantes_ver','vacantes_retirar','contenido_ver','contenido_retirar','moderar',
      'finanzas_ver','creditos_ajustar','precios_editar','geo_ver','admins_gestionar','auditoria_ver',
      'analytics_ver','verificar']
    when 'operaciones' then array[
      'dashboard','usuarios_ver','email_ver','usuarios_suspender','vacantes_ver','vacantes_retirar',
      'contenido_ver','geo_ver','analytics_ver','verificar']
    when 'finanzas' then array['dashboard','finanzas_ver','creditos_ajustar','precios_editar','geo_ver']
    when 'moderador' then array[
      'dashboard','usuarios_ver','usuarios_suspender','vacantes_ver','vacantes_retirar',
      'contenido_ver','contenido_retirar','moderar','verificar']
    when 'soporte' then array['dashboard','usuarios_ver','email_ver','vacantes_ver']
    when 'marketing' then array['dashboard','geo_ver','analytics_ver']
    when 'tecnico' then array['dashboard','auditoria_ver','analytics_ver']
    when 'analista' then array['dashboard','finanzas_ver','geo_ver','vacantes_ver','analytics_ver']
    else array[]::text[]
  end;
$$;

-- ════════════════════════════════════════════════════════════════════════════
-- A. Analytics
-- ════════════════════════════════════════════════════════════════════════════
create index if not exists app_events_created_idx on public.app_events (created_at desc);
create index if not exists app_events_user_created_idx on public.app_events (user_id, created_at desc);

-- La app inserta sus propios eventos (policy existente "Users insert own events").
-- Se asegura el grant mínimo y se limita el tamaño de lo que se guarda.
revoke all on public.app_events from anon;
grant insert on public.app_events to authenticated;
grant select, insert, delete on public.app_events to service_role;

create or replace function public.app_events_sanear()
returns trigger language plpgsql as $$
begin
  new.event_type := left(coalesce(new.event_type,''), 40);
  new.event_name := left(coalesce(new.event_name,''), 80);
  if new.metadata is not null and octet_length(new.metadata::text) > 2000 then
    new.metadata := jsonb_build_object('recortado', true);
  end if;
  if new.created_at is null or new.created_at > now() + interval '5 minutes' or new.created_at < now() - interval '3 days' then
    new.created_at := now();
  end if;
  return new;
end; $$;
drop trigger if exists app_events_sanear on public.app_events;
create trigger app_events_sanear before insert on public.app_events
  for each row execute function public.app_events_sanear();

create or replace function public.admin_analytics(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_days int := least(greatest(coalesce(p_days,30),7),365);
  v_desde timestamptz := date_trunc('day', now()) - make_interval(days => v_days - 1);
  v jsonb;
begin
  perform public.admin_require('analytics_ver');
  with ev as (
    select * from public.app_events where created_at >= v_desde
  ), cohorte as (
    select u.id, u.created_at, public.admin_tipo(u.account_type::text) tipo, u.onboarding_step,
           u.video_url is not null tiene_video,
           public._dio_primer_paso(u.id) primer_paso
    from public.users u
    where u.created_at >= v_desde and u.deleted_at is null
  ), ret as (
    select u.id, u.created_at,
      exists (select 1 from public.app_events e where e.user_id = u.id and e.created_at >= u.created_at + interval '1 day') d1,
      exists (select 1 from public.app_events e where e.user_id = u.id and e.created_at >= u.created_at + interval '7 days') d7,
      exists (select 1 from public.app_events e where e.user_id = u.id and e.created_at >= u.created_at + interval '30 days') d30
    from public.users u
    where u.deleted_at is null and u.created_at >= now() - interval '120 days'
  )
  select jsonb_build_object(
    'eventos', (select count(*) from ev),
    'usuarios_con_eventos', (select count(distinct user_id) from ev),
    'primer_evento', (select min(created_at) from public.app_events),
    'diario', (select coalesce(jsonb_agg(jsonb_build_object('dia', d::date,
                  'activos', (select count(distinct user_id) from ev where created_at >= d and created_at < d + interval '1 day'),
                  'eventos', (select count(*) from ev where created_at >= d and created_at < d + interval '1 day')) order by d), '[]')
               from generate_series(v_desde, date_trunc('day', now()), interval '1 day') d),
    'embudo', jsonb_build_object(
      'registrados', (select count(*) from cohorte),
      'con_rol', (select count(*) from cohorte where tipo <> 'sin_rol'),
      'perfil', (select count(*) from cohorte where onboarding_step >= 2),
      'primer_paso', (select count(*) from cohorte where primer_paso),
      'candidatos', (select count(*) from cohorte where tipo in ('candidato','confidencial')),
      'candidatos_con_video', (select count(*) from cohorte where tipo in ('candidato','confidencial') and tiene_video),
      'empresas', (select count(*) from cohorte where tipo in ('empresa','headhunter')),
      'empresas_con_vacante', (select count(*) from cohorte c where tipo in ('empresa','headhunter')
                                and exists (select 1 from public.jobs j where j.company_id = c.id))
    ),
    'retencion', jsonb_build_object(
      'd1_base', (select count(*) from ret where created_at <= now() - interval '1 day'),
      'd1', (select count(*) from ret where created_at <= now() - interval '1 day' and d1),
      'd7_base', (select count(*) from ret where created_at <= now() - interval '7 days'),
      'd7', (select count(*) from ret where created_at <= now() - interval '7 days' and d7),
      'd30_base', (select count(*) from ret where created_at <= now() - interval '30 days'),
      'd30', (select count(*) from ret where created_at <= now() - interval '30 days' and d30)
    ),
    'pantallas', (select coalesce(jsonb_agg(jsonb_build_object('nombre', event_name, 'n', n, 'personas', p) order by n desc), '[]') from
                  (select event_name, count(*) n, count(distinct user_id) p from ev where event_type = 'screen_view'
                   group by 1 order by n desc limit 12) s),
    'acciones', (select coalesce(jsonb_agg(jsonb_build_object('nombre', event_name, 'n', n, 'personas', p) order by n desc), '[]') from
                 (select event_name, count(*) n, count(distinct user_id) p from ev where event_type = 'action'
                  group by 1 order by n desc limit 15) s),
    'plataformas', (select coalesce(jsonb_object_agg(pl, n), '{}') from
                    (select coalesce(metadata->>'platform','desconocida') pl, count(distinct user_id) n from ev group by 1) s)
  ) into v;
  return v;
end; $$;

-- ════════════════════════════════════════════════════════════════════════════
-- C. Coincidencia vacante ↔ candidato (la usan las alertas push y el mail)
-- ════════════════════════════════════════════════════════════════════════════
create or replace function public._km(lat1 float8, lon1 float8, lat2 float8, lon2 float8)
returns float8 language sql immutable as $$
  select 6371 * 2 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)));
$$;

create or replace function public._vacante_coincide(p_job uuid, p_user uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from public.jobs j, public.users u
    where j.id = p_job and u.id = p_user and u.id <> j.company_id
      and (
        j.is_remote is true or coalesce(j.modality,'') ilike 'remot%'
        or (j.latitude is not null and u.latitude is not null
            and public._km(j.latitude, j.longitude, u.latitude, u.longitude) <= 60)
        or (coalesce(btrim(u.city),'') <> '' and coalesce(j.location,'') ilike '%' || btrim(u.city) || '%')
      )
      and (
        coalesce(btrim(u.headline),'') = ''
        or (j.tags is not null and u.tags is not null and j.tags && u.tags)
        or exists (
          select 1 from regexp_split_to_table(lower(u.headline), '[^a-záéíóúüñ]+') w
          where length(w) >= 4
            and w not in ('para','con','como','busco','buscando','trabajo','empleo','experiencia','años','junior','senior')
            and lower(j.title) like '%' || w || '%')
      )
  );
$$;

create or replace function public.notify_job_alert()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare v_empresa text;
begin
  if new.is_active is false then return new; end if;
  select coalesce(nullif(btrim(new.company_name),''), nullif(btrim(u.company),''), nullif(btrim(u.name),''))
    into v_empresa from public.users u where u.id = new.company_id;

  insert into public.notifications (user_id, type, title, body, data)
  select u.id, 'jobAlert',
         '💼 Nueva vacante para vos',
         left('"' || new.title || '"' || coalesce(' en ' || v_empresa, '') ||
              case when coalesce(new.location,'') <> '' then ' · ' || new.location else '' end, 180),
         jsonb_build_object('job_id', new.id::text)
  from public.users u
  where public.admin_tipo(u.account_type::text) in ('candidato','confidencial')
    and u.deleted_at is null
    and u.job_alerts_enabled is not false
    and u.id <> coalesce(new.company_id, '00000000-0000-0000-0000-000000000000'::uuid)
    and not exists (select 1 from public.suspended_users s where s.user_id = u.id)
    and (select count(*) from public.notifications n where n.user_id = u.id and n.type = 'jobAlert'
         and n.created_at > now() - interval '1 day') < 3
    and public._vacante_coincide(new.id, u.id)
  limit 300;
  return new;
exception when others then
  raise warning 'notify_job_alert falló: %', sqlerrm;
  return new;
end; $$;
drop trigger if exists trg_job_alert_on_insert on public.jobs;
create trigger trg_job_alert_on_insert after insert on public.jobs
  for each row execute function public.notify_job_alert();

-- ════════════════════════════════════════════════════════════════════════════
-- B. Mails: baja firmada + tipos nuevos
-- ════════════════════════════════════════════════════════════════════════════
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'mail_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'mail_secret', 'Firma de los links de baja de mails');
  end if;
end $$;

create or replace function public._mail_token(p_user uuid)
returns text language sql stable security definer set search_path = public, extensions, vault, pg_temp as $$
  select encode(extensions.hmac(p_user::text,
    (select decrypted_secret from vault.decrypted_secrets where name = 'mail_secret' limit 1), 'sha256'), 'hex');
$$;
revoke all on function public._mail_token(uuid) from public, anon, authenticated;

-- La llama la página mploya.ai/baja (sin sesión). Solo da de baja si la firma coincide.
create or replace function public.mail_baja(p_user uuid, p_token text)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_user is null or coalesce(p_token,'') = '' or p_token <> public._mail_token(p_user) then
    return false;
  end if;
  insert into public.email_envios (user_id, tipo) values (p_user, 'baja') on conflict do nothing;
  update public.users set email_notifications_enabled = false where id = p_user;
  return true;
end; $$;
revoke all on function public.mail_baja(uuid, text) from public;
grant execute on function public.mail_baja(uuid, text) to anon, authenticated;

create or replace function public.mails_pendientes(p_limit integer default 40)
returns jsonb language sql stable security definer set search_path = public, auth, pg_temp as $$
  with base as (
    select u.id, au.email::text as email, u.name::text as nombre,
           public._pago_rol(u.id) as rol, u.country_code::text as pais, u.city::text as ciudad,
           u.created_at, u.email_notifications_enabled is not false as acepta, u.job_alerts_enabled is not false as alertas
      from public.users u
      join auth.users au on au.id = u.id
     where u.deleted_at is null
       and au.email is not null
       and not exists (select 1 from public.email_envios b where b.user_id = u.id and b.tipo = 'baja')
       and not exists (select 1 from public.suspended_users s where s.user_id = u.id)
  ),
  ahora as (select (now() at time zone 'America/Asuncion') l),
  bienvenida as (
    select b.*, 'bienvenida'::text as tipo, null::text as premio, null::jsonb as datos
      from base b
     where b.created_at <= now() - interval '10 minutes' and b.created_at >= now() - interval '2 days'
       and b.rol is not null
       and not exists (select 1 from public.email_envios e where e.user_id = b.id and e.tipo = 'bienvenida')
  ),
  recordatorio as (
    select b.*, 'recordatorio'::text, null::text, null::jsonb
      from base b
     where b.created_at <= now() - interval '2 days' and b.created_at >= now() - interval '7 days'
       and b.rol is not null and b.acepta
       and not public._dio_primer_paso(b.id)
       and not exists (select 1 from public.email_envios e where e.user_id = b.id and e.tipo = 'recordatorio')
  ),
  recordatorio2 as (
    select b.*, 'recordatorio2'::text, null::text, null::jsonb
      from base b
     where b.created_at <= now() - interval '10 days' and b.created_at >= now() - interval '30 days'
       and b.rol is not null and b.acepta
       and not public._dio_primer_paso(b.id)
       and not exists (select 1 from public.email_envios e where e.user_id = b.id and e.tipo = 'recordatorio2')
  ),
  premiados as (
    select f.referred_id as uid, 'premio_' || f.id::text || '_i' as tipo
      from public.referrals f
     where f.invitado_premiado and f.premiado_at >= now() - interval '3 days'
    union all
    select x.referrer_id, 'premio_' || x.id::text || '_r'
      from (select f.*, row_number() over (partition by f.referrer_id order by f.premiado_at, f.id) as n
              from public.referrals f where f.reward_granted and f.premiado_at is not null) x
     where x.n <= 10 and x.premiado_at >= now() - interval '3 days'
  ),
  premio as (
    select b.*, p.tipo as tipo,
           case when b.rol in ('empresa', 'headhunter') then 'creditos' else 'boost' end as premio,
           null::jsonb as datos
      from premiados p join base b on b.id = p.uid
     where not exists (select 1 from public.email_envios e where e.user_id = b.id and e.tipo = p.tipo)
  ),
  -- Resumen semanal: lunes de 9 a 12 (hora de Paraguay), solo si hay algo para contar.
  semanal_datos as (
    select b.*,
      case when b.rol in ('empresa','headhunter') then jsonb_build_object(
        'candidatos_nuevos', (select count(*) from public.users c
                               where public.admin_tipo(c.account_type::text) in ('candidato','confidencial')
                                 and c.video_url is not null and c.deleted_at is null
                                 and c.created_at > now() - interval '7 days'
                                 and (b.pais is null or c.country_code is null or c.country_code = b.pais)),
        'postulaciones_pendientes', (select count(*) from public.job_applications ja join public.jobs j on j.id = ja.job_id
                                      where j.company_id = b.id and coalesce(ja.status,'pending') = 'pending'),
        'mensajes_sin_leer', (select count(*) from public.messages m where m.receiver_id = b.id and m.is_read is false))
      else jsonb_build_object(
        'vistas', (select count(*) from public.profile_views pv where pv.viewed_id = b.id and pv.created_at > now() - interval '7 days'),
        'vacantes_nuevas', (select count(*) from public.jobs j where j.is_active is not false and j.created_at > now() - interval '7 days'
                             and public._vacante_coincide(j.id, b.id)),
        'mensajes_sin_leer', (select count(*) from public.messages m where m.receiver_id = b.id and m.is_read is false))
      end as d
    from base b, ahora
    where extract(isodow from ahora.l) = 1 and extract(hour from ahora.l) between 9 and 11
      and b.acepta and b.rol is not null and b.created_at <= now() - interval '7 days'
      and not exists (select 1 from public.email_envios e where e.user_id = b.id
                       and e.tipo = 'semanal_' || to_char(ahora.l, 'IYYY_IW'))
  ),
  semanal as (
    select s.id, s.email, s.nombre, s.rol, s.pais, s.ciudad, s.created_at, s.acepta, s.alertas,
           'semanal_' || to_char((select l from ahora), 'IYYY_IW'), null::text, s.d
      from semanal_datos s
     where (select sum(value::int) from jsonb_each_text(s.d)) > 0
  ),
  -- Alertas de vacantes: una vez por día (9 a 12), con las vacantes de las últimas 24 h que coinciden.
  alertas_datos as (
    select b.*,
      (select coalesce(jsonb_agg(jsonb_build_object('id', j.id, 'titulo', j.title,
                'empresa', coalesce(nullif(btrim(j.company_name),''), nullif(btrim(cu.company),''), cu.name),
                'lugar', case when j.is_remote then 'Remoto' else j.location end) order by j.created_at desc), '[]')
         from (select j2.* from public.jobs j2
                where j2.is_active is not false and j2.created_at > now() - interval '24 hours'
                  and public._vacante_coincide(j2.id, b.id)
                order by j2.created_at desc limit 5) j
         left join public.users cu on cu.id = j.company_id) as vacantes
    from base b, ahora
    where extract(hour from ahora.l) between 9 and 11
      and b.acepta and b.alertas and b.rol in ('candidato','confidencial')
      and not exists (select 1 from public.email_envios e where e.user_id = b.id
                       and e.tipo = 'alertas_' || to_char(ahora.l, 'YYYYMMDD'))
  ),
  alertas as (
    select a.id, a.email, a.nombre, a.rol, a.pais, a.ciudad, a.created_at, a.acepta, a.alertas,
           'alertas_' || to_char((select l from ahora), 'YYYYMMDD'), null::text,
           jsonb_build_object('vacantes', a.vacantes)
      from alertas_datos a
     where jsonb_array_length(a.vacantes) > 0
  ),
  todo as (
    select * from premio
    union all select * from bienvenida
    union all select * from recordatorio
    union all select * from recordatorio2
    union all select * from alertas
    union all select * from semanal
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'user_id', t.id, 'email', t.email, 'nombre', t.nombre,
           'rol', t.rol, 'pais', t.pais, 'tipo', t.tipo, 'premio', t.premio, 'datos', t.datos,
           'baja_url', 'https://mploya.ai/baja?u=' || t.id::text || '&t=' || public._mail_token(t.id))), '[]'::jsonb)
    from (select * from todo limit least(greatest(coalesce(p_limit, 40), 1), 200)) t;
$$;
alter function public.mails_pendientes(integer) owner to postgres;
revoke all on function public.mails_pendientes(integer) from public, anon, authenticated;
grant execute on function public.mails_pendientes(integer) to service_role;

-- ════════════════════════════════════════════════════════════════════════════
-- D. Verificación de empresas
-- ════════════════════════════════════════════════════════════════════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('verificaciones', 'verificaciones', false, 10485760,
        array['application/pdf','image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists verif_docs_insert_own on storage.objects;
create policy verif_docs_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'verificaciones' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists verif_docs_read_own on storage.objects;
create policy verif_docs_read_own on storage.objects for select to authenticated
  using (bucket_id = 'verificaciones' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or 'verificar' = any(public.admin_perms_for(public.admin_my_role()))));

-- La solicitud solo entra por RPC (status siempre pending, company_id = quien llama).
drop policy if exists verif_insert_own on public.company_verifications;
revoke insert, update, delete on public.company_verifications from anon, authenticated;

create or replace function public.request_company_verification(p_docs text[], p_notes text default '')
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare v_uid uuid := auth.uid(); v_tipo text; v_nombre text; v_id uuid; d text;
begin
  if v_uid is null then raise exception 'Tenés que iniciar sesión.' using errcode = '28000'; end if;
  select public.admin_tipo(account_type::text), coalesce(nullif(btrim(company),''), name)
    into v_tipo, v_nombre from public.users where id = v_uid and deleted_at is null;
  if v_tipo not in ('empresa','headhunter') then
    raise exception 'Solo las empresas y headhunters pueden pedir la verificación.' using errcode = '42501';
  end if;
  if coalesce(array_length(p_docs,1),0) not between 1 and 5 then
    raise exception 'Subí entre 1 y 5 documentos.' using errcode = '22023';
  end if;
  foreach d in array p_docs loop
    if d is null or split_part(d, '/', 1) <> v_uid::text or d like '%..%' then
      raise exception 'Documento inválido.' using errcode = '22023';
    end if;
  end loop;
  if exists (select 1 from public.company_verifications where company_id = v_uid and status = 'pending') then
    raise exception 'Ya tenés una solicitud en revisión.' using errcode = '22023';
  end if;
  insert into public.company_verifications (company_id, company_name, level, status, document_urls, notes)
  values (v_uid, v_nombre, 'verified', 'pending', to_jsonb(p_docs), left(coalesce(p_notes,''), 1000))
  returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.request_company_verification(text[], text) from public, anon;
grant execute on function public.request_company_verification(text[], text) to authenticated;

create or replace function public.admin_verifications(p_estado text default 'pending')
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform public.admin_require('verificar');
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', v.id, 'empresa_id', v.company_id, 'empresa', coalesce(v.company_name, u.company, u.name),
      'tipo', public.admin_tipo(u.account_type::text), 'email', u.email, 'ciudad', u.city, 'pais', upper(u.country_code),
      'nivel', v.level, 'estado', v.status, 'documentos', to_jsonb(v.document_urls), 'notas', v.notes,
      'nota_revision', v.review_note, 'revisado', v.reviewed_at, 'fecha', v.created_at,
      'vacantes', (select count(*) from public.jobs j where j.company_id = v.company_id),
      'creada', u.created_at, 'verificada', u.is_verified) order by v.created_at desc), '[]')
    from public.company_verifications v left join public.users u on u.id = v.company_id
    where p_estado is null or v.status = p_estado);
end; $$;

create or replace function public.admin_review_verification(p_id uuid, p_aprobar boolean, p_nota text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_admin uuid := public.admin_require('verificar'); v_nota text := public.admin_motivo(p_nota); v public.company_verifications%rowtype;
begin
  select * into v from public.company_verifications where id = p_id for update;
  if not found then raise exception 'admin: solicitud inexistente' using errcode = 'P0002'; end if;
  if v.status <> 'pending' then raise exception 'admin: la solicitud ya fue revisada' using errcode = '22023'; end if;
  update public.company_verifications
     set status = case when p_aprobar then 'approved' else 'rejected' end,
         review_note = v_nota, reviewed_by = v_admin, reviewed_at = now()
   where id = p_id;
  if p_aprobar then
    update public.users set is_verified = true where id = v.company_id;
  end if;
  insert into public.notifications (user_id, type, title, body, data)
  values (v.company_id, 'system',
          case when p_aprobar then '✅ Tu empresa quedó verificada' else 'Revisamos tu verificación' end,
          case when p_aprobar then 'Los candidatos ya ven la insignia de empresa verificada en tu perfil y tus vacantes.'
               else 'No pudimos aprobarla: ' || v_nota end,
          jsonb_build_object('verificacion_id', p_id::text));
  perform public.admin_log(case when p_aprobar then 'aprobar_verificacion' else 'rechazar_verificacion' end,
    'verificaciones', 'user', v.company_id::text, jsonb_build_object('estado', v.status),
    jsonb_build_object('estado', case when p_aprobar then 'approved' else 'rejected' end), v_nota);
  return jsonb_build_object('ok', true);
end; $$;

-- ════════════════════════════════════════════════════════════════════════════
-- E. Vacantes públicas (páginas mploya.ai/empleos, solo lectura)
-- ════════════════════════════════════════════════════════════════════════════
create or replace function public._job_publica(j public.jobs)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'id', j.id, 'titulo', j.title,
    'empresa', coalesce(nullif(btrim(j.company_name),''), nullif(btrim(u.company),''), nullif(btrim(u.name),''), 'Empresa'),
    'verificada', coalesce(u.is_verified, false),
    'logo', coalesce(nullif(j.logo_url,''), u.avatar_url),
    'ubicacion', j.location, 'pais', upper(u.country_code), 'remoto', coalesce(j.is_remote, false) or coalesce(j.modality,'') ilike 'remot%',
    'modalidad', j.modality, 'tipo', coalesce(j.employment_type, j.type, j.contract_type), 'nivel', coalesce(j.seniority, j.level, j.experience_level),
    'salario_min', j.salary_min, 'salario_max', j.salary_max, 'moneda', j.salary_currency, 'periodo', j.salary_period,
    'descripcion', left(coalesce(j.description,''), 6000), 'habilidades', to_jsonb(j.skills),
    'publicada', j.created_at, 'actualizada', coalesce(j.updated_at, j.created_at),
    'vence', coalesce(j.updated_at, j.created_at) + interval '60 days', 'postulantes', j.applicants_count)
  from public.users u where u.id = j.company_id;
$$;
revoke all on function public._job_publica(public.jobs) from public, anon, authenticated;

create or replace function public.public_jobs(p_limit int default 100, p_offset int default 0)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(public._job_publica(j) order by j.created_at desc), '[]')
  from (select j.* from public.jobs j
         join public.users u on u.id = j.company_id
        where j.is_active is not false and u.deleted_at is null
          and not exists (select 1 from public.suspended_users s where s.user_id = j.company_id)
          and coalesce(j.updated_at, j.created_at) > now() - interval '60 days'
        order by j.created_at desc
        limit least(greatest(coalesce(p_limit,100),1),500) offset greatest(coalesce(p_offset,0),0)) j;
$$;

create or replace function public.public_job(p_id uuid)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select public._job_publica(j) || jsonb_build_object(
           'activa', j.is_active is not false and coalesce(j.updated_at, j.created_at) > now() - interval '60 days')
  from public.jobs j join public.users u on u.id = j.company_id
  where j.id = p_id and u.deleted_at is null
    and not exists (select 1 from public.suspended_users s where s.user_id = j.company_id);
$$;
revoke all on function public.public_jobs(int, int), public.public_job(uuid) from public;
grant execute on function public.public_jobs(int, int), public.public_job(uuid) to anon, authenticated;

-- ════════════════════════════════════════════════════════════════════════════
-- Dueño y permisos de las funciones nuevas
-- ════════════════════════════════════════════════════════════════════════════
do $$
declare f record;
begin
  for f in select p.oid::regprocedure sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in
             ('admin_analytics','admin_verifications','admin_review_verification','_vacante_coincide','notify_job_alert','_km')
  loop
    execute format('alter function %s owner to postgres', f.sig);
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname like 'admin_%' then
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;
alter function public.admin_perms_for(text) owner to postgres;

commit;
