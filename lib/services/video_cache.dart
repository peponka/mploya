import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:video_player/video_player.dart';

/// Caché de videos en el celular (3/12/2026, Pedro).
///
/// Supabase cobra (y el plan gratis limita a 5 GB/mes) cada vez que se
/// descarga un video. El reproductor de Android no guarda nada: volver a pasar
/// por un video lo bajaba entero de nuevo. Acá cada video se baja UNA vez y
/// después se reproduce desde el teléfono.
///
/// En la web no hace falta: el navegador ya cachea (los archivos se suben con
/// Cache-Control de un año).
class VideoCache {
  VideoCache._();

  static final CacheManager _mgr = CacheManager(
    Config(
      'mployaVideos',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 80, // ~2 MB cada uno: ~160 MB como máximo
    ),
  );

  /// Videos que vale la pena guardar: los nuestros (Supabase Storage).
  static bool _cacheable(String url) =>
      !kIsWeb &&
      url.startsWith('https://') &&
      url.contains('/storage/v1/object/');

  /// Crea el controller del video: desde el archivo guardado si existe; si
  /// no, lo baja una vez y lo guarda. Si algo falla, cae al streaming normal.
  ///
  /// [sigueQueriendo]: si se pasa, antes de bajar un video nuevo se espera un
  /// instante y se pregunta si todavía hace falta. Así, al pasar rápido por el
  /// feed no se bajan enteros los videos que la persona salteó.
  /// Videos cuyo archivo guardado se trabó: van siempre por internet.
  static final Set<String> _soloRed = {};

  /// Borra el archivo guardado de [url] y la próxima vez lo reproduce por
  /// internet (7/12/2026: archivos cortados dejaban el video congelado).
  static Future<void> descartar(String url) async {
    _soloRed.add(url);
    try {
      await _mgr.removeFile(url);
    } catch (_) {}
  }

  static Future<VideoPlayerController> controlador(String url,
      {bool Function()? sigueQueriendo}) async {
    if (!_cacheable(url) || _soloRed.contains(url)) {
      return VideoPlayerController.networkUrl(Uri.parse(url));
    }
    try {
      final enCache = await _mgr.getFileFromCache(url);
      if (enCache != null && await enCache.file.exists()) {
        return VideoPlayerController.file(enCache.file);
      }
      if (sigueQueriendo != null) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!sigueQueriendo()) throw const VideoDescartado();
      }
      final archivo = await _mgr
          .getSingleFile(url)
          .timeout(const Duration(seconds: 45));
      return VideoPlayerController.file(archivo);
    } on VideoDescartado {
      rethrow;
    } catch (e) {
      debugPrint('VideoCache: $e — se reproduce por streaming');
      return VideoPlayerController.networkUrl(Uri.parse(url));
    }
  }

  /// Inicializa el controller. Si el archivo guardado no se puede abrir
  /// (descarga cortada, formato raro), lo descarta y reproduce por internet:
  /// así un archivo malo nunca deja el video en "Error de reproducción".
  /// Devuelve el controller que quedó andando (puede ser otro).
  static Future<VideoPlayerController> inicializar(
      VideoPlayerController c, String url) async {
    try {
      await c.initialize();
      return c;
    } catch (e) {
      if (c.dataSourceType != DataSourceType.file) rethrow;
      debugPrint('VideoCache: archivo guardado inválido ($e), por internet');
      await c.dispose();
      try {
        await _mgr.removeFile(url);
      } catch (_) {}
      final red = VideoPlayerController.networkUrl(Uri.parse(url));
      await red.initialize();
      return red;
    }
  }

  /// Borra los videos guardados (por ejemplo, al cerrar sesión).
  static Future<void> limpiar() => _mgr.emptyCache();
}

/// El video ya no hacía falta (la persona pasó de largo).
class VideoDescartado implements Exception {
  const VideoDescartado();
}
