import 'dart:async';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../services/auth_service.dart';
import '../l10n/tr.dart';
import '../widgets/language_picker.dart';
import '../services/my_profile_service.dart';
import '../navigation/main_navigation.dart';
import '../services/deep_link_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../screens/role_selection_screen.dart';
import '../screens/onboarding_pitch_screen.dart';

import '../screens/candidate_profile_form_screen.dart';
import '../screens/stealth_profile_form_screen.dart';
import '../screens/company_profile_form_screen.dart';
import '../screens/headhunter_profile_form_screen.dart';
import '../screens/forgot_password_screen.dart';
import '../services/video_preload_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/ds/mp_brand.dart';

/// El formulario de perfil que le corresponde a cada rol.
///
/// ADENDA 30/8/2026. Esta correspondencia estaba escrita tres veces en
/// este archivo (OAuth pendiente, paso 0 y paso 1). Tenerla una sola vez
/// evita que una de las ramas quede vieja: ya pasó una vez que el
/// headhunter cayera en el `else` equivocado y terminara con el
/// formulario —y el rol— de candidato.
Widget formularioDeRol(String role) {
  switch (role) {
    case 'headhunter':
      return const HeadhunterProfileFormScreen();
    case 'empresa':
      return const CompanyProfileFormScreen();
    case 'confidencial':
      return const StealthProfileFormScreen();
    default:
      return const CandidateProfileFormScreen();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// NOTA SQL — Ejecuta esto en Supabase SQL Editor para que el trigger cree
// el registro en public.users automáticamente al registrarse:
//
// CREATE OR REPLACE FUNCTION public.handle_new_user()
// RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
// BEGIN
//   INSERT INTO public.users (id, email, name)
//   VALUES (
//     NEW.id,
//     NEW.email,
//     COALESCE(NEW.raw_user_meta_data->>'name', split_part(NEW.email,'@',1))
//   )
//   ON CONFLICT (id) DO NOTHING;
//   RETURN NEW;
// END;
// $$;
//
// CREATE OR REPLACE TRIGGER on_auth_user_created
//   AFTER INSERT ON auth.users
//   FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();
//
// CREATE POLICY "Users can upsert own profile"
//   ON public.users FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
// ─────────────────────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _contentController;
  late Animation<double> _logoScale;
  late Animation<double> _logoOpacity;
  late Animation<Offset> _contentSlide;
  late Animation<double> _contentOpacity;
  StreamSubscription<AuthState>? _authSubscription;

  // true mientras Supabase procesa el ?code= del callback OAuth
  bool _processingOAuth = false;

  @override
  void initState() {
    super.initState();

    // Detectar callback OAuth en web (?code= en la URL) — mostrar spinner
    if (kIsWeb) {
      final uri = Uri.base;
      if (uri.queryParameters.containsKey('code') ||
          uri.queryParameters.containsKey('access_token')) {
        _processingOAuth = true;
      }
    }

    // ── Animaciones ──
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _logoScale = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _contentSlide =
        Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _contentController,
            curve: Curves.easeOutCubic,
          ),
        );
    _contentOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _contentController, curve: Curves.easeOut),
    );

    _logoController.forward().then((_) {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted && !_processingOAuth) _contentController.forward();
      });
    });

    // ── Escuchar cambios de Auth State vía AuthService ──
    _authSubscription = AuthService.instance.authStateStream.listen(
      (data) async {
        if (!mounted || _hasNavigated) return;
        if ((data.event == AuthChangeEvent.signedIn ||
                data.event == AuthChangeEvent.initialSession) &&
            data.session != null) {
          if (mounted && _processingOAuth) {
            setState(() => _processingOAuth = false);
          }
          // El trigger on_auth_user_created crea la fila en public.users.
          // upsertUserProfile solo actúa de red de seguridad sin escribir name.
          try {
            await AuthService.instance.upsertUserProfile(data.session!.user);
          } catch (e) {
            final errorStr = e.toString().toLowerCase();
            if (errorStr.contains('refresh_token') ||
                errorStr.contains('already_used')) {
              debugPrint(
                '⚠️ Refresh token corrupto en authStateStream → forzando sign-out',
              );
              AuthService.instance.forceSignOutCorruptSession();
              return; // Quedarse en login
            }
          }
          if (mounted && !_hasNavigated) {
            _hasNavigated = true;
            _navigateToHome();
          }
        }
      },
      onError: (Object error) {
        // Capturar errores del stream de auth (incluye refresh_token_already_used)
        final errorStr = error.toString().toLowerCase();
        debugPrint('⚠️ authStateStream onError: $error');
        if (errorStr.contains('refresh_token') ||
            errorStr.contains('already_used')) {
          AuthService.instance.forceSignOutCorruptSession();
        }
      },
    );

    // ── Llegada desde la portada (mploya.ai) con ?rol= ──
    // "Busco trabajo" / "Busco talento" mandan el perfil elegido en la URL.
    // Si no hay sesión, se abre directo el acceso con ese perfil en vez de
    // volver a preguntar "¿Cómo querés usar Mploya?".
    if (kIsWeb && !_processingOAuth) {
      final rol = Uri.base.queryParameters['rol'];
      if (rol != null &&
          const {
            'candidato',
            'confidencial',
            'empresa',
            'headhunter',
            'freelancer',
          }.contains(rol)) {
        Future.delayed(const Duration(milliseconds: 1100), () {
          if (!mounted || _hasNavigated) return;
          if (AuthService.instance.currentSession != null) return;
          _startAsRole(rol);
        });
      }
    }

    // ── Sesión ya activa al abrir la app ──
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (AuthService.instance.currentSession != null &&
          mounted &&
          !_hasNavigated) {
        // Verificar que la sesión sea válida antes de navegar.
        // Si el refresh token está corrupto (ya usado/expirado),
        // la sesión parece existir pero falla en cualquier query.
        try {
          final user = Supabase.instance.client.auth.currentUser;
          if (user != null) {
            // La RPC valida la sesion y nunca acepta un id externo.
            await loadMyProfile();
          }
          // Si llegamos aquí, la sesión es válida
          if (mounted && !_hasNavigated) {
            _hasNavigated = true;
            _navigateToHome();
          }
        } catch (e) {
          // Token corrupto/expirado → limpiar sesión y quedarse en login
          debugPrint('⚠️ Sesión corrupta detectada: $e → cerrando sesión');
          try {
            VideoPreloadManager.instance.disposeAll();
            await Supabase.instance.client.auth.signOut();
          } catch (_) {}
          // Quedarse en SplashScreen/Login — no navegar
        }
      }
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    _contentController.dispose();
    _authSubscription?.cancel();
    super.dispose();
  }

  bool _hasNavigated = false;

  static const _termsUrl = 'https://mploya.ai/terms.html';
  static const _privacyUrl = 'https://mploya.ai/privacy.html';

  void _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _navigateToHome() async {
    if (!mounted) return;

    // Esperar hasta 3 segundos a que la sesión se propague completamente.
    // signInWithPassword puede retornar éxito antes de que currentUser esté listo.
    User? user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      for (int i = 0; i < 6; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        user = Supabase.instance.client.auth.currentUser;
        if (user != null) break;
      }
    }

    if (user == null) {
      // Después de 3 segundos sin sesión → probablemente requiere confirmar email.
      if (!mounted) return;
      setState(() => _hasNavigated = false);
      showCupertinoDialog(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('Verificá tu email')),
          content: Text(
            tr('Si acabás de crear tu cuenta, revisá tu bandeja de entrada y confirmá tu email para poder entrar.'),
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    try {
      final data = await loadMyProfile();

      // onboarding_step es la única fuente de verdad del flujo de registro.
      // 0 = nuevo sin rol · 1 = rol elegido · 2 = perfil completo · 3 = video subido
      final step = (data?['onboarding_step'] as int?) ?? 0;

      if (!mounted) return;

      if (step == 0) {
        // Si el usuario vino de Google/Apple OAuth y ya eligió rol antes del redirect, aplicarlo directo
        final prefs = await SharedPreferences.getInstance();
        final pendingRole = prefs.getString('pending_oauth_account_type');
        if (pendingRole != null) {
          await prefs.remove('pending_oauth_account_type');
          await prefs.setString('mploya_account_type', pendingRole);
          try {
            await setMyInitialRole(role: pendingRole, completeSelection: true);
          } catch (e) {
            debugPrint('Error applying pending OAuth role: $e');
          }
          if (!mounted) return;
          final Widget form;
          if (pendingRole == 'headhunter') {
            form = const HeadhunterProfileFormScreen();
          } else if (pendingRole == 'empresa') {
            form = const CompanyProfileFormScreen();
          } else if (pendingRole == 'confidencial') {
            form = const StealthProfileFormScreen();
          } else {
            form = const CandidateProfileFormScreen();
          }
          Navigator.of(
            context,
          ).pushReplacement(CupertinoPageRoute(builder: (_) => form));
          return;
        }
        // ADENDA 30/8/2026 — LOOP DE REGISTRO. `set_my_initial_role` con
        // `p_complete_selection = false` deja `onboarding_step = 0` aunque
        // el rol YA esté elegido y guardado en la fila. Este router leía
        // ese 0 como "cuenta nueva sin rol" y devolvía a elegir rol: la
        // persona tocaba "Soy Candidato", creaba la cuenta, y volvía al
        // principio —en loop, y sin ningún mensaje que lo explicara—.
        //
        // Si la fila trae un rol válido, la elección ya ocurrió: volver a
        // preguntarla es pedir dos veces lo mismo. Se sigue preguntando
        // sólo cuando de verdad no hay rol.
        final rolPaso0 = (data?['account_type'] as String?) ?? '';
        if (const {
          'candidato',
          'confidencial',
          'empresa',
          'headhunter',
          'freelancer',
        }.contains(rolPaso0)) {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(builder: (_) => formularioDeRol(rolPaso0)),
          );
          return;
        }
        Navigator.of(context).pushReplacement(
          CupertinoPageRoute(builder: (_) => const RoleSelectionScreen()),
        );
        return;
      }

      if (step == 1) {
        final role = (data?['account_type'] as String?) ?? '';
        final Widget form;
        // El headhunter tiene su propio formulario (más simple, de comisionista).
        // Antes caía al else → formulario de candidato y terminaba como candidato.
        if (role == 'headhunter') {
          form = const HeadhunterProfileFormScreen();
        } else if (role == 'empresa') {
          form = const CompanyProfileFormScreen();
        } else if (role == 'confidencial') {
          form = const StealthProfileFormScreen();
        } else {
          form = const CandidateProfileFormScreen();
        }
        Navigator.of(
          context,
        ).pushReplacement(CupertinoPageRoute(builder: (_) => form));
        return;
      }

      if (step == 2) {
        final isCompany = (data?['account_type'] as String?) == 'empresa';
        Navigator.of(context).pushReplacement(
          CupertinoPageRoute(
            builder: (_) => OnboardingPitchScreen(isCompany: isCompany),
          ),
        );
        return;
      }

      // step >= 3: onboarding completo.
      //
      // ADENDA 29/8/2026: se sacó el tour de 5 pantallas (OnboardingTourScreen)
      // a pedido de Pedro — "hay que sacarlo ahora e inventar otra forma de
      // comunicar cómo funciona". Motivos concretos que dio: muy largo, colores
      // propios que no son los de la marca, y aparecía en momentos que no
      // correspondían. En su lugar, la explicación de "cómo funciona" ahora
      // vive en el lugar donde se usa: coach marks contextuales sobre los
      // controles reales (mismo patrón que ya usa el feed de Candidato vía
      // `CoachMarkService`), no una pantalla aparte al arrancar.
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(builder: (_) => const MainNavigation()),
      );

      // Resolver deep links pendientes (si el usuario llegó desde un link sin estar logueado)
      Future.delayed(const Duration(milliseconds: 500), () {
        DeepLinkService.instance.resolvePendingDeepLink();
      });
    } catch (e) {
      debugPrint('Error en routing post-auth (¿falta migración SQL?): $e');
      if (mounted) {
        Navigator.of(context).pushReplacement(
          CupertinoPageRoute(builder: (_) => const RoleSelectionScreen()),
        );
      }
    }
  }

  /// Guarda el rol seleccionado y abre el bottom sheet de auth
  String _selectedRole = 'candidato';

  void _startAsRole(String role) {
    _selectedRole = role;
    _showEmailAuth();
  }

  void _showEmailAuth() {
    showCupertinoModalPopup<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _AuthBottomSheet(
        accountType: _selectedRole,
        onAuthSuccess: () {
          if (mounted && !_hasNavigated) {
            _hasNavigated = true;
            _navigateToHome();
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Mientras se procesa el callback OAuth mostrar spinner — no el formulario
    if (_processingOAuth) {
      return CupertinoPageScaffold(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CupertinoActivityIndicator(radius: 18),
              SizedBox(height: 16),
              Text(
                tr('Verificando sesión…'),
                style: TextStyle(
                  fontSize: 15,
                  color: Color(0xFF8E8E93),
                  decoration: TextDecoration.none,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
        ),
      );
    }
    final isWideWeb = kIsWeb && MediaQuery.of(context).size.width > 700;
    return CupertinoPageScaffold(
      child: isWideWeb ? _buildWebLayout(context) : _buildMobileLayout(context),
    );
  }

  // ── Entrada rediseñada (26/11/2026, muestra aprobada por Pedro) ──────────
  //
  // Compu: a la izquierda la portada de mploya.ai (fondo oscuro, CV volando,
  // "Sí, el CV ya no alcanza."); a la derecha los pasos, las 4 opciones en
  // mosaicos estilo Claro, "Continuar" en negro y el acceso con Email,
  // Google o Apple. Celular: la misma idea en una columna.

  static const _ink = Color(0xFF0B1220);
  static const _ink2 = Color(0xFF3B4556);
  static const _blue = Color(0xFF1F5ED9);
  static const _page = Color(0xFFF7F7F4);
  static const _line = Color(0xFFE2E5EA);

  /// Celular (boceto 42): primero la bienvenida azul, después elegir rol.
  bool _verRoles = false;

  Widget _bienvenidaMovil(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return Container(
      color: _blue,
      padding: EdgeInsets.fromLTRB(22, pad.top + 14, 22, pad.bottom + 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              _BrandMark(size: 30),
              Spacer(),
              LanguagePill(onDark: true),
            ],
          ),
          const SizedBox(height: 30),
          FadeTransition(opacity: _logoOpacity, child: _heroTitle(46)),
          const SizedBox(height: 14),
          Text(
            tr('La primera red profesional en video. Grabá tu presentación en 1 minuto y conectá con empresas.'),
            style: const TextStyle(
              color: Color(0xE6FFFFFF),
              fontSize: 15,
              height: 1.5,
              decoration: TextDecoration.none,
            ),
          ),
          const Expanded(
            child: Center(child: _HeroPhone()),
          ),
          GestureDetector(
            onTap: () => setState(() => _verRoles = true),
            child: Container(
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFC93C),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _ink, width: 1.5),
                boxShadow: const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Text(
                '${tr('Empezar')} →',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _showEmailAuth,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '${tr('Ya tengo cuenta')} · ${tr('Iniciar sesión')}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFFFFFFF),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    if (!_verRoles) return _bienvenidaMovil(context);
    return Container(
      color: _page,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                  16, MediaQuery.of(context).padding.top + 8, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _verRoles = false),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: _ink, width: 1.5),
                      ),
                      child: const Icon(CupertinoIcons.chevron_back,
                          size: 17, color: _ink),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
              child: SlideTransition(
                position: _contentSlide,
                child: FadeTransition(
                  opacity: _contentOpacity,
                  child: _rolePanel(context, compact: true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileHero(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Container(
        decoration: const BoxDecoration(gradient: _heroGradient),
        padding: EdgeInsets.fromLTRB(22, top + 18, 22, 32),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(right: -40, top: 50, child: _CvPaper(width: 90, angle: 0.24)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    _BrandMark(size: 30),
                    Spacer(),
                    LanguagePill(onDark: true),
                  ],
                ),
                const SizedBox(height: 30),
                FadeTransition(
                  opacity: _logoOpacity,
                  child: _heroTitle(46),
                ),
                const SizedBox(height: 12),
                Text(
                  tr('Grabá tu presentación en 60 segundos y conectá con empresas.'),
                  style: const TextStyle(
                    color: Color(0xD9FFFFFF),
                    fontSize: 15,
                    height: 1.5,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static const RadialGradient _heroGradient = RadialGradient(
    center: Alignment(-0.2, -0.4),
    radius: 1.2,
    colors: [Color(0xFF2A3A5C), Color(0xFF141C2C), Color(0xFF0C111B)],
    stops: [0, 0.6, 1],
  );

  Widget _heroTitle(double size) {
    final base = TextStyle(
      fontFamily: 'Titulos',
      fontSize: size,
      height: 0.98,
      letterSpacing: -size * 0.025,
      color: Colors.white,
      decoration: TextDecoration.none,
      fontWeight: FontWeight.w400,
    );
    final parts = tr('Sí, el CV\nya no alcanza.').split(',');
    if (parts.length < 2) return Text(tr('Sí, el CV\nya no alcanza.'), style: base);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: parts.first, style: const TextStyle(fontStyle: FontStyle.italic)),
          TextSpan(text: ',${parts.sublist(1).join(',')}'),
        ],
      ),
    );
  }

  Widget _buildWebLayout(BuildContext context) {
    return Container(
      color: _page,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _webHero()),
          SizedBox(
            width: 640,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(64, 36, 64, 36),
              child: SlideTransition(
                position: _contentSlide,
                child: FadeTransition(
                  opacity: _contentOpacity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerRight,
                        child: LanguagePill(),
                      ),
                      const SizedBox(height: 40),
                      _rolePanel(context, compact: false),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _webHero() {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return Container(
          decoration: const BoxDecoration(gradient: _heroGradient),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // CV volando por los bordes, sin tapar el texto.
              Positioned(left: w * 0.41, top: -70, child: const _CvPaper(width: 130, angle: -0.35)),
              Positioned(left: w * 0.65, top: 10, child: const _CvPaper(width: 140, angle: 0.12)),
              Positioned(left: w * 0.85, top: 190, child: const _CvPaper(width: 130, angle: 0.42)),
              Positioned(left: w * 0.87, top: 430, child: const _CvPaper(width: 140, angle: -0.5)),
              Positioned(left: w * 0.59, bottom: -90, child: const _CvPaper(width: 130, angle: 0.6)),
              Positioned(left: w * 0.31, bottom: -120, child: const _CvPaper(width: 120, angle: -0.2)),
              const Positioned(left: 48, top: 36, child: _BrandMark(size: 34, onDark: true)),
              Positioned(
                left: 64,
                right: 64,
                top: 200,
                child: FadeTransition(
                  opacity: _logoOpacity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _heroTitle(w > 760 ? 96 : 72),
                      const SizedBox(height: 24),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Text(
                          tr('La primera red profesional en video. Grabá tu presentación en 60 segundos y conectá con empresas al instante.'),
                          style: const TextStyle(
                            color: Color(0xD9FFFFFF),
                            fontSize: 20,
                            height: 1.5,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 64,
                bottom: 96,
                child: Row(
                  children: [
                    _heroStat('60 s', tr('de video, sin CV')),
                    const SizedBox(width: 44),
                    _heroStat('3', tr('idiomas')),
                    const SizedBox(width: 44),
                    _heroStat('\$0', tr('para empezar')),
                  ],
                ),
              ),
              if (w > 720)
                const Positioned(right: 64, bottom: 150, child: _HeroPhone()),
            ],
          ),
        );
      },
    );
  }

  Widget _heroStat(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Titulos',
            fontSize: 41.5,
            height: 1,
            color: Colors.white,
            decoration: TextDecoration.none,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xCCFFFFFF),
            fontSize: 14,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  // ── Panel de opciones (compartido compu / celular) ──

  String _continueLabel() {
    switch (_selectedRole) {
      case 'confidencial':
        return tr('Continuar en modo privado');
      case 'empresa':
        return tr('Continuar como empresa');
      case 'headhunter':
        return tr('Continuar como headhunter');
      case 'freelancer':
        return tr('Continuar como freelancer');
      default:
        return tr('Continuar como candidato');
    }
  }

  Widget _rolePanel(BuildContext context, {required bool compact}) {
    final roles = <_RoleOption>[
      _RoleOption('candidato', tr('Busco trabajo'), tr('Descubrí empresas y vacantes en video'),
          CupertinoIcons.person, const Color(0xFFFFF4D6), const Color(0xFF7A5300)),
      _RoleOption('confidencial', tr('Busco en privado'), tr('Tu empleador actual no te ve'),
          CupertinoIcons.eye_slash, const Color(0xFFDDF6EA), const Color(0xFF0E7A4F)),
      _RoleOption('empresa', tr('Busco talento'), tr('Publicá vacantes y mirá candidatos'),
          CupertinoIcons.briefcase, const Color(0xFFE8F0FF), _blue),
      _RoleOption('headhunter', tr('Soy headhunter'), tr('Clientes, búsquedas y talento'),
          CupertinoIcons.person_badge_plus, const Color(0xFFEDE7FF), const Color(0xFF5B3FD6)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Stepper(compact: compact),
        SizedBox(height: compact ? 18 : 28),
        Text(
          tr('¿Cómo querés usar Mploya?'),
          style: TextStyle(
            fontFamily: 'Titulos',
            fontSize: compact ? 32 : 46,
            height: 1.02,
            letterSpacing: compact ? -0.6 : -1,
            color: _ink,
            decoration: TextDecoration.none,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          tr('Elegí una opción para empezar.'),
          style: TextStyle(
            fontSize: compact ? 14 : 16,
            color: _ink2,
            decoration: TextDecoration.none,
          ),
        ),
        SizedBox(height: compact ? 18 : 26),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: compact ? 10 : 14,
          crossAxisSpacing: compact ? 10 : 14,
          childAspectRatio: compact ? 1.0 : 1.45,
          children: [
            for (final r in roles)
              _RoleTile(
                option: r,
                selected: _selectedRole == r.value,
                compact: compact,
                onTap: () => setState(() => _selectedRole = r.value),
              ),
          ],
        ),
        // Freelancer (14/12/2026, pantalla aprobada): quinta opción, a lo
        // ancho debajo de las cuatro de siempre.
        SizedBox(height: compact ? 10 : 14),
        _RoleTile(
          option: _RoleOption(
              'freelancer',
              tr('Soy freelancer'),
              tr('Mostrá tus servicios con precio y conseguí proyectos'),
              CupertinoIcons.device_laptop,
              const Color(0xFFEEE8FF),
              const Color(0xFF5B3FD6)),
          selected: _selectedRole == 'freelancer',
          compact: compact,
          ancho: true,
          onTap: () => setState(() => _selectedRole = 'freelancer'),
        ),
        SizedBox(height: compact ? 18 : 22),
        _PillButton(
          label: _continueLabel(),
          height: compact ? 52 : 56,
          filled: true,
          trailingArrow: true,
          onTap: () => _startAsRole(_selectedRole),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Row(
            children: [
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _line))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  tr('¿Ya tenés cuenta? Entrá con'),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7585),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _line))),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _PillButton(
                label: tr('Email'),
                icon: CupertinoIcons.mail,
                onTap: _showEmailAuth,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PillButton(
                label: 'Google',
                icon: CupertinoIcons.globe,
                onTap: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('pending_oauth_account_type', _selectedRole);
                  try {
                    final error = await AuthService.instance.signInWithGoogle();
                    if (!context.mounted) return;
                    if (error != null) _showEmailAuth();
                  } catch (_) {
                    if (context.mounted) _showEmailAuth();
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PillButton(
                label: 'Apple',
                icon: CupertinoIcons.device_phone_portrait,
                onTap: () async {
                  try {
                    final error = await AuthService.instance.signInWithApple();
                    if (!context.mounted) return;
                    if (error != null) _showEmailAuth();
                  } catch (_) {
                    if (context.mounted) _showEmailAuth();
                  }
                },
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 18 : 40),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            Text(tr('Al continuar, aceptás los '), style: _legalStyle),
            GestureDetector(
              onTap: () => _launchUrl(_termsUrl),
              child: Text(tr('Términos de uso'), style: _legalLink),
            ),
            Text(tr(' y '), style: _legalStyle),
            GestureDetector(
              onTap: () => _launchUrl(_privacyUrl),
              child: Text(tr('Política de privacidad'), style: _legalLink),
            ),
          ],
        ),
      ],
    );
  }

  static const TextStyle _legalStyle = TextStyle(
    fontSize: 12.5,
    color: Color(0xFF6B7585),
    height: 1.4,
    decoration: TextDecoration.none,
  );
  static const TextStyle _legalLink = TextStyle(
    fontSize: 12.5,
    color: _ink,
    height: 1.4,
    decoration: TextDecoration.underline,
    decorationColor: _ink,
    fontWeight: FontWeight.w500,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Piezas de la entrada
// ─────────────────────────────────────────────────────────────────────────────

class _RoleOption {
  final String value;
  final String title;
  final String detail;
  final IconData icon;
  final Color soft;
  final Color color;
  const _RoleOption(this.value, this.title, this.detail, this.icon, this.soft, this.color);
}

/// Mosaico de rol (estilo Claro). El elegido lleva borde negro, sombra
/// marcada y un tilde.
class _RoleTile extends StatelessWidget {
  final _RoleOption option;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  /// A lo ancho: ícono a la izquierda y texto al lado (opción freelancer).
  final bool ancho;

  const _RoleTile({
    required this.option,
    required this.selected,
    required this.compact,
    required this.onTap,
    this.ancho = false,
  });

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0B1220);
    return Semantics(
      button: true,
      selected: selected,
      label: option.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.all(compact ? 14 : 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(compact ? 18 : 20),
              border: Border.all(
                color: selected ? ink : const Color(0xFFE2E5EA),
                width: selected ? 1.5 : 1,
              ),
              boxShadow: selected
                  ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))]
                  : const [],
            ),
            child: Stack(
              children: [
                if (ancho)
                  Padding(
                    padding: EdgeInsets.only(right: compact ? 28 : 34),
                    child: Row(
                      children: [
                        Container(
                          width: compact ? 44 : 48,
                          height: compact ? 44 : 48,
                          decoration: BoxDecoration(
                            color: option.soft,
                            borderRadius:
                                BorderRadius.circular(compact ? 12 : 14),
                          ),
                          child: Icon(option.icon,
                              size: compact ? 22 : 23, color: option.color),
                        ),
                        SizedBox(width: compact ? 14 : 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                option.title,
                                style: TextStyle(
                                  fontSize: compact ? 15.5 : 17,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                option.detail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 12.5 : 13.5,
                                  height: 1.35,
                                  color: const Color(0xFF3B4556),
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: compact ? 40 : 48,
                      height: compact ? 40 : 48,
                      decoration: BoxDecoration(
                        color: option.soft,
                        borderRadius: BorderRadius.circular(compact ? 12 : 14),
                      ),
                      child: Icon(option.icon, size: compact ? 20 : 23, color: option.color),
                    ),
                    const Spacer(),
                    Text(
                      option.title,
                      style: TextStyle(
                        fontSize: compact ? 15 : 17,
                        fontWeight: FontWeight.w700,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      option.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 13.5,
                        height: 1.35,
                        color: const Color(0xFF3B4556),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
                if (selected)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: compact ? 22 : 26,
                      height: compact ? 22 : 26,
                      decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                      child: Icon(CupertinoIcons.checkmark, size: compact ? 12 : 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pasos 1 Elegí → 2 Creá tu cuenta → 3 Grabá tu video (estilo Glassdoor).
class _Stepper extends StatelessWidget {
  final bool compact;
  const _Stepper({required this.compact});

  @override
  Widget build(BuildContext context) {
    final labels = compact
        ? [tr('Elegí'), tr('Cuenta'), tr('Video')]
        : [tr('Elegí'), tr('Creá tu cuenta'), tr('Grabá tu video')];
    Widget step(int i) {
      final on = i == 0;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? const Color(0xFF0B1220) : null,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF0B1220), width: 1.5),
            ),
            child: Text(
              '${i + 1}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: on ? Colors.white : const Color(0xFF0B1220),
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            labels[i],
            style: TextStyle(
              fontSize: compact ? 11.5 : 13,
              fontWeight: FontWeight.w600,
              color: on ? const Color(0xFF0B1220) : const Color(0xFF3B4556),
              decoration: TextDecoration.none,
            ),
          ),
        ],
      );
    }

    Widget bar() => const Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: SizedBox(height: 1.5, child: ColoredBox(color: Color(0xFFD6DAE1))),
          ),
        );
    return Row(children: [step(0), bar(), step(1), bar(), step(2)]);
  }
}

/// Botón tipo píldora: negro relleno o blanco con borde negro.
class _PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool filled;
  final bool trailingArrow;
  final double height;
  final VoidCallback onTap;

  const _PillButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.filled = false,
    this.trailingArrow = false,
    this.height = 46,
  });

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0B1220);
    final fg = filled ? Colors.white : ink;
    return Semantics(
      button: true,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: filled ? ink : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: filled ? null : Border.all(color: ink, width: 1.5),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 17, color: fg),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: filled ? 16 : 14,
                      fontWeight: FontWeight.w600,
                      color: fg,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                if (trailingArrow) ...[
                  const SizedBox(width: 10),
                  Icon(CupertinoIcons.arrow_right, size: 18, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marca: cuadrado con la "m" azul (igual que mploya.ai).
class _BrandMark extends StatelessWidget {
  final double size;
  final bool onDark;
  const _BrandMark({required this.size, this.onDark = true});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MployaIsotipo(size: size, invertido: onDark),
        SizedBox(width: size * 0.3),
        Text(
          'mploya',
          style: TextStyle(
            color: onDark ? Colors.white : const Color(0xFF0B1220),
            fontWeight: FontWeight.w700,
            fontSize: size * 0.62,
            letterSpacing: -0.4,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }
}

/// Hoja de CV de la portada.
class _CvPaper extends StatelessWidget {
  final double width;
  final double angle;
  const _CvPaper({required this.width, required this.angle});

  @override
  Widget build(BuildContext context) {
    const widths = [0.9, 0.75, 0.6, 0.85, 0.7];
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: width,
        height: width * 1.3,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        decoration: const BoxDecoration(
          color: Color(0xF2FFFFFF),
          boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 30, offset: Offset(0, 14))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CURRICULUM',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: Color(0xFF8A93A3),
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 6),
            for (final f in widths)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FractionallySizedBox(
                  widthFactor: f,
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFC9CED6),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Teléfono con el video de presentación de ejemplo.
class _HeroPhone extends StatelessWidget {
  const _HeroPhone();

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0B1220);
    return Transform.rotate(
      angle: -0.07,
      child: Container(
        width: 190,
        height: 260,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 30))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFC93C), Color(0xFFF59E0B)],
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 14,
                  left: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xD90B1220),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '● 1:00',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600, decoration: TextDecoration.none),
                    ),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, -0.35),
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Text(
                      'LM',
                      style: TextStyle(color: ink, fontSize: 26, fontWeight: FontWeight.w700, decoration: TextDecoration.none),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Lucía Martínez',
                        style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700, decoration: TextDecoration.none),
                      ),
                      Text(
                        tr('Diseñadora UX · Asunción'),
                        style: const TextStyle(color: Color(0xCC0B1220), fontSize: 12, decoration: TextDecoration.none),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(999)),
                        child: const Text(
                          '92% match',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, decoration: TextDecoration.none),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// _AuthBottomSheet — Login / Registro clásico con Email + Contraseña
// ─────────────────────────────────────────────────────────────────────────────

class _AuthBottomSheet extends StatefulWidget {
  final VoidCallback onAuthSuccess;
  final String accountType;
  const _AuthBottomSheet({
    required this.onAuthSuccess,
    this.accountType = 'candidato',
  });

  @override
  State<_AuthBottomSheet> createState() => _AuthBottomSheetState();
}

class _AuthBottomSheetState extends State<_AuthBottomSheet> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  int _tabIndex = 0; // 0: Login, 1: Registro

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _showErrorDialog(String message) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_tabIndex == 0 ? tr('No pudimos iniciar sesión') : tr('No pudimos crear la cuenta')),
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

  Future<void> _submitAuth() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showErrorDialog('Completa el email y la contraseña.');
      return;
    }

    if (_tabIndex == 1) {
      final confirm = _confirmPasswordController.text;
      if (password != confirm) {
        _showErrorDialog('Las contraseñas no coinciden.');
        return;
      }
    }

    setState(() => _loading = true);

    // La experiencia se elige antes de abrir este formulario. Guardarla para
    // login y registro evita que una cuenta existente vuelva a su antiguo
    // modo (por ejemplo Empresa) al entrar como Candidato.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mploya_account_type', widget.accountType);

    String? error;
    if (_tabIndex == 0) {
      error = await AuthService.instance.signInWithEmail(email, password);
    } else {
      // El rol lo eligió la persona en la pantalla inicial ("Soy
      // Candidato", "Soy Empresa", …) ANTES de abrir este formulario. Se
      // guarda en preferencias antes del alta, porque el listener de auth
      // corre apenas Supabase confirma la sesión —puede ganarle a estas
      // líneas— y sin ese dato crea la fila asumiendo 'candidato'.
      error = await AuthService.instance.signUpWithEmail(email, password);
      if (error == null) {
        final uid = Supabase.instance.client.auth.currentUser?.id;
        if (uid != null) {
          // ADENDA 30/8/2026 — acá iba `completeSelection: false`, que deja
          // el onboarding en el paso 0, y el paso 0 significa "todavía no
          // eligió rol". Pero el rol YA está elegido: es el que trajo esta
          // pantalla. Registrarlo como incompleto era lo que mandaba a la
          // persona de vuelta a la pantalla de elegir rol recién creada la
          // cuenta.
          await setMyInitialRole(
            role: widget.accountType,
            completeSelection: true,
          );
        }
      }
    }

    if (!mounted) return;
    setState(() => _loading = false);

    if (error != null) {
      _showErrorDialog(error);
      return;
    }

    // Auth exitoso — cerramos el bottom sheet
    if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }

    // Callback al SplashScreen parent para que navegue desde su contexto
    widget.onAuthSuccess();
  }

  Future<void> _submitGoogle() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_oauth_account_type', widget.accountType);
    final error = await AuthService.instance.signInWithGoogle();
    if (!mounted) return;
    setState(() => _loading = false);
    if (error != null) _showErrorDialog(error);
  }

  Future<void> _submitApple() async {
    setState(() => _loading = true);
    final error = await AuthService.instance.signInWithApple();
    if (!mounted) return;
    setState(() => _loading = false);
    if (error != null) _showErrorDialog(error);
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    // Cerrar el bottom sheet antes de navegar
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    // Esperar a que el bottom sheet se cierre
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute(
        builder: (_) => ForgotPasswordScreen(
          prefilledEmail: email.isNotEmpty ? email : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: EdgeInsets.only(bottom: bottomInset),
        decoration: const BoxDecoration(
          color: MployaTheme.lightCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Handle ──
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: MployaTheme.lightDivider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Segmented Control (Tabs) ──
                SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<int>(
                    groupValue: _tabIndex,
                    children: {
                      0: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: Text(tr('Iniciar sesión')),
                      ),
                      1: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: Text(tr('Crear cuenta')),
                      ),
                    },
                    onValueChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _tabIndex = val;
                          // Opcional: reset fields al cambiar de tab
                          _confirmPasswordController.clear();
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(height: 24),

                // ── Campo Email ──
                CupertinoTextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  placeholder: tr('tu@email.com'),
                  autofocus: true,
                  style: const TextStyle(
                    color: MployaTheme.lightText,
                    fontSize: 17,
                  ),
                  placeholderStyle: const TextStyle(
                    color: MployaTheme.lightTertiary,
                    fontSize: 17,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: MployaTheme.lightBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: MployaTheme.lightDivider),
                  ),
                  onSubmitted: (_) => _submitAuth(),
                ),
                const SizedBox(height: 12),

                // ── Campo Contraseña ──
                CupertinoTextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  placeholder: tr('Contraseña'),
                  style: const TextStyle(
                    color: MployaTheme.lightText,
                    fontSize: 17,
                  ),
                  placeholderStyle: const TextStyle(
                    color: MployaTheme.lightTertiary,
                    fontSize: 17,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: MployaTheme.lightBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: MployaTheme.lightDivider),
                  ),
                  suffix: CupertinoButton(
                    padding: const EdgeInsets.only(right: 16),
                    minimumSize: const Size(0, 0),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    child: Icon(
                      _obscurePassword
                          ? CupertinoIcons.eye
                          : CupertinoIcons.eye_slash,
                      color: MployaTheme.lightTertiary,
                      size: 20,
                    ),
                  ),
                  onSubmitted: (_) => _submitAuth(),
                ),

                // ── Campo Confirmar Contraseña (solo si tabIndex == 1) ──
                if (_tabIndex == 1) ...[
                  const SizedBox(height: 12),
                  CupertinoTextField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirm,
                    placeholder: tr('Confirmar contraseña'),
                    style: const TextStyle(
                      color: MployaTheme.lightText,
                      fontSize: 17,
                    ),
                    placeholderStyle: const TextStyle(
                      color: MployaTheme.lightTertiary,
                      fontSize: 17,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: MployaTheme.lightBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: MployaTheme.lightDivider),
                    ),
                    suffix: CupertinoButton(
                      padding: const EdgeInsets.only(right: 16),
                      minimumSize: const Size(0, 0),
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                      child: Icon(
                        _obscureConfirm
                            ? CupertinoIcons.eye
                            : CupertinoIcons.eye_slash,
                        color: MployaTheme.lightTertiary,
                        size: 20,
                      ),
                    ),
                    onSubmitted: (_) => _submitAuth(),
                  ),
                ],

                // ── "Olvidaste tu contraseña" ──
                Align(
                  alignment: Alignment.centerRight,
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    minimumSize: Size.zero,
                    onPressed: _loading ? null : _forgotPassword,
                    child: Text(
                      tr('¿Olvidaste tu contraseña?'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: MployaTheme.brandAccent,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // ── Botón Autenticación ──
                GestureDetector(
                  onTap: _loading ? null : _submitAuth,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 52,
                    decoration: BoxDecoration(
                      color: _loading
                          ? MployaTheme.brandAccent.withValues(alpha: 0.5)
                          : MployaTheme.brandAccent,
                      borderRadius: BorderRadius.circular(
                        MployaTheme.radiusPill,
                      ),
                      boxShadow: _loading
                          ? null
                          : [
                              BoxShadow(
                                color: MployaTheme.brandAccent.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    child: Center(
                      child: _loading
                          ? const CupertinoActivityIndicator(
                              color: Colors.white,
                            )
                          : Text(
                              _tabIndex == 0
                                  ? tr('Iniciar sesión  →')
                                  : tr('Crear cuenta  →'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                decoration: TextDecoration.none,
                                fontFamily: 'Inter',
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Divisor ──
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 1,
                        color: MployaTheme.lightDivider,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        tr('o continuá con'),
                        style: TextStyle(
                          fontSize: 12,
                          color: MployaTheme.lightTertiary,
                          decoration: TextDecoration.none,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 1,
                        color: MployaTheme.lightDivider,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Botón Google ──
                GestureDetector(
                  onTap: _loading ? null : _submitGoogle,
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: MployaTheme.lightBg,
                      borderRadius: BorderRadius.circular(
                        MployaTheme.radiusPill,
                      ),
                      border: Border.all(color: MployaTheme.lightDivider),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.globe,
                          color: MployaTheme.lightText,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Text(
                          tr('Continuar con Google'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: MployaTheme.lightText,
                            decoration: TextDecoration.none,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // ── Botón Apple ──
                GestureDetector(
                  onTap: _loading ? null : _submitApple,
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(
                        MployaTheme.radiusPill,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.device_phone_portrait,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Text(
                          tr('Continuar con Apple'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            decoration: TextDecoration.none,
                            fontFamily: 'Inter',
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
    );
  }
}
