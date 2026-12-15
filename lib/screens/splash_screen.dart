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
import '../widgets/inicio/inicio_movil.dart';
import '../services/rol_al_entrar.dart';
import 'freelancer/pasar_a_freelancer_screen.dart';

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
      // 15/12/2026 (Pedro): entrar nunca cambia el rol de la cuenta. Se mira
      // qué botón tocó al entrar ("Soy freelancer", "Soy empresa"…) contra
      // el rol de su cuenta: el candidato que tocó "Soy freelancer" ve el
      // paso a freelancer; cualquier otra diferencia entra con su rol y se le
      // avisa cuál es.
      final prefs = await SharedPreferences.getInstance();
      final elegido = prefs.getString(kRolElegidoAlEntrar);
      await prefs.remove(kRolElegidoAlEntrar);
      await prefs.remove('pending_oauth_account_type');
      final rolCuenta = (data?['account_type'] as String?) ?? '';
      if (rolCuenta.isNotEmpty) {
        // Así el menú arranca con el rol real y no con el botón que tocó.
        await prefs.setString('mploya_account_type', rolCuenta);
      }
      final accion = accionAlEntrar(
        elegido: elegido,
        deLaCuenta: rolCuenta,
        pasoAlta: step,
      );

      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pushReplacement(
        CupertinoPageRoute(builder: (_) => const MainNavigation()),
      );
      if (accion == AccionAlEntrar.ofrecerPasarAFreelancer) {
        nav.push(
          CupertinoPageRoute(builder: (_) => const PasarAFreelancerScreen()),
        );
      } else if (accion == AccionAlEntrar.avisarRolDeLaCuenta) {
        Future.delayed(const Duration(milliseconds: 700), () {
          if (!nav.mounted) return;
          showCupertinoDialog<void>(
            context: nav.context,
            builder: (ctx) => CupertinoAlertDialog(
              title: Text(tr('Entraste con tu cuenta de {1}',
                  {'1': tr(nombreDeRol(rolCuenta))})),
              content: Text(tr('Este mail ya tiene una cuenta de {1}, así que entraste ahí. Para usar Mploya como {2}, creá una cuenta con otro mail.',
                  {'1': tr(nombreDeRol(rolCuenta)), '2': tr(nombreDeRol(elegido))})),
              actions: [
                CupertinoDialogAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('Entendido')),
                ),
              ],
            ),
          );
        });
      }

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

  // ── Entrada (15/12/2026): la portada de mploya.ai ─────────────────────────
  //
  // Celular: InicioMovil (una columna). Compu: InicioCompu (tres columnas).
  // Las dos usan las mismas 5 opciones y las mismas acciones de acá abajo.

  static const _ink = Color(0xFF0E1A3D);

  /// Celular (15/12/2026, muestra aprobada por Pedro): una sola pantalla con
  /// la portada de mploya.ai arriba y la tarjeta para elegir el rol abajo.
  /// Reemplaza la bienvenida azul "Sí, el CV ya no alcanza" + Empezar.
  Widget _buildMobileLayout(BuildContext context) {
    return InicioMovil(
      rolElegido: _selectedRole,
      onElegir: (rol) => setState(() => _selectedRole = rol),
      textoContinuar: _continueLabel(),
      onContinuar: () => _startAsRole(_selectedRole),
      onEntrar: _showEmailAuth,
      legal: Wrap(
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
    );
  }

  /// Compu (15/12/2026): la portada de mploya.ai tal cual (InicioCompu), con
  /// las mismas 5 opciones y acciones que el celular. Reemplaza la entrada
  /// del 26/11 ("Sí, el CV ya no alcanza").
  Widget _buildWebLayout(BuildContext context) {
    return InicioCompu(
      rolElegido: _selectedRole,
      onElegir: (rol) => setState(() => _selectedRole = rol),
      textoContinuar: _continueLabel(),
      onContinuar: () => _startAsRole(_selectedRole),
      onEntrar: _showEmailAuth,
      legal: Wrap(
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
    );
  }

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
    await prefs.setString(kRolElegidoAlEntrar, widget.accountType);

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
    // 15/12/2026: igual que con email. Al volver de Google, el listener de
    // auth guarda el rol que lee de acá; sin esto no encontraba ninguno y
    // pasaba la cuenta a 'candidato' aunque se hubiera elegido otro.
    await prefs.setString('mploya_account_type', widget.accountType);
    await prefs.setString(kRolElegidoAlEntrar, widget.accountType);
    final error = await AuthService.instance.signInWithGoogle();
    if (!mounted) return;
    setState(() => _loading = false);
    if (error != null) _showErrorDialog(error);
  }

  Future<void> _submitApple() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_oauth_account_type', widget.accountType);
    await prefs.setString('mploya_account_type', widget.accountType);
    await prefs.setString(kRolElegidoAlEntrar, widget.accountType);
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
