-- ============================================================================
-- 062 — Empresa: sueldo ordenado, entrevistas agendadas, notas internas y
--       respuestas guardadas
-- ============================================================================
-- Revisión de Empresa del 29/11/2026. Lo que ya existía y NO se toca acá:
--   · historial de etapas (050), ofertas (051), denuncias y bloqueos (057).
--
-- Qué hace este archivo:
--   1) jobs: sueldo mínimo/máximo, moneda y período, y tipo de contrato
--      separado de la jornada. `salary_range` (texto) se sigue llenando desde
--      la app, así las pantallas que ya lo muestran no cambian.
--   2) scheduled_interviews: la empresa puede agendar una entrevista desde el
--      pipeline sin pasar por un "turno" previo. Se avisa al candidato.
--   3) candidate_notes: notas internas por candidato, solo de la empresa.
--   4) saved_replies (NUEVA): respuestas guardadas para los mensajes.
--
-- Regla del proyecto (CLAUDE.md): RLS + grants explícitos y mínimos en el
-- mismo archivo. Nada de escritura para anon. Idempotente: se puede correr de
-- nuevo sin romper nada.
--
-- Cómo correrlo: Supabase → SQL Editor → pegar todo → Run.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1) jobs: sueldo ordenado y tipo de contrato
-- ----------------------------------------------------------------------------
alter table public.jobs add column if not exists salary_min      numeric(14,2);
alter table public.jobs add column if not exists salary_max      numeric(14,2);
alter table public.jobs add column if not exists salary_currency text;
alter table public.jobs add column if not exists salary_period   text;
alter table public.jobs add column if not exists contract_type   text;

alter table public.jobs drop constraint if exists jobs_salary_currency_chk;
alter table public.jobs add  constraint jobs_salary_currency_chk
  check (salary_currency is null or salary_currency in ('PYG','USD','ARS','BRL'));

alter table public.jobs drop constraint if exists jobs_salary_period_chk;
alter table public.jobs add  constraint jobs_salary_period_chk
  check (salary_period is null or salary_period in ('mes','hora','año'));

alter table public.jobs drop constraint if exists jobs_salary_rango_chk;
alter table public.jobs add  constraint jobs_salary_rango_chk
  check (
    (salary_min is null or salary_min >= 0)
    and (salary_max is null or salary_max >= 0)
    and (salary_min is null or salary_max is null or salary_min <= salary_max)
  );

alter table public.jobs drop constraint if exists jobs_contract_type_chk;
alter table public.jobs add  constraint jobs_contract_type_chk
  check (contract_type is null or length(btrim(contract_type)) between 1 and 60);

-- La tabla ya existía: sus grants y policies no cambian. Por si tiene grants
-- por columna, se abren solo las columnas nuevas a quien ya puede editar
-- (la policy de jobs sigue limitando a la empresa dueña).
grant select (salary_min, salary_max, salary_currency, salary_period, contract_type)
  on public.jobs to authenticated;
grant update (salary_min, salary_max, salary_currency, salary_period, contract_type)
  on public.jobs to authenticated;


-- ----------------------------------------------------------------------------
-- 2) scheduled_interviews: agendar desde el pipeline
-- ----------------------------------------------------------------------------
alter table public.scheduled_interviews alter column slot_id drop not null;
alter table public.scheduled_interviews
  add column if not exists application_id uuid
    references public.job_applications(id) on delete set null;
alter table public.scheduled_interviews
  add column if not exists job_id uuid
    references public.jobs(id) on delete set null;

create index if not exists scheduled_interviews_company_idx
  on public.scheduled_interviews (company_id, scheduled_date);
create index if not exists scheduled_interviews_candidate_idx
  on public.scheduled_interviews (candidate_id, scheduled_date);

alter table public.scheduled_interviews enable row level security;

-- Se reemplazan las policies anteriores (venían de la etapa Lovable y no
-- están en el repo) por unas explícitas.
do $$
declare p record;
begin
  for p in select policyname from pg_policies
            where schemaname = 'public' and tablename = 'scheduled_interviews'
  loop
    execute format('drop policy %I on public.scheduled_interviews', p.policyname);
  end loop;
end $$;

-- La empresa maneja sus entrevistas.
create policy si_empresa_todo on public.scheduled_interviews
  for all to authenticated
  using (company_id = auth.uid())
  with check (company_id = auth.uid());

-- El candidato ve las suyas.
create policy si_candidato_ver on public.scheduled_interviews
  for select to authenticated
  using (candidate_id = auth.uid());

-- El candidato puede reservar un turno que la empresa publicó (flujo viejo).
create policy si_candidato_reservar on public.scheduled_interviews
  for insert to authenticated
  with check (candidate_id = auth.uid() and slot_id is not null);

-- El candidato puede cancelar la suya (la app solo cambia `status`).
create policy si_candidato_cancelar on public.scheduled_interviews
  for update to authenticated
  using (candidate_id = auth.uid())
  with check (candidate_id = auth.uid() and status in ('confirmed','cancelled'));

revoke all on public.scheduled_interviews from anon;
grant select, insert, update, delete on public.scheduled_interviews to authenticated;
grant select, insert, update, delete on public.scheduled_interviews to service_role;

