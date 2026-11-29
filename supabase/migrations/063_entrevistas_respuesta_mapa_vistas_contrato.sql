-- ============================================================================
-- 063 — Entrevistas con respuesta y recordatorio, ubicación de la empresa,
--       vistas por vacante y contrato en la oferta
-- ============================================================================
-- Revisión de Empresa del 29/11/2026 (segunda tanda). Qué hace:
--   1) scheduled_interviews: el candidato confirma, pide otro horario o
--      cancela; la empresa la mueve o la cancela; cada cambio avisa al otro.
--      Recordatorio 1 hora antes (pg_cron cada 10 minutos).
--   2) set_my_location: la empresa guarda su ubicación (centro del Mapa).
--   3) job_views (NUEVA): vistas de cada vacante, una por persona y por día.
--   4) job_offers: contrato en PDF (bucket privado `contratos`) y registro de
--      cuándo lo aceptó el candidato. Monedas PYG y BRL en la oferta.
--
-- Regla del proyecto (CLAUDE.md): RLS + grants explícitos y mínimos en el
-- mismo archivo. Nada para anon. Idempotente.
--
-- Cómo correrlo: Supabase → SQL Editor → pegar todo → Run.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) scheduled_interviews: respuesta del candidato, cambios y recordatorio
-- ----------------------------------------------------------------------------
alter table public.scheduled_interviews add column if not exists scheduled_at     timestamptz;
alter table public.scheduled_interviews add column if not exists candidate_note   text;
alter table public.scheduled_interviews add column if not exists responded_at     timestamptz;
alter table public.scheduled_interviews add column if not exists reminder_sent_at timestamptz;

