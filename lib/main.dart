import 'screens/invitado_sala_screen.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/cupertino.dart';
import 'widgets/ds/adaptive_sheet.dart' show mpLastPointerPosition;
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/app_localizations.dart';
import 'l10n/tr.dart';
import 'theme/app_theme.dart';
import 'preview/preview_flags.dart';
import 'preview/preview_app.dart';
import 'screens/empresa/empresa_sala_preview_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/splash_screen.dart';
import 'navigation/main_navigation.dart' show feedRouteObserver;
import 'services/video_preload_manager.dart';
import 'services/event_analytics_service.dart';
import 'services/push_notification_service.dart';
import 'firebase_options.dart';
import 'services/deep_link_service.dart';
import 'utils/supabase_config.dart';
import 'services/connectivity_service.dart';
import 'services/referral_service.dart';
import 'services/block_user_service.dart';
import 'services/auth_service.dart';
import 'services/certificate_pinning.dart';

// ── Notifier global de Dark Mode ──────────────────────────────────────────
/// Se usa desde settings_screen.dart para cambiar el tema en tiempo real.
final ValueNotifier<bool> darkModeNotifier = ValueNotifier<bool>(false);

/// Modo de tema elegido por el usuario: 'auto' | 'light' | 'dark'.
/// 'auto' sigue el brillo del sistema (y reacciona si cambia en caliente).
final ValueNotifier<String> themeModeNotifier = ValueNotifier<String>('light');

const String kThemeModeKey = 'settings_theme_mode';

/// Aplica el modo elegido y actualiza [darkModeNotifier] con el valor efectivo.
void applyThemeMode(String mode) {
  themeModeNotifier.value = mode;
  switch (mode) {
    case 'dark':
      darkModeNotifier.value = true;
    case 'light':
      darkModeNotifier.value = false;
    default: // 'auto'
      darkModeNotifier.value =
          PlatformDispatcher.instance.platformBrightness == Brightness.dark;
  }
}

/// Lee la preferencia guardada.
String readThemeMode(SharedPreferences prefs) {
  final stored = prefs.getString(kThemeModeKey);
  if (stored != null) return stored;
  if (prefs.containsKey('settings_dark_mode')) {
    return (prefs.getBool('settings_dark_mode') ?? false) ? 'dark' : 'light';
  }
  return 'auto';
}

bool _isRefreshTokenError(String msg) =>
    msg.contains('refresh_token') ||
    msg.contains('already_used') ||
    msg.contains('invalid refresh token');

void _handleFlutterError(FlutterErrorDetails details) {
  if (_isRefreshTokenError(details.exceptionAsString().toLowerCase())) {
    debugPrint('⚠️ Refresh token corrupto → forzando sign-out');
    AuthService.instance.forceSignOutCorruptSession();
    return;
  }
  try {
    if (FirebaseCrashlytics.instance.isCrashlyticsCollectionEnabled) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      return;
    }
  } catch (_) {}
  FlutterError.presentError(details);
  debugPrint('Flutter Error: ${details.exceptionAsString()}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── MODO PREVIEW LOCAL ────────────────────────────────────────────────
  // Corta ANTES de inicializar Supabase, Firebase, pinning, push, deep links
  // y conectividad: el preview no debe tocar ningún servicio productivo.
  //
  // `kPreviewMode` es `kDebugMode && bool.fromEnvironment('MPLOYA_PREVIEW')`,
  // las dos resueltas en compilación. En un build de release la constante es
  // `false` y el tree shaking se lleva esta rama y todo `lib/preview/`.
  if (kPreviewMode) {
    runApp(const PreviewApp());
    return;
  }

  // Error handling — Fase 1: captura básica antes de Firebase
  FlutterError.onError = _handleFlutterError;
  ErrorWidget.builder = (FlutterErrorDetails details) {
    debugPrint('⚠️ ErrorWidget caught: ${details.exceptionAsString()}');
    return const SizedBox.shrink();
  };

  // ── Certificate Pinning (antes de cualquier request) ─────────────────
  if (!kIsWeb) {
    enableCertificatePinning();
  }

  // ── Inicialización crítica con retry ──────────────────────────────────
  try {
    await _initCore();
  } catch (e) {
    debugPrint('⚠️ First init failed ($e), retrying in 1s...');
    await Future.delayed(const Duration(seconds: 1));
    try {
      await _initCore();
    } catch (e2) {
      debugPrint('🔴 Critical init failed: $e2');
    }
  }

  // Set system UI overlay style (solo mobile)
  if (!kIsWeb) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarBrightness: Brightness.light,
      ),
    );
  }

  runApp(
    const ProviderScope(
      child: MployaApp(),
    ),
  );

  // ═══════════════════════════════════════════════════════════════════════
  // NO BLOQUEANTE: Se inicia DESPUÉS de que la UI ya está visible
  // ═══════════════════════════════════════════════════════════════════════
  _initDeferredServices();
}