-- Aviso al candidato cuando la empresa le agenda una entrevista.
create or replace function public.notify_scheduled_interview()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_empresa text;
  v_cuando  text;
begin
  -- Solo cuando la agenda la empresa (no cuando el candidato reserva).
  if auth.uid() is distinct from new.company_id then
    return new;
  end if;

  select coalesce(nullif(btrim(u.company::text), ''),
                  nullif(btrim(u.name::text), ''),
                  'Una empresa')
    into v_empresa
    from public.users u where u.id = new.company_id;

  v_cuando := coalesce(to_char(new.scheduled_date::date, 'DD/MM'), '')
           || coalesce(' a las ' || to_char(new.scheduled_time::time, 'HH24:MI'), '');

  begin
    insert into public.notifications (user_id, type, title, body, sender_name, is_read, data)
    values (
      new.candidate_id,
      'interview_scheduled',
      'Te invitaron a una entrevista',
      coalesce(v_empresa, 'Una empresa') || ' te propone una videollamada el '
        || v_cuando || '.',
      coalesce(v_empresa, 'Una empresa'),
      false,
      jsonb_build_object('scheduled_interview_id', new.id,
                         'meeting_url', new.meeting_url)
    );
  exception when check_violation then
    -- Si la tabla restringe los tipos, se avisa igual como alerta genérica.
    insert into public.notifications (user_id, type, title, body, sender_name, is_read)
    values (
      new.candidate_id, 'jobAlert', 'Te invitaron a una entrevista',
      coalesce(v_empresa, 'Una empresa') || ' te propone una videollamada el '
        || v_cuando || '.',
      coalesce(v_empresa, 'Una empresa'), false
    );
  end;

  return new;
end;
$$;

alter function public.notify_scheduled_interview() owner to postgres;
revoke all on function public.notify_scheduled_interview() from public, anon, authenticated;

drop trigger if exists trg_notify_scheduled_interview on public.scheduled_interviews;
create trigger trg_notify_scheduled_interview
  after insert on public.scheduled_interviews
  for each row execute function public.notify_scheduled_interview();


-- ----------------------------------------------------------------------------
-- 3) candidate_notes: notas internas (solo las ve la empresa que las escribe)
-- ----------------------------------------------------------------------------
create table if not exists public.candidate_notes (
  id           uuid primary key default gen_random_uuid(),
  company_id   uuid not null references public.users(id) on delete cascade,
  author_id    uuid references public.users(id) on delete set null,
  candidate_id uuid not null references public.users(id) on delete cascade,
  body         text not null,
  created_at   timestamptz not null default now()
);

alter table public.candidate_notes alter column company_id set default auth.uid();
alter table public.candidate_notes alter column author_id  set default auth.uid();

alter table public.candidate_notes drop constraint if exists candidate_notes_body_chk;
alter table public.candidate_notes add  constraint candidate_notes_body_chk
  check (length(btrim(body)) between 1 and 2000) not valid;

create index if not exists candidate_notes_empresa_candidato_idx
  on public.candidate_notes (company_id, candidate_id, created_at desc);

alter table public.candidate_notes enable row level security;

do $$
declare p record;
begin
  for p in select policyname from pg_policies
            where schemaname = 'public' and tablename = 'candidate_notes'
  loop
    execute format('drop policy %I on public.candidate_notes', p.policyname);
  end loop;
end $$;

create policy cn_empresa_todo on public.candidate_notes
  for all to authenticated
  using (company_id = auth.uid())
  with check (company_id = auth.uid() and author_id = auth.uid());

revoke all on public.candidate_notes from anon;
grant select, insert, update, delete on public.candidate_notes to authenticated;
grant select, insert, update, delete on public.candidate_notes to service_role;


-- ----------------------------------------------------------------------------
-- 4) saved_replies: respuestas guardadas para los mensajes (NUEVA)
-- ----------------------------------------------------------------------------
create table if not exists public.saved_replies (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null default auth.uid()
               references public.users(id) on delete cascade,
  title      text not null check (length(btrim(title)) between 1 and 60),
  body       text not null check (length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists saved_replies_owner_idx
  on public.saved_replies (owner_id, created_at);

alter table public.saved_replies enable row level security;

drop policy if exists sr_propias on public.saved_replies;
create policy sr_propias on public.saved_replies
  for all to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

-- Tope: 50 respuestas por persona.
create or replace function public.saved_replies_tope()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if (select count(*) from public.saved_replies where owner_id = new.owner_id) >= 50 then
    raise exception 'Llegaste al máximo de 50 respuestas guardadas'
      using errcode = '22023';
  end if;
  return new;
end;
$$;
alter function public.saved_replies_tope() owner to postgres;
revoke all on function public.saved_replies_tope() from public, anon, authenticated;

drop trigger if exists trg_saved_replies_tope on public.saved_replies;
create trigger trg_saved_replies_tope
  before insert on public.saved_replies
  for each row execute function public.saved_replies_tope();

revoke all on public.saved_replies from anon;
grant select, insert, update, delete on public.saved_replies to authenticated;
grant select, insert, update, delete on public.saved_replies to service_role;


notify pgrst, 'reload schema';

commit;
