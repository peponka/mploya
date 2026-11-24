-- ============================================================================
-- 057 — Moderación: denuncias, bloqueos y suspensión de cuentas
-- ============================================================================
-- Google Play y App Store exigen, en apps con contenido de usuarios (videos):
--   • que cualquiera pueda denunciar un video o una cuenta,
--   • que cualquiera pueda bloquear a otro usuario,
--   • que el equipo pueda ocultar contenido y suspender cuentas.
--
-- Este archivo es idempotente: se puede correr aunque alguna tabla ya exista.
-- Sigue la regla del proyecto: RLS + grants explícitos y mínimos en el mismo
-- archivo que crea cada tabla. Nada para anon.
--
-- Cómo correrlo: Supabase → SQL Editor → pegar todo → Run.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1) Denuncias: public.user_reports
-- ----------------------------------------------------------------------------
create table if not exists public.user_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.users(id) on delete cascade,
  reported_id uuid not null references public.users(id) on delete cascade,
  reason      text not null check (length(btrim(reason)) between 1 and 100),
  details     text check (details is null or length(details) <= 1000),
  status      text not null default 'pending',
  created_at  timestamptz not null default now(),
  check (reporter_id <> reported_id)
);

-- Columnas nuevas (por si la tabla ya existía con menos columnas).
alter table public.user_reports add column if not exists details text;
alter table public.user_reports add column if not exists status text not null default 'pending';
alter table public.user_reports add column if not exists content_type text not null default 'perfil';
alter table public.user_reports add column if not exists action_taken text;
alter table public.user_reports add column if not exists hidden_video_url text;
alter table public.user_reports add column if not exists resolved_by uuid references public.users(id) on delete set null;
alter table public.user_reports add column if not exists resolved_at timestamptz;

create index if not exists user_reports_status_created_idx
  on public.user_reports (status, created_at desc);
create index if not exists user_reports_reported_idx
  on public.user_reports (reported_id);

alter table public.user_reports enable row level security;

-- Quien denuncia solo puede crear su propia denuncia, siempre "pending".
drop policy if exists "user_reports insert own" on public.user_reports;
create policy "user_reports insert own" on public.user_reports
  for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and reported_id <> auth.uid()
    and status = 'pending'
  );

-- Los administradores ven y resuelven todas.
drop policy if exists "admins manage reports" on public.user_reports;
create policy "admins manage reports" on public.user_reports
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Grants: insert solo de las columnas que completa quien denuncia.
revoke all on public.user_reports from anon;
revoke insert, update, delete on public.user_reports from authenticated;
grant insert (reporter_id, reported_id, reason, details, content_type)
  on public.user_reports to authenticated;
grant select, update on public.user_reports to authenticated;   -- filtrado por la policy de admins
grant select, insert, update, delete on public.user_reports to service_role;

-- Límite anti-abuso: 20 denuncias por persona cada 24 h.
create or replace function public.user_reports_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if (
    select count(*) from public.user_reports r
    where r.reporter_id = new.reporter_id
      and r.created_at > now() - interval '24 hours'
  ) >= 20 then
    raise exception 'user_reports: demasiadas denuncias en 24 horas'
      using errcode = '54000';
  end if;
  return new;
end;
$$;
alter function public.user_reports_rate_limit() owner to postgres;
revoke all on function public.user_reports_rate_limit() from public, anon, authenticated;

drop trigger if exists trg_user_reports_rate_limit on public.user_reports;
create trigger trg_user_reports_rate_limit
before insert on public.user_reports
for each row execute function public.user_reports_rate_limit();


