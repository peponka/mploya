-- 081 — Acciones clave registradas desde la base (8/12/2026).
--
-- Las acciones de negocio (postularse, publicar vacante, mandar mensaje,
-- subir video, etc.) se anotan en app_events con un trigger en cada tabla.
-- Así cuentan igual desde la web, la app nueva y las versiones viejas, sin
-- depender de que cada pantalla lo registre. La app solo manda pantallas y
-- aperturas (con la plataforma).
--
-- No crea tablas: escribe en app_events (081 no cambia sus grants).

create or replace function public._evento(p_user uuid, p_nombre text, p_meta jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = public, pg_temp as $$
  insert into public.app_events (user_id, event_type, event_name, metadata)
  select p_user, 'action', p_nombre, coalesce(p_meta, '{}'::jsonb) || jsonb_build_object('origen', 'servidor')
  where p_user is not null;
$$;
alter function public._evento(uuid, text, jsonb) owner to postgres;
revoke all on function public._evento(uuid, text, jsonb) from public, anon, authenticated;

create or replace function public.ev_trigger()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  case tg_table_name
    when 'job_applications' then perform public._evento(new.candidate_id, 'postulacion_enviada');
    when 'jobs' then perform public._evento(new.company_id, 'vacante_publicada');
    when 'messages' then
      if coalesce(new.content, new.text, '') like '📹 CALL:%' then
        perform public._evento(new.sender_id, 'videollamada_iniciada');
      else
        perform public._evento(new.sender_id, 'mensaje_enviado');
      end if;
    when 'stories' then perform public._evento(new.user_id, 'historia_publicada');
    when 'profile_views' then
      if new.viewer_id is distinct from new.viewed_id then perform public._evento(new.viewer_id, 'perfil_visto'); end if;
    when 'payment_orders' then perform public._evento(new.user_id, 'compra_iniciada', jsonb_build_object('producto', new.product_key));
    when 'company_verifications' then perform public._evento(new.company_id, 'verificacion_pedida');
    when 'scheduled_interviews' then perform public._evento(new.company_id, 'entrevista_agendada');
    when 'users' then
      if new.video_url is not null and old.video_url is null then perform public._evento(new.id, 'video_subido'); end if;
      if coalesce(old.onboarding_step, 0) < 1 and coalesce(new.onboarding_step, 0) >= 1 then perform public._evento(new.id, 'registro_rol'); end if;
      if coalesce(old.onboarding_step, 0) < 2 and coalesce(new.onboarding_step, 0) >= 2 then perform public._evento(new.id, 'perfil_guardado'); end if;
      if new.avatar_url is not null and old.avatar_url is null then perform public._evento(new.id, 'foto_subida'); end if;
    else null;
  end case;
  return new;
exception when others then
  return new; -- un evento nunca puede romper la acción del usuario
end; $$;
alter function public.ev_trigger() owner to postgres;
revoke all on function public.ev_trigger() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['job_applications','jobs','messages','stories','profile_views','payment_orders','company_verifications','scheduled_interviews'] loop
    execute format('drop trigger if exists ev_%1$s on public.%1$I', t);
    execute format('create trigger ev_%1$s after insert on public.%1$I for each row execute function public.ev_trigger()', t);
  end loop;
end $$;
drop trigger if exists ev_users on public.users;
create trigger ev_users after update of video_url, onboarding_step, avatar_url on public.users
  for each row execute function public.ev_trigger();