-- Estados: pending (propuesta, esperando al candidato), confirmed,
-- reschedule_requested (el candidato pidió otro horario), cancelled.
-- 'completed' se acepta por compatibilidad con filas viejas.
-- Las restricciones viejas sobre `status` (etapa Lovable, no están en el
-- repo) se reemplazan por la de abajo.
do $$
declare c record;
begin
  for c in
    select con.conname
      from pg_constraint con
     where con.conrelid = 'public.scheduled_interviews'::regclass
       and con.contype = 'c'
       and pg_get_constraintdef(con.oid) ilike '%status%'
  loop
    execute format('alter table public.scheduled_interviews drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.scheduled_interviews drop constraint if exists scheduled_interviews_status_chk;
alter table public.scheduled_interviews add constraint scheduled_interviews_status_chk
  check (status in ('pending','confirmed','reschedule_requested','cancelled','completed')) not valid;

alter table public.scheduled_interviews drop constraint if exists scheduled_interviews_note_chk;
alter table public.scheduled_interviews add constraint scheduled_interviews_note_chk
  check (candidate_note is null or length(candidate_note) <= 500) not valid;

create index if not exists scheduled_interviews_recordatorio_idx
  on public.scheduled_interviews (scheduled_at)
  where reminder_sent_at is null;

-- El candidato puede responder (estado + nota) y nada más.
drop policy if exists si_candidato_cancelar on public.scheduled_interviews;
drop policy if exists si_candidato_responder on public.scheduled_interviews;
create policy si_candidato_responder on public.scheduled_interviews
  for update to authenticated
  using (candidate_id = auth.uid())
  with check (
    candidate_id = auth.uid()
    and status in ('confirmed','reschedule_requested','cancelled')
  );

-- Guarda: lo que el candidato no puede tocar (fecha, link, empresa…).
create or replace function public.scheduled_interviews_guarda()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null
     and auth.uid() = old.candidate_id
     and auth.uid() is distinct from old.company_id then
    if new.company_id      is distinct from old.company_id
    or new.candidate_id    is distinct from old.candidate_id
    or new.scheduled_date  is distinct from old.scheduled_date
    or new.scheduled_time  is distinct from old.scheduled_time
    or new.scheduled_at    is distinct from old.scheduled_at
    or new.duration_minutes is distinct from old.duration_minutes
    or new.meeting_url     is distinct from old.meeting_url
    or new.notes           is distinct from old.notes
    or new.application_id  is distinct from old.application_id
    or new.job_id          is distinct from old.job_id
    or new.reminder_sent_at is distinct from old.reminder_sent_at then
      raise exception 'El candidato solo puede responder la entrevista'
        using errcode = '42501';
    end if;
    if new.status is distinct from old.status then
      new.responded_at := now();
    end if;
  end if;

  -- Si la empresa cambia día u hora, vuelve a quedar pendiente de respuesta
  -- y el recordatorio se vuelve a programar.
  if auth.uid() is not distinct from old.company_id
     and (new.scheduled_date is distinct from old.scheduled_date
          or new.scheduled_time is distinct from old.scheduled_time
          or new.scheduled_at is distinct from old.scheduled_at)
     and new.status <> 'cancelled' then
    new.status := 'pending';
    new.candidate_note := null;
    new.responded_at := null;
    new.reminder_sent_at := null;
  end if;

  return new;
end;
$$;
alter function public.scheduled_interviews_guarda() owner to postgres;
revoke all on function public.scheduled_interviews_guarda() from public, anon, authenticated;

drop trigger if exists trg_scheduled_interviews_guarda on public.scheduled_interviews;
create trigger trg_scheduled_interviews_guarda
  before update on public.scheduled_interviews
  for each row execute function public.scheduled_interviews_guarda();

-- Nombre visible de una cuenta para los avisos.
create or replace function public.nombre_para_aviso(p_user uuid, p_defecto text)
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(nullif(btrim(u.company::text), ''),
                  nullif(btrim(u.name::text), ''),
                  p_defecto)
    from public.users u where u.id = p_user;
$$;
alter function public.nombre_para_aviso(uuid, text) owner to postgres;
revoke all on function public.nombre_para_aviso(uuid, text) from public, anon, authenticated;

-- Inserta un aviso; si la tabla restringe el tipo, cae a jobAlert.
create or replace function public.insertar_aviso(
  p_user uuid, p_tipo text, p_titulo text, p_cuerpo text, p_remitente text, p_data jsonb
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    insert into public.notifications (user_id, type, title, body, sender_name, is_read, data)
    values (p_user, p_tipo, p_titulo, p_cuerpo, p_remitente, false, p_data);
  exception when check_violation then
    insert into public.notifications (user_id, type, title, body, sender_name, is_read, data)
    values (p_user, 'jobAlert', p_titulo, p_cuerpo, p_remitente, false, p_data);
  end;
end;
$$;
alter function public.insertar_aviso(uuid, text, text, text, text, jsonb) owner to postgres;
revoke all on function public.insertar_aviso(uuid, text, text, text, text, jsonb) from public, anon, authenticated;

-- Avisos por cambios en una entrevista ya agendada.
create or replace function public.notify_scheduled_interview_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_empresa   text := public.nombre_para_aviso(new.company_id, 'La empresa');
  v_candidato text := public.nombre_para_aviso(new.candidate_id, 'El candidato');
  v_cuando    text := coalesce(to_char(new.scheduled_date::date, 'DD/MM'), '')
                   || coalesce(' a las ' || to_char(new.scheduled_time::time, 'HH24:MI'), '');
  v_data      jsonb := jsonb_build_object('scheduled_interview_id', new.id,
                                          'meeting_url', new.meeting_url);
begin
  -- Respuesta del candidato → aviso a la empresa.
  if auth.uid() is not distinct from new.candidate_id
     and new.status is distinct from old.status then
    perform public.insertar_aviso(
      new.company_id,
      'interview_response',
      case new.status
        when 'confirmed' then v_candidato || ' confirmó la entrevista'
        when 'reschedule_requested' then v_candidato || ' pidió otro horario'
        else v_candidato || ' canceló la entrevista'
      end,
      case new.status
        when 'reschedule_requested' then
          'Entrevista del ' || v_cuando || '.'
          || coalesce(' Mensaje: "' || nullif(btrim(new.candidate_note), '') || '"', '')
        else 'Entrevista del ' || v_cuando || '.'
      end,
      v_candidato,
      v_data
    );
  end if;

  -- Cambio de la empresa → aviso al candidato.
  if auth.uid() is not distinct from new.company_id then
    if new.status = 'cancelled' and old.status <> 'cancelled' then
      perform public.insertar_aviso(
        new.candidate_id, 'interview_cancelled',
        'Se canceló tu entrevista',
        v_empresa || ' canceló la entrevista del ' || v_cuando || '.',
        v_empresa, v_data);
    elsif new.scheduled_date is distinct from old.scheduled_date
       or new.scheduled_time is distinct from old.scheduled_time then
      perform public.insertar_aviso(
        new.candidate_id, 'interview_scheduled',
        'Cambió el horario de tu entrevista',
        v_empresa || ' la movió al ' || v_cuando || '. Confirmá si podés.',
        v_empresa, v_data);
    end if;
  end if;

  return new;
end;
$$;
alter function public.notify_scheduled_interview_update() owner to postgres;
revoke all on function public.notify_scheduled_interview_update() from public, anon, authenticated;

drop trigger if exists trg_notify_scheduled_interview_update on public.scheduled_interviews;
create trigger trg_notify_scheduled_interview_update
  after update on public.scheduled_interviews
  for each row execute function public.notify_scheduled_interview_update();

-- Recordatorio: corre cada 10 minutos y avisa a los dos ~1 hora antes.
create or replace function public.enviar_recordatorios_entrevista()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r record;
  n integer := 0;
begin
  for r in
    select si.*
      from public.scheduled_interviews si
     where si.reminder_sent_at is null
       and si.status in ('pending','confirmed')
       and si.scheduled_at is not null
       and si.scheduled_at > now()
       and si.scheduled_at <= now() + interval '65 minutes'
     for update skip locked
  loop
    perform public.insertar_aviso(
      r.candidate_id, 'interview_reminder',
      'Tu entrevista empieza en menos de una hora',
      'Con ' || public.nombre_para_aviso(r.company_id, 'la empresa')
        || '. Entrá desde este aviso cuando sea la hora.',
      public.nombre_para_aviso(r.company_id, 'Mploya'),
      jsonb_build_object('scheduled_interview_id', r.id, 'meeting_url', r.meeting_url));
    perform public.insertar_aviso(
      r.company_id, 'interview_reminder',
      'Tu entrevista empieza en menos de una hora',
      'Con ' || public.nombre_para_aviso(r.candidate_id, 'el candidato') || '.',
      'Mploya',
      jsonb_build_object('scheduled_interview_id', r.id, 'meeting_url', r.meeting_url));
    update public.scheduled_interviews set reminder_sent_at = now() where id = r.id;
    n := n + 1;
  end loop;
  return n;
end;
$$;
alter function public.enviar_recordatorios_entrevista() owner to postgres;
revoke all on function public.enviar_recordatorios_entrevista() from public, anon, authenticated;
grant execute on function public.enviar_recordatorios_entrevista() to service_role;

create extension if not exists pg_cron;

do $$
begin
  perform cron.unschedule(jobid) from cron.job where jobname = 'mploya-recordatorio-entrevistas';
  perform cron.schedule('mploya-recordatorio-entrevistas', '*/10 * * * *',
                        'select public.enviar_recordatorios_entrevista()');
end $$;


-- ----------------------------------------------------------------------------
-- 2) Ubicación de la cuenta (la usa el Mapa de Empresa como centro)
-- ----------------------------------------------------------------------------
create or replace function public.set_my_location(
  p_latitude double precision,
  p_longitude double precision
)
returns void
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'set_my_location: sin sesión' using errcode = '28000';
  end if;
  if p_latitude is null or p_longitude is null
     or p_latitude < -90 or p_latitude > 90
     or p_longitude < -180 or p_longitude > 180 then
    raise exception 'set_my_location: ubicación inválida' using errcode = '22023';
  end if;

  update public.users
     set latitude = p_latitude, longitude = p_longitude
   where id = v_actor;

  -- La columna geográfica es opcional: si PostGIS no responde, igual queda
  -- guardada la latitud y longitud.
  begin
    update public.users
       set location = st_setsrid(st_makepoint(p_longitude, p_latitude), 4326)::geography
     where id = v_actor;
  exception when others then
    null;
  end;
end;
$$;
alter function public.set_my_location(double precision, double precision) owner to postgres;
revoke all on function public.set_my_location(double precision, double precision)
  from public, anon, authenticated, service_role;
grant execute on function public.set_my_location(double precision, double precision)
  to authenticated;


-- ----------------------------------------------------------------------------
-- 3) job_views (NUEVA): vistas de cada vacante
-- ----------------------------------------------------------------------------
create table if not exists public.job_views (
  job_id    uuid not null references public.jobs(id) on delete cascade,
  viewer_id uuid not null references public.users(id) on delete cascade,
  dia       date not null default current_date,
  viewed_at timestamptz not null default now(),
  primary key (job_id, viewer_id, dia)
);