-- ----------------------------------------------------------------------------
-- 2) Bloqueos: public.blocked_users
-- ----------------------------------------------------------------------------
create table if not exists public.blocked_users (
  blocker_id uuid not null references public.users(id) on delete cascade,
  blocked_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

alter table public.blocked_users enable row level security;

drop policy if exists "blocked_users own select" on public.blocked_users;
create policy "blocked_users own select" on public.blocked_users
  for select to authenticated using (blocker_id = auth.uid());

drop policy if exists "blocked_users own insert" on public.blocked_users;
create policy "blocked_users own insert" on public.blocked_users
  for insert to authenticated
  with check (blocker_id = auth.uid() and blocked_id <> auth.uid());

drop policy if exists "blocked_users own delete" on public.blocked_users;
create policy "blocked_users own delete" on public.blocked_users
  for delete to authenticated using (blocker_id = auth.uid());

revoke all on public.blocked_users from anon;
grant select, insert, delete on public.blocked_users to authenticated;
grant select, insert, update, delete on public.blocked_users to service_role;


-- Un bloqueo corta los mensajes en los dos sentidos: nadie puede escribirle a
-- quien lo bloqueó, ni a quien bloqueó. (Reemplaza la policy de inserción de
-- 014_enable_all_rls.sql, que solo pedía ser el remitente.)
--
-- La consulta va en una función SECURITY DEFINER porque las policies de
-- blocked_users solo dejan ver los bloqueos propios: el remitente no podría
-- ver que el destinatario lo bloqueó. La función solo responde sí/no y solo
-- sobre la persona que llama.
create or replace function public.is_blocked_with(p_other uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.blocked_users b
    where (b.blocker_id = p_other and b.blocked_id = auth.uid())
       or (b.blocker_id = auth.uid() and b.blocked_id = p_other)
  );
$$;
alter function public.is_blocked_with(uuid) owner to postgres;
revoke all on function public.is_blocked_with(uuid) from public, anon, authenticated, service_role;
grant execute on function public.is_blocked_with(uuid) to authenticated;

do $$
begin
  if exists (select 1 from pg_tables where schemaname = 'public' and tablename = 'messages') then
    drop policy if exists "messages_insert" on public.messages;
    create policy "messages_insert" on public.messages
      for insert to authenticated
      with check (
        auth.uid() = sender_id
        and not public.is_blocked_with(receiver_id)
      );
  end if;
end $$;


-- ----------------------------------------------------------------------------
-- 3) Cuentas suspendidas: public.suspended_users
--    Tabla aparte (no una columna en users) para no tocar el trigger que
--    protege las columnas privilegiadas de users (migración 033).
-- ----------------------------------------------------------------------------
create table if not exists public.suspended_users (
  user_id      uuid primary key references public.users(id) on delete cascade,
  reason       text,
  suspended_by uuid references public.users(id) on delete set null,
  created_at   timestamptz not null default now()
);

alter table public.suspended_users enable row level security;

-- Cada persona puede ver si SU cuenta está suspendida (la app lo consulta al
-- entrar); los administradores ven todas. Nadie escribe directo: solo las
-- funciones de abajo.
drop policy if exists "suspended_users own or admin select" on public.suspended_users;
create policy "suspended_users own or admin select" on public.suspended_users
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

revoke all on public.suspended_users from anon;
revoke insert, update, delete on public.suspended_users from authenticated;
grant select on public.suspended_users to authenticated;
grant select, insert, update, delete on public.suspended_users to service_role;


