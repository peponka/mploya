-- ============================================================================
-- 056 — "Eliminar cuenta" desde la app
-- ============================================================================
-- Google Play exige que la persona pueda borrar su cuenta desde la app. Hasta
-- ahora AuthService.deleteAccount() devolvía "servicio no disponible".
--
-- delete_my_account() borra SOLO la cuenta de quien la llama (auth.uid()):
--   1. Intenta el borrado completo: la fila de public.users (con todo lo que
--      cuelga en cascada) y el usuario de autenticación.
--   2. Si alguna tabla lo impide a propósito (por ejemplo el registro de
--      desbloqueos candidate_unlock_ledger, que es ON DELETE RESTRICT), no
--      falla: anonimiza el perfil (sin nombre real, video, foto ni datos de
--      contacto) y bloquea el acceso de forma permanente.
--
-- Los archivos del bucket "videos" los borra la app antes de llamar a esta
-- función, por la API de Storage (Supabase no permite borrarlos desde SQL).
-- ============================================================================

create or replace function public.delete_my_account()
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'delete_my_account: sesion no disponible'
      using errcode = '28000';
  end if;

  -- 1) Borrado completo.
  begin
    delete from public.users where id = v_uid;
    delete from auth.users where id = v_uid;
    return 'deleted';
  exception when foreign_key_violation then
    null; -- sigue con la anonimización
  end;

  -- 2) Anonimizar el perfil. Primero lo esencial (nombre, video, foto,
  --    correo); después el resto, cada parte por separado para que una
  --    columna con restricción no impida lo demás.
  update public.users
  set name = 'Cuenta eliminada',
      video_url = null,
      avatar_url = null,
      banner_url = null,
      headline = null,
      about = null,
      open_to_work = false,
      is_hiring = false
  where id = v_uid;

  begin
    update public.users
    set email = 'eliminada+' || v_uid::text || '@mploya.invalid'
    where id = v_uid;
  exception when others then null;
  end;

  begin
    update public.users
    set transcript_url = null,
        ai_transcript_json = null,
        location = null,
        city = null,
        latitude = null,
        longitude = null,
        company = null,
        salary_expectation = null
    where id = v_uid;
  exception when others then null;
  end;

  begin
    update public.users
    set skills = null, experience = null, education = null, tags = null
    where id = v_uid;
  exception when others then null;
  end;

  -- 3) Cerrar el acceso: borrar el usuario de autenticación o, si tampoco se
  --    puede, bloquearlo para siempre.
  begin
    delete from auth.users where id = v_uid;
  exception when others then
    update auth.users
    set banned_until = 'infinity'::timestamptz
    where id = v_uid;
  end;

  return 'anonymized';
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

comment on function public.delete_my_account() is
  'Borra (o anonimiza y bloquea) la cuenta del usuario autenticado. Solo afecta a auth.uid().';

notify pgrst, 'reload schema';
