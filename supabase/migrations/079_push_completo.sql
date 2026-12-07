-- 079 — Notificaciones push completas.
--
-- Hasta acá llegaban push solo de lo que creaba una fila en notifications
-- (postulaciones, ofertas, entrevistas) y nunca de los mensajes de chat.
-- Esta migración:
--   1. _push_enviar(): una sola función que manda el push por la Edge Function
--      send-fcm, respetando push_enabled y saltando usuarios sin dispositivo.
--   2. notify_push_on_notification(): usa _push_enviar (misma conducta, ahora
--      respeta "push desactivadas").
--   3. Mensajes de chat → push "Te escribió X". Las reacciones y respuestas a
--      historias también son mensajes, así que quedan cubiertas. Las
--      videollamadas (mensaje con prefijo 📹 CALL:) llegan como "te está llamando".
--      Anti-ráfaga: un push por conversación cada 2 minutos.
--   4. Vistas de perfil de empresas/headhunters a candidatos → notificación
--      "Una empresa vio tu perfil", como máximo una cada 24 h por persona.
--   5. Cuando la app ya no manda push por su cuenta, send-fcm solo acepta la
--      clave de servicio (ver index.ts): nadie puede mandarle push a otro
--      desde el cliente.
--
-- No crea tablas: no hacen falta grants nuevos.

-- 1) Envío único ---------------------------------------------------------------
create or replace function public._push_enviar(p_user uuid, p_title text, p_body text, p_data jsonb default '{}'::jsonb)
returns void
language plpgsql
security definer
set search_path = public, extensions, vault, pg_temp
as $$
declare
  v_ok  boolean;
  v_key text;
begin
  select coalesce(fcm_token,'') <> '' and push_enabled is not false and deleted_at is null
    into v_ok from public.users where id = p_user;
  if v_ok is not true then return; end if;
  if exists (select 1 from public.suspended_users where user_id = p_user) then return; end if;

  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'service_role_key' limit 1;
  if coalesce(v_key,'') = '' then return; end if;

  perform net.http_post(
    url     := 'https://qclipzefqndcefwwixdy.supabase.co/functions/v1/send-fcm',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' || v_key),
    body    := jsonb_build_object(
                 'target_user_id', p_user,
                 'title', left(coalesce(p_title,'Mploya'), 80),
                 'body',  left(coalesce(p_body,''), 180),
                 'data',  coalesce(p_data,'{}'::jsonb))
  );
exception when others then
  raise warning '_push_enviar falló: %', sqlerrm;
end;
$$;
alter function public._push_enviar(uuid, text, text, jsonb) owner to postgres;
revoke all on function public._push_enviar(uuid, text, text, jsonb) from public, anon, authenticated;

-- 2) Notificaciones de la app → push -------------------------------------------
create or replace function public.notify_push_on_notification()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, vault, pg_temp
as $$
begin
  perform public._push_enviar(
    new.user_id,
    coalesce(nullif(new.title,''), public.notification_title_for_type(new.type)),
    coalesce(new.body,''),
    jsonb_build_object('type', coalesce(new.type,''), 'notification_id', new.id::text));
  return new;
exception when others then
  raise warning 'notify_push_on_notification falló: %', sqlerrm;
  return new;
end;
$$;
drop trigger if exists on_notification_push on public.notifications;
create trigger on_notification_push after insert on public.notifications
  for each row execute function public.notify_push_on_notification();

-- 3) Mensajes de chat → push ---------------------------------------------------
create or replace function public.notify_push_on_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_to    uuid := new.receiver_id;
  v_texto text := btrim(coalesce(nullif(new.content,''), nullif(new.text,''), ''));
  v_tipo  text;
  v_nombre text;
  v_titulo text;
  v_cuerpo text;
begin
  if v_to is null or v_to = new.sender_id then return new; end if;

  select public.admin_tipo(u.account_type::text),
         coalesce(nullif(btrim(u.company),''), nullif(btrim(u.name),''), 'Alguien')
    into v_tipo, v_nombre
    from public.users u where u.id = new.sender_id;
  -- Un confidencial nunca expone su nombre en el push.
  if v_tipo = 'confidencial' then v_nombre := 'Un candidato confidencial'; end if;

  if v_texto like '📹 CALL:%' then
    v_titulo := '📹 Videollamada entrante';
    v_cuerpo := v_nombre || ' te está llamando. Abrí el chat para unirte.';
    perform public._push_enviar(v_to, v_titulo, v_cuerpo,
      jsonb_build_object('type','call','sender_id', new.sender_id::text));
    return new;
  end if;

  -- Anti-ráfaga: si el mismo remitente ya le escribió en los últimos 2 minutos, no repetir.
  if exists (
    select 1 from public.messages m
    where m.sender_id = new.sender_id and m.receiver_id = v_to and m.id <> new.id
      and m.created_at > now() - interval '2 minutes'
  ) then
    return new;
  end if;

  v_titulo := case when v_tipo in ('empresa','headhunter') then '💼 ' || v_nombre || ' te escribió'
                   else v_nombre || ' te escribió' end;
  v_cuerpo := case
    when coalesce(new.media_url, new.file_url) is not null and v_texto = '' then 'Te mandó un archivo'
    when v_texto = '' then 'Tenés un mensaje nuevo'
    else left(v_texto, 120) end;

  perform public._push_enviar(v_to, v_titulo, v_cuerpo,
    jsonb_build_object('type','message','sender_id', new.sender_id::text));
  return new;
exception when others then
  raise warning 'notify_push_on_message falló: %', sqlerrm;
  return new;
end;
$$;
alter function public.notify_push_on_message() owner to postgres;
revoke all on function public.notify_push_on_message() from public, anon, authenticated;
drop trigger if exists on_message_push on public.messages;
create trigger on_message_push after insert on public.messages
  for each row execute function public.notify_push_on_message();

-- 4) "Una empresa vio tu perfil" -----------------------------------------------
create or replace function public.notify_profile_view()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_viewer text; v_viewed text;
begin
  if new.viewer_id is null or new.viewer_id = new.viewed_id then return new; end if;
  select public.admin_tipo(account_type::text) into v_viewer from public.users where id = new.viewer_id;
  select public.admin_tipo(account_type::text) into v_viewed from public.users where id = new.viewed_id;
  if v_viewer not in ('empresa','headhunter') or v_viewed not in ('candidato','confidencial') then return new; end if;
  if exists (select 1 from public.notifications n where n.user_id = new.viewed_id and n.type = 'profileView'
             and n.created_at > now() - interval '24 hours') then
    return new;
  end if;
  insert into public.notifications (user_id, type, title, body, is_read)
  values (new.viewed_id, 'profileView',
          case when v_viewer = 'headhunter' then '👀 Un headhunter vio tu perfil' else '👀 Una empresa vio tu perfil' end,
          'Mirá quién está viendo tu video en Mploya.', false);
  return new;
exception when others then
  raise warning 'notify_profile_view falló: %', sqlerrm;
  return new;
end;
$$;
alter function public.notify_profile_view() owner to postgres;
revoke all on function public.notify_profile_view() from public, anon, authenticated;
drop trigger if exists on_profile_view_notify on public.profile_views;
create trigger on_profile_view_notify after insert on public.profile_views
  for each row execute function public.notify_profile_view();
