-- 065 — Avisos de ofertas de trabajo (30/11/2026)
--
-- Hasta ahora, cuando una empresa mandaba una oferta, al candidato no le
-- llegaba ningún aviso, y a la empresa tampoco cuando el candidato respondía.
-- Este trigger crea esos avisos en public.notifications:
--
--   * Al candidato (tipo 'offer_received'): oferta nueva, oferta modificada
--     (nueva versión) o oferta retirada.
--   * A la empresa (tipo 'offer_response'): el candidato aceptó, rechazó o
--     pidió cambios.
--
-- No crea tablas: no hacen falta grants nuevos. Usa los helpers de la 063
-- (nombre_para_aviso, insertar_aviso), que ya son security definer.
--
-- Al final avisa una sola vez de las ofertas que hoy están enviadas y sin
-- aviso, para que el candidato las vea sin que la empresa tenga que
-- reenviarlas.
--
-- Cómo correrlo: SQL Editor de Supabase → pegar todo → Run.

begin;

create or replace function public.notify_job_offer()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_empresa   text := public.nombre_para_aviso(new.company_id, 'La empresa');
  v_candidato text := public.nombre_para_aviso(new.candidate_id, 'El candidato');
  v_vacante   text;
  v_data      jsonb;
  v_nueva     boolean;
begin
  select nullif(btrim(j.title::text), '') into v_vacante
    from public.jobs j where j.id = new.job_id;
  v_vacante := coalesce(v_vacante, 'la vacante');

  v_data := jsonb_build_object(
    'job_offer_id',   new.id,
    'application_id', new.application_id,
    'vacante',        v_vacante,
    'candidato',      v_candidato
  );

  -- Oferta enviada al candidato: recién creada como enviada, pasó de
  -- borrador a enviada, o la empresa mandó una versión nueva.
  v_nueva := new.status = 'sent' and (
       tg_op = 'INSERT'
    or old.status is distinct from 'sent'
    or new.version is distinct from old.version
  );

  if v_nueva then
    perform public.insertar_aviso(
      new.candidate_id,
      'offer_received',
      case when tg_op = 'UPDATE' and old.status <> 'draft'
           then v_empresa || ' actualizó su oferta'
           else v_empresa || ' te hizo una oferta' end,
      'Para ' || v_vacante
        || case when new.contract_path is not null
                then '. Incluye el contrato para que lo leas.' else '.' end,
      v_empresa,
      v_data
    );
    return new;
  end if;

  if tg_op <> 'UPDATE' or new.status is not distinct from old.status then
    return new;
  end if;

  -- La empresa retiró la oferta → aviso al candidato.
  if new.status = 'withdrawn' then
    perform public.insertar_aviso(
      new.candidate_id,
      'offer_received',
      v_empresa || ' retiró su oferta',
      'La oferta para ' || v_vacante || ' ya no está vigente.',
      v_empresa,
      v_data
    );
    return new;
  end if;

  -- Respuesta del candidato → aviso a la empresa.
  if new.status in ('accepted', 'declined', 'changes_requested') then
    perform public.insertar_aviso(
      new.company_id,
      'offer_response',
      case new.status
        when 'accepted' then v_candidato || ' aceptó tu oferta'
        when 'declined' then v_candidato || ' rechazó tu oferta'
        else v_candidato || ' pidió cambios en tu oferta'
      end,
      'Para ' || v_vacante
        || case when new.status = 'accepted' and new.contract_path is not null
                then '. Confirmó que leyó el contrato.' else '.' end,
      v_candidato,
      v_data
    );
  end if;

  return new;
end;
$$;
alter function public.notify_job_offer() owner to postgres;
revoke all on function public.notify_job_offer() from public, anon, authenticated;

drop trigger if exists trg_notify_job_offer on public.job_offers;
create trigger trg_notify_job_offer
  after insert or update on public.job_offers
  for each row execute function public.notify_job_offer();

-- Una sola vez: ofertas enviadas hoy pendientes y sin aviso.
do $$
declare
  o record;
  v_empresa text;
  v_vacante text;
begin
  for o in
    select jo.* from public.job_offers jo
     where jo.status in ('sent', 'viewed')
       and (jo.expires_at is null or jo.expires_at > now())
       and not exists (
         select 1 from public.notifications n
          where n.user_id = jo.candidate_id
            and n.type = 'offer_received'
            and n.data->>'job_offer_id' = jo.id::text)
  loop
    v_empresa := public.nombre_para_aviso(o.company_id, 'La empresa');
    select coalesce(nullif(btrim(j.title::text), ''), 'la vacante')
      into v_vacante from public.jobs j where j.id = o.job_id;
    v_vacante := coalesce(v_vacante, 'la vacante');
    perform public.insertar_aviso(
      o.candidate_id,
      'offer_received',
      v_empresa || ' te hizo una oferta',
      'Para ' || v_vacante
        || case when o.contract_path is not null
                then '. Incluye el contrato para que lo leas.' else '.' end,
      v_empresa,
      jsonb_build_object(
        'job_offer_id',   o.id,
        'application_id', o.application_id,
        'vacante',        v_vacante,
        'candidato',      public.nombre_para_aviso(o.candidate_id, 'El candidato'))
    );
  end loop;
end $$;

commit;