/// Carga Supabase + SharedPreferences.
Future<void> _initCore() async {
  if (!SupabaseConfig.isInjected) {
    debugPrint('⚠️ Using default Supabase credentials (not injected via --dart-define)');
  }

  final prefsFuture = SharedPreferences.getInstance();
  final supabaseFuture = Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.anonKey,
  );

  final results = await Future.wait([prefsFuture, supabaseFuture]);
  final prefs = results[0] as SharedPreferences;
  applyThemeMode(readThemeMode(prefs));
  initLanguage(prefs);

  // En modo 'auto', reaccionar si el sistema cambia entre claro y oscuro
  PlatformDispatcher.instance.onPlatformBrightnessChanged = () {
    if (themeModeNotifier.value == 'auto') {
      darkModeNotifier.value =
          PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    }
  };
}

/// Servicios secundarios: Firebase, Deep Links.
/// Se ejecutan en background sin bloquear el splash.
Future<void> _initDeferredServices() async {
  // Connectivity monitoring (no-blocking)
  ConnectivityService.instance.initialize();

  // Uso de la app (pantallas y aperturas) para el panel de analytics. Las
  // acciones de negocio las registra la base con triggers (081).
  EventAnalyticsService.instance.init();
  _registrarAperturas();

  // Código de referido del link de invitación (/app/?ref=CODE): se guarda ahora
  // y se canjea cuando haya sesión (ver _redeemPendingReferral).
  ReferralService.instance.captureCodeFromUrl();
  _redeemPendingReferral();
  if (kIsWeb) DeepLinkService.instance.capturarDeUrlWeb(Uri.base);

  // Load blocked users cache for feed filtering
  BlockUserService.instance.loadBlockedUsers();

  // Deep Links (no crítico para el primer frame)
  try {
    await DeepLinkService.instance.initialize();
  } catch (e) {
    debugPrint('DeepLink init: $e');
  }

  // ATT (solo iOS — skip on web)
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    // app_tracking_transparency omitted for web builds
    debugPrint('ℹ️ ATT skipped (web/non-iOS platform)');
  }

  // Firebase + Crashlytics + Push
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // ── Crashlytics: reusa el handler unificado + captura errores async ──
    FlutterError.onError = _handleFlutterError;
    if (!kIsWeb) {
      PlatformDispatcher.instance.onError = (error, stack) {
        if (_isRefreshTokenError(error.toString().toLowerCase())) {
          debugPrint('⚠️ Refresh token corrupto (async) → forzando sign-out');
          AuthService.instance.forceSignOutCorruptSession();
          return true;
        }
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        debugPrint('🔴 Crashlytics Async Error: $error');
        return true;
      };
    }

    if (!kIsWeb) {
      await PushNotificationService.instance.initialize();
    }
  } catch (e) {
    debugPrint('Firebase/Crashlytics init: $e');
  }
}

/// Canjea el código de referido pendiente en cuanto haya sesión.
///
/// El flujo es: mploya.ai/invite/<code> → /app/?ref=<code> → se guarda el código
/// → el usuario se registra → acá se canjea. Se escucha el stream de auth porque
/// el registro puede tardar (onboarding, confirmación de mail, OAuth).
void _redeemPendingReferral() {
  // Si ya había sesión al abrir (p. ej. volvió por el link estando logueado).
  ReferralService.instance.applyPendingCode();

  Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    if (data.event == AuthChangeEvent.signedIn) {
      ReferralService.instance.applyPendingCode();
    }
  });
}

class MployaApp extends StatelessWidget {
  const MployaApp({super.key});

