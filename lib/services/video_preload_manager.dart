import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import '../models/models.dart' show resolveVideoUrl;
import 'video_cache.dart';

/// Manager singleton que pre-inicializa VideoPlayerControllers
/// para los próximos videos del feed, eliminando el spinner al hacer swipe.
///
/// Estrategia: mantiene hasta [_maxCache] controllers inicializados.
/// Cuando el usuario está en el card N, pre-carga N+1 y N+2.
/// Los controllers más de [_maxCache] posiciones atrás se disponen.
/// La app está a la vista (8/12/2026). Al minimizarla o apagar la pantalla
/// pasa a `false` y todo video se pausa: antes se seguía oyendo la voz con la
/// app en segundo plano. Lo actualiza main.dart.
final ValueNotifier<bool> appEnPrimerPlano = ValueNotifier<bool>(true);

class VideoPreloadManager {
  VideoPreloadManager._();
  static final instance = VideoPreloadManager._();

  /// Máximo de controllers en caché simultáneos.
  ///
  /// 28/11/2026: en el celular cada video cargado ocupa mucha memoria
  /// (búfer del reproductor nativo). Con 6 a la vez, la app de Android se
  /// cerraba por falta de memoria (OutOfMemoryError en ExoPlayer) a los pocos
  /// minutos de pasar videos. En el celular quedan 3 (anterior, actual y
  /// siguiente); en web se mantienen 6.
  // 3/12/2026: en web también 3 (antes 6): menos videos descargados de más.
  static final int _maxCache = 3;

  /// Cuántos videos pre-cargar adelante (1 en el celular, 2 en web).
  // 1 adelante también en la web (antes 2): cada video precargado es tráfico
  // de Supabase aunque nadie lo mire (30/11/2026).
  int _preloadAhead = 1;

  /// Ajustar la agresividad de pre-carga según el tipo de conexión.
  /// Llamar desde el feed cuando se detecte WiFi/cellular.
  ///
  /// 1/12/2026: fijo en 1 en todos lados. Cada video de más es transferencia
  /// de Supabase (el plan gratis trae 5 GB/mes y nos pasamos).
  void setPreloadAhead(int count) {
    _preloadAhead = 1;
  }

  /// Pool de controllers indexados por URL
  final Map<String, _CachedController> _cache = {};
  Object? _playingCard;
  VideoPlayerController? _playingController;

  /// Orden de URLs para saber cuáles descartar (LRU)
  final List<String> _accessOrder = [];

  /// Índice actual del feed (se actualiza desde el PageView)
  int _currentIndex = 0;

  /// Lista de URLs del feed actual (se actualiza cuando cambian los rows)
  List<String> _feedUrls = [];

  /// Actualiza la lista de URLs del feed. Llamar cuando _allRows cambie.
  void updateFeedUrls(List<String> urls, {int? currentIndex}) {
    _feedUrls = urls;
    if (currentIndex != null) _currentIndex = currentIndex;
    _preloadAround(_currentIndex);
  }

  /// Notifica que el usuario cambió a este índice.
  /// Pre-carga los próximos videos y libera los lejanos.
  void onPageChanged(int index) {
    _currentIndex = index;
    _preloadAround(index);
  }

  /// Obtiene un controller ya inicializado (o null si no está listo).
  /// Si no existe, lo crea y devuelve null (el card mostrará spinner
  /// mientras se inicializa, pero esto solo pasa en el primer card).
  VideoPlayerController? getController(String url) {
    final cached = _cache[url];
    if (cached != null && cached.isReady && cached.controller != null) {
      _touchUrl(url);
      return cached.controller;
    }
    // Si no está en caché, iniciarlo
    if (cached == null) {
      _startPreload(url);
    }
    return null;
  }

  /// Verifica si un controller está listo para reproducir.
  bool isReady(String url) {
    return _cache[url]?.isReady ?? false;
  }

  /// Verifica si la precarga de esa URL falló.
  bool hasError(String url) {
    return _cache[url]?.hasError ?? false;
  }

  /// Registra un callback para cuando el controller esté listo.
  void onReady(String url, VoidCallback callback) {
    final cached = _cache[url];
    if (cached != null) {
      if (cached.isReady || cached.hasError) {
        callback();
      } else {
        cached.onReadyCallbacks.add(callback);
      }
    } else {
      // Crear y esperar
      _startPreload(url, onReady: callback);
    }
  }

  /// Detiene todos los videos (ej: cuando se cambia de tab).
  void pauseAll() {
    _playingCard = null;
    _playingController = null;
    for (final c in _cache.values) {
      final ctrl = c.controller;
      if (c.isReady && ctrl != null && ctrl.value.isPlaying) {
        ctrl.pause();
      }
    }
  }

  /// La tarjeta visible elige el video, incluso si la lista cambió de orden.
  void playForCard(Object card, VideoPlayerController controller, double volume) {
    final previous = _playingController;
    if (previous != null && !identical(previous, controller)) {
      previous.setVolume(0);
      previous.pause();
    }
    _playingCard = card;
    _playingController = controller;
    controller.setVolume(volume);
    if (!controller.value.isPlaying) controller.play();
  }

  /// La app se fue a segundo plano: se calla todo lo que esté sonando.
  void pausarTodo() {
    _playingController?.setVolume(0);
    _playingController?.pause();
    for (final c in _cache.values) {
      final ctrl = c.controller;
      if (c.isReady && ctrl != null && ctrl.value.isPlaying) ctrl.pause();
    }
  }

