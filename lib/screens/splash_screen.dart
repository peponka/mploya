import 'dart:async';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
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
          const {'candidato', 'confidencial', 'empresa', 'headhunter'}
              .contains(rol)) {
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
                  fontFamily: 'Plus Jakarta Sans',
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

  // ── Layout móvil / ventana angosta (diseño original) ──
  Widget _buildMobileLayout(BuildContext context) {
    return Container(
      color: CupertinoColors.white,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: LanguagePill(),
              ),
              const Spacer(flex: 3),
              _buildLogo(),
              const Spacer(flex: 3),
              _buildAuthActions(context),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  // ── Layout web: panel de marca (izq) + card de acceso (der) ──
  Widget _buildWebLayout(BuildContext context) {
    return Container(
      color: CupertinoColors.white,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Panel de marca
          Expanded(
            flex: 5,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF378ADD), Color(0xFF0C447C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              padding: const EdgeInsets.all(64),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/branding/app_icon_1024.png',
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 40),
                  Text(
                    tr('Mutea el papel.\nDale play a tu carrera.'),
                    style: TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.1,
                      letterSpacing: -1,
                      decoration: TextDecoration.none,
                      fontFamily: 'Plus Jakarta Sans',
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr('La primera red profesional 100% en video. Grabá tu presentación en 60 segundos, conectá con empresas al instante y olvidate de los CVs.'),
                    style: TextStyle(
                      fontSize: 17,
                      color: Color(0xFFE6F1FB),
                      height: 1.5,
                      decoration: TextDecoration.none,
                      fontWeight: FontWeight.w400,
                      fontFamily: 'Plus Jakarta Sans',
                    ),
                  ),
                  const SizedBox(height: 40),
                  Row(
                    children: [
                      _WebBrandStat(value: '60s', label: tr('Video de presentación')),
                      SizedBox(width: 40),
                      _WebBrandStat(value: '0', label: 'CVs'),
                      SizedBox(width: 40),
                      _WebBrandStat(value: '100%', label: tr('Gratis')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Card de acceso
          Expanded(
            flex: 4,
            child: Stack(
              children: [
                const Positioned(
                  top: 24,
                  right: 24,
                  child: LanguagePill(),
                ),
                Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 56,
                  vertical: 48,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildLogo(),
                      const SizedBox(height: 48),
                      _buildAuthActions(context),
                    ],
                  ),
                ),
              ),
            ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Logo + tagline ──
  Widget _buildLogo() {
    return AnimatedBuilder(
      animation: _logoController,
      builder: (context, child) {
        return Opacity(
          opacity: _logoOpacity.value,
          child: Transform.scale(scale: _logoScale.value, child: child),
        );
      },
      child: Column(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: NexTheme.brandAccent.withValues(alpha: 0.25),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/branding/app_icon_1024.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 24),
          RichText(
            text: const TextSpan(
              children: [
                TextSpan(
                  text: 'mploya',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1C1C1E),
                    letterSpacing: -0.5,
                    fontFamily: 'Plus Jakarta Sans',
                  ),
                ),
                TextSpan(
                  text: '.ai',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: NexTheme.brandAccent,
                    letterSpacing: -0.5,
                    fontFamily: 'Plus Jakarta Sans',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            tr('Mutea el papel. Dale play a tu carrera.'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: Color(0xFF8E8E93),
              fontFamily: 'Plus Jakarta Sans',
              decoration: TextDecoration.none,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  // ── Acciones de acceso (roles + login social) ──
  Widget _buildAuthActions(BuildContext context) {
    return SlideTransition(
      position: _contentSlide,
      child: FadeTransition(
        opacity: _contentOpacity,
        child: Column(
          children: [
            // ── Tipo de cuenta ──
            Text(
              tr('¿Cómo querés usar Mploya?'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF3A3A3C),
                decoration: TextDecoration.none,
                fontFamily: 'Plus Jakarta Sans',
              ),
            ),
            const SizedBox(height: 14),

            // Candidato — principal
            _SignInButton(
              label: tr('Busco trabajo'),
              subtitle: tr('Descubrí empresas y vacantes para vos'),
              icon: CupertinoIcons.person_fill,
              backgroundColor: const Color(0xFF1C1C1E),
              textColor: Colors.white,
              onTap: () => _startAsRole('candidato'),
            ),
            const SizedBox(height: 10),

            // Candidato Confidencial
            _SignInButton(
              label: tr('Busco trabajo en privado'),
              subtitle: tr('Tu empleador actual no te ve'),
              icon: CupertinoIcons.eye_slash_fill,
              backgroundColor: Colors.white,
              textColor: const Color(0xFF3A3A3C),
              borderColor: const Color(0xFFD1D1D6),
              onTap: () => _startAsRole('confidencial'),
            ),
            const SizedBox(height: 10),

            // Empresa
            _SignInButton(
              label: tr('Busco talento'),
              subtitle: tr('Encontrá talento para tu equipo'),
              icon: CupertinoIcons.building_2_fill,
              backgroundColor: Colors.white,
              textColor: const Color(0xFF3A3A3C),
              borderColor: const Color(0xFFD1D1D6),
              onTap: () => _startAsRole('empresa'),
            ),
            const SizedBox(height: 10),

            // Headhunter — recluta y ve candidatos Y empresas
            _SignInButton(
              label: tr('Soy headhunter'),
              subtitle: tr('Gestioná clientes, búsquedas y talento'),
              icon: CupertinoIcons.person_2_square_stack_fill,
              backgroundColor: Colors.white,
              textColor: const Color(0xFF3A3A3C),
              borderColor: const Color(0xFFD1D1D6),
              onTap: () => _startAsRole('headhunter'),
            ),

            // ── Separador ──
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 0.5,
                      color: const Color(0xFFD1D1D6),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      tr('o entrá con'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF8E8E93),
                        decoration: TextDecoration.none,
                        fontFamily: 'Plus Jakarta Sans',
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 0.5,
                      color: const Color(0xFFD1D1D6),
                    ),
                  ),
                ],
              ),
            ),

            // ── Métodos de login ──
            Row(
              children: [
                // Email
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    onPressed: _showEmailAuth,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.mail_solid,
                          size: 18,
                          color: Color(0xFF3A3A3C),
                        ),
                        SizedBox(width: 6),
                        Text(
                          tr('Email'),
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF3A3A3C),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Google
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(
                        'pending_oauth_account_type',
                        _selectedRole,
                      );
                      try {
                        final error = await AuthService.instance
                            .signInWithGoogle();
                        if (!context.mounted) return;
                        if (error != null) _showEmailAuth();
                      } catch (_) {
                        if (context.mounted) _showEmailAuth();
                      }
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.globe,
                          size: 18,
                          color: Color(0xFF3A3A3C),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Google',
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF3A3A3C),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Apple
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    color: const Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.circular(14),
                    onPressed: () async {
                      try {
                        final error = await AuthService.instance
                            .signInWithApple();
                        if (!context.mounted) return;
                        if (error != null) _showEmailAuth();
                      } catch (_) {
                        if (context.mounted) _showEmailAuth();
                      }
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.device_phone_portrait,
                          size: 18,
                          color: Colors.white,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Apple',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                Text(
                  tr('Al continuar, aceptás los '),
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFFC7C7CC),
                    height: 1.4,
                    decoration: TextDecoration.none,
                    fontFamily: 'Plus Jakarta Sans',
                    fontWeight: FontWeight.w400,
                  ),
                ),
                GestureDetector(
                  onTap: () => _launchUrl(_termsUrl),
                  child: Text(
                    tr('Términos de uso'),
                    style: TextStyle(
                      fontSize: 12,
                      color: NexTheme.brandAccent,
                      height: 1.4,
                      decoration: TextDecoration.underline,
                      decorationColor: NexTheme.brandAccent,
                      fontFamily: 'Plus Jakarta Sans',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  tr(' y '),
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFFC7C7CC),
                    height: 1.4,
                    decoration: TextDecoration.none,
                    fontFamily: 'Plus Jakarta Sans',
                    fontWeight: FontWeight.w400,
                  ),
                ),
                GestureDetector(
                  onTap: () => _launchUrl(_privacyUrl),
                  child: Text(
                    tr('Política de privacidad'),
                    style: TextStyle(
                      fontSize: 12,
                      color: NexTheme.brandAccent,
                      height: 1.4,
                      decoration: TextDecoration.underline,
                      decorationColor: NexTheme.brandAccent,
                      fontFamily: 'Plus Jakarta Sans',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _WebBrandStat — métrica del panel de marca (layout web)
// ─────────────────────────────────────────────────────────────────────────────
class _WebBrandStat extends StatelessWidget {
  final String value;
  final String label;
  const _WebBrandStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: -1,
            decoration: TextDecoration.none,
            fontFamily: 'Plus Jakarta Sans',
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Color(0xFFE6F1FB),
            decoration: TextDecoration.none,
            fontFamily: 'Plus Jakarta Sans',
          ),
        ),
      ],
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
                                fontFamily: 'Plus Jakarta Sans',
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
                          fontFamily: 'Plus Jakarta Sans',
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
                            fontFamily: 'Plus Jakarta Sans',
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
                            fontFamily: 'Plus Jakarta Sans',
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

// ─────────────────────────────────────────────────────────────────────────────
// _SignInButton — reutilizable para los botones de la pantalla principal
// ─────────────────────────────────────────────────────────────────────────────

class _SignInButton extends StatelessWidget {
  final String label;
  final String? subtitle;
  final IconData icon;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;
  final VoidCallback onTap;

  const _SignInButton({
    required this.label,
    this.subtitle,
    required this.icon,
    required this.backgroundColor,
    required this.textColor,
    this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: subtitle == null ? 52 : 64,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(MployaTheme.radiusPill),
          border: borderColor != null
              ? Border.all(color: borderColor!, width: 1.5)
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Icon(icon, size: 20, color: textColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                        fontFamily: 'Plus Jakarta Sans',
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: textColor.withValues(alpha: 0.66),
                          fontFamily: 'Plus Jakarta Sans',
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: textColor.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 18),
            ],
          ),
        ),
      ),
    );
  }
}