create index if not exists job_views_job_dia_idx on public.job_views (job_id, dia);

alter table public.job_views enable row level security;
-- Sin policies para authenticated: se escribe y se lee solo por las dos
-- funciones de abajo (nadie ve quién miró qué).
revoke all on public.job_views from anon, authenticated;
grant select, insert, update, delete on public.job_views to service_role;

create or replace function public.registrar_vista_vacante(p_job_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null or p_job_id is null then return; end if;
  -- La empresa mirando su propia vacante no cuenta.
  if exists (select 1 from public.jobs j where j.id = p_job_id and j.company_id = v_actor) then
    return;
  end if;
  insert into public.job_views (job_id, viewer_id)
  values (p_job_id, v_actor)
  on conflict do nothing;
end;
$$;
alter function public.registrar_vista_vacante(uuid) owner to postgres;
revoke all on function public.registrar_vista_vacante(uuid) from public, anon, authenticated, service_role;
grant execute on function public.registrar_vista_vacante(uuid) to authenticated;

create or replace function public.vistas_de_mis_vacantes(p_desde timestamptz default null)
returns table (job_id uuid, vistas bigint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select v.job_id, count(*)::bigint
    from public.job_views v
    join public.jobs j on j.id = v.job_id
   where j.company_id = auth.uid()
     and (p_desde is null or v.viewed_at >= p_desde)
   group by v.job_id;
$$;
alter function public.vistas_de_mis_vacantes(timestamptz) owner to postgres;
revoke all on function public.vistas_de_mis_vacantes(timestamptz) from public, anon, authenticated, service_role;
grant execute on function public.vistas_de_mis_vacantes(timestamptz) to authenticated;


-- ----------------------------------------------------------------------------
-- 4) job_offers: contrato en PDF y monedas de la región
-- ----------------------------------------------------------------------------
alter table public.job_offers add column if not exists contract_path        text;
alter table public.job_offers add column if not exists contract_accepted_at timestamptz;

alter table public.job_offers drop constraint if exists job_offers_salary_currency_check;
alter table public.job_offers add constraint job_offers_salary_currency_check
  check (salary_currency is null or salary_currency in ('ARS','USD','PYG','BRL'));

-- Bucket privado para los contratos (solo PDF, hasta 10 MB).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('contratos', 'contratos', false, 10485760, array['application/pdf'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- La empresa sube y borra en su carpeta (<id de la empresa>/...).
drop policy if exists contratos_empresa_subir on storage.objects;
create policy contratos_empresa_subir on storage.objects
  for insert to authenticated
  with check (bucket_id = 'contratos'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists contratos_empresa_borrar on storage.objects;
create policy contratos_empresa_borrar on storage.objects
  for delete to authenticated
  using (bucket_id = 'contratos'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- Leen: la empresa dueña y el candidato de una oferta ya enviada.
drop policy if exists contratos_leer on storage.objects;
create policy contratos_leer on storage.objects
  for select to authenticated
  using (
    bucket_id = 'contratos'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.job_offers o
         where o.contract_path = storage.objects.name
           and o.candidate_id = auth.uid()
           and o.status <> 'draft'
      )
    )
  );

-- Adjuntar o sacar el contrato de una oferta propia.
create or replace function public.set_job_offer_contract(p_offer_id uuid, p_path text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_actor uuid := auth.uid();
  v_estado text;
begin
  if v_actor is null then
    raise exception 'set_job_offer_contract: sin sesión' using errcode = '28000';
  end if;
  select o.status into v_estado
    from public.job_offers o
   where o.id = p_offer_id and o.company_id = v_actor
   for update;
  if not found then
    raise exception 'set_job_offer_contract: la oferta no existe o no es tuya'
      using errcode = '42501';
  end if;
  if v_estado in ('accepted','declined','withdrawn','expired') then
    raise exception 'set_job_offer_contract: la oferta ya está cerrada'
      using errcode = '22023';
  end if;
  if p_path is not null and split_part(p_path, '/', 1) <> v_actor::text then
    raise exception 'set_job_offer_contract: ruta inválida' using errcode = '22023';
  end if;
  update public.job_offers
     set contract_path = p_path, updated_at = now()
   where id = p_offer_id;
end;
$$;
alter function public.set_job_offer_contract(uuid, text) owner to postgres;
revoke all on function public.set_job_offer_contract(uuid, text) from public, anon, authenticated, service_role;
grant execute on function public.set_job_offer_contract(uuid, text) to authenticated;

-- Cuando el candidato acepta una oferta con contrato, queda la fecha.
create or replace function public.job_offers_contrato_aceptado()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status = 'accepted' and old.status is distinct from 'accepted'
     and new.contract_path is not null then
    new.contract_accepted_at := now();
  end if;
  return new;
end;
$$;
alter function public.job_offers_contrato_aceptado() owner to postgres;
revoke all on function public.job_offers_contrato_aceptado() from public, anon, authenticated;

drop trigger if exists trg_job_offers_contrato_aceptado on public.job_offers;
create trigger trg_job_offers_contrato_aceptado
  before update on public.job_offers
  for each row execute function public.job_offers_contrato_aceptado();


notify pgrst, 'reload schema';

commit;
