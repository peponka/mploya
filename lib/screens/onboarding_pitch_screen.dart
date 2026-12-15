import 'dart:async';

import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../services/my_profile_service.dart';
import 'camera_screen.dart';
import 'micro_pitch_web_stub.dart'
    if (dart.library.html) 'micro_pitch_web_recorder.dart';
import '../navigation/main_navigation.dart';
import 'talent_onboarding_complete_screen.dart';
import 'freelancer/freelancer_servicio_screen.dart';
import '../l10n/tr.dart';
import '../theme/mploya_tokens.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/candidato/cand_ui.dart' show candFormatoDe, CandFormato;

class OnboardingPitchScreen extends StatefulWidget {
  final bool isCompany;

  const OnboardingPitchScreen({super.key, required this.isCompany});

  @override
  State<OnboardingPitchScreen> createState() => _OnboardingPitchScreenState();
}

class _OnboardingPitchScreenState extends State<OnboardingPitchScreen> {
  final bool _isRecording = false;
  bool _isUploading = false;
  int _seconds = 0;
  Timer? _timer;

  /// El confidencial: la empresa no ve su video hasta desbloquearlo, así que
  /// no se le dice "es lo primero que ven las empresas".
  bool _esConfidencial = false;

  /// Freelancer (dic 2026): después del video carga su primer servicio.
  bool _esFreelancer = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isCompany) {
      loadMyProfile().then((u) {
        final t = (u?['account_type'] ?? '').toString().toLowerCase();
        if (!mounted) return;
        if (t == 'confidencial' || t == 'stealth') {
          setState(() => _esConfidencial = true);
        } else if (t == 'freelancer') {
          setState(() => _esFreelancer = true);
        }
      }).catchError((_) {});
    }
  }

  String get _bajadaCandidato => _esConfidencial
      ? tr('Solo lo ven las empresas que te desbloquean. Seguí estos 3 pasos y listo.')
      : tr('Es lo primero que ven las empresas. Seguí estos 3 pasos y listo.');

  void _finishAndEnterMploya() async {
    _timer?.cancel();

    if (widget.isCompany) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          final userData = await loadMyProfile();

          if (userData != null) {
            final title = userData['headline']?.toString().isEmpty ?? true
                ? 'Nueva Vacante'
                : userData['headline'];
            final companyName =
                userData['company'] ??
                userData['name'] ??
                'Empresa Confidencial';

            await Supabase.instance.client.from('jobs').insert({
              'company_id': user.id,
              'company_name': companyName,
              'title': title,
              'description':
                  userData['about'] ?? 'Oferta publicada desde onboarding.',
              'location': userData['location'] ?? 'Remoto',
              'modality': 'remote',
              'seniority': 'mid',
              'salary_range': 'A convenir',
            });
            debugPrint(
              'Vacante auto-creada en onboarding (direct insert sin tags).',
            );
          }
        } catch (e) {
          debugPrint('Error auto-creando vacante directa: $e');
          if (mounted) {
            await showCupertinoDialog(
              context: context,
              builder: (ctx) => CupertinoAlertDialog(
                title: Text(tr('No pudimos crear la vacante')),
                content: Text(e.toString()),
                actions: [
                  CupertinoDialogAction(
                    child: Text(tr('Entendido')),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            );
          }
        }
      }

      if (!mounted) return;

      // ADENDA 29/8/2026: antes abría el tour de 5 pantallas
      // (OnboardingTourScreen), sacado de toda la app a pedido de Pedro. El
      // dashboard de Empresa ahora explica "cómo funciona" con un coach mark
      // contextual — ver CoachMarkService.showEmpresaDashboardTour.
      Navigator.of(context, rootNavigator: true).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const MainNavigation(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 600),
        ),
      );
      return;
    }

    if (!mounted) return;

    var esFreelancer = _esFreelancer;
    if (!esFreelancer) {
      try {
        final prefs = await SharedPreferences.getInstance();
        esFreelancer = prefs.getString('mploya_account_type') == 'freelancer';
      } catch (_) {}
      if (!mounted) return;
    }
    if (esFreelancer) {
      // Paso 3 de 3 del alta freelancer: su primer servicio con precio.
      Navigator.of(context, rootNavigator: true).pushReplacement(
        CupertinoPageRoute(
          builder: (ctx) => FreelancerServicioScreen(
            registro: true,
            alTerminar: () => Navigator.of(ctx, rootNavigator: true)
                .pushReplacement(
              CupertinoPageRoute(
                builder: (_) => const TalentOnboardingCompleteScreen(),
              ),
            ),
          ),
        ),
      );
      return;
    }

    Navigator.of(context, rootNavigator: true).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const TalentOnboardingCompleteScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  void _showPitchSuccessDialog() {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('¡Video listo!')),
        content: Text(
          tr('Tu video ya quedó guardado. Ahora te mostramos cómo quedó tu perfil.'),
        ),
        actions: [
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _seconds = 0);
            },
            child: Text(tr('Grabar de nuevo')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _finishAndEnterMploya();
            },
            child: Text(tr('Continuar')),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message, {required VoidCallback onRetry}) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('No pudimos subir el video')),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              onRetry();
            },
            child: Text(tr('Reintentar')),
          ),
        ],
      ),
    );
  }

  void _showValidationAlert(String message) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Completar perfil')),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  Future<void> _handleVideoReady(XFile file) async {
    final user = Supabase.instance.client.auth.currentUser;

    setState(() => _isUploading = true);

    try {
      final videoUrl = await StorageService.instance.uploadPitchVideo(
        user?.id ?? 'anonymous',
        file,
      );

      if (!mounted) return;

      if (videoUrl == null) {
        setState(() => _isUploading = false);
        _showErrorDialog(
          StorageService.instance.lastError ??
              tr('No pudimos subir el video. Probá de nuevo.'),
          onRetry: () => _handleVideoReady(file),
        );
        return;
      }

      if (user != null) {
        final profileError = await AuthService.instance.updatePitchUrl(videoUrl);
        if (!mounted) return;
        if (profileError != null) {
          setState(() => _isUploading = false);
          _showErrorDialog(
            'El video se subio, pero no se pudo guardar en tu perfil: $profileError',
            onRetry: () async {
              setState(() => _isUploading = true);
              await AuthService.instance.updatePitchUrl(videoUrl);
              if (mounted) setState(() => _isUploading = false);
              if (mounted) _showPitchSuccessDialog();
            },
          );
          return;
        }
      }

      setState(() => _isUploading = false);
      _showPitchSuccessDialog();
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        _showErrorDialog(
          'Error inesperado: ${e.toString()}',
          onRetry: () => _handleVideoReady(file),
        );
      }
    }
  }

  Future<void> _toggleRecording() async {
    if (kIsWeb) {
      final file = await WebRecorderHelper.recordVideo(context);
      if (!mounted) return;
      if (file != null) {
        await _handleVideoReady(file);
      }
      return;
    }

    final result = await Navigator.of(
      context,
    ).push<bool>(CupertinoPageRoute(builder: (_) => const CameraScreen()));

    if (!mounted) return;

    if (result == true) {
      _showPitchSuccessDialog();
    }
  }

  Future<void> _pickFromGallery() async {
    showCupertinoModalPopup(
      context: context,
      builder: (BuildContext context) => CupertinoActionSheet(
        title: Text(tr('Agregar video')),
        message: Text(tr('¿De dónde querés sacar el video?')),
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () async {
              Navigator.pop(context);
              final camStatus = await Permission.camera.request();
              final micStatus = await Permission.microphone.request();
              if (camStatus.isGranted && micStatus.isGranted) {
                final picker = ImagePicker();
                final file = await picker.pickVideo(
                  source: ImageSource.camera,
                  maxDuration: const Duration(seconds: 60),
                );
                if (file != null && mounted) {
                  await _handleVideoReady(file);
                }
              } else {
                _showValidationAlert(
                  tr('Hace falta permiso para usar la cámara y el micrófono.'),
                );
              }
            },
            child: Text(tr('Grabar con la cámara')),
          ),
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(context);
              final picker = ImagePicker();
              final file = await picker.pickVideo(source: ImageSource.gallery);
              if (file != null && mounted) {
                await _handleVideoReady(file);
              }
            },
            child: Text(tr('Subir desde la galería')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () {
            Navigator.pop(context);
          },
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  Future<void> _subirDeLaCompu() async {
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (file != null && mounted) await _handleVideoReady(file);
  }

  Widget _desk() {
    final pasos = [
      ('1', cpAmarillo, tr('Quién sos'), tr('Tu nombre y a qué te dedicás.'), '0 – 15 s'),
      ('2', cpVerde, tr('Qué sabés hacer'), tr('Dónde generás más valor, con un ejemplo.'), '15 – 40 s'),
      ('3', cpVioleta, _esFreelancer ? tr('Qué ofrecés') : tr('Qué buscás'), _esFreelancer ? tr('Tus servicios y para qué clientes trabajás.') : tr('Puesto, industria o modalidad que te interesa.'), '40 – 60 s'),
    ];
    final consejos = [
      ('💡', tr('Buena luz de frente'), const Color(0xFFFFF4D6)),
      ('👀', tr('Mirá a la cámara'), const Color(0xFFE8F0FF)),
      ('🤫', tr('Lugar silencioso'), const Color(0xFFDDF6EA)),
    ];

    return CandPaginaCompu(
      titulo: widget.isCompany
          ? tr('Video de presentación')
          : tr('Tu video de presentación'),
      onCerrar: _isUploading ? () {} : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 380,
            child: AspectRatio(
              aspectRatio: 9 / 17,
              child: Container(
                decoration: BoxDecoration(
                  color: MpTokens.primary,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: cpInk, width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      left: 18,
                      top: 18,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0x590E1A3D),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '● 0:00 / 1:00',
                          style: TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: _isUploading
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CupertinoActivityIndicator(
                                    radius: 16, color: Color(0xFFFFFFFF)),
                                const SizedBox(height: 14),
                                _TextoSubida(
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFFFFFFF),
                                  ),
                                ),
                              ],
                            )
                          : Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                color: const Color(0x26FFFFFF),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: const Color(0x80FFFFFF), width: 2),
                              ),
                              child: const Icon(CupertinoIcons.videocam_fill,
                                  size: 52, color: Color(0xFFFFFFFF)),
                            ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 18,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        decoration: BoxDecoration(
                          color: const Color(0xF2FFFFFF),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${tr('Paso 1')} · 0 – 15 s',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: MpTokens.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('Contá quién sos y a qué te dedicás'),
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 18,
                                height: 1.15,
                                color: cpInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 56),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                cpTitular(
                  tr('Presentate en un minuto'),
                  bajada: _bajadaCandidato,
                  tamano: 46,
                ),
                const SizedBox(height: 22),
                for (final p in pasos) ...[
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    decoration: cpTarjeta(radio: 20),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.$2,
                            shape: BoxShape.circle,
                            border: Border.all(color: cpInk, width: 1.5),
                          ),
                          child: Text(
                            p.$1,
                            style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 19,
                              color: cpInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.$3,
                                  style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                      color: cpInk)),
                              Text(p.$4,
                                  style: const TextStyle(
                                      fontSize: 14, color: cpTexto2)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4F5F7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            p.$5,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cpInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in consejos)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: c.$3,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${c.$1} ${c.$2}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cpInk,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: cpClic(
                        onTap: _isUploading ? null : _toggleRecording,
                        child: Opacity(
                          opacity: _isUploading ? 0.5 : 1,
                          child: Container(
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4136),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: cpInk, width: 1.5),
                              boxShadow: const [
                                BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                              ],
                            ),
                            child: Text(
                              '● ${tr('Grabar ahora')}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFFFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      // Texto corto en la compu (6/12/2026): el largo quedaba
                      // cortado ("Subir un video que ya").
                      child: cpPildora(
                        '⬆ ${tr('Subir video')}',
                        _isUploading ? null : _subirDeLaCompu,
                        alto: 56,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  tr('Máximo 1 minuto. Lo podés regrabar cuando quieras.'),
                  style: const TextStyle(fontSize: 13.5, color: cpTexto2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(int sec) {
    final m = (sec / 60).floor().toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (candFormatoDe(context) == CandFormato.desktop) return _desk();
    return _movil();
  }

  // ── Celular (bocetos 46 y 68, aprobados 26/11/2026) ─────────────────────

  Widget _movil() {
    final pasos = widget.isCompany
        ? [
            ('1', cpAmarillo, tr('Quiénes son'), tr('Presentá tu empresa y a qué se dedican.')),
            ('2', cpVerde, tr('Qué los hace únicos'), tr('Cultura, equipo y forma de trabajar.')),
            ('3', cpVioleta, tr('A quién buscan'), tr('El tipo de talento que quieren sumar.')),
          ]
        : [
            ('1', cpAmarillo, tr('Quién sos'), tr('Tu nombre y a qué te dedicás.')),
            ('2', cpVerde, tr('Qué sabés hacer'), tr('Dónde generás más valor, con un ejemplo.')),
            ('3', cpVioleta, _esFreelancer ? tr('Qué ofrecés') : tr('Qué buscás'), _esFreelancer ? tr('Tus servicios y para qué clientes trabajás.') : tr('Puesto, industria o modalidad que te interesa.')),
          ];
    final consejos = [
      ('💡', tr('Buena luz de frente'), const Color(0xFFFFF4D6)),
      ('👀', tr('Mirá a la cámara'), const Color(0xFFE8F0FF)),
      ('🤫', tr('Lugar silencioso'), const Color(0xFFDDF6EA)),
    ];
    final grabar = kIsWeb ? _toggleRecording : _pickFromGallery;

    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: tr('Volver'),
                    child: GestureDetector(
                      onTap: _isUploading
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: cpInk, width: 1.5),
                        ),
                        child: const Icon(CupertinoIcons.chevron_back,
                            size: 17, color: cpInk),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr('Video de presentación'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: cpInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                children: [
                  Text(
                    widget.isCompany
                        ? tr('Presentá tu empresa en un minuto')
                        : tr('Presentate en un minuto'),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 27.5,
                      height: 1.04,
                      letterSpacing: -0.6,
                      color: cpInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.isCompany
                        ? tr('Es lo primero que ven los candidatos. Seguí estos 3 pasos.')
                        : _bajadaCandidato,
                    style: const TextStyle(
                        fontSize: 14, height: 1.4, color: cpTexto2),
                  ),
                  const SizedBox(height: 16),
                  for (final p in pasos) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: cpTarjeta(radio: 18),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.$2,
                              shape: BoxShape.circle,
                              border: Border.all(color: cpInk, width: 1.5),
                            ),
                            child: Text(
                              p.$1,
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 19,
                                color: cpInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.$3,
                                    style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: cpInk)),
                                Text(p.$4,
                                    style: const TextStyle(
                                        fontSize: 12.5, color: cpTexto2)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in consejos)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: c.$3,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${c.$1} ${c.$2}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: cpInk,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4D6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      widget.isCompany
                          ? tr('"Somos una empresa en crecimiento que valora la acción, la claridad y las ganas de construir. Hoy buscamos sumar a alguien que genere impacto desde el primer mes."')
                          : tr('"Soy una persona proactiva, con foco en resultados y ganas de crecer en un lugar donde pueda aportar criterio, ejecución y buena energía."'),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        fontStyle: FontStyle.italic,
                        color: cpInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GestureDetector(
                    onTap: _isUploading ? null : grabar,
                    child: Opacity(
                      opacity: _isUploading ? 0.6 : 1,
                      child: Container(
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4136),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: cpInk, width: 1.5),
                          boxShadow: const [
                            BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                          ],
                        ),
                        child: _isUploading
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CupertinoActivityIndicator(
                                      color: Color(0xFFFFFFFF)),
                                  const SizedBox(width: 10),
                                  _TextoSubida(
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                '● ${tr('Grabar ahora')}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFFFFF),
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  cpPildora(
                    '⬆ ${tr('Subir un video que ya tengo')}',
                    _isUploading ? null : _subirDeLaCompu,
                    alto: 46,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('Máximo 1 minuto. Lo podés regrabar cuando quieras.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: cpTexto2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Versión anterior de celular (se deja por si hay que volver atrás).
  // ignore: unused_element
  Widget _movilAnterior(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFE5F5FD),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                children: [
                  Row(
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 44),
                        onPressed: _isUploading
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5F5FD)),
                          ),
                          child: const Icon(
                            CupertinoIcons.chevron_back,
                            color: Color(0xFF15163D),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1F5ED9), Color(0xFF3D84EA)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          tr('Tu video'),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 44),
                        onPressed: _isUploading
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5F5FD)),
                          ),
                          child: const Icon(
                            CupertinoIcons.xmark,
                            color: Color(0xFF15163D),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Video de presentación'),
                            style: TextStyle(
                              color: Color(0xFF15163D),
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.2,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.isCompany
                                ? tr('Mostrá en un minuto qué hace especial a tu empresa y a quién estás buscando.')
                                : tr('Mostrá en un minuto tu energía, tu foco y el tipo de oportunidad que buscás.'),
                            style: const TextStyle(
                              color: Color(0xFF69708F),
                              fontSize: 16,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 22),
                          const _PitchProgressRow(),
                          const SizedBox(height: 22),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: const Color(0xFFE5F5FD),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      CupertinoIcons.lightbulb_fill,
                                      color: Color(0xFF1F5ED9),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      tr('Guía rápida'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF15163D),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                _GuideBullet(
                                  text: widget.isCompany
                                      ? tr('Contá qué ofrece tu empresa y qué talento querés sumar.')
                                      : tr('Contá qué sabés hacer y dónde generás más valor.'),
                                ),
                                const SizedBox(height: 10),
                                _GuideBullet(
                                  text: widget.isCompany
                                      ? tr('Hablá claro, con buena luz y una propuesta concreta.')
                                      : tr('Mencioná el tipo de puesto, industria o modalidad que buscás.'),
                                ),
                                const SizedBox(height: 10),
                                _GuideBullet(
                                  text:
                                      tr('El video es obligatorio para usar Mploya completo.'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0D1A32), Color(0xFF1A2B4A)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(30),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF1F5ED9,
                                  ).withValues(alpha: 0.18),
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        _isUploading
                                            ? tr('Subiendo…')
                                            : _isRecording
                                            ? _formatTime(_seconds)
                                            : tr('Máx. 60 segundos'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.10,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        kIsWeb
                                            ? tr('Grabación en el navegador')
                                            : tr('Cámara del teléfono'),
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.82,
                                          ),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 22),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  // ADENDA 30/8/2026 — este recuadro se veía
                                  // como un botón de grabar y no lo era: el
                                  // círculo rojo era decoración sin gesto, y
                                  // la única vía real era el botón de abajo.
                                  // Ahora hace lo mismo que ese botón.
                                  onTap: _isUploading
                                      ? null
                                      : (kIsWeb
                                            ? _toggleRecording
                                            : _pickFromGallery),
                                  child: Container(
                                    // Altura MÍNIMA, no fija: antes era
                                    // `AspectRatio(16/9)` y el contenido no
                                    // entraba —36 px de overflow—, porque los
                                    // textos envuelven distinto en cada ancho.
                                    constraints: const BoxConstraints(
                                      minHeight: 190,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 20,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(24),
                                      color: Colors.white.withValues(
                                        alpha: 0.06,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.10,
                                        ),
                                      ),
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Positioned.fill(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.white.withValues(
                                                    alpha: 0.04,
                                                  ),
                                                  Colors.white.withValues(
                                                    alpha: 0.01,
                                                  ),
                                                ],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 94,
                                              height: 94,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Colors.white.withValues(
                                                  alpha: 0.10,
                                                ),
                                                border: Border.all(
                                                  color: Colors.white,
                                                  width: 3,
                                                ),
                                              ),
                                              child: Center(
                                                child: Container(
                                                  width: _isRecording ? 38 : 74,
                                                  height: _isRecording
                                                      ? 38
                                                      : 74,
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFFF5A5F,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          _isRecording
                                                              ? 10
                                                              : 40,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 18),
                                            Text(
                                              _isUploading
                                                  ? tr('Estamos subiendo tu video')
                                                  : kIsWeb
                                                  ? tr('Grabá con la cámara o subí un video que ya tengas')
                                                  : tr('Grabá ahora o usá un video de tu galería'),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              widget.isCompany
                                                  ? tr('Queremos entender tu cultura, tu propuesta y el perfil que necesitás.')
                                                  : tr('Queremos verte como te presentarías ante una empresa.'),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.white.withValues(
                                                  alpha: 0.74,
                                                ),
                                                fontSize: 14,
                                                height: 1.4,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: const Color(0xFFE5F5FD),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      CupertinoIcons.sparkles,
                                      color: Color(0xFF1F5ED9),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      tr('Idea sugerida'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF15163D),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  widget.isCompany
                                      ? tr('"Somos una empresa en crecimiento que valora la acción, la claridad y las ganas de construir. Hoy buscamos sumar a alguien que genere impacto desde el primer mes."')
                                      : tr('"Soy una persona proactiva, con foco en resultados y ganas de crecer en un lugar donde pueda aportar criterio, ejecución y buena energía."'),
                                  style: const TextStyle(
                                    color: Color(0xFF4A5073),
                                    fontSize: 15,
                                    height: 1.55,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: _isUploading
                              ? null
                              : () => Navigator.of(context).maybePop(),
                          child: Container(
                            height: 60,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFE5F5FD),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              tr('Atrás'),
                              style: TextStyle(
                                color: Color(0xFF1F5ED9),
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 2,
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: _isUploading
                              ? null
                              : (kIsWeb ? _toggleRecording : _pickFromGallery),
                          child: Container(
                            height: 60,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF1F5ED9), Color(0xFF3D84EA)],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF1F5ED9,
                                  ).withValues(alpha: 0.25),
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: _isUploading
                                ? const CupertinoActivityIndicator(
                                    color: Colors.white,
                                  )
                                : Text(
                                    kIsWeb ? tr('Grabar ahora') : tr('Subir video'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PitchProgressRow extends StatelessWidget {
  const _PitchProgressRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(4, (index) {
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: index == 3 ? 0 : 8),
            height: 8,
            decoration: BoxDecoration(
              color: const Color(0xFF1F5ED9),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        );
      }),
    );
  }
}

class _GuideBullet extends StatelessWidget {
  final String text;

  const _GuideBullet({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          margin: const EdgeInsets.only(top: 1),
          decoration: const BoxDecoration(
            color: Color(0xFFE5F5FD),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            CupertinoIcons.check_mark,
            size: 14,
            color: Color(0xFF1F5ED9),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF4A5073),
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}


/// "Preparando tu video… 40%" mientras se achica en el celular y "Subiendo tu
/// video…" mientras se manda (2/12/2026): antes sólo decía "Subiendo" y la
/// espera parecía más larga de lo que era.
class _TextoSubida extends StatelessWidget {
  const _TextoSubida({required this.style});
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: StorageService.instance.progresoPreparacion,
      builder: (_, p, __) => Text(
        p == null
            ? tr('Subiendo tu video…')
            : tr('Preparando tu video… {1}%', {'1': (p * 100).round()}),
        style: style,
      ),
    );
  }
}
