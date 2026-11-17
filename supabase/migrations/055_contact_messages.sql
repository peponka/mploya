-- ============================================================================
-- 055 — Mensajes del formulario de contacto de mploya.ai
-- ============================================================================
-- La portada (mploya.ai, página estática) guarda acá lo que la gente escribe
-- en "Escribinos". Se leen desde el panel de Supabase (Table Editor →
-- contact_messages). No usa ningún servicio de correo pago.
--
-- Seguridad:
--   * Es el caso de "formulario público explícito" de CLAUDE.md: anon puede
--     INSERTAR, nada más. No puede leer, editar ni borrar.
--   * La policy limita largos y formato para que no sirva de depósito
--     arbitrario. authenticated no tiene ningún permiso.
--   * La columna id es identity: no hace falta grant de secuencia.
-- ============================================================================

create table if not exists public.contact_messages (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  name        text not null,
  email       text not null,
  kind        text not null default 'otro',
  message     text not null,
  source      text not null default 'landing',
  handled     boolean not null default false
);

comment on table public.contact_messages is
  'Mensajes del formulario de contacto de mploya.ai. Solo inserta anon; se leen desde el panel.';

alter table public.contact_messages enable row level security;

drop policy if exists "contact_messages_public_insert" on public.contact_messages;

create policy "contact_messages_public_insert"
  on public.contact_messages
  for insert
  to anon
  with check (
    char_length(btrim(name)) between 2 and 120
    and char_length(email) between 5 and 200
    and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'
    and kind in ('candidato', 'empresa', 'otro')
    and char_length(btrim(message)) between 10 and 2000
    and source = 'landing'
    and handled = false
  );

-- Grants mínimos (obligatorio desde 30/10/2026).
revoke all on public.contact_messages from anon, authenticated;
grant insert (name, email, kind, message, source) on public.contact_messages to anon;
grant select, insert, update, delete on public.contact_messages to service_role;

notify pgrst, 'reload schema';
