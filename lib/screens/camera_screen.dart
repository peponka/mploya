import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_theme.dart';
import '../theme/mploya_tokens.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../services/ia_coach_service.dart';
import '../services/claude_ai_service.dart';
import '../services/my_profile_service.dart';
import 'ia_coach_result_screen.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];
  bool _isCameraInitialized = false;
  int _activeCameraIndex = 0;
  bool _isRecording = false;
  bool _isUploading = false;
  bool _isAnalyzing = false;
  int _seconds = 0;
  Timer? _countdownTimer;
  Timer? _secondsTimer;
  // Timer & Teleprompter
  bool _isCountingDown = false;
  int _countdown = 0;
  bool _showTeleprompter = false;
  
  late ScrollController _teleprompterScrollController;

  // Texto dinámico — vacío hasta que el usuario genera su guion con IA
  String _teleprompterText = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _teleprompterScrollController = ScrollController();
    _initCamera();
  }

  Future<void> _initCamera({int? cameraIndex}) async {
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        debugPrint('⚠️ Permiso de cámara denegado');
        return;
      }
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) return;

      // Primera vez: preferir cámara frontal
      if (cameraIndex == null) {
        _activeCameraIndex = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
        );
        if (_activeCameraIndex == -1) _activeCameraIndex = 0;
      } else {
        _activeCameraIndex = cameraIndex;
      }

      _cameraController = CameraController(
        _cameras[_activeCameraIndex],
        ResolutionPreset.medium,
        enableAudio: true,
      );

      await _cameraController!.initialize();
      if (mounted) {
        setState(() => _isCameraInitialized = true);
      }
    } catch (e) {
      debugPrint('Error inicializando cámara: $e');
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isRecording || _isCountingDown) return;
    setState(() => _isCameraInitialized = false);
    await _cameraController?.dispose();
    final nextIndex = (_activeCameraIndex + 1) % _cameras.length;
    await _initCamera(cameraIndex: nextIndex);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _cameraController?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  void _startRecordingProcess() {
    setState(() {
      _isCountingDown = true;
      _countdown = 3;
    });
    
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        
        if (_isCameraInitialized && !_cameraController!.value.isRecordingVideo) {
          try {
            await _cameraController!.startVideoRecording();
          } catch(e) {
            debugPrint('Error iniciando camara: $e');
          }
        }

        setState(() {
          _isCountingDown = false;
          _isRecording = true;
          _seconds = 0;
        });
        
        _secondsTimer = Timer.periodic(const Duration(seconds: 1), (t) {
          setState(() => _seconds++);
        });
        
        // Auto-scroll teleprompter setup based on text length
        if (_showTeleprompter) {
          _startTeleprompterScroll();
        }
      }
    });
  }

  void _startTeleprompterScroll() {
    Future.delayed(const Duration(seconds: 2), () {
      if (_isRecording && _showTeleprompter && _teleprompterScrollController.hasClients) {
        _teleprompterScrollController.animateTo(
          _teleprompterScrollController.position.maxScrollExtent,
          duration: const Duration(seconds: 60),
          curve: Curves.linear,
        );
      }
    });
  }

  void _toggleRecording() async {
    if (_isCountingDown) return;

    if (_isRecording) {
      // STOP
      _countdownTimer?.cancel();
      _secondsTimer?.cancel();
      setState(() => _isRecording = false);
      
      XFile? recordedFile;
      if (_isCameraInitialized && _cameraController!.value.isRecordingVideo) {
        try {
          recordedFile = await _cameraController!.stopVideoRecording();
        } catch(e) {
          debugPrint('Error deteniendo camara: $e');
        }
      }
      
      if (!mounted) return;

      _showPostRecordingSheet(recordedFile, _seconds);
    } else {
      // START
      _startRecordingProcess();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _secondsTimer?.cancel();
    _teleprompterScrollController.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final file = await picker.pickVideo(source: ImageSource.gallery);
    if (file != null && mounted) {
      _showPostRecordingSheet(file, 30); // Estimated duration for gallery videos
    }
  }

  Future<void> _uploadAndUsePitch(XFile file) async {
    final session = AuthService.instance.currentSession;
    if (session == null) {
      _showError(tr('Tenés que iniciar sesión para subir tu video.'));
      return;
    }
    
    final userId = session.user.id;
    
    setState(() => _isUploading = true);

    final url = await StorageService.instance.uploadPitchVideo(userId, file);
    
    if (!mounted) return;

    if (url != null) {
      final error = await AuthService.instance.updatePitchUrl(url);
      if (error == null) {
        bool isStealth = false;
        try {
          final userData = await loadMyProfile();
          final type = userData?['account_type']?.toString().toLowerCase() ?? '';
          isStealth = type == 'stealth' || type.startsWith('confidenc');
        } catch (e, stackTrace) {
          FirebaseCrashlytics.instance.recordError(
            e,
            stackTrace,
            reason: 'camera_screen: leer account_type para stealth',
            fatal: false,
          );
        }

        if (!mounted) return;
        setState(() => _isUploading = false);
        
        if (isStealth) {
           await showCupertinoDialog(
              context: context,
              builder: (ctx) => CupertinoAlertDialog(
                title: Text(tr('Excelente. Protegiendo tu video…')),
                content: Text(tr('Ninguna empresa podrá ver tu rostro ni este video sin tu permiso y sin desbloquear su acceso previamente.')),
                actions: [
                  CupertinoDialogAction(
                    child: Text(tr('Entendido')),
                    onPressed: () => Navigator.pop(ctx),
                  )
                ],
              )
           );
        }
        
        if (mounted) Navigator.pop(context, true); // Devolver true = video subido OK
      } else {
        setState(() => _isUploading = false);
        _showError(error);
      }
    } else {
      setState(() => _isUploading = false);
      _showError(StorageService.instance.lastError ?? tr('Error desconocido'));
    }
  }

  // ── Post-Recording Sheet with IA Coach option ──────────────────────────────

  void _showPostRecordingSheet(XFile? file, int recordedSeconds) {
    if (!mounted) return;

    // Rediseño 26/11/2026: la hoja era oscura, a todo el ancho, y en la compu
    // el video ocupaba toda la pantalla y tapaba los botones. Ahora es clara
    // (estilo mploya.ai), el video entra siempre en la pantalla y en la compu
    // va al lado de las opciones. Las cuatro acciones son las mismas de antes.
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) {
        final size = MediaQuery.sizeOf(ctx);
        final ancho = size.width >= 900;
        const ink = Color(0xFF0E1A3D);

        void cerrarY(VoidCallback accion) {
          Navigator.pop(ctx);
          accion();
        }

        final encabezado = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
              decoration: BoxDecoration(
                color: const Color(0xFFDDF6EA),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(CupertinoIcons.checkmark_circle_fill,
                      size: 15, color: Color(0xFF0E7A4F)),
                  const SizedBox(width: 6),
                  Text(
                    tr('Video de {1} segundos listo', {'1': recordedSeconds}),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0E7A4F),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr('¡Video grabado!'),
              style: const TextStyle(
                fontFamily: 'Titulos',
                fontSize: 29,
                height: 1.05,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr('Miralo antes de publicarlo. Si no te convence, grabalo de nuevo.'),
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: MpTokens.lightTextSecondary,
              ),
            ),
          ],
        );

        final acciones = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _SheetActionButton(
              icon: CupertinoIcons.arrow_up_circle_fill,
              label: tr('Subir video directo'),
              subtitle: tr('Publicar sin análisis de IA'),
              principal: true,
              onTap: () => cerrarY(() {
                if (file != null) _uploadAndUsePitch(file);
              }),
            ),
            const SizedBox(height: 10),
            _SheetActionButton(
              icon: CupertinoIcons.wand_stars,
              label: tr('Analizar con IA'),
              subtitle: tr('Recibí sugerencias para mejorar tu video'),
              tinte: const Color(0xFFFFE7A3),
              onTap: () => cerrarY(() {
                if (file != null) _analyzeWithIACoach(file, recordedSeconds);
              }),
            ),
            const SizedBox(height: 10),
            _SheetActionButton(
              icon: CupertinoIcons.sparkles,
              label: tr('Analizar con IA avanzada'),
              subtitle: tr('Análisis más profundo con IA avanzada'),
              tinte: const Color(0xFFCFE2FA),
              onTap: () => cerrarY(() {
                if (file != null) {
                  _showClaudeTranscriptionSheet(file, recordedSeconds);
                }
              }),
            ),
            const SizedBox(height: 6),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 10),
              onPressed: () => cerrarY(() => setState(() => _seconds = 0)),
              child: Text(
                tr('Descartar'),
                style: const TextStyle(
                  color: MpTokens.lightTextSecondary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );

        final altoVideo = ancho ? size.height * 0.62 : size.height * 0.40;
        final video = file == null
            ? const SizedBox.shrink()
            : _PitchPreviewPlayer(
                file: file,
                altoMaximo: altoVideo,
                anchoMaximo: ancho ? 440 : size.width - 44,
              );

        final contenido = ancho
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  video,
                  const SizedBox(width: 32),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        encabezado,
                        const SizedBox(height: 24),
                        acciones,
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  encabezado,
                  const SizedBox(height: 16),
                  if (file != null) ...[
                    Center(child: video),
                    const SizedBox(height: 18),
                  ],
                  acciones,
                ],
              );

        return Align(
          alignment: ancho ? Alignment.center : Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ancho ? 880 : double.infinity,
              maxHeight: size.height * (ancho ? 0.9 : 0.94),
            ),
            child: Container(
              margin: ancho ? const EdgeInsets.all(24) : EdgeInsets.zero,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F6FA),
                borderRadius: ancho
                    ? BorderRadius.circular(28)
                    : const BorderRadius.vertical(top: Radius.circular(28)),
                border: ancho ? Border.all(color: ink, width: 1.5) : null,
                boxShadow: ancho
                    ? const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))]
                    : null,
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  ancho ? 32 : 22,
                  ancho ? 32 : 12,
                  ancho ? 32 : 22,
                  (ancho ? 24 : MediaQuery.of(ctx).padding.bottom + 12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!ancho) ...[
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0x330E1A3D),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    contenido,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ── IA Coach Analysis Flow ─────────────────────────────────────────────────

  Future<void> _analyzeWithIACoach(XFile file, int recordedSeconds) async {
    final session = AuthService.instance.currentSession;
    if (session == null) {
      _showError(tr('Tenés que iniciar sesión.'));
      return;
    }

    setState(() => _isAnalyzing = true);

    final userId = session.user.id;

    // Step 1: Upload temporarily for analysis
    final url = await StorageService.instance.uploadPitchVideo(userId, file);

    if (!mounted) return;

    if (url == null) {
      setState(() => _isAnalyzing = false);
      _showError(tr('No se pudo subir el video para análisis.'));
      return;
    }

    // Step 2: Analyze with IA Coach
    try {
      final analysis = await IACoachService.instance.analyzePitch(
        videoUrl: url,
        durationSeconds: recordedSeconds,
      );

      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      // Step 3: Show results screen
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => IACoachResultScreen(
            analysis: analysis,
            onReRecord: () {
              // Reset and allow re-recording
              setState(() => _seconds = 0);
            },
            onPublish: () {
              // The video is already uploaded, just update the user profile
              _finalizePitchUpload(url);
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      _showError(tr('Error al analizar: {1}', {'1': e}));
    }
  }

  // ── Claude AI Video Coach Flow ─────────────────────────────────────────────

  void _showClaudeTranscriptionSheet(XFile file, int recordedSeconds) {
    final controller = TextEditingController();
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Container(
          color: const Color(0xFF1C1C1E),
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Escribí lo que decís en tu video'),
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                tr('La IA va a analizar el texto de lo que dijiste en el video.'),
                style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 13),
              ),
              const SizedBox(height: 16),
              CupertinoTextField(
                controller: controller,
                placeholder: tr('Ej: Soy desarrollador con 3 años de experiencia en Flutter...'),
                maxLines: 5,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                placeholderStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(12),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: CupertinoButton(
                  color: const Color(0xFF1F5ED9),
                  borderRadius: BorderRadius.circular(14),
                  onPressed: () {
                    final text = controller.text.trim();
                    if (text.isEmpty) return;
                    Navigator.pop(ctx);
                    _analyzeWithClaude(file, recordedSeconds, text);
                  },
                  child: Text(tr('Analizar'), style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _analyzeWithClaude(XFile file, int recordedSeconds, String transcripcion) async {
    final session = AuthService.instance.currentSession;
    if (session == null) {
      _showError(tr('Tenés que iniciar sesión.'));
      return;
    }

    setState(() => _isAnalyzing = true);

    try {
      final result = await ClaudeAIService.instance.videoCoach(
        transcripcion: transcripcion,
        nombreCandidato: session.user.userMetadata?['name'] as String? ?? tr('Candidato'),
      );

      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      showCupertinoModalPopup<void>(
        context: context,
        builder: (ctx) => _ClaudeVideoCoachSheet(result: result),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      _showError(tr('Error al analizar: {1}', {'1': e}));
    }
  }

  /// Finalizes the pitch upload (updates user profile with the URL)
  Future<void> _finalizePitchUpload(String url) async {
    setState(() => _isUploading = true);

    final error = await AuthService.instance.updatePitchUrl(url);
    if (!mounted) return;

    if (error == null) {
      bool isStealth = false;
      try {
        final userData = await loadMyProfile();
        final type = userData?['account_type']?.toString().toLowerCase() ?? '';
        isStealth = type == 'stealth' || type.startsWith('confidenc');
      } catch (e, stackTrace) {
        FirebaseCrashlytics.instance.recordError(
          e,
          stackTrace,
          reason: 'camera_screen: leer account_type para stealth',
          fatal: false,
        );
      }

      if (!mounted) return;
      setState(() => _isUploading = false);

      if (isStealth) {
        await showCupertinoDialog(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(tr('Excelente. Protegiendo tu video…')),
            content: Text(tr('Ninguna empresa podrá ver tu rostro ni este video sin tu permiso y sin desbloquear su acceso previamente.')),
            actions: [
              CupertinoDialogAction(
                child: Text(tr('Entendido')),
                onPressed: () => Navigator.pop(ctx),
              )
            ],
          ),
        );
      }

      if (mounted) Navigator.pop(context, true);
    } else {
      setState(() => _isUploading = false);
      _showError(error);
    }
  }

  void _showTeleprompterSetup() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => _TeleprompterSetupSheet(
        onScriptGenerated: (script) {
          setState(() {
            _teleprompterText = script;
            _showTeleprompter = true;
          });
        },
      ),
    );
  }

  void _showError(String errMsg) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Ups')),
        content: Text(errMsg),
        actions: [
          CupertinoDialogAction(
            child: const Text('OK'),
            onPressed: () => Navigator.pop(ctx),
          )
        ],
      )
    );
  }

  String _formatTime(int sec) {
    final m = (sec / 60).floor().toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          // ── Camera Preview ──
          Positioned.fill(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(32),
              ),
              child: Container(
                color: const Color(0xFF1E1E1E), // Dark blank background
                child: _isCameraInitialized
                    ? SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _cameraController!.value.previewSize?.height ?? MediaQuery.of(context).size.width,
                            height: _cameraController!.value.previewSize?.width ?? MediaQuery.of(context).size.height,
                            child: CameraPreview(_cameraController!),
                          ),
                        ),
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.video_camera, size: 60, color: Colors.white.withValues(alpha: 0.3)),
                            const SizedBox(height: 16),
                            Text(
                              tr('Cámara inactiva\n(iniciando o sin permiso)'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 13, height: 1.5),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),

          // ── Countdown Overlay ──
          if (_isCountingDown)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.4),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Text(
                      '$_countdown',
                      key: ValueKey(_countdown),
                      style: const TextStyle(
                        fontSize: 120,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        shadows: [Shadow(color: Colors.black45, blurRadius: 20)],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Teleprompter Overlay (Glassmorphism & Fade) ──
          if (_showTeleprompter)
            Positioned(
              top: 100, // Pegado arriba cerca del lente
              left: 16,
              right: 16,
              height: 240,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E).withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 1.5),
                    ),
                    child: Stack(
                      children: [
                        // Scrollable content with ShaderMask for fading edges
                        ShaderMask(
                          shaderCallback: (Rect bounds) {
                            return const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                              stops: [0.0, 0.2, 0.8, 1.0],
                            ).createShader(bounds);
                          },
                          blendMode: BlendMode.dstIn,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                            child: SingleChildScrollView(
                              controller: _teleprompterScrollController,
                              physics: const BouncingScrollPhysics(),
                              child: Column(
                                children: [
                                  // Espacio superior para que la primera linea comience en el lente
                                  const SizedBox(height: 80),
                                  Text(
                                    _teleprompterText,
                                    style: const TextStyle(
                                      fontSize: 32,
                                      height: 1.3,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      shadows: [Shadow(color: Colors.black87, blurRadius: 10)],
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 100), // Espacio extra abajo
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Eye-line indicator (Línea de visión a la altura del lente)
                        const Positioned(
                          top: 90,
                          left: 12,
                          child: Icon(CupertinoIcons.play_arrow_solid, color: MployaTheme.brandAccent, size: 24),
                        ),
                        const Positioned(
                          top: 90,
                          right: 12,
                          child: RotatedBox(
                            quarterTurns: 2,
                            child: Icon(CupertinoIcons.play_arrow_solid, color: MployaTheme.brandAccent, size: 24),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // ── Header / Volver / Teleprompter Toggle ──
          if (!_isRecording && !_isCountingDown)
            Positioned(
              top: 50,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.all(12),
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(30),
                    minimumSize: Size.zero,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 24),
                  ),
                  GestureDetector(
                    onTap: () {
                      if (_showTeleprompter) {
                        // Ya está encendido → apagar
                        setState(() => _showTeleprompter = false);
                      } else if (_teleprompterText.isNotEmpty) {
                        // Tiene guion → encender directo
                        setState(() => _showTeleprompter = true);
                      } else {
                        // Sin guion → abrir setup modal de IA
                        _showTeleprompterSetup();
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: _showTeleprompter
                            ? MployaTheme.brandAccent
                            : Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _showTeleprompter
                              ? Colors.transparent
                              : Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _teleprompterText.isNotEmpty
                                ? CupertinoIcons.text_badge_checkmark
                                : CupertinoIcons.wand_stars,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _teleprompterText.isNotEmpty
                                ? tr('Teleprompter ON')
                                : tr('Teleprompter (opcional)'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Controles Inferiores ──
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isRecording && !_isCountingDown && _teleprompterText.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr('Podés grabar libremente o usar el teleprompter de arriba ☝️'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
                      ),
                    ),
                  ),
                Container(
                  height: 140,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                       AnimatedOpacity(
                        opacity: _isRecording || _isCountingDown ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: GestureDetector(
                          onTap: _isRecording || _isCountingDown ? null : _pickFromGallery,
                          child: Icon(CupertinoIcons.photo_on_rectangle, color: Colors.white.withValues(alpha: 0.8), size: 28),
                        ),
                      ),
                  
                  // Botón rojo central interactivo
                  GestureDetector(
                    onTap: _toggleRecording,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isRecording ? MployaTheme.danger.withValues(alpha: 0.4) : Colors.white, 
                          width: _isRecording ? 6 : 4
                        ),
                      ),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: _isRecording ? 36 : 68,
                          height: _isRecording ? 36 : 68,
                          decoration: BoxDecoration(
                            color: MployaTheme.danger,
                            borderRadius: BorderRadius.circular(_isRecording ? 8 : 40),
                          ),
                        ),
                      ),
                    ),
                  ),

                  AnimatedOpacity(
                    opacity: _isRecording || _isCountingDown ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: GestureDetector(
                      onTap: _switchCamera,
                      child: Icon(CupertinoIcons.switch_camera, color: Colors.white.withValues(alpha: 0.8), size: 28),
                    ),
                  ),
                 ],
               ),
             ),
           ],
         ),
       ),
          
          // ── Badge Superior (Tiempo / Nombre) ──
          Positioned(
            top: 60,
            left: 0,
            right: 0,
            child: Center(
              child: AnimatedOpacity(
                opacity: _isCountingDown ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: _isRecording ? MployaTheme.danger.withValues(alpha: 0.9) : MployaTheme.brandAccent.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _isRecording ? _formatTime(_seconds) : tr('Video de presentación'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── Overlay de Carga de Pitch ──
          if (_isUploading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CupertinoActivityIndicator(radius: 20, color: MployaTheme.brandAccent),
                    SizedBox(height: 24),
                    Text(
                      tr('Subiendo y procesando tu video…'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Overlay de Análisis IA ──
          if (_isAnalyzing)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.85),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Animated IA logo
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.8, end: 1.0),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeInOut,
                      builder: (ctx, val, child) => Transform.scale(
                        scale: val,
                        child: child,
                      ),
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [MployaTheme.brandAccent, NexTheme.premiumEnd],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: MployaTheme.brandAccent.withValues(alpha: 0.4),
                              blurRadius: 30,
                              spreadRadius: 5,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(CupertinoIcons.wand_stars, color: Colors.white, size: 36),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      tr('Analizando tu video…'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr('La IA está evaluando comunicación,\ncontenido, técnica e impacto'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const CupertinoActivityIndicator(radius: 14, color: MployaTheme.brandAccent),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Teleprompter Setup Sheet — Generación de Guion con IA
// ─────────────────────────────────────────────────────────────────────────────

class _ScriptRole {
  final String emoji;
  final String title;
  final String subtitle;
  final String script;

  const _ScriptRole({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.script,
  });
}

List<_ScriptRole> get _kScriptRoles => [
  _ScriptRole(
    emoji: '👨‍💻',
    title: tr('Programador / Tech'),
    subtitle: tr('Dev, arquitecto, data engineer…'),
    script:
        tr('Hola. Soy desarrollador de software y llevo años construyendo productos digitales que escalan.\n\nMe especializo en arquitecturas modernas, APIs robustas y experiencias de usuario que funcionan de verdad. He optimizado sistemas lentos, liderado migraciones críticas y entregado features que duplicaron la retención de usuarios.\n\nNo solo escribo código que funciona: escribo código que el equipo puede leer, mantener y mostrar con orgullo en un code review. Creo en la documentación, en los tests y en los deploys sin drama.\n\nSi estás buscando a alguien que une mentalidad técnica con visión de producto, y que no le teme a un repositorio heredado de 10 años, me encantaría explorar cómo puedo sumar a tu equipo.\n\nHablemos.'),
  ),
  _ScriptRole(
    emoji: '🎨',
    title: tr('Diseñador UI/UX'),
    subtitle: tr('Product design, sistemas de diseño…'),
    script:
        tr('Diseño experiencias que hacen que los usuarios digan "esto se siente increíble" sin saber exactamente por qué.\n\nVengo de un background mixto: empecé en diseño gráfico, migré al producto digital, y hoy vivo en la intersección del diseño de sistemas y la psicología del usuario. Mi proceso siempre arranca del problema real, no de la pantalla en blanco.\n\nEntrevisto usuarios, construyo journeys, itero prototipos de baja y alta fidelidad, y entrego handoffs de Figma que hacen felices a los desarrolladores. He construido design systems desde cero que redujeron el tiempo de desarrollo un 35%.\n\nÚltimamente estoy obsesionado con la accesibilidad y el diseño inclusivo. Creo que el mejor diseño es invisible, funcional y justo para todos.\n\n¿Tu producto necesita claridad, coherencia y un poco de magia? Hablemos.'),
  ),
  _ScriptRole(
    emoji: '💼',
    title: tr('Ventas / Marketing'),
    subtitle: tr('Growth, performance, copywriting…'),
    script:
        tr('Hola. Llevo años convirtiendo atención en conversión y conversión en ingresos predecibles.\n\nHe gestionado estrategias de performance marketing con budgets de cinco cifras mensuales, optimizado funnels de ventas B2B y B2C, y construido pipelines de prospección que funcionan mientras duermo. Los números me gustan, pero lo que realmente me mueve es entender por qué la gente compra.\n\nNo soy solo ejecutor: soy estratega. He detectado oportunidades de mercado que el equipo tenía frente a los ojos y no estaba viendo, y he pivotado campañas en tiempo real cuando los datos lo pedían.\n\nSi tu empresa necesita alguien que cierre deals, escale canales digitales y hable el lenguaje del ROI, soy tu próximo fichaje.\n\nHagamos match.'),
  ),
  _ScriptRole(
    emoji: '🎬',
    title: tr('Creativo / Audiovisual'),
    subtitle: tr('Video, motion, dirección creativa…'),
    script:
        tr('Cuento historias que la gente no puede ignorar.\n\nHe producido contenido para marcas con millones de seguidores, dirigido campañas audiovisuales de 360 grados y editado piezas que se viralizaron sin presupuesto de medios. El storytelling no es solo una habilidad para mí, es la lente con la que veo todos los proyectos.\n\nManejo el proceso completo: concepto, guion, producción, postproducción y distribución. Me adapto igual de bien a un brief de 10 páginas que a "necesitamos algo para mañana".\n\nTrabajo bien en equipo, mejor aún cuando me dan la suficiente autonomía creativa para sorprender. He colaborado con agencias, startups y equipos in-house, y siempre entrego antes del deadline.\n\nSi buscas a alguien que convierta tu visión en imágenes que impactan, empecemos hoy.'),
  ),
  _ScriptRole(
    emoji: '📊',
    title: tr('Data / Analítica'),
    subtitle: tr('BI, ciencia de datos, producto…'),
    script:
        tr('Convierto datos en decisiones que mueven el negocio.\n\nTengo experiencia construyendo dashboards ejecutivos, modelos predictivos y pipelines de datos que alimentan decisiones en tiempo real. He trabajado con equipos de producto, marketing y finanzas, ayudando a cada uno a hacer las preguntas correctas antes de buscar las respuestas.\n\nNo soy solo alguien que corre queries: soy el puente entre el dato crudo y la estrategia. He encontrado oportunidades de revenue escondidas en datasets que nadie estaba mirando y he construido alertas que previenen problemas antes de que escalen.\n\nDomino SQL, Python y las herramientas de BI más usadas en la industria. Pero más importante que las herramientas es la curiosidad: siempre quiero entender el "por qué" detrás del número.\n\nSi tu empresa quiere tomar mejores decisiones más rápido, hablemos.'),
  ),
];

class _TeleprompterSetupSheet extends StatefulWidget {
  final void Function(String script) onScriptGenerated;

  const _TeleprompterSetupSheet({required this.onScriptGenerated});

  @override
  State<_TeleprompterSetupSheet> createState() =>
      _TeleprompterSetupSheetState();
}

class _TeleprompterSetupSheetState extends State<_TeleprompterSetupSheet> {
  bool _isGenerating = false;
  String _generatingLabel = '';
  late final TextEditingController _customScriptController;

  @override
  void initState() {
    super.initState();
    _customScriptController = TextEditingController();
  }

  @override
  void dispose() {
    _customScriptController.dispose();
    super.dispose();
  }

  Future<void> _selectRole(_ScriptRole role) async {
    setState(() {
      _isGenerating = true;
      _generatingLabel = role.title;
    });

    // Simula el tiempo de generación IA (1.2 s — se siente más natural que 1 s exacto)
    await Future.delayed(const Duration(milliseconds: 1200));

    if (!mounted) return;
    widget.onScriptGenerated(role.script);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xF2161616),
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(color: Color(0x28FFFFFF), width: 0.5),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Asa ──
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ── Header ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: MployaTheme.brandAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        CupertinoIcons.wand_stars,
                        color: MployaTheme.brandAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Generar guion con IA'),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Plus Jakarta Sans',
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          tr('Elegí tu perfil profesional'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 13,
                            fontFamily: 'Plus Jakarta Sans',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // ── Lista de roles / Loading overlay ──
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: _isGenerating
                    ? Padding(
                        key: const ValueKey('loading'),
                        padding: EdgeInsets.only(
                            top: 28, bottom: 28 + bottomPadding),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CupertinoActivityIndicator(
                              radius: 16,
                              color: MployaTheme.brandAccent,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              tr('La IA está escribiendo tu guion…'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                fontFamily: 'Plus Jakarta Sans',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _generatingLabel,
                              style: const TextStyle(
                                color: MployaTheme.brandAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'Plus Jakarta Sans',
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        key: const ValueKey('roles'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: CupertinoTextField(
                                    controller: _customScriptController,
                                    placeholder: tr('Escribí o pegá acá tu propio guion…'),
                                    placeholderStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 14),
                                    style: const TextStyle(color: Colors.white, fontSize: 14),
                                    maxLines: 3,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                CupertinoButton(
                                  padding: const EdgeInsets.all(12),
                                  color: MployaTheme.brandAccent,
                                  borderRadius: BorderRadius.circular(12),
                                  minimumSize: const Size(0, 0),
                                  onPressed: () {
                                    if (_customScriptController.text.trim().isNotEmpty) {
                                      widget.onScriptGenerated(_customScriptController.text.trim());
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  child: const Icon(CupertinoIcons.play_arrow_solid, color: Colors.white, size: 20),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                tr('O elegí una plantilla generada por IA:'),
                                style: TextStyle(color: Colors.white54, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                          ..._kScriptRoles.map((role) => _RoleRow(
                                role: role,
                                onTap: () => _selectRole(role),
                              )),
                          SizedBox(height: 12 + bottomPadding),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  final _ScriptRole role;
  final VoidCallback onTap;

  const _RoleRow({required this.role, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Colors.white.withValues(alpha: 0.07),
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          children: [
            // Emoji avatar
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(role.emoji,
                    style: const TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Plus Jakarta Sans',
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    role.subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 12,
                      fontFamily: 'Plus Jakarta Sans',
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 14,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ],
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// Sheet Action Button — Used in post-recording bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

/// Preview real del video recién grabado, antes de elegir qué hacer con él
/// — CANDIDATO TANDA 3 (`revisa tu video candidato.png`). Usa `video_player`,
/// ya dependencia del proyecto — no crea un segundo sistema de video. Si no
/// logra inicializar (plataforma sin soporte, archivo no legible) se omite en
/// silencio: el resto del sheet sigue funcionando exactamente igual que antes
/// de este cambio, nunca bloquea el flujo de publicar/analizar/descartar.
class _PitchPreviewPlayer extends StatefulWidget {
  /// El video nunca pasa de este alto: así entra en la pantalla y deja
  /// ver los botones, sea vertical (celular) u horizontal (compu).
  final double altoMaximo;
  const _PitchPreviewPlayer({
    required this.file,
    this.altoMaximo = 420,
    this.anchoMaximo = 460,
  });

  final double anchoMaximo;
  final XFile file;

  @override
  State<_PitchPreviewPlayer> createState() => _PitchPreviewPlayerState();
}

class _PitchPreviewPlayerState extends State<_PitchPreviewPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    try {
      final controller = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(widget.file.path))
          : VideoPlayerController.file(File(widget.file.path));
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (e) {
      debugPrint('Preview de pitch: no se pudo inicializar ($e)');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        if (c.value.position >= c.value.duration) {
          c.seekTo(Duration.zero);
        }
        c.play();
      }
    });
  }

  String _formatearDuracion(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) return const SizedBox.shrink();
    if (controller == null) {
      // Mientras carga, el lugar del video ya ocupa su espacio: así la hoja
      // no salta cuando aparece.
      final alto = widget.altoMaximo;
      return Container(
        height: alto,
        width: (alto * 9 / 16).clamp(0, widget.anchoMaximo).toDouble(),
        decoration: BoxDecoration(
          color: const Color(0xFF13203A),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(
          child: CupertinoActivityIndicator(color: Colors.white),
        ),
      );
    }

    final aspect = controller.value.aspectRatio;
    final relacion = aspect == 0 ? 9 / 16 : aspect;
    var ancho = widget.altoMaximo * relacion;
    if (ancho > widget.anchoMaximo) ancho = widget.anchoMaximo;
    return SizedBox(
      height: ancho / relacion,
      width: ancho,
      child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: relacion,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            VideoPlayer(controller),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePlay,
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final playing = controller.value.isPlaying;
                  return AnimatedOpacity(
                    opacity: playing ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.18),
                      child: Center(
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final value = controller.value;
                  return Container(
                    padding: const EdgeInsets.fromLTRB(10, 20, 10, 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 20,
                          child: VideoProgressIndicator(
                            controller,
                            allowScrubbing: true,
                            padding: EdgeInsets.zero,
                            colors: const VideoProgressColors(
                              playedColor: MpTokens.primary,
                              bufferedColor: Colors.white24,
                              backgroundColor: Colors.white12,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatearDuracion(value.position),
                              style: const TextStyle(color: Colors.white, fontSize: 11),
                            ),
                            Text(
                              _formatearDuracion(value.duration),
                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SheetActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  /// La acción principal va en negro; el resto, en blanco con borde.
  final bool principal;

  /// Color del cuadradito del ícono en las acciones secundarias.
  final Color tinte;

  const _SheetActionButton({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.principal = false,
    this.tinte = const Color(0xFFEFF1F4),
  });

  static const _ink = Color(0xFF0E1A3D);

  @override
  Widget build(BuildContext context) {
    final texto = principal ? Colors.white : _ink;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
          decoration: BoxDecoration(
            color: principal ? _ink : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _ink, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: principal ? const Color(0xFFFFC531) : tinte,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _ink, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: texto,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: principal
                            ? Colors.white.withValues(alpha: 0.75)
                            : MpTokens.lightTextSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_forward,
                size: 16,
                color: principal
                    ? Colors.white.withValues(alpha: 0.7)
                    : MpTokens.lightTextSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Claude Video Coach Result Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _ClaudeVideoCoachSheet extends StatelessWidget {
  final ClaudeVideoCoachResult result;

  const _ClaudeVideoCoachSheet({required this.result});

  @override
  Widget build(BuildContext context) {
    final score = result.puntuacionGeneral;
    final scoreColor = score >= 75
        ? NexTheme.premiumEnd
        : score >= 50
            ? const Color(0xFFFFB800)
            : const Color(0xFFFF4444);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        color: const Color(0xFF111111),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Column(
          children: [
            // Handle
            const SizedBox(height: 12),
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 56, height: 56,
                    decoration: BoxDecoration(
                      color: scoreColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '$score',
                        style: TextStyle(color: scoreColor, fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Análisis de IA'),
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          result.resumen,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 13, height: 1.4),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Divider(color: Colors.white12, height: 1),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).padding.bottom + 20),
                children: [
                  // Puntuaciones
                  if (result.puntuaciones.isNotEmpty) ...[
                    Text(tr('Puntuaciones'), style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8)),
                    const SizedBox(height: 10),
                    ...result.puntuaciones.entries.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(child: Text(e.key[0].toUpperCase() + e.key.substring(1), style: const TextStyle(color: Colors.white, fontSize: 14))),
                          Text('${e.value}/10', style: TextStyle(color: scoreColor, fontSize: 14, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    )),
                    const SizedBox(height: 16),
                  ],
                  // Puntos fuertes
                  if (result.puntosFuertes.isNotEmpty) ...[
                    Text(tr('Puntos fuertes'), style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8)),
                    const SizedBox(height: 10),
                    ...result.puntosFuertes.map((p) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('✓ ', style: TextStyle(color: NexTheme.premiumEnd, fontSize: 14)),
                          Expanded(child: Text(p, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4))),
                        ],
                      ),
                    )),
                    const SizedBox(height: 16),
                  ],
                  // Áreas de mejora
                  if (result.areasMejora.isNotEmpty) ...[
                    Text(tr('Áreas de mejora'), style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8)),
                    const SizedBox(height: 10),
                    ...result.areasMejora.map((a) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12, width: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.area, style: const TextStyle(color: Color(0xFFFFB800), fontSize: 13, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(a.sugerencia, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4)),
                        ],
                      ),
                    )),
                  ],
                  // Frase destacada
                  if (result.fraseDestacada != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF1F5ED9), Color(0xFF3D84EA)]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('Frase destacada'), style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8)),
                          const SizedBox(height: 6),
                          Text('"${result.fraseDestacada}"', style: const TextStyle(color: Colors.white, fontSize: 14, fontStyle: FontStyle.italic, height: 1.4)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
