-- 059: dos triggers seguían escribiendo en columnas viejas de notifications
-- (description, actor_id) que ya no existen. Resultado: fallaba toda la
-- operación que los dispara.
--   * profile_unlocks  -> on_profile_unlock_notify: nadie podía desbloquear
--     un perfil confidencial ("No pudimos desbloquear").
--   * pitch_likes      -> notify_pitch_like: fallaba el like al video-pitch.
-- Se reescriben con las columnas actuales: title, body, sender_name.
-- No se crean tablas: no hacen falta grants nuevos.

CREATE OR REPLACE FUNCTION public.on_profile_unlock_notify()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_empresa TEXT;
BEGIN
  UPDATE public.ghost_applications g
     SET is_unlocked = TRUE,
         unlocked_at = COALESCE(g.unlocked_at, NEW.unlocked_at, now()),
         unlocked_by = NEW.company_id
    FROM public.jobs j
   WHERE j.id = g.job_id
     AND j.company_id = NEW.company_id
     AND g.candidate_id = NEW.candidate_id;

  v_empresa := (
    SELECT COALESCE(NULLIF(btrim(u.company::TEXT), ''),
                    NULLIF(btrim(u.name::TEXT), ''),
                    'Una empresa')
      FROM public.users u
     WHERE u.id = NEW.company_id
  );

  INSERT INTO public.notifications (user_id, type, title, body, sender_name, is_read)
  VALUES (
    NEW.candidate_id,
    'profileUnlocked',
    'Desbloquearon tu perfil',
    COALESCE(v_empresa, 'Una empresa')
      || ' desbloqueó tu perfil. Solo esa cuenta ve quién sos.',
    COALESCE(v_empresa, 'Una empresa'),
    false
  );

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.notify_pitch_like()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_liker_name TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT name INTO v_liker_name FROM public.users WHERE id = NEW.liker_id;
    INSERT INTO public.notifications (user_id, type, title, body, sender_name, is_read)
    VALUES (
      NEW.pitch_owner_id,
      'like',
      'Nuevo like',
      COALESCE(v_liker_name, 'Alguien') || ' le dio like a tu video-pitch',
      v_liker_name,
      false
    );
  END IF;
  RETURN NULL;
END;
$function$;
