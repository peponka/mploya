-- ============================================================================
-- 064 — Link de invitado para la videollamada de una entrevista
-- ============================================================================
-- Videollamada propia de Mploya (30/11/2026). La empresa comparte el link
-- `https://app.mploya.ai/?sala=<sala>` con sus compañeros, que entran desde
-- el navegador SIN cuenta. Antes de dejarlos pasar, la web pregunta a esta
-- función si el link sigue vigente:
--   · existe una entrevista con esa sala,
--   · no está cancelada,
--   · no terminó hace más de 3 horas.
--
-- Devuelve solo lo necesario para la pantalla de entrada: nombre de la
-- empresa y horario. Nunca datos del candidato (puede ser confidencial).
--
-- No crea tablas. La función la puede llamar anon porque el invitado no tiene
-- cuenta; es de solo lectura y exige el nombre exacto de la sala (32
-- caracteres al azar en las salas nuevas).
--
-- Cómo correrlo: Supabase → SQL Editor → pegar todo → Run.
-- ============================================================================

begin;

create or replace function public.sala_invitado_info(p_sala text)
returns table (vigente boolean, empresa text, cuando timestamptz, motivo text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  r record;
begin
  if p_sala is null or length(p_sala) < 20 or p_sala !~ '^[A-Za-z0-9_-]+$' then
    return query select false, null::text, null::timestamptz, 'invalida'::text;
    return;
  end if;

  select si.status, si.scheduled_at, si.duration_minutes, si.company_id
    into r
    from public.scheduled_interviews si
   where si.meeting_url like '%?sala=' || p_sala
   order by si.created_at desc
   limit 1;

  if not found then
    return query select false, null::text, null::timestamptz, 'invalida'::text;
    return;
  end if;

  if r.status = 'cancelled' then
    return query select false, null::text, r.scheduled_at, 'cancelada'::text;
    return;
  end if;

  if r.scheduled_at is not null
     and now() > r.scheduled_at
               + make_interval(mins => coalesce(r.duration_minutes, 60))
               + interval '3 hours' then
    return query select false, null::text, r.scheduled_at, 'terminada'::text;
    return;
  end if;

  return query
    select true,
           coalesce(nullif(btrim(u.company::text), ''),
                    nullif(btrim(u.name::text), ''),
                    'la empresa'),
           r.scheduled_at,
           null::text
      from public.users u
     where u.id = r.company_id;
end;
$$;

alter function public.sala_invitado_info(text) owner to postgres;
revoke all on function public.sala_invitado_info(text) from public;
grant execute on function public.sala_invitado_info(text) to anon, authenticated, service_role;

commit;