  Widget _resolveInitialScreen() {
    // Link de invitado a una videollamada (30/11/2026): entra sin cuenta.
    final sala = kIsWeb ? Uri.base.queryParameters['sala'] : null;
    if (sala != null && sala.isNotEmpty) {
      return InvitadoSalaScreen(sala: sala);
    }
    if (kIsWeb && Uri.base.path == '/debug-candidate-profile') {
      return const ProfileScreen();
    }
    if (kIsWeb && Uri.base.path == '/candidate/profile') {
      return const ProfileScreen();
    }
    return const SplashScreen();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: darkModeNotifier,
      builder: (context, isDark, _) => ValueListenableBuilder<String>(
        valueListenable: appLanguage,
        builder: (context, lang, _) => _buildApp(context, isDark, lang),
      ),
    );
  }

  /// La clave con el idioma hace que, al cambiarlo, toda la app se vuelva a
  /// construir con los textos nuevos (vuelve a pasar por el splash, que
  /// reenvía a la pantalla de inicio si hay sesión).
  Widget _buildApp(BuildContext context, bool isDark, String lang) {
    {
      {
        // Update system UI based on theme
        if (!kIsWeb) {
          SystemChrome.setSystemUIOverlayStyle(
            SystemUiOverlayStyle(
              statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
            ),
          );
        }

        return CupertinoApp(
          key: ValueKey('app-$lang'),
          // Sin barra de scroll encima del contenido (se comía el borde
          // derecho de las tarjetas). Rueda, trackpad y arrastre siguen igual.
          scrollBehavior: const _SinBarraDeScroll(),
          locale: Locale(lang),
          navigatorKey: DeepLinkService.navigatorKey,
          navigatorObservers: [feedRouteObserver],
          title: 'Mploya',
          debugShowCheckedModeBanner: false,
          theme: isDark ? MployaTheme.darkTheme : MployaTheme.lightTheme,
          routes: {
            '/candidate/profile': (_) => const ProfileScreen(),
            '/debug-candidate-profile': (_) => const ProfileScreen(),
            // PREVIEW DE LA SALA DE ENTREVISTA — sólo en debug.
            //
            // `kDebugMode` es una constante de compilación: en release esta
            // entrada del mapa desaparece, la clase queda sin referencias y el
            // compilador la elimina del bundle. Verificado buscando su texto en
            // `main.dart.js` después de `flutter build web --release`.
            if (kDebugMode)
              rutaPreviewSalaEntrevista: (_) =>
                  const EmpresaSalaPreviewScreen(),
          },
          // ── Internationalization (ES/EN/PT) ──
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) {
            final bgColor =
                isDark ? const Color(0xFF040D1C) : const Color(0xFFF5F7FA);
            final containerColor =
                isDark ? const Color(0xFF000000) : CupertinoColors.white;
            // Widgets Material dentro del CupertinoApp: misma tipografía y
            // paleta que mploya.ai (DM Sans + azul).
            // El Listener guarda dónde se hizo clic para abrir los menús
            // flotantes de escritorio al lado del botón (adaptive_sheet.dart).
            final content = Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) => mpLastPointerPosition = e.position,
              child: Theme(
                data: MployaTheme.materialTheme(dark: isDark),
                child: child ?? const SizedBox.shrink(),
              ),
            );

            // ── Web ancho: usar todo el viewport (layout web real). ──
            // El frame "celular" de 430px se reserva solo para móvil real o
            // ventanas angostas. Cada pantalla decide su propio ancho interno.
            final isWideWeb =
                kIsWeb && MediaQuery.of(context).size.width > 700;
            if (isWideWeb) {
              return Container(color: containerColor, child: content);
            }

            return Container(
              color: bgColor,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Container(
                    decoration: BoxDecoration(
                      color: containerColor,
                      boxShadow: isDark
                          ? []
                          : [
                              BoxShadow(
                                color: const Color(0xFF000000)
                                    .withValues(alpha: 0.05),
                                blurRadius: 20,
                                spreadRadius: 5,
                              ),
                            ],
                    ),
                    child: ClipRect(
                      child: content,
                    ),
                  ),
                ),
              ),
            );
          },
          // Si la URL pide el preview de la sala, se entra DIRECTO.
          //
          // Registrarlo sólo como ruta no alcanzaba: la pantalla inicial
          // resuelve la sesión y hace `pushReplacement`, que reemplaza la ruta
          // de más arriba de la pila — o sea, el preview recién abierto. Se veía
          // un instante y la app lo tapaba.
          //
          // Sigue detrás de `kDebugMode`: en release esta condición es una
          // constante falsa y desaparece junto con la pantalla.
          home: (kDebugMode &&
                  kIsWeb &&
                  Uri.base.fragment.startsWith(rutaPreviewSalaEntrevista))
              ? const EmpresaSalaPreviewScreen()
              : _resolveInitialScreen(),
        );
      }
    }
  }
}


