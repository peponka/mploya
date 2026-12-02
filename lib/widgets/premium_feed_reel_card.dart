import '../utils/headhunter_paywall.dart';
import 'ds/mp_nav.dart' show MpBottomNav;
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../models/models.dart';
import '../navigation/main_navigation.dart';
import '../theme/mploya_tokens.dart';
import '../screens/profile_screen.dart';
import '../services/coach_mark_service.dart';
import '../services/social_service.dart';
import '../services/postulacion_flow.dart';
import '../services/video_preload_manager.dart';
import 'reel_card_video.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';

class PremiumFeedReelCard extends ConsumerStatefulWidget {
  final Post post;
  final bool webMode;
  final bool isFirstCard;

  /// Render aislado (tests y capturas): no abre el video ni consulta el estado
  /// de guardado. En producción es `false` y el comportamiento es el de antes.
  final bool esPreview;
  final String? viewerAccountType;

  /// Compu (26/11/2026): las acciones (Guardar, Match, Compartir) van en la
  /// ficha de al lado, así que el video queda limpio.
  final bool sinAcciones;

  const PremiumFeedReelCard({
    super.key,
    required this.post,
    this.sinAcciones = false,
    this.webMode = false,
    this.isFirstCard = false,
    this.esPreview = false,
    this.viewerAccountType,
  });

  @override
  ConsumerState<PremiumFeedReelCard> createState() =>
      _PremiumFeedReelCardState();
}

class _IdentityInitials extends StatelessWidget {
  const _IdentityInitials({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        initials,
        style: TextStyle(
          color: const Color(0xFF0B1220),
          fontWeight: FontWeight.w800,
          fontSize: size,
        ),
      ),
    );
  }
}

/// Fondo violeta del reel mientras el video todavía no está listo para
/// reproducirse. Es el mismo lenguaje visual de la composición aprobada
/// (`cand_inicio_preview.dart` → `_Reel`): degradado violeta oscuro + círculo
/// de play + "Video pitch". Sustituye sólo el negro plano que dejaba el
/// spinner de carga; los estados reales de error y "sin video" de
/// `ReelVideoBackground` —compartido con el feed de talento de Empresa— no
/// se tocan.
Widget _fondoVideoIdle() {
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0D1A32), Color(0xFF1A2B4A), Color(0xFF0D1A32)],
      ),
    ),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CirculoPlayIdle(),
          SizedBox(height: 14),
          Text(
            tr('Video de presentación'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: Color(0xBFFFFFFF),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CirculoPlayIdle extends StatelessWidget {
  const _CirculoPlayIdle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.5),
          width: 2,
        ),
      ),
      child: const Icon(
        CupertinoIcons.play_fill,
        size: 30,
        color: Colors.white,
      ),
    );
  }
}

