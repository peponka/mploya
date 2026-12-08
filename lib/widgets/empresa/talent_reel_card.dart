import 'agendar_entrevista_sheet.dart';
import '../../services/interes_service.dart';
import 'dart:async';

import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../models/models.dart';
import '../../navigation/main_navigation.dart';
import '../../screens/chat_inmail_screen.dart';
import '../../screens/empresa/empresa_candidato_perfil_screen.dart';
import '../../services/video_preload_manager.dart';
import '../ds/mploya_ds.dart';
import '../reel_card_video.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../../l10n/tr.dart';

/// Reel de UN candidato para el feed de talento de Empresa.
///
/// ADENDA 30/8/2026: el riel de acciones se metía debajo de la barra
/// superior de la pantalla (el anillo de Match pisaba los botones de sonido
/// y menú). Bug de layout concreto y demostrable, reportado con captura. Ver
/// el comentario de `railTop` en build(). Al mover el riel cambian los
/// goldens `empresa_feed_con_vacante.png` / `empresa_feed_sin_vacante.png`
/// (hay que regenerarlos con --update-goldens); el test que verifica que el
/// riel NO se comprime en 393x852 sigue pasando.
///
/// UI reconstruida desde `video pantalla completa candidato.png`
/// (15. Video a Pantalla Completa - Candidato).
///
/// El objeto es el CANDIDATO: acá el usuario es un recruiter. El riel de
/// acciones del mockup es, en orden: Match IA · Guardar · Mensaje · Invitar ·
/// Interesado (relleno violeta = acción principal) · Compartir.
/// No existe "Postularme".
///
/// INVESTIGADO 11/9/2026 — Pedro reportó "los videos faltan" al ver una
/// CAPTURA de este reel. No era un bug: el video carga y reproduce solo bien
/// (confirmado en vivo en el teléfono), pero una captura nunca muestra
/// movimiento, así que un video andando y una foto fija se ven idénticos en
/// una imagen — es una limitación de probar con capturas, no algo que se
/// arregle en la UI. Se evaluó agregar un ícono de video fijo y se descartó:
/// no prueba nada distinto en una captura y el autoplay ya es el
/// comportamiento correcto (el video arranca solo, sin pedir ningún tap).
class TalentReelCard extends StatefulWidget {
  final NexUser candidate;

  /// Es la página visible del PageView.
  final bool isActive;

  /// La pantalla que lo contiene está en primer plano. Se separa de [isActive]
  /// porque el feed puede vivir como pestaña o como ruta empujada.
  final bool screenVisible;

  /// Silencio global del feed, controlado desde la barra superior.
  final bool muted;

  /// Vacante contra la que se calcula el Match. Si es null NO hay porcentaje:
  /// el Match de Empresa es candidato ↔ vacante, nunca un score universal.
  final String? selectedJobTitle;
  final String? selectedJobCompany;
  final String? selectedJobMeta;
  final int? matchPercentage;

  final VoidCallback onSelectJob;
  final VoidCallback? onShortlist;

  /// Tocar el video activa o silencia el sonido (como en TikTok). El estado
  /// vive en la pantalla para que no se reinicie al pasar de candidato.
  final VoidCallback? onToggleMute;

  /// Alto extra de la barra de arriba (la fila de historias, 7/12/2026):
  /// baja el botón de sonido para que no quede tapado.
  final double extraArriba;

  /// Avisa a la pantalla si la información está visible o atenuada, para que
  /// la barra superior se atenúe junto con el card.
  final ValueChanged<bool>? onChromeVisibleChanged;

  /// Primer card del feed embebido: acá se ancla el coach mark que
  /// explica que el Match IA necesita una vacante elegida (29/8/2026).
  final bool isFirstCard;

  /// Nombre, habilidades y riel de acciones encima del video. En escritorio
  /// van en el panel lateral, así que el video queda limpio (false).
  final bool showOverlay;

  const TalentReelCard({
    super.key,
    required this.candidate,
    required this.isActive,
    required this.screenVisible,
    required this.muted,
    required this.onSelectJob,
    this.selectedJobTitle,
    this.selectedJobCompany,
    this.selectedJobMeta,
    this.matchPercentage,
    this.onShortlist,
    this.onToggleMute,
    this.extraArriba = 0,
    this.onChromeVisibleChanged,
    this.isFirstCard = false,
    this.showOverlay = true,
  });

  @override
  State<TalentReelCard> createState() => _TalentReelCardState();
}