/// Barra de scroll sólo donde no molesta: en el scroll principal de cada
/// pantalla (el que ocupa la columna principal), pegada a su borde derecho. Los scrolls internos (columnas, tarjetas, listas
/// laterales) van sin barra: ahí se dibujaba encima del borde de las
/// tarjetas. Rueda, trackpad, teclado y arrastre funcionan igual en todos.
class _SinBarraDeScroll extends CupertinoScrollBehavior {
  const _SinBarraDeScroll();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final vertical = details.direction == AxisDirection.down ||
        details.direction == AxisDirection.up;
    if (!vertical) return child;
    return _BarraSoloPrincipal(controller: details.controller, child: child);
  }
}

/// Siempre envuelve con la misma barra (así el scroll no pierde su estado) y
/// sólo le da grosor cuando el scroll ocupa casi todo el ancho de la ventana.
/// Mide el ancho con un RenderProxyBox y no con LayoutBuilder, para no romper
/// los diálogos que piden medidas intrínsecas.
class _BarraSoloPrincipal extends StatefulWidget {
  const _BarraSoloPrincipal({required this.controller, required this.child});

  final ScrollController? controller;
  final Widget child;

  @override
  State<_BarraSoloPrincipal> createState() => _BarraSoloPrincipalState();
}

class _BarraSoloPrincipalState extends State<_BarraSoloPrincipal> {
  bool _principal = false;
  bool _panel = false;
  double _anchoVentana = 0;

  void _medido(double ancho) {
    // El contenido de cada pantalla va en una columna de hasta 1280 px:
    // con 0,6 entra la columna principal aun en monitores grandes.
    final principal = _anchoVentana > 0 && ancho >= _anchoVentana * 0.6;
    // Columnas laterales y paneles con contenido propio (29/11/2026): en la
    // compu también muestran su barra para que se note que hay más abajo.
    final panel = ancho >= 220;
    if (principal == _principal && panel == _panel) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (principal != _principal || panel != _panel) {
        setState(() {
          _principal = principal;
          _panel = panel;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _anchoVentana = MediaQuery.sizeOf(context).width;
    final medido = _MedidorDeAncho(onAncho: _medido, child: widget.child);

    // Compu (29/11/2026, Pedro: "que el scroll se vea claro"): la barra
    // queda siempre visible, gris oscura, en todo lo que tenga más contenido.
    // Si no hay nada para bajar, no se dibuja.
    if (kIsWeb && _anchoVentana >= 900) {
      final visible = _principal || _panel;
      return RawScrollbar(
        controller: widget.controller,
        thumbVisibility: visible,
        thickness: visible ? (_principal ? 9 : 7) : 0,
        radius: const Radius.circular(8),
        thumbColor: const Color(0x8C0B1220),
        crossAxisMargin: 2,
        mainAxisMargin: 4,
        child: medido,
      );
    }

    // Celular: barra fina de iOS que aparece al deslizar.
    return CupertinoScrollbar(
      controller: widget.controller,
      thickness: _principal ? 6 : 0,
      thicknessWhileDragging: _principal ? 8 : 0,
      child: medido,
    );
  }
}

class _MedidorDeAncho extends SingleChildRenderObjectWidget {
  const _MedidorDeAncho({required this.onAncho, super.child});

  final void Function(double ancho) onAncho;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMedidorDeAncho(onAncho);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMedidorDeAncho renderObject,
  ) {
    renderObject.onAncho = onAncho;
  }
}

class _RenderMedidorDeAncho extends RenderProxyBox {
  _RenderMedidorDeAncho(this.onAncho);

  void Function(double ancho) onAncho;

  @override
  void performLayout() {
    super.performLayout();
    if (constraints.hasBoundedWidth) onAncho(constraints.maxWidth);
  }
}


/// Anota una apertura al entrar con sesión y cada vez que la app vuelve al
/// frente; al irse a segundo plano manda lo que haya en cola.
void _registrarAperturas() {
  Supabase.instance.client.auth.onAuthStateChange.listen((e) {
    if (e.session != null &&
        (e.event == AuthChangeEvent.initialSession || e.event == AuthChangeEvent.signedIn)) {
      EventAnalyticsService.instance.appAbierta();
    }
  });
  AppLifecycleListener(
    onResume: () {
      appEnPrimerPlano.value = true;
      EventAnalyticsService.instance.appAbierta();
    },
    onShow: () => appEnPrimerPlano.value = true,
    onPause: () {
      _aSegundoPlano();
      EventAnalyticsService.instance.flush();
    },
    onHide: () {
      _aSegundoPlano();
      EventAnalyticsService.instance.flush();
    },
  );
}

/// Minimizó la app o apagó la pantalla: ningún video sigue sonando.
void _aSegundoPlano() {
  appEnPrimerPlano.value = false;
  VideoPreloadManager.instance.pausarTodo();
}
