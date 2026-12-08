import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../l10n/tr.dart';
import '../models/models.dart';
import '../services/story_service.dart';
import '../services/video_preload_manager.dart';
import '../theme/mploya_tokens.dart';
import '../utils/headhunter_paywall.dart';
import '../utils/texto_prolijo.dart';
import '../utils/time_utils.dart';
import '../widgets/nex_avatar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Visor de historias estilo Instagram (reescrito 7/12/2026).
//
// Por qué se reescribió (la pantalla quedaba congelada después de ver una
// historia):
//  - El video de la historia se creaba con varias esperas seguidas; si se
//    tocaba rápido para pasar, quedaban reproductores viejos sin liberar. En
//    Android cada uno ocupa un decodificador y al quedarse sin, los videos
//    (los de la historia y los del feed al volver) se congelaban.
//  - El feed seguía con su video listo y a veces sonando detrás.
//
// Ahora:
//  - Un solo reproductor a la vez; cada carga tiene un número y la que llega
//    tarde se descarta y se libera.
//  - Al abrir se pausa el feed; al cerrar, el feed se reanuda solo (las
//    tarjetas escuchan el cierre de esta pantalla).
//  - Se pausa al mandar la app al fondo y al mantener apretado.
//  - Varias historias por persona: barra de progreso por cada una.
//  - Vistas, reacciones con emoji y respuesta por Mensajes; en las propias,
//    quién la vio y opción de eliminar.
// ─────────────────────────────────────────────────────────────────────────────

class StoryViewerScreen extends StatefulWidget {
  /// Se mantiene por compatibilidad con la fila vieja; no se usa.
  final List<NexUser> users;
  final int initialIndex;

