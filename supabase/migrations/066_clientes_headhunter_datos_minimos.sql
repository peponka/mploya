-- 066 — Clientes del headhunter con datos mínimos (1/12/2026)
--
-- Antes, para cargar un cliente había que completar 9 campos obligatorios
-- (industria, país, ciudad y 5 datos del contacto) antes de poder guardar.
-- Ahora alcanza con lo imprescindible para empezar a trabajar:
--   * nombre de la empresa (sigue NOT NULL desde la 039),
--   * nombre del contacto,
--   * un email o un teléfono del contacto (la app lo exige; acá se valida
--     con un CHECK para que no se pueda saltear).
-- El resto se completa después editando el cliente.
--
-- No crea tablas: no hacen falta grants nuevos. RLS de headhunter_clients
-- no cambia.
--
-- Cómo correrlo: SQL Editor de Supabase → pegar todo → Run.

begin;

alter table public.headhunter_clients
  alter column industry           drop not null,
  alter column country            drop not null,
  alter column city               drop not null,
  alter column contact_last_name  drop not null,
  alter column contact_role       drop not null,
  alter column contact_email      drop not null,
  alter column contact_phone      drop not null;

-- Al menos un medio de contacto. Las filas que ya existen tienen los dos
-- (eran obligatorios), así que el CHECK no rompe nada.
alter table public.headhunter_clients
  drop constraint if exists headhunter_clients_un_contacto;
alter table public.headhunter_clients
  add constraint headhunter_clients_un_contacto check (
    nullif(btrim(coalesce(contact_email, '')), '') is not null
    or nullif(btrim(coalesce(contact_phone, '')), '') is not null
  );

commit;