  void pauseForCard(Object card) {
    if (!identical(card, _playingCard)) return;
    _playingController?.setVolume(0);
    _playingController?.pause();
    _playingCard = null;
    _playingController = null;
  }

  /// Saca un video de la caché para volver a crearlo desde cero (y por
  /// internet). Lo usa la tarjeta cuando el video quedó congelado.
  Future<void> reiniciar(String url) async {
    final resolved = resolveVideoUrl(url);
    final quitado = _cache.remove(url);
    _accessOrder.remove(url);
    if (quitado != null) {
      if (identical(quitado.controller, _playingController)) {
        _playingCard = null;
        _playingController = null;
      }
      quitado.liberar();
    }
    await VideoCache.descartar(resolved);
  }

  /// Libera todos los controllers. Llamar en dispose del feed.
  void disposeAll() {
    _playingCard = null;
    _playingController = null;
    for (final c in _cache.values) {
      c.liberar();
    }
    _cache.clear();
    _accessOrder.clear();
    _feedUrls.clear();
  }

  // ── Internals ──────────────────────────────────────────────────────────

  void _preloadAround(int index) {
    // Pre-cargar: actual + _preloadAhead videos adelante
    final toPreload = <String>[];
    for (int i = index; i <= index + _preloadAhead && i < _feedUrls.length; i++) {
      final url = _feedUrls[i];
      if (url.isNotEmpty) toPreload.add(url);
    }

    for (final url in toPreload) {
      if (!_cache.containsKey(url)) {
        _startPreload(url);
      }
    }

    // Limpiar controllers lejanos
    _evictOldEntries(toPreload);
  }

  void _startPreload(String url, {VoidCallback? onReady}) {
    if (_cache.containsKey(url)) {
      if (onReady != null) _cache[url]!.onReadyCallbacks.add(onReady);
      return;
    }

    // Cachea por la URL original, pero resuelve dominios bloqueados por CORS
    // a un asset local antes de crear el controller — mismo criterio que
    // usaba antes tiktok_reel_card.dart en su fallback (ahora unificado acá,
    // fuente única de verdad para evitar dos controllers sobre la misma URL).
    final resolved = resolveVideoUrl(url);
    final cached = _CachedController();
    if (onReady != null) cached.onReadyCallbacks.add(onReady);
    _cache[url] = cached;
    _touchUrl(url);
    // Sin esto, cada tarjeta que pedía su video sumaba un reproductor más
    // y la caché solo se limpiaba al cambiar de página.
    _evictOldEntries(_ventanaActual()..add(url));

    void avisar() {
      for (final cb in cached.onReadyCallbacks) {
        cb();
      }
      cached.onReadyCallbacks.clear();
    }

    // En el celular el video sale del archivo guardado (VideoCache) si ya se
    // bajó antes: así no se vuelve a descargar de Supabase (3/12/2026).
    final Future<VideoPlayerController> crear = resolved.startsWith('asset:')
        ? Future.value(
            VideoPlayerController.asset(resolved.replaceAll('asset:', '')))
        : VideoCache.controlador(resolved,
            sigueQueriendo: () =>
                !cached.liberado && identical(_cache[url], cached));

    crear.then((controller) async {
      if (cached.liberado || !identical(_cache[url], cached)) {
        controller.dispose(); // evicteado mientras se bajaba
        return;
      }
      cached.controller = controller;
      final listo = await VideoCache.inicializar(controller, resolved);
      cached.controller = listo;
      if (cached.liberado || !identical(_cache[url], cached)) {
        if (!identical(listo, controller)) listo.dispose();
        return;
      }
      controller = listo;
      controller.setLooping(true);
      cached.isReady = true;
      avisar();
    }).catchError((Object e) {
      if (e is VideoDescartado) return; // se pasó de largo: no es un error
      debugPrint('⚠️ Preload error for $url: $e');
      cached.hasError = true;
      // Avisar a quien esté esperando este controller — si no, onReady()
      // se queda colgado para siempre (spinner infinito) cuando la carga
      // falla en vez de solo tardar.
      avisar();
    });
  }

  /// URLs que conviene conservar: la actual y las que se precargan adelante.
  List<String> _ventanaActual() {
    final out = <String>[];
    for (int i = _currentIndex;
        i <= _currentIndex + _preloadAhead && i < _feedUrls.length;
        i++) {
      if (i >= 0 && _feedUrls[i].isNotEmpty) out.add(_feedUrls[i]);
    }
    return out;
  }

  void _touchUrl(String url) {
    _accessOrder.remove(url);
    _accessOrder.add(url);
  }

  void _evictOldEntries(List<String> keepUrls) {
    while (_cache.length > _maxCache) {
      // Encontrar el más antiguo que no esté en keepUrls
      String? toRemove;
      for (final url in _accessOrder) {
        if (!keepUrls.contains(url) &&
            (_playingController == null ||
                !identical(_cache[url]?.controller, _playingController))) {
          toRemove = url;
          break;
        }
      }
      if (toRemove == null) break; // Todos son necesarios

      final removed = _cache.remove(toRemove);
      _accessOrder.remove(toRemove);
      removed?.liberar();
    }
  }
}

class _CachedController {
  /// Null mientras el video se baja o se busca en la caché del celular.
  VideoPlayerController? controller;
  bool isReady = false;
  bool hasError = false;
  bool liberado = false;
  final List<VoidCallback> onReadyCallbacks = [];

  void liberar() {
    liberado = true;
    final c = controller;
    if (c == null) return;
    if (isReady) c.pause();
    c.dispose();
  }
}