-- ----------------------------------------------------------------------------
-- 4) Acciones del panel: admin_moderate / admin_unsuspend / admin_restore_video
-- ----------------------------------------------------------------------------
-- p_action:
--   'dismiss'    → la denuncia no corresponde; no se toca nada.
--   'hide_video' → se quita el video del perfil denunciado (se guarda la URL en
--                  la denuncia para poder restaurarlo).
--   'suspend'    → se quita el video y se suspende la cuenta.
create or replace function public.admin_moderate(
  p_report_id uuid,
  p_action    text,
  p_note      text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_admin  uuid := auth.uid();
  v_report public.user_reports%rowtype;
  v_video  text;
begin
  if not public.is_admin() then
    raise exception 'admin_moderate: solo administradores' using errcode = '42501';
  end if;
  if p_action not in ('dismiss', 'hide_video', 'suspend') then
    raise exception 'admin_moderate: accion invalida' using errcode = '22023';
  end if;

  select * into v_report from public.user_reports where id = p_report_id for update;
  if not found then
    raise exception 'admin_moderate: denuncia inexistente' using errcode = 'P0002';
  end if;

  if p_action in ('hide_video', 'suspend') then
    select u.video_url into v_video from public.users u where u.id = v_report.reported_id;
    update public.users set video_url = null where id = v_report.reported_id;
  end if;

  if p_action = 'suspend' then
    insert into public.suspended_users (user_id, reason, suspended_by)
    values (v_report.reported_id, coalesce(p_note, v_report.reason), v_admin)
    on conflict (user_id) do update
      set reason = excluded.reason, suspended_by = excluded.suspended_by, created_at = now();
  end if;

  update public.user_reports
     set status           = case when p_action = 'dismiss' then 'dismissed' else 'resolved' end,
         action_taken     = p_action,
         hidden_video_url = coalesce(v_video, hidden_video_url),
         resolved_by      = v_admin,
         resolved_at      = now()
   where id = p_report_id;

  -- Las demás denuncias pendientes contra la misma persona quedan resueltas
  -- con la misma acción (evita revisar diez veces el mismo video).
  if p_action in ('hide_video', 'suspend') then
    update public.user_reports
       set status = 'resolved', action_taken = p_action,
           resolved_by = v_admin, resolved_at = now()
     where reported_id = v_report.reported_id
       and status = 'pending'
       and id <> p_report_id;
  end if;

  return jsonb_build_object('ok', true, 'action', p_action);
end;
$$;
alter function public.admin_moderate(uuid, text, text) owner to postgres;
revoke all on function public.admin_moderate(uuid, text, text) from public, anon, authenticated, service_role;
grant execute on function public.admin_moderate(uuid, text, text) to authenticated;


create or replace function public.admin_unsuspend(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_unsuspend: solo administradores' using errcode = '42501';
  end if;
  delete from public.suspended_users where user_id = p_user_id;
  return jsonb_build_object('ok', true);
end;
$$;
alter function public.admin_unsuspend(uuid) owner to postgres;
revoke all on function public.admin_unsuspend(uuid) from public, anon, authenticated, service_role;
grant execute on function public.admin_unsuspend(uuid) to authenticated;


-- Devuelve el video ocultado por una denuncia (si la persona no subió otro).
create or replace function public.admin_restore_video(p_report_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_report public.user_reports%rowtype;
begin
  if not public.is_admin() then
    raise exception 'admin_restore_video: solo administradores' using errcode = '42501';
  end if;
  select * into v_report from public.user_reports where id = p_report_id;
  if not found or v_report.hidden_video_url is null then
    raise exception 'admin_restore_video: no hay video para restaurar' using errcode = 'P0002';
  end if;
  update public.users
     set video_url = v_report.hidden_video_url
   where id = v_report.reported_id
     and video_url is null;
  update public.user_reports
     set action_taken = 'restored'
   where id = p_report_id;
  return jsonb_build_object('ok', true);
end;
$$;
alter function public.admin_restore_video(uuid) owner to postgres;
revoke all on function public.admin_restore_video(uuid) from public, anon, authenticated, service_role;
grant execute on function public.admin_restore_video(uuid) to authenticated;


-- ----------------------------------------------------------------------------
-- 5) Tu cuenta como administrador (necesario para entrar al panel)
-- ----------------------------------------------------------------------------
insert into public.admin_memberships (user_id, active, reason)
select u.id, true, 'Fundador: moderación y panel de administración'
from public.users u
where u.email = 'pepeq68@gmail.com'
on conflict (user_id) do update set active = true;


-- ----------------------------------------------------------------------------
-- Verificación (opcional): debería devolver 3 filas con rls = true.
-- ----------------------------------------------------------------------------
-- select relname, relrowsecurity as rls from pg_class
-- where relnamespace = 'public'::regnamespace
--   and relname in ('user_reports', 'blocked_users', 'suspended_users');