/// Ícono en placa translúcida para el fondo de respaldo sin video. Mismo
/// lenguaje visual que `_CirculoPlayIdle` del feed de Candidato, sin el
/// triángulo de play (acá no hay nada para reproducir).
class _NoVideoBadge extends StatelessWidget {
  const _NoVideoBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: const Color(0x24FFFFFF),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: const Icon(
        CupertinoIcons.videocam,
        size: 28,
        color: Color(0xCCFFFFFF),
      ),
    );
  }
}

class _TalentReelCardState extends State<TalentReelCard> with RouteAware {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _usesPreloaded = false;
  bool _isSaved = false;
  bool _interested = false;
  bool _wasPlayingBeforeRoute = false;

  /// Feed limpio (nov 2026): a los 3 s de reproducción la información y el
  /// riel se atenúan para dejar el video despejado; tocar la pantalla los
  /// vuelve a mostrar.
  static const Duration _chromeIdle = Duration(seconds: 3);
  bool _chromeVisible = true;
  Timer? _chromeTimer;

  /// Pedro (15/11/2026): un toque sobre el video lo pausa y otro lo reanuda.
  /// Mientras está en pausa queda el ícono de play en el centro. El sonido
  /// pasó a un botón propio, arriba a la izquierda.
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    appEnPrimerPlano.addListener(_syncPlayback);
    _initVideo();
    _loadSavedState();
    _scheduleChromeHide();
    InteresService.yaMarcado(widget.candidate.id).then((ya) {
      if (mounted && ya != null) setState(() => _interested = ya);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is ModalRoute<dynamic>) {
      feedRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(covariant TalentReelCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.candidate.videoUrl != widget.candidate.videoUrl ||
        oldWidget.candidate.id != widget.candidate.id) {
      _initVideo();
      _loadSavedState();
    } else if (oldWidget.isActive != widget.isActive ||
        oldWidget.screenVisible != widget.screenVisible ||
        oldWidget.muted != widget.muted) {
      // Al cambiar de candidato la pausa manual no se arrastra.
      if (oldWidget.isActive != widget.isActive) _userPaused = false;
      _syncPlayback();
    }
    // Al llegar a este candidato la información se muestra de nuevo y vuelve
    // a correr la cuenta para atenuarse.
    // Se asigna directo (estamos dentro del build del padre) y se le avisa
    // a la pantalla recién en el próximo frame.
    if (widget.isActive && !oldWidget.isActive) {
      _chromeVisible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isActive) {
          widget.onChromeVisibleChanged?.call(true);
        }
      });
      _scheduleChromeHide();
    }
  }

  // ── Feed limpio: mostrar / atenuar la información ────────────────────────

  /// Pedro (13/11/2026): la información y los botones quedan SIEMPRE
  /// visibles. El atenuado automático queda apagado detrás de esta bandera.
  static const bool _autoHideChrome = false;

  void _scheduleChromeHide() {
    _chromeTimer?.cancel();
    if (!_autoHideChrome) return;
    if (!widget.isActive) return;
    _chromeTimer = Timer(_chromeIdle, () {
      if (!mounted || !widget.isActive) return;
      setState(() => _chromeVisible = false);
      widget.onChromeVisibleChanged?.call(false);
    });
  }

  void _showChrome() {
    if (!_chromeVisible) {
      setState(() => _chromeVisible = true);
      widget.onChromeVisibleChanged?.call(true);
    }
    _scheduleChromeHide();
  }

  /// Tap sobre el video: si la información está atenuada, sólo la muestra;
  /// si ya está visible, pausa o reanuda.
  void _onVideoTap() {
    if (!_chromeVisible) {
      _showChrome();
      return;
    }
    _togglePlayPause();
    _scheduleChromeHide();
  }

  @override
  void dispose() {
    _chromeTimer?.cancel();
    appEnPrimerPlano.removeListener(_syncPlayback);
    feedRouteObserver.unsubscribe(this);
    if (_controller != null && !_usesPreloaded) {
      _controller!.dispose();
    }
    super.dispose();
  }

  // Hay otra pantalla encima (una historia, un perfil): nada suena acá
  // aunque el video termine de cargar mientras tanto (7/12/2026).
  bool _tapada = false;

  @override
  void didPushNext() {
    _tapada = true;
    if (_controller == null) return;
    _wasPlayingBeforeRoute = _controller!.value.isPlaying;
    if (_wasPlayingBeforeRoute) {
      _controller!.pause();
      _controller!.setVolume(0);
    }
  }

  @override
  void didPopNext() {
    _tapada = false;
    _syncPlayback();
    _wasPlayingBeforeRoute = false;
  }

  // ── Video ─────────────────────────────────────────────────────────────────

  Future<void> _initVideo() async {
    final url = widget.candidate.videoUrl;
    if (url == null || url.isEmpty) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isInitialized = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isInitialized = false;
        _hasError = false;
      });
    }

    final preloaded = VideoPreloadManager.instance.getController(url);
    if (preloaded != null) {
      if (_controller != null && !_usesPreloaded) {
        await _controller!.dispose();
      }
      _controller = preloaded;
      _usesPreloaded = true;
      if (mounted) {
        setState(() => _isInitialized = true);
        _syncPlayback();
      }
      return;
    }

    VideoPreloadManager.instance.onReady(url, () {
      if (!mounted) return;
      if (VideoPreloadManager.instance.hasError(url)) {
        setState(() => _hasError = true);
        return;
      }
      final ready = VideoPreloadManager.instance.getController(url);
      if (ready == null) return;
      _controller = ready;
      _usesPreloaded = true;
      setState(() => _isInitialized = true);
      _syncPlayback();
    });
  }

  /// Sólo reproduce el candidato visible, y sólo si la pantalla está adelante.
  /// Todo lo demás se pausa y se silencia.
  void _syncPlayback() {
    if (!mounted || _controller == null || !_isInitialized) return;
    // Con la app minimizada no suena nada (8/12/2026).
    if (appEnPrimerPlano.value &&
        widget.isActive &&
        widget.screenVisible &&
        !_userPaused &&
        !_tapada) {
      _controller!.setVolume(widget.muted ? 0 : 1);
      _controller!.play();
    } else {
      _controller!.pause();
      _controller!.setVolume(0);
    }
  }

  void _togglePlayPause() {
    if (_controller == null || !_isInitialized) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _controller!.setVolume(0);
      _userPaused = true;
    } else {
      _controller!.setVolume(widget.muted ? 0 : 1);
      _controller!.play();
      _userPaused = false;
    }
    setState(() {});
  }

  // ── Acciones del recruiter ────────────────────────────────────────────────

  Future<void> _loadSavedState() async {
    // El try envuelve también la lectura de `Supabase.instance`: si el cliente
    // todavía no se inicializó, lanza, y acá eso no debe tumbar el reel.
    try {
      final myId = Supabase.instance.client.auth.currentUser?.id;
      if (myId == null) return;
      final row = await Supabase.instance.client
          .from('saved_profiles')
          .select('saved_user_id')
          .eq('user_id', myId)
          .eq('saved_user_id', widget.candidate.id)
          .maybeSingle();
      if (mounted) setState(() => _isSaved = row != null);
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'talent_reel_card: leer si esta guardado',
        fatal: false,
      );
    }
  }

  Future<void> _toggleSaved() async {
    final next = !_isSaved;
    setState(() => _isSaved = next);
    try {
      final myId = Supabase.instance.client.auth.currentUser?.id;
      if (myId == null) return;
      if (next) {
        await Supabase.instance.client.from('saved_profiles').upsert({
          'user_id': myId,
          'saved_user_id': widget.candidate.id,
        }, onConflict: 'user_id,saved_user_id');
      } else {
        await Supabase.instance.client
            .from('saved_profiles')
            .delete()
            .eq('user_id', myId)
            .eq('saved_user_id', widget.candidate.id);
      }
    } catch (_) {
      if (mounted) setState(() => _isSaved = !next);
    }
  }

  Future<void> _openProfile() => Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => EmpresaCandidatoPerfilScreen(
            candidatoId: widget.candidate.id,
          ),
        ),
      );

  Future<void> _openChat() => Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ChatInmailScreen(targetUser: widget.candidate),
        ),
      );

  Future<void> _openScheduling() => mostrarAgendarEntrevista(
        context,
        candidatoId: widget.candidate.id,
        nombreCandidato: widget.candidate.name,
      );

  /// "Interesado" registra el interés y le avisa al candidato (29/11/2026).
  /// Antes solo abría el Pipeline sin guardar nada.
  Future<void> _markInterested() async {
    if (widget.onShortlist != null) {
      setState(() => _interested = !_interested);
      widget.onShortlist!();
      return;
    }
    final antes = _interested;
    setState(() => _interested = !antes);
    final nuevo = await InteresService.alternar(widget.candidate.id);
    if (!mounted) return;
    setState(() => _interested = nuevo ?? antes);
  }

  Future<void> _share() async {
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(widget.candidate.name),
        actions: [

          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _openProfile();
            },
            child: Text(tr('Ver perfil completo')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _markInterested();
            },
            child: Text(tr('Agregar a mis candidatos')),
          ),
          // "Invitar" salió del riel (feed limpio, nov 2026) y vive acá.
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _openScheduling();
            },
            child: Text(tr('Invitar a entrevista')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              widget.onSelectJob();
            },
            child: Text(
              widget.selectedJobTitle == null
                  ? tr('Elegir vacante para el Match')
                  : tr('Cambiar vacante del Match'),
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }

  // ── UI · feed limpio (nov 2026) ───────────────────────────────────────────
  //
  // Rediseño pedido por Pedro: la pantalla anterior tapaba más de la mitad del
  // video (6 botones grandes con placa, 5 chips, bio de 2 líneas y la tarjeta
  // de vacante). Ahora:
  //   · riel de 4 acciones (Interesado · Guardar · Mensaje · Compartir), sin
  //     placa salvo la principal; "Invitar" y "Elegir vacante" pasaron a la
  //     hoja de Compartir y a la píldora de vacante de la barra superior;
  //   · info en 2 líneas (nombre + Match, puesto) + 2 habilidades; la bio, la
  //     meta y la disponibilidad se ven en el perfil (tocando el nombre);
  //   · velo sólo en el tercio inferior;
  //   · a los 3 s la información se atenúa; tocar la pantalla la devuelve.

  static const List<Shadow> _textShadow = [
    Shadow(color: Color(0x73000000), blurRadius: 8, offset: Offset(0, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.dark,
      child: GestureDetector(
        onTap: _onVideoTap,
        behavior: HitTestBehavior.opaque,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final topInset = MediaQuery.of(context).padding.top;
            // La barra superior de la pantalla mide ~58pt + notch: el riel
            // nunca sube por encima de eso (bug del 30/8/2026).
            // En el celular la barra suma una fila con la píldora de vacante
            // (28/11/2026), así que el riel baja para no pisarla.
            final railTop = topInset +
                (MediaQuery.sizeOf(context).width < 480 ? 112 : 66);

            return Stack(
              fit: StackFit.expand,
              children: [
                if (_hasError)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF0D1A32),
                          Color(0xFF0D1A32),
                          MpTokens.darkBg,
                        ],
                      ),
                    ),
                    child: Align(
                      alignment: Alignment(0, -0.32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _NoVideoBadge(),
                          SizedBox(height: 12),
                          Text(
                            tr('Sin video todavía'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                              color: Color(0xBFFFFFFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ReelVideoBackground(
                    author: widget.candidate,
                    controller: _controller,
                    isInitialized: _isInitialized,
                    hasError: _hasError,
                  ),
                // Velo superior finito: sólo para que se lea la barra de
                // arriba (Para ti / Explorar) sobre videos claros.
                if (widget.showOverlay)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 130,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x59000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
                // Velo inferior sólo en el tercio de abajo, y se va con la
                // información para que el video quede limpio.
                if (widget.showOverlay)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: constraints.maxHeight * 0.38,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _chromeVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 350),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Color(0xB3000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!_isInitialized && !_hasError)
                  const Center(
                    child: CupertinoActivityIndicator(
                      radius: 16,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                // Ícono de play mientras el video está en pausa.
                Center(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _userPaused ? 1 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(
                          color: Color(0x66000000),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          CupertinoIcons.play_fill,
                          size: 32,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                  ),
                ),
                // Riel + info: se atenúan juntos. Con la info oculta no
                // reciben toques, así el primer tap sólo la vuelve a mostrar.
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_chromeVisible,
                    child: AnimatedOpacity(
                      opacity: _chromeVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 350),
                      child: Stack(
                        children: [
                          if (widget.onToggleMute != null)
                            Positioned(
                              left: MpTokens.screenPadding,
                              top: widget.showOverlay
                                  ? railTop + widget.extraArriba
                                  : MpTokens.space16,
                              child: Semantics(
                                button: true,
                                label: widget.muted
                                    ? tr('Activar sonido')
                                    : tr('Silenciar'),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: widget.onToggleMute,
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(
                                      color: Color(0x59000000),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      widget.muted
                                          ? CupertinoIcons.volume_off
                                          : CupertinoIcons.volume_up,
                                      size: 20,
                                      color: const Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (widget.showOverlay)
                          Positioned(
                            right: MpTokens.space8,
                            bottom: MpTokens.space24,
                            top: railTop,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomCenter,
                              child: _actionRail(),
                            ),
                          ),
                          if (widget.showOverlay)
                          Positioned(
                            left: MpTokens.screenPadding,
                            // Reserva para el riel (botón de 48 + margen).
                            right: 88,
                            bottom: MpTokens.space24,
                            child: _candidateInfo(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Riel de acciones ──────────────────────────────────────────────────────

  Widget _actionRail() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Acción principal del recruiter: la única con placa de color.
        _railAction(
          icon: _interested
              ? CupertinoIcons.hand_thumbsup_fill
              : CupertinoIcons.hand_thumbsup,
          label: tr('Interesado'),
          solid: true,
          onTap: _markInterested,
        ),
        const SizedBox(height: 20),
        _railAction(
          icon: _isSaved
              ? CupertinoIcons.bookmark_fill
              : CupertinoIcons.bookmark,
          label: tr('Guardar'),
          active: _isSaved,
          onTap: _toggleSaved,
        ),
        const SizedBox(height: 20),
        _railAction(
          icon: CupertinoIcons.chat_bubble_text,
          label: tr('Mensaje'),
          onTap: _openChat,
        ),
        const SizedBox(height: 20),
        _railAction(
          icon: CupertinoIcons.ellipsis_circle,
          label: tr('Más'),
          onTap: _share,
        ),
      ],
    );
  }

  Widget _railAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool solid = false,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: () {
        onTap();
        _scheduleChromeHide();
      },
      behavior: HitTestBehavior.opaque,
      // 70 de ancho: "Interesado" entra entero (con 56 se cortaba).
      child: SizedBox(
        width: 70,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (solid)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: MpTokens.primary,
                  shape: BoxShape.circle,
                  boxShadow: MpTokens.glow(MpTokens.primary),
                ),
                child: Icon(icon, size: 23, color: const Color(0xFFFFFFFF)),
              )
            else
              // Boceto 43: círculo traslúcido.
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? const Color(0xFFFFC93C)
                      : const Color(0x33FFFFFF),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: active
                      ? const Color(0xFF0B1220)
                      : const Color(0xFFFFFFFF),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MpTokens.micro.copyWith(
                color: const Color(0xFFFFFFFF),
                fontSize: 11.5,
                shadows: _textShadow,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Información del candidato ─────────────────────────────────────────────

  Widget _candidateInfo() {
    const white = Color(0xFFFFFFFF);
    final candidate = widget.candidate;
    final skills = candidate.tags.take(2).toList();
    final extra = candidate.tags.length - skills.length;
    final match = widget.matchPercentage;

    return GestureDetector(
      // Tocar el bloque abre el perfil completo (bio, experiencia, idiomas).
      onTap: _openProfile,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (match != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              // El verde queda para un match alto. Con 0% no se muestra un
              // "0%" festivo: se dice que no hay coincidencias.
              decoration: BoxDecoration(
                color: match >= 60
                    ? const Color(0xFF7FE0B6)
                    : match >= 30
                        ? const Color(0xFFFFD66B)
                        : const Color(0xE6FFFFFF),
                borderRadius: BorderRadius.circular(MpTokens.radiusPill),
              ),
              child: Text(
                match == 0
                    ? tr('Sin coincidencias con tu vacante')
                    : '✦ ${tr('{1}% match con tu vacante', {'1': match})}',
                style: MpTokens.micro.copyWith(
                  color: MpTokens.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  candidate.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    color: white,
                    fontSize: 32,
                    height: 1.04,
                    letterSpacing: -0.5,
                    shadows: _textShadow,
                  ),
                ),
              ),
              if (candidate.isVerified) ...[
                const SizedBox(width: 6),
                const MpVerifiedBadge(size: 16, color: MpTokens.sky),
              ],
            ],
          ),
          if (candidate.headline.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              candidate.headline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MpTokens.bodyStrong.copyWith(
                color: const Color(0xE6FFFFFF),
                fontSize: 14,
                fontWeight: FontWeight.w500,
                shadows: _textShadow,
              ),
            ),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final skill in skills) _skillChip(skill),
                if (extra > 0) _skillChip('+$extra'),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFC93C),
              borderRadius: BorderRadius.circular(MpTokens.radiusPill),
            ),
            child: Text(
              '${tr('Ver perfil completo')} →',
              style: const TextStyle(
                color: Color(0xFF0B1220),
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _skillChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x2EFFFFFF),
        borderRadius: BorderRadius.circular(MpTokens.radiusPill),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: MpTokens.micro.copyWith(
          color: const Color(0xFFFFFFFF),
          fontSize: 12,
        ),
      ),
    );
  }
}
