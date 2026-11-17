-- ============================================================================
-- 054 — Permitir que cada persona borre SUS videos de pitch viejos
-- ============================================================================
-- Al regrabar, la app sube el video nuevo a `videos/pitches/<uid>_<ts>.<ext>`
-- y después borra el anterior (AuthService._deleteReplacedPitch). Sin esta
-- política el borrado falla en silencio y los videos viejos se acumulan en el
-- plan gratis.
--
-- Alcance mínimo: sólo DELETE, sólo bucket "videos", sólo archivos de la
-- carpeta pitches/ cuyo nombre empieza con el id de quien borra. No toca
-- tablas de `public`, así que no requiere grants nuevos.
-- ============================================================================

DROP POLICY IF EXISTS "pitches_delete_own" ON storage.objects;

CREATE POLICY "pitches_delete_own"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'videos'
    AND name LIKE 'pitches/' || auth.uid()::text || '\_%'
  );