class _PremiumFeedReelCardState extends ConsumerState<PremiumFeedReelCard>
    with RouteAware {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _usesPreloaded = false;
  bool _isMatched = false;

  /// Búsquedas abiertas de quien publica el video (solo para candidatos).
  List<BusquedaAbierta> _busquedas = const [];

  Future<void> _cargarBusquedas() async {
    final viewer = widget.viewerAccountType?.toLowerCase() ?? '';
    if (viewer == 'empresa' || viewer == 'headhunter') return;
    final tipo = widget.post.author.accountType.toLowerCase();
    if (tipo != 'empresa' && tipo != 'headhunter') return;
    final lista = await busquedasAbiertasDe(widget.post.author.id);
    if (mounted && lista.isNotEmpty) setState(() => _busquedas = lista);
  }
  bool _isBookmarked = false;
  int _matchCount = 0;
  bool _wasPlayingBeforeRoute = false;
  bool _isMuted = false;

  /// Feed limpio (nov 2026): a los 3 s la información y las acciones se
  /// atenúan; tocar la pantalla las devuelve. Mismo criterio que el feed de
  /// talento de Empresa.
  static const Duration _chromeIdle = Duration(seconds: 3);
  bool _chromeVisible = true;
  Timer? _chromeTimer;
  bool _showMuteFeedback = false;
  Timer? _muteFeedbackTimer;

  static const List<Shadow> _textShadow = [
    Shadow(color: Color(0x73000000), blurRadius: 8, offset: Offset(0, 1)),
  ];

  /// Pedro (13/11/2026): la información y los botones quedan SIEMPRE
  /// visibles. El atenuado automático queda apagado detrás de esta bandera.
  static const bool _autoHideChrome = false;

  void _scheduleChromeHide() {
    _chromeTimer?.cancel();
    if (!_autoHideChrome) return;
    if (widget.esPreview) return;
    _chromeTimer = Timer(_chromeIdle, () {
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _showChrome() {
    if (!_chromeVisible) setState(() => _chromeVisible = true);
    _scheduleChromeHide();
  }

  /// Tap sobre el video: con la información oculta sólo la muestra; si el
  /// video está en pausa lo reproduce; si no, activa o silencia el sonido.
  void _onVideoTap() {
    if (!_chromeVisible) {
      _showChrome();
      return;
    }
    final playing = _controller?.value.isPlaying ?? false;
    if (!playing) {
      _togglePlayPause();
    } else {
      _toggleMute();
      _muteFeedbackTimer?.cancel();
      setState(() => _showMuteFeedback = true);
      _muteFeedbackTimer = Timer(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _showMuteFeedback = false);
      });
    }
    _scheduleChromeHide();
  }

  @override
  void initState() {
    super.initState();
    _isMatched = widget.post.isLiked;
    _matchCount = widget.post.likes;
    currentMainTabNotifier.addListener(_onTabChanged);
    // En render aislado no hay plugin de video ni sesión: se dibuja la portada
    // del reel sin abrir nada.
    if (widget.esPreview) return;
    _initVideo();
    _loadBookmarkState();
    _scheduleChromeHide();
    _cargarBusquedas();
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
  void dispose() {
    _chromeTimer?.cancel();
    _muteFeedbackTimer?.cancel();
    currentMainTabNotifier.removeListener(_onTabChanged);
    if (_controller != null && !_usesPreloaded) {
      _controller!.dispose();
    }
    super.dispose();
  }

  @override
  void didPushNext() {
    if (_controller == null) return;
    _wasPlayingBeforeRoute = _controller!.value.isPlaying;
    if (_wasPlayingBeforeRoute) {
      _controller!.pause();
      _controller!.setVolume(0);
    }
  }

  @override
  void didPopNext() {
    if (!mounted || _controller == null) return;
    if (_wasPlayingBeforeRoute && currentMainTabNotifier.value == 0) {
      _controller!.setVolume(_isMuted ? 0 : 1);
      _controller!.play();
    }
    _wasPlayingBeforeRoute = false;
  }

  void _onTabChanged() {
    if (!mounted || _controller == null) return;
    if (currentMainTabNotifier.value != 0 && _controller!.value.isPlaying) {
      _controller!.pause();
      _controller!.setVolume(0);
    }
  }

  Future<void> _loadBookmarkState() async {
    final myId = Supabase.instance.client.auth.currentUser?.id;
    if (myId == null) return;
    try {
      final row = await Supabase.instance.client
          .from('saved_profiles')
          .select('saved_user_id')
          .eq('user_id', myId)
          .eq('saved_user_id', widget.post.author.id)
          .maybeSingle();
      if (mounted) {
        setState(() => _isBookmarked = row != null);
      }
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'premium_feed_reel_card: leer si esta guardado',
        fatal: false,
      );
    }
  }

  Future<void> _initVideo() async {
    final url = widget.post.videoUrl;
    if (url == null || url.isEmpty) {
      if (mounted) setState(() => _hasError = true);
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
      if (_controller != null && !_usesPreloaded) await _controller!.dispose();
      _controller = preloaded;
      _usesPreloaded = true;
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _hasError = false;
        });
        _controller!.setVolume(_isMuted ? 0 : 1);
        _controller!.play();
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
      setState(() {
        _isInitialized = true;
        _hasError = false;
      });
      _controller!.setVolume(_isMuted ? 0 : 1);
      _controller!.play();
    });
  }

  void _handleVisibility(VisibilityInfo info) {
    if (!_isInitialized || _controller == null) return;
    if (currentMainTabNotifier.value != 0) return;
    if (info.visibleFraction > 0.6) {
      if (!_controller!.value.isPlaying) {
        _controller!.setVolume(_isMuted ? 0 : 1);
        _controller!.play();
        // Llegó a pantalla: se muestra la info y corre la cuenta otra vez.
        _showChrome();
      }
    } else if (info.visibleFraction < 0.2 && _controller!.value.isPlaying) {
      _controller!.pause();
      _controller!.setVolume(0);
    }
  }

  void _togglePlayPause() {
    if (!_isInitialized || _controller == null) return;
    HapticFeedback.selectionClick();
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _controller!.setVolume(0);
    } else {
      _controller!.setVolume(_isMuted ? 0 : 1);
      _controller!.play();
    }
    setState(() {});
  }

  // Feed limpio (nov 2026): se dispara tocando el video (ver _onVideoTap).
  void _toggleMute() {
    if (_controller == null) return;
    setState(() => _isMuted = !_isMuted);
    _controller!.setVolume(_isMuted ? 0 : 1);
  }

  Future<void> _toggleMatch() async {
    if (!_isMatched && !await puedeContactarComoHeadhunter(context)) return;
    HapticFeedback.lightImpact();
    setState(() {
      _isMatched = !_isMatched;
      _matchCount += _isMatched ? 1 : -1;
    });
    final result = await SocialService.instance.togglePitchLike(
      widget.post.author.id,
    );
    if (mounted && result != null) {
      setState(() {
        _isMatched = result.liked;
        _matchCount = result.likeCount;
      });
    }
  }

  Future<void> _toggleBookmark() async {
    final myId = Supabase.instance.client.auth.currentUser?.id;
    if (myId == null) return;
    final authorId = widget.post.author.id;
    setState(() => _isBookmarked = !_isBookmarked);
    try {
      if (_isBookmarked) {
        await Supabase.instance.client.from('saved_profiles').upsert({
          'user_id': myId,
          'saved_user_id': authorId,
        }, onConflict: 'user_id,saved_user_id');
      } else {
        await Supabase.instance.client
            .from('saved_profiles')
            .delete()
            .eq('user_id', myId)
            .eq('saved_user_id', authorId);
      }
    } catch (_) {
      if (mounted) setState(() => _isBookmarked = !_isBookmarked);
    }
  }

  Future<void> _shareProfile() async {
    final profileUrl = 'https://mploya.ai/u/${widget.post.author.id}';
    await Clipboard.setData(ClipboardData(text: profileUrl));
    if (!mounted) return;
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Enlace copiado')),
        content: Text(tr('Ya podés compartir este perfil o vacante.')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _openProfile() {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ProfileScreen(
          user: widget.post.author,
          viewerAccountType: widget.viewerAccountType,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 2/12/2026: en el celular el texto y los botones del video quedan
    // siempre por encima de la barra flotante de abajo (antes, con la barra
    // de gestos de Android, "Compartir" y los botones quedaban tapados).
    final abajoCel = MpBottomNav.totalHeight(context) + 14;
    final author = widget.post.author;
    // `valueOrNull` y no `value`: con la sesión en error, `value` relanza la
    // excepción y tira abajo el render de la tarjeta entera.
    final isCompany = author.accountType.toLowerCase() == 'empresa';
    final isHeadhunter = author.accountType.toLowerCase() == 'headhunter';
    // Sin match calculado no se dibuja el badge. Antes caía en un 82 % fijo:
    // un número inventado presentado como resultado de la IA.
    final int? matchScore = author.matchPercentage > 0
        ? author.matchPercentage.round()
        : (widget.post.matchPercentage > 0
              ? widget.post.matchPercentage.round()
              : null);
    final location = (author.location ?? '').trim();
    final salary = (author.salaryExpectation ?? '').trim();
    final title = author.headline.isNotEmpty
        ? author.headline
        : (author.isCompanyAct ? tr('Oportunidad destacada') : author.name);
    // La línea chica siempre es el nombre de quien publica (29/11/2026):
    // antes el headhunter mostraba su titular dos veces y su nombre no
    // aparecía, así no se entendía quién era.
    final subtitle = author.name;
    // El CTA describe el destino, no el rol del espectador: un candidato
    // puede ver empresas y headhunters en el mismo feed.
    final detailActionLabel = isCompany ? 'Ver vacante' : tr('Ver perfil');
    // Etiqueta del tipo de perfil, bien visible: en el feed del headhunter
    // se mezclan candidatos, confidenciales y empresas (informe 1/12/2026).
    final roleLabel = isCompany
        ? tr('Empresa')
        : isHeadhunter
            ? tr('Headhunter')
            : author.isConfidential
                ? tr('Confidencial')
                : tr('Candidato');
    final playing = _controller?.value.isPlaying ?? false;
    // El reel llega a Supabase sin abrir el video en el render aislado
    // (tests, capturas): ahí queda siempre en el fondo violeta de espera.
    final mostrarFondoIdle =
        (author.videoUrl ?? '').isNotEmpty && !_isInitialized && !_hasError;

    // Los cuatro botones de la composición aprobada son Guardar, Match,
    // Comentar y Compartir. Comentar se deja afuera a propósito: no hay
    // ningún conteo real de comentarios en el camino productivo (`Post.
    // comments` no lo llena ninguna consulta), así que mostrarlo sería
    // inventar un dato — la fidelidad visual cede ante "no inventar".
    Widget sideAction({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      String? value,
      bool activo = false,
    }) {
      final tamano = widget.webMode ? 50.0 : 46.0;
      return GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Feed limpio: sólo la acción principal lleva placa; el resto es
            // el ícono solo, con sombra para leerse sobre cualquier video.
            if (activo)
              Container(
                width: tamano,
                height: tamano,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MpTokens.primary,
                  boxShadow: MpTokens.glow(MpTokens.primary),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: widget.webMode ? 23 : 21,
                ),
              )
            else
              // Boceto 40: círculo traslúcido con el ícono blanco.
              Container(
                width: tamano,
                height: tamano,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: widget.webMode ? 23 : 21,
                ),
              ),
            const SizedBox(height: 4),
            if (value != null)
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  shadows: _textShadow,
                ),
              ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                shadows: _textShadow,
              ),
            ),
          ],
        ),
      );
    }

    // Envuelve lo que se atenúa a los 3 s. Oculto no recibe toques: el primer
    // tap sólo devuelve la información.
    Widget chrome(Widget child) => IgnorePointer(
          ignoring: !_chromeVisible,
          child: AnimatedOpacity(
            opacity: _chromeVisible ? 1 : 0,
            duration: const Duration(milliseconds: 350),
            child: child,
          ),
        );

    final overlay = Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onVideoTap,
          // 26/11/2026: el confidencial muestra su video también al
          // headhunter, como a la empresa; sólo se oculta su identidad.
          child: mostrarFondoIdle
              ? _fondoVideoIdle()
              : ReelVideoBackground(
                  author: author,
                  controller: _controller,
                  isInitialized: _isInitialized,
                  hasError: _hasError,
                ),
        ),
        if (kIsWeb)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _onVideoTap,
            ),
          ),
        // Acciones laterales simples: Guardar, Match, Compartir. Sin badges
        // de match ni botón de mute arriba — la composición aprobada no los
        // tiene; el % de match vive sólo en la barra inferior.
        if (!widget.sinAcciones)
        Positioned(
          bottom: widget.webMode ? 28 : abajoCel,
          right: widget.webMode ? 20 : 10,
          child: chrome(Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sideAction(
                icon: _isBookmarked
                    ? CupertinoIcons.bookmark_fill
                    : CupertinoIcons.bookmark,
                label: tr('Guardar'),
                onTap: _toggleBookmark,
              ),
              const SizedBox(height: 16),
              sideAction(
                icon: _isMatched
                    ? CupertinoIcons.heart_fill
                    : CupertinoIcons.heart,
                label: tr('Match'),
                value: '${_matchCount < 0 ? 0 : _matchCount}',
                onTap: _toggleMatch,
                activo: true,
              ),
              const SizedBox(height: 16),
              sideAction(
                icon: CupertinoIcons.arrowshape_turn_up_right,
                label: tr('Compartir'),
                onTap: _shareProfile,
              ),
            ],
          )),
        ),
        if (mostrarFondoIdle)
          const SizedBox.shrink()
        else if (!_hasError && !_isInitialized)
          const Center(
            child: CupertinoActivityIndicator(radius: 18, color: Colors.white),
          )
        else if (!playing && _isInitialized && !_hasError)
          Center(
            child: Container(
              width: widget.webMode ? 108 : 88,
              height: widget.webMode ? 108 : 88,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.32),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.26),
                  width: 2,
                ),
              ),
              child: Icon(
                CupertinoIcons.play_fill,
                color: Colors.white,
                size: widget.webMode ? 42 : 36,
              ),
            ),
          ),
        // Velo inferior sólo en el tercio de abajo (se va con la info).
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 300,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _chromeVisible ? 1 : 0,
              duration: const Duration(milliseconds: 350),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0x99000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
        ),
        // Feedback de sonido al tocar el video.
        Center(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _showMuteFeedback ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Color(0x66000000),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _isMuted
                      ? CupertinoIcons.volume_off
                      : CupertinoIcons.volume_up,
                  size: 28,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        // Información (feed limpio, nov 2026): empresa + título en una línea,
        // salario/ubicación como texto y una fila chica de Match + CTA. Antes
        // eran título de 2 líneas a 24pt, píldoras y una barra blanca de
        // Match que tapaban buena parte del video.
        Positioned(
          left: widget.webMode ? 28 : 16,
          right: widget.sinAcciones ? 20 : (widget.webMode ? 120 : 92),
          bottom: widget.webMode ? 28 : abajoCel,
          child: chrome(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC93C),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: author.avatarUrl?.trim().isNotEmpty == true
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              author.avatarUrl!,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _IdentityInitials(
                                initials: author.initials,
                                size: 11,
                              ),
                            ),
                          )
                        : _IdentityInitials(
                            initials: author.initials,
                            size: 11,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      subtitle.isNotEmpty ? subtitle : author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        shadows: _textShadow,
                      ),
                    ),
                  ),
                  if (author.isVerified) ...[
                    const SizedBox(width: 5),
                    const Icon(
                      CupertinoIcons.checkmark_seal_fill,
                      color: MpTokens.sky,
                      size: 14,
                    ),
                  ],
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      roleLabel,
                      style: const TextStyle(
                        color: MpTokens.ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: widget.webMode ? 30 : 30,
                  fontWeight: FontWeight.w400,
                  letterSpacing: -0.5,
                  color: Colors.white,
                  height: 1.05,
                  shadows: _textShadow,
                ),
              ),
              if (salary.isNotEmpty || location.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  [
                    if (salary.isNotEmpty) salary,
                    if (location.isNotEmpty) location,
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9),
                    shadows: _textShadow,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                key: widget.isFirstCard ? cmFeedActionsKey : null,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Sin match calculado no se dibuja nada (no inventar datos).
                  if (matchScore != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7FE0B6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '✦ ${tr('{1}% match', {'1': matchScore})}',
                        style: const TextStyle(
                          color: MpTokens.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  // Buscar trabajo tipo TikTok (28/11/2026): si quien publica
                  // tiene búsquedas abiertas, el candidato se postula sin
                  // salir del video; "Ver perfil" queda al lado.
                  // 2/12/2026: en el Inicio de la compu (sinAcciones) estos
                  // botones ya están en la tarjeta de la derecha; el video
                  // queda limpio, solo con quién habla y el match.
                  if (_busquedas.isNotEmpty && !widget.sinAcciones) ...[
                    GestureDetector(
                      onTap: () => postularseDesdeFeed(
                        context,
                        autorNombre: author.name,
                        busquedas: _busquedas,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFC93C),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _busquedas.length == 1
                              ? tr('Postularme')
                              : tr('Ver {1} búsquedas',
                                  {'1': _busquedas.length}),
                          style: const TextStyle(
                            color: Color(0xFF0B1220),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (!widget.sinAcciones)
                  GestureDetector(
                    onTap: _openProfile,
                    child: Container(
                      // Boceto 40: píldora amarilla de mploya.ai.
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: _busquedas.isNotEmpty
                            ? const Color(0xE6FFFFFF)
                            : const Color(0xFFFFC93C),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _busquedas.isNotEmpty
                                ? tr('Ver perfil')
                                : detailActionLabel,
                            style: const TextStyle(
                              color: Color(0xFF0B1220),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            CupertinoIcons.chevron_right,
                            size: 12,
                            color: Color(0xFF0B1220),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          )),
        ),
      ],
    );

    // Mobile va a pantalla completa, sin margen ni esquinas redondeadas: es
    // la superficie principal, no una tarjeta dentro de otra pantalla.
    // Tablet y desktop conservan el tratamiento de tarjeta con borde
    // redondeado de la composición aprobada.
    final llenoCompleto = !widget.webMode;

    return VisibilityDetector(
      key: Key('premium-feed-${widget.post.id}'),
      onVisibilityChanged: _handleVisibility,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (llenoCompleto) {
            return SizedBox(
              height: constraints.maxHeight,
              width: constraints.maxWidth,
              child: overlay,
            );
          }
          return SizedBox(
            height: constraints.maxHeight,
            width: constraints.maxWidth,
            child: Container(
              margin: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(34)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 26,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(34)),
                child: overlay,
              ),
            ),
          );
        },
      ),
    );
  }
}