  const StoryViewerScreen({
    super.key,
    this.users = const [],
    this.initialIndex = 0,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with WidgetsBindingObserver {
  List<StoryUser> _grupos = [];
  bool _cargando = true;
  int _g = 0; // persona
  int _s = 0; // historia de esa persona

  VideoPlayerController? _video;
  int _cargaN = 0; // número de la carga actual (descarta las viejas)
  bool _errorVideo = false;
  bool _pausadoAMano = false;
  bool _cerrando = false;

  final ValueNotifier<double> _progreso = ValueNotifier(0);
  Timer? _reloj;

  final TextEditingController _respuesta = TextEditingController();
  final FocusNode _foco = FocusNode();
  String? _confirmacion; // "Enviado ✓" unos segundos
  Timer? _confirmacionTimer;
  bool _enviando = false;

  StoryUser? get _grupo => _g < _grupos.length ? _grupos[_g] : null;
  Story? get _historia {
    final g = _grupo;
    if (g == null || _s >= g.stories.length) return null;
    return g.stories[_s];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Que no suene el feed detrás de la historia.
    VideoPreloadManager.instance.pauseAll();
    _foco.addListener(() {
      // Mientras se escribe la respuesta, la historia espera.
      if (_foco.hasFocus) {
        _video?.pause();
      } else if (!_pausadoAMano) {
        _video?.play();
      }
    });
    _cargar();
  }

  Future<void> _cargar() async {
    final grupos = await StoryService.instance.getStoryUsers();
    if (!mounted) return;
    setState(() {
      _grupos = grupos.where((g) => g.stories.isNotEmpty).toList();
      _cargando = false;
      _g = widget.initialIndex.clamp(0, _grupos.isEmpty ? 0 : _grupos.length - 1);
      _s = _grupo?.isMe == true ? 0 : (_grupo?.primeraSinVer ?? 0);
    });
    if (_grupos.isNotEmpty) _cargarVideo();
  }

  // ── Video ────────────────────────────────────────────────────────────────

  Future<void> _cargarVideo() async {
    final historia = _historia;
    if (historia == null) return;
    final n = ++_cargaN;
    _soltarVideo();
    setState(() => _errorVideo = false);

    final url = resolveVideoUrl(historia.videoUrl);
    VideoPlayerController c;
    if (url.startsWith('asset:')) {
      c = VideoPlayerController.asset(url.replaceAll('asset:', ''));
    } else {
      // Por internet y sin guardar en el celular: una historia se mira una
      // vez, y así no compite con los archivos del feed.
      c = VideoPlayerController.networkUrl(Uri.parse(url));
    }
    try {
      await c.initialize();
    } catch (e) {
      debugPrint('Historia: no se pudo abrir el video: $e');
      await c.dispose();
      if (mounted && n == _cargaN) setState(() => _errorVideo = true);
      return;
    }
    // Llegó tarde (la persona ya pasó a otra): se libera y listo.
    if (!mounted || n != _cargaN || _cerrando) {
      await c.dispose();
      return;
    }
    _video = c;
    setState(() {});
    if (!_pausadoAMano && !_foco.hasFocus) c.play();
    _arrancarReloj();
    final g = _grupo;
    if (g != null && !g.isMe && !historia.vista) {
      historia.vista = true;
      StoryService.instance.marcarVista(historia.id);
    }
  }

  void _soltarVideo() {
    _reloj?.cancel();
    final viejo = _video;
    _video = null;
    _progreso.value = 0;
    if (viejo != null) {
      viejo.pause();
      viejo.dispose();
    }
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(milliseconds: 80), (_) {
      final c = _video;
      if (!mounted || c == null || !c.value.isInitialized) return;
      final total = c.value.duration.inMilliseconds;
      if (total <= 0) return;
      final p = (c.value.position.inMilliseconds / total).clamp(0.0, 1.0);
      _progreso.value = p;
      final termino = (p >= 0.995 && !c.value.isPlaying) ||
          (c.value.position >= c.value.duration &&
              c.value.duration > Duration.zero);
      // Sólo una vez: _siguiente() suelta este reloj al cargar la próxima.
      if (termino && !_pausadoAMano) _siguiente();
    });
  }

  // ── Navegación ───────────────────────────────────────────────────────────

  void _siguiente() {
    final g = _grupo;
    if (g == null) return _cerrar();
    if (_s < g.stories.length - 1) {
      setState(() => _s++);
      _cargarVideo();
    } else if (_g < _grupos.length - 1) {
      setState(() {
        _g++;
        _s = _grupos[_g].isMe ? 0 : _grupos[_g].primeraSinVer;
      });
      _cargarVideo();
    } else {
      _cerrar();
    }
  }

  void _anterior() {
    if (_s > 0) {
      setState(() => _s--);
      _cargarVideo();
    } else if (_g > 0) {
      setState(() {
        _g--;
        _s = _grupos[_g].stories.length - 1;
      });
      _cargarVideo();
    } else {
      _video?.seekTo(Duration.zero);
    }
  }

  void _cerrar() {
    if (_cerrando) return;
    _cerrando = true;
    _cargaN++;
    _soltarVideo();
    if (mounted) Navigator.of(context).maybePop();
  }

  void _pausar(bool pausar) {
    _pausadoAMano = pausar;
    if (pausar) {
      _video?.pause();
    } else {
      _video?.play();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_pausadoAMano && !_foco.hasFocus) _video?.play();
    } else {
      _video?.pause();
    }
  }

  // ── Reacciones y respuesta ───────────────────────────────────────────────

  Future<bool> _puedeEscribir() async {
    // El headhunter tiene su límite de contactos: se respeta igual que en
    // Mensajes (una reacción no puede saltearlo).
    if (StoryService.instance.miTipo == 'headhunter') {
      _video?.pause();
      final ok = await puedeContactarComoHeadhunter(context);
      if (!_pausadoAMano) _video?.play();
      return ok;
    }
    return true;
  }

  void _mostrarConfirmacion(String texto) {
    _confirmacionTimer?.cancel();
    setState(() => _confirmacion = texto);
    _confirmacionTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _confirmacion = null);
    });
  }

  Future<void> _reaccionar(String emoji) async {
    final h = _historia;
    if (h == null || _enviando) return;
    if (!await _puedeEscribir()) return;
    HapticFeedback.mediumImpact();
    setState(() => _enviando = true);
    final ok = await StoryService.instance.reaccionar(h, emoji);
    if (!mounted) return;
    setState(() => _enviando = false);
    _mostrarConfirmacion(ok
        ? tr('{1} Enviado a {2}', {'1': emoji, '2': _primerNombre(_grupo!.user.name)})
        : tr('Ya reaccionaste con {1}', {'1': emoji}));
  }

  Future<void> _responder() async {
    final h = _historia;
    final texto = _respuesta.text.trim();
    if (h == null || texto.isEmpty || _enviando) return;
    if (!await _puedeEscribir()) return;
    setState(() => _enviando = true);
    final ok = await StoryService.instance.responder(h, texto);
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) {
      _respuesta.clear();
      _foco.unfocus();
      _mostrarConfirmacion(tr('Respuesta enviada a Mensajes ✓'));
    } else {
      _mostrarConfirmacion(tr('No se pudo enviar. Probá de nuevo.'));
    }
  }

  // ── Historias propias: vistas y eliminar ─────────────────────────────────

  Future<void> _verVistas() async {
    final h = _historia;
    if (h == null) return;
    _video?.pause();
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => _HojaVistas(storyId: h.id),
    );
    if (mounted && !_pausadoAMano) _video?.play();
  }

  Future<void> _eliminar() async {
    final h = _historia;
    if (h == null) return;
    _video?.pause();
    final seguro = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('¿Eliminar esta historia?')),
        content: Text(tr('Se borra para todos y no se puede deshacer.')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('Eliminar')),
          ),
        ],
      ),
    );
    if (seguro != true || !mounted) {
      if (mounted && !_pausadoAMano) _video?.play();
      return;
    }
    final ok = await StoryService.instance.deleteStory(h.id);
    if (!mounted) return;
    if (!ok) {
      _mostrarConfirmacion(tr('No se pudo eliminar. Probá de nuevo.'));
      _video?.play();
      return;
    }
    final g = _grupo!;
    g.stories.removeAt(_s);
    if (g.stories.isEmpty) {
      _grupos.removeAt(_g);
      if (_grupos.isEmpty) return _cerrar();
      _g = _g.clamp(0, _grupos.length - 1);
      _s = 0;
    } else {
      _s = _s.clamp(0, g.stories.length - 1);
    }
    setState(() {});
    _cargarVideo();
  }

  // ── Ciclo de vida ────────────────────────────────────────────────────────

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cargaN++;
    _soltarVideo();
    _confirmacionTimer?.cancel();
    _progreso.dispose();
    _respuesta.dispose();
    _foco.dispose();
    super.dispose();
  }

  static String _primerNombre(String nombre) =>
      prolijo(nombre, cadaPalabra: true).split(' ').first;

  static String _rol(String tipo) {
    switch (tipo.toLowerCase()) {
      case 'empresa':
        return tr('Empresa');
      case 'headhunter':
        return tr('Headhunter');
      default:
        return tr('Candidato');
    }
  }

  // ── Pantalla ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const CupertinoPageScaffold(
        backgroundColor: Colors.black,
        child: Center(
            child: CupertinoActivityIndicator(radius: 16, color: Colors.white)),
      );
    }
    if (_grupos.isEmpty) return _vacio();

    final g = _grupo!;
    final h = _historia!;
    final pad = MediaQuery.paddingOf(context);
    final teclado = MediaQuery.viewInsetsOf(context).bottom;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF05080F),
      resizeToAvoidBottomInset: false,
      child: LayoutBuilder(builder: (context, caja) {
        // En la compu la historia va en un marco vertical centrado (como
        // Instagram web); en el celular ocupa toda la pantalla.
        final ancho = caja.maxWidth > 600
            ? (caja.maxHeight * 9 / 16).clamp(320.0, 480.0).toDouble()
            : caja.maxWidth;
        return Center(
          child: SizedBox(
            width: ancho,
            height: caja.maxHeight,
            child: ClipRRect(
              borderRadius:
                  BorderRadius.circular(caja.maxWidth > 600 ? 18 : 0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Video
                  ColoredBox(
                    color: Colors.black,
                    child: _video != null && _video!.value.isInitialized
                        ? Center(
                            child: AspectRatio(
                              aspectRatio: _video!.value.aspectRatio,
                              child: VideoPlayer(_video!),
                            ),
                          )
                        : Center(
                            child: _errorVideo
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(CupertinoIcons.wifi_exclamationmark,
                                          color: Colors.white70, size: 36),
                                      const SizedBox(height: 10),
                                      Text(tr('No se pudo cargar esta historia'),
                                          style: const TextStyle(
                                              color: Colors.white70, fontSize: 14)),
                                      const SizedBox(height: 12),
                                      CupertinoButton(
                                        color: MpTokens.primary,
                                        borderRadius: BorderRadius.circular(22),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 20, vertical: 10),
                                        onPressed: _cargarVideo,
                                        child: Text(tr('Reintentar'),
                                            style: const TextStyle(fontSize: 14)),
                                      ),
                                    ],
                                  )
                                : const CupertinoActivityIndicator(
                                    radius: 16, color: Colors.white),
                          ),
                  ),
                  // Toques: izquierda atrás, derecha adelante; mantener pausa.
                  Positioned.fill(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _anterior,
                            onLongPressStart: (_) => _pausar(true),
                            onLongPressEnd: (_) => _pausar(false),
                          ),
                        ),
                        Expanded(
                          flex: 7,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _siguiente,
                            onLongPressStart: (_) => _pausar(true),
                            onLongPressEnd: (_) => _pausar(false),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Sombra arriba y abajo para leer
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 140,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xAA000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: 220,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Color(0xCC000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Barras de progreso (una por historia de esta persona)
                  Positioned(
                    top: pad.top + 8,
                    left: 10,
                    right: 10,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<double>(
                        valueListenable: _progreso,
                        builder: (_, p, _) => Row(
                          children: [
                            for (var i = 0; i < g.stories.length; i++)
                              Expanded(
                                child: Container(
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0x4DFFFFFF),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: i < _s ? 1 : (i == _s ? p : 0),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Autor: foto, nombre, rol, hace cuánto y cerrar
                  Positioned(
                    top: pad.top + 20,
                    left: 12,
                    right: 4,
                    child: Row(
                      children: [
                        IgnorePointer(
                          child: NexAvatar(
                              user: g.user, size: 38, showStoryRing: false),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                g.isMe
                                    ? tr('Tu historia')
                                    : prolijo(g.user.name, cadaPalabra: true),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  shadows: _sombra,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${_rol(g.user.accountType)} · ${timeAgo(h.createdAt.toUtc().toIso8601String(), fallback: tr('ahora'))}',
                                style: const TextStyle(
                                    color: Color(0xCCFFFFFF),
                                    fontSize: 12,
                                    shadows: _sombra),
                              ),
                            ],
                          ),
                        ),
                        if (g.isMe)
                          _BotonIcono(
                            icono: CupertinoIcons.trash,
                            etiqueta: tr('Eliminar historia'),
                            onTap: _eliminar,
                          ),
                        _BotonIcono(
                          icono: CupertinoIcons.xmark,
                          etiqueta: tr('Cerrar'),
                          onTap: _cerrar,
                        ),
                      ],
                    ),
                  ),
                  // Texto de la historia
                  if ((h.caption ?? '').trim().isNotEmpty)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: pad.bottom + (g.isMe ? 84 : 132),
                      child: IgnorePointer(
                        child: Text(
                          h.caption!.trim(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            shadows: [Shadow(color: Colors.black, blurRadius: 8)],
                          ),
                        ),
                      ),
                    ),
                  // Abajo: propias → vistas; ajenas → emojis + responder
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: (teclado > 0 ? teclado : pad.bottom) + 14,
                    child: g.isMe ? _barraPropia() : _barraReacciones(g),
                  ),
                  // Confirmación de envío
                  if (_confirmacion != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: caja.maxHeight * 0.42,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xE6FFFFFF),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text(
                              _confirmacion!,
                              style: const TextStyle(
                                color: MpTokens.ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _barraPropia() {
    return Row(
      children: [
        GestureDetector(
          onTap: _verVistas,
          // Modelo D (8/12/2026): ícono y texto sueltos, sin fondo.
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(CupertinoIcons.eye,
                    color: Colors.white, size: 20, shadows: _sombra),
                const SizedBox(width: 8),
                Text(
                  tr('Quién la vio'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    shadows: _sombra,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _barraReacciones(StoryUser g) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Emojis rápidos
        if (!_foco.hasFocus)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final e in StoryService.reacciones)
                Semantics(
                  button: true,
                  label: tr('Reaccionar con {1}', {'1': e}),
                  child: GestureDetector(
                    onTap: () => _reaccionar(e),
                    // Modelo D: los emojis sueltos, sin círculo.
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Text(e, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (!_foco.hasFocus) const SizedBox(height: 12),
        // Responder
        Row(
          children: [
            Expanded(
              child: Container(
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(23),
                  border: Border.all(color: const Color(0x66FFFFFF)),
                ),
                child: CupertinoTextField(
                  controller: _respuesta,
                  focusNode: _foco,
                  placeholder: tr('Responder a {1}…',
                      {'1': _primerNombre(g.user.name)}),
                  placeholderStyle:
                      const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: null,
                  cursorColor: Colors.white,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _responder(),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
            if (_respuesta.text.trim().isNotEmpty) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: _responder,
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  // El amarillo es el color de acción (modelo D).
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFC93C),
                    shape: BoxShape.circle,
                  ),
                  child: _enviando
                      ? const CupertinoActivityIndicator(color: MpTokens.ink)
                      : const Icon(CupertinoIcons.arrow_up,
                          color: MpTokens.ink, size: 22),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _vacio() {
    return CupertinoPageScaffold(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(CupertinoIcons.film, size: 56, color: Colors.white24),
              const SizedBox(height: 14),
              Text(
                tr('No hay historias por ahora'),
                style: const TextStyle(
                    color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 20),
              CupertinoButton(
                color: MpTokens.primary,
                borderRadius: BorderRadius.circular(24),
                onPressed: _cerrar,
                child: Text(tr('Volver')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sombra para leer texto e íconos sueltos sobre la historia (modelo D).
const List<Shadow> _sombra = [Shadow(color: Color(0x73000000), blurRadius: 8)];

class _BotonIcono extends StatelessWidget {
  const _BotonIcono({
    required this.icono,
    required this.etiqueta,
    required this.onTap,
  });

  final IconData icono;
  final String etiqueta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: etiqueta,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icono, color: Colors.white, size: 24, shadows: _sombra),
        ),
      ),
    );
  }
}

/// Hoja con quién vio una historia propia.
class _HojaVistas extends StatelessWidget {
  const _HojaVistas({required this.storyId});

  final String storyId;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.55,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD5DAE3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr('Quién la vio'),
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 20.5,
                color: MpTokens.ink,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<VistaHistoria>>(
                future: StoryService.instance.vistasDe(storyId),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(child: CupertinoActivityIndicator());
                  }
                  final vistas = snap.data!;
                  if (vistas.isEmpty) {
                    return Center(
                      child: Text(
                        tr('Todavía nadie la vio.'),
                        style: const TextStyle(
                            color: MpTokens.lightTextSecondary, fontSize: 14),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: vistas.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final v = vistas[i];
                      return Row(
                        children: [
                          IgnorePointer(
                            child: NexAvatar(user: v.user, size: 40),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              prolijo(v.user.name, cadaPalabra: true),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: MpTokens.ink,
                              ),
                            ),
                          ),
                          Text(
                            timeAgo(v.vistaEl.toUtc().toIso8601String()),
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: MpTokens.lightTextSecondary),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
