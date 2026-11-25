import 'dart:async';

import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/create_story_screen.dart';
import '../screens/empresa/empresa_actividad_screen.dart';
import '../screens/empresa/empresa_dashboard_screen.dart';
import '../screens/empresa/empresa_herramientas_screen.dart';
import '../screens/empresa/empresa_mapa_screen.dart';
import '../screens/empresa/empresa_mensajes_screen.dart';
import '../screens/empresa/empresa_perfil_screen.dart';
import '../screens/empresa/empresa_pipeline_screen.dart';
import '../screens/empresa/empresa_publicar_vacante_screen.dart';
import '../screens/empresa/empresa_shell.dart';
import '../screens/empresa/empresa_talent_feed_screen.dart';
import '../screens/empresa/empresa_vacantes_screen.dart';
import '../screens/explore_screen.dart';
import '../screens/home_feed_screen.dart';
import '../screens/headhunter/headhunter_busquedas_screen.dart';
import '../screens/headhunter/headhunter_clients_screen.dart';
import '../screens/headhunter/headhunter_dashboard_screen.dart';
import '../screens/headhunter/headhunter_publish_job_screen.dart';
import '../screens/headhunter/headhunter_talent_pool_screen.dart';
import '../screens/jobs_screen.dart';
import '../screens/messaging_screen.dart';
import '../screens/network_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/onboarding_pitch_screen.dart';
import '../screens/post_composer_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/tools_hub_entry_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/user_provider.dart';
import '../providers/feed_provider.dart';
import '../services/my_profile_service.dart';
import '../services/coach_mark_service.dart';
import '../widgets/suspended_account_view.dart';
import '../widgets/ds/mp_desk.dart';
import '../theme/mploya_tokens.dart';
import '../services/connectivity_service.dart';
import '../services/revenuecat_service.dart';
import '../services/video_preload_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/ds/mp_roles.dart';
import '../widgets/mploya_shell.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';
import '../widgets/language_picker.dart';

final ValueNotifier<int> currentMainTabNotifier = ValueNotifier<int>(0);

/// Se incrementa para pedirle a `_MainNavigationState` que abra "Cambiar
/// experiencia" desde una pantalla que no conoce su estado interno — mismo
/// patrón que `currentMainTabNotifier` (ver `empresa_talent_feed_screen.dart`
/// y `premium_feed_reel_card.dart` para el mismo idioma). El valor en sí no
/// importa, sólo que cambie.
final ValueNotifier<int> requestRoleSwitchNotifier = ValueNotifier<int>(0);

/// Navegación nueva de Empresa (nov 2026): los encabezados de las pantallas
/// (campanita y logo "Tu empresa") viven en otros archivos y no pueden llamar
/// a `_onTabTap`. Piden un destino escribiendo acá su índice global; el shell
/// lo atiende y vuelve el valor a -1.
final ValueNotifier<int> requestEmpresaTabNotifier = ValueNotifier<int>(-1);

/// Alertas sin leer, para el puntito de la campanita de los encabezados.
final ValueNotifier<int> unreadNotificationsNotifier = ValueNotifier<int>(0);

final RouteObserver<ModalRoute<dynamic>> feedRouteObserver =
    RouteObserver<ModalRoute<dynamic>>();

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  int _unreadNotifications = 0;
  int _pendingConnections = 0;
  int _unreadMessages = 0;
  String _accountType = 'candidato';
  int _fetchAccountTypeRetries = 0;
  bool _suspended = false;

  StreamSubscription<List<Map<String, dynamic>>>? _notifSub;
  StreamSubscription<List<Map<String, dynamic>>>? _connSub;
  StreamSubscription<List<Map<String, dynamic>>>? _msgSub;

  static const _homeFeed = HomeFeedScreen();
  // TANDA 1 — Empresa: feed de talento y dashboard rediseñados contra
  // FINAL_SCREENS_CODEX. Las pantallas legacy siguen en el repo para los otros
  // roles hasta que les toque su tanda.
  static const _companyTalentFeed = EmpresaTalentFeedScreen(embedded: true);
  static const _network = NetworkScreen();
  static const _headhunterClients = HeadhunterClientsScreen();
  static const _headhunterBusquedas = HeadhunterBusquedasScreen();
  static const _headhunterDashboard = HeadhunterDashboardScreen();
  static const _headhunterTalentPool = HeadhunterTalentPoolScreen();
  static const _notifications = NotificationsScreen();
  static const _profile = ProfileScreen();
  static const _messages = MessagingScreen();
  static const _tools = ToolsHubEntryScreen();
  // TANDA 3 — Vacantes de Empresa rediseñada. `VacantesScreen` (legacy) queda
  // en el repo para los otros roles hasta que les toque su tanda.
  static const _companyVacantes = EmpresaVacantesScreen();

  /// No es `const`: le pasa el contador real de notificaciones a la campana.
  Widget get _companyDashboard =>
      EmpresaDashboardScreen(unreadNotifications: _unreadNotifications);

  /// Las ranuras son COMPARTIDAS por los tres roles y su numeración es un
  /// contrato: Empresa usa 0-8 y Headhunter {0,1,2,3,5,6,7,8,9}. Por eso el array
  /// no se reordena ni cambia de longitud — sólo cambia qué monta cada rol.
  ///
  /// Las ranuras que un rol no expone en su barra se neutralizan con
  /// `SizedBox.shrink()`: el `IndexedStack` construye TODOS sus hijos, así que
  /// dejar una pantalla real en una ranura inalcanzable la monta igual y
  /// dispara sus consultas para nada.
  List<Widget> get _screens => [
    // 0 · Inicio
    _accountType == 'empresa' ? _companyTalentFeed : _homeFeed,
    // 1 · Empresa: Pipeline · Headhunter: ATS · Candidato: Vacantes
    _accountType == 'empresa'
        ? const EmpresaPipelineScreen()
        : (_accountType == 'headhunter'
              ? _headhunterClients
              : const JobsScreen()),
    // 2 · Empresa: Mapa · Headhunter: Explorar · Candidato: Red
    _accountType == 'empresa'
        ? const EmpresaMapaScreen()
        : (_accountType == 'headhunter' ? _headhunterTalentPool : _network),
    // 3 · Actividad / Notificaciones. Candidato llega desde Inicio, no por barra.
    _accountType == 'empresa' ? const EmpresaActividadScreen() : _notifications,
    // FASE DE CIERRE DE LEGACY — la ranura 4 es "Perfil". Para Empresa abre su
    // ficha institucional; `ProfileScreen` es el perfil personal del rol
    // candidato y no corresponde acá. Para los demás roles queda vacía: el
    // perfil personal vive en la ranura 9 y montarlo dos veces duplicaba
    // consultas sin que se pudiera llegar a esta copia.
    _accountType == 'empresa'
        ? const EmpresaPerfilScreen()
        : const SizedBox.shrink(),
    // 5 · Mensajes
    _accountType == 'empresa' ? const EmpresaMensajesScreen() : _messages,
    // 6 · Empresa: Vacantes · Headhunter: Búsquedas · Candidato: vacía, porque
    //     sus Vacantes pasaron a la ranura 1 y montar `JobsScreen` dos veces
    //     dispararía dos veces la carga de vacantes.
    _accountType == 'empresa'
        ? _companyVacantes
        : (_accountType == 'headhunter'
              ? _headhunterBusquedas
              : const SizedBox.shrink()),
    // 7 · Empresa: Dashboard · Headhunter: hub · Candidato: vacía (era una
    //     pantalla de Empresa en la ranura de un candidato).
    _accountType == 'empresa'
        ? _companyDashboard
        : (_accountType == 'headhunter'
              ? _headhunterDashboard
              : const SizedBox.shrink()),
    // 8 · Herramientas. El hub es compartido: ningún rol queda con destinos
    //     invisibles sólo porque su barra móvil tiene cuatro pestañas.
    _accountType == 'empresa'
        ? EmpresaHerramientasScreen(unreadNotifications: _unreadNotifications)
        : _tools,
    // 9 · Perfil personal
    _profile,
  ];

  @override
  void initState() {
    super.initState();
    _subscribeToCounters();
    _fetchAccountType();
    isCurrentAccountSuspended().then((v) {
      if (v && mounted) setState(() => _suspended = true);
    });
    requestRoleSwitchNotifier.addListener(_onRoleSwitchRequested);
    requestEmpresaTabNotifier.addListener(_onEmpresaTabRequested);

    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      RevenueCatService.instance.initialize(uid);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) CoachMarkService.showNavTour(context);
    });
  }

  /// Reacciona a `requestRoleSwitchNotifier` — la tarjeta contextual de
  /// "Cambiar experiencia" en `profile_screen.dart` y la fila del mismo
  /// nombre en `settings_screen.dart` no pueden llamar a `_chooseExperience`
  /// directo porque viven en otro archivo, así que piden esto y el diálogo se
  /// abre acá, con el `_accountType` real.
  void _onRoleSwitchRequested() {
    if (mounted) _chooseExperience();
  }

  void _onEmpresaTabRequested() {
    final index = requestEmpresaTabNotifier.value;
    if (index < 0) return;
    requestEmpresaTabNotifier.value = -1;
    if (!mounted) return;
    // Si el pedido llega desde una pantalla empujada encima del shell (por
    // ejemplo el Mapa), se vuelve al shell antes de cambiar de pestaña.
    Navigator.of(context).popUntil((route) => route.isFirst);
    _onTabTap(index);
  }

  int _defaultIndexForAccount(String accountType) {
    switch (accountType) {
      // ADENDA (11/9/2026, pedido explícito de Pedro): Empresa arrancaba en
      // el Dashboard (KPIs). Ahora arranca directo en el Feed de Talento
      // (los videos de candidatos) — es lo primero que se ve al abrir la
      // cuenta, no un panel de números. Headhunter no se tocó, sigue en
      // Dashboard (7).
      case 'empresa':
        return 0;
      case 'headhunter':
        return 7;
      default:
        return 0;
    }
  }

  bool _isIndexAllowedForAccount(String accountType, int index) {
    switch (accountType) {
      case 'empresa':
        return const {0, 1, 2, 3, 4, 5, 6, 7, 8}.contains(index);
      case 'headhunter':
        return const {0, 1, 2, 3, 5, 6, 7, 8, 9}.contains(index);
      default:
        // La barra presenta cuatro destinos; Red y Perfil quedan disponibles
        // desde el menú central. Herramientas ya no queda escondida.
        return const {0, 1, 2, 5, 8, 9}.contains(index);
    }
  }

  void _applyAccountType(String newType) {
    final nextIndex = _isIndexAllowedForAccount(newType, _currentIndex)
        ? _currentIndex
        : _defaultIndexForAccount(newType);
    if (!mounted) return;
    setState(() {
      _accountType = newType;
      _currentIndex = nextIndex;
      currentMainTabNotifier.value = nextIndex;
    });

    // El texto del tour depende del rol, así que espera a que el tipo de
    // cuenta real esté aplicado (no el 'candidato' por defecto del arranque).
    // El propio servicio se asegura de mostrarlo una sola vez por usuario.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) CoachMarkService.showPlusButtonTour(context, newType);
    });
  }

  Future<void> _fetchAccountType() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    String? selectedExperience;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('mploya_account_type');
      if (cached != null &&
          const {
            'candidato',
            'confidencial',
            'empresa',
            'headhunter',
          }.contains(cached) &&
          (cached != _accountType ||
              !_isIndexAllowedForAccount(cached, _currentIndex))) {
        selectedExperience = cached;
        _applyAccountType(cached);
      }
      // La experiencia elegida es deliberada. No debe ser reemplazada por el
      // último rol que quedó guardado en el servidor: eso hacía que alguien
      // que acababa de elegir Candidato volviera al feed de Empresa.
      if (cached != null &&
          const {
            'candidato',
            'confidencial',
            'empresa',
            'headhunter',
          }.contains(cached)) {
        selectedExperience ??= cached;
      }
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'main_navigation: leer mploya_account_type cacheado',
        fatal: false,
      );
    }

    try {
      final res = await loadMyProfile();
      final serverType = res?['account_type']?.toString() ?? 'candidato';
      final newType = selectedExperience ?? serverType;

      try {
        final prefs = await SharedPreferences.getInstance();
        // Sólo se hidrata la preferencia si todavía no se eligió una
        // experiencia en este dispositivo. La elección del usuario manda.
        if (selectedExperience == null) {
          await prefs.setString('mploya_account_type', newType);
        }
      } catch (e, stackTrace) {
        FirebaseCrashlytics.instance.recordError(
          e,
          stackTrace,
          reason: 'main_navigation: guardar mploya_account_type',
          fatal: false,
        );
      }

      if (mounted &&
          (newType != _accountType ||
              !_isIndexAllowedForAccount(newType, _currentIndex))) {
        _applyAccountType(newType);
      }
    } catch (e) {
      debugPrint('fetchAccountType failed: $e');
      if (mounted && _fetchAccountTypeRetries < 3) {
        _fetchAccountTypeRetries++;
        Future.delayed(
          Duration(seconds: 3 * _fetchAccountTypeRetries),
          _fetchAccountType,
        );
      }
    }
  }

  void _subscribeToCounters() {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    _notifSub = Supabase.instance.client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', uid)
        .listen((rows) {
          if (!mounted) return;
          setState(() {
            _unreadNotifications = rows
                .where((r) => r['is_read'] == false)
                .length;
          });
          unreadNotificationsNotifier.value = _unreadNotifications;
        }, onError: (e) => debugPrint('notifications stream error: $e'));

    _connSub = Supabase.instance.client
        .from('connections')
        .stream(primaryKey: ['id'])
        .eq('addressee_id', uid)
        .listen((rows) {
          if (!mounted) return;
          setState(() {
            _pendingConnections = rows
                .where((r) => r['status'] == 'pending')
                .length;
          });
        }, onError: (e) => debugPrint('connections stream error: $e'));

    _msgSub = Supabase.instance.client
        .from('messages')
        .stream(primaryKey: ['id'])
        .listen((rows) {
          if (!mounted) return;
          setState(() {
            _unreadMessages = rows
                .where((r) => r['receiver_id'] == uid && r['is_read'] == false)
                .length;
          });
        }, onError: (e) => debugPrint('messages stream error: $e'));
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _connSub?.cancel();
    _msgSub?.cancel();
    requestRoleSwitchNotifier.removeListener(_onRoleSwitchRequested);
    requestEmpresaTabNotifier.removeListener(_onEmpresaTabRequested);
    super.dispose();
  }

  void _onTabTap(int index) {
    // BLINDAJE. Las ranuras que un rol no expone montan `SizedBox.shrink()`,
    // así que aterrizar en una sería una pantalla en blanco sin forma de
    // volver. Hoy todos los llamadores están gateados por rol, pero eso es una
    // garantía del llamador, no de esta función: un acceso nuevo, un deep link
    // o un estado restaurado alcanzarían para romperlo. La regla vive acá.
    if (!_isIndexAllowedForAccount(_accountType, index)) return;
    if (index == _currentIndex) return;
    if (!kIsWeb) HapticFeedback.selectionClick();
    if (index != 0) {
      VideoPreloadManager.instance.pauseAll();
    } else {
      VideoPreloadManager.instance.resumeCurrent();
    }
    setState(() => _currentIndex = index);
    currentMainTabNotifier.value = index;
  }

  Future<void> _toggleDemoRole() async {
    final newType = _accountType == 'empresa' ? 'candidato' : 'empresa';
    await _activateExperience(newType);
  }

  /// Cambia la experiencia activa sin depender del rol histórico que quedó en
  /// el perfil. La preferencia local permite que el cambio sea inmediato y la
  /// sincronización con el servidor se intenta en segundo plano.
  Future<void> _activateExperience(String newType) async {
    if (!const {
      'candidato',
      'confidencial',
      'empresa',
      'headhunter',
    }.contains(newType)) {
      return;
    }
    _applyAccountType(newType);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('mploya_account_type', newType);
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        await setMyInitialRole(role: newType, completeSelection: true);
      }
      // ADENDA (Pedro, 29/8/2026): "me metí como candidato y debería ver
      // empresas/headhunters en el feed, pero veo candidatos" — el rol se
      // actualizaba bien en el backend (set_my_initial_role) pero nada
      // invalidaba currentUserProvider/manualUserRefreshProvider, así que
      // feedProvider seguía leyendo el account_type VIEJO desde el usuario
      // cacheado y armaba el feed con el filtro equivocado. Mismo patrón
      // que ya usa tiktok_reel_card.dart tras otras acciones que cambian
      // el perfil propio.
      if (mounted) {
        final container = ProviderScope.containerOf(context, listen: false);
        container.invalidate(currentUserProvider);
        container.invalidate(manualUserRefreshProvider);
        container.invalidate(feedProvider);
      }
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'main_navigation: setMyInitialRole',
        fatal: false,
      );
    }
  }

  Future<void> _chooseExperience() async {
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(tr('Cambiar experiencia')),
        message: Text(
          tr('Elegí cómo querés usar Mploya ahora. La app cambia al instante.'),
        ),
        actions: [
          for (final option in [
            ('candidato', tr('Talento · ver empresas y vacantes')),
            ('empresa', tr('Empresa · descubrir candidatos')),
            ('headhunter', tr('Headhunter · gestionar búsquedas')),
            ('confidencial', tr('Candidato confidencial')),
          ])
            CupertinoActionSheetAction(
              isDefaultAction: option.$1 == _accountType,
              onPressed: () {
                Navigator.pop(sheetContext);
                _confirmExperience(option.$1, option.$2);
              },
              child: Text(option.$2),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }

  /// "Cambiar experiencia" cambia el tipo de cuenta de verdad (no es sólo una
  /// vista), así que pide confirmación antes (navegación nueva, nov 2026).
  Future<void> _confirmExperience(String newType, String label) async {
    if (newType == _accountType) return;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(tr('¿Cambiar de experiencia?')),
        content: Text(
          tr('Vas a pasar a "{1}". Tu cuenta cambia de tipo y la app se reorganiza para ese rol. Podés volver cuando quieras desde Ajustes.', {'1': label}),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Cambiar')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _activateExperience(newType);
  }

  Future<void> _openPrimaryAction() async {
    if (!mounted) return;
    final navigator = Navigator.of(context);

    if (_accountType == 'empresa') {
      // Navegación nueva (nov 2026): el "+" de Empresa CREA, como en
      // cualquier app — abre Publicar vacante directo. La hoja de "Accesos"
      // con 7 opciones se eliminó: Talento, Vacantes, Pipeline y Mensajes
      // están en la barra; Perfil, Panel, Herramientas, Alertas y Mapa viven
      // en el logo "Tu empresa" de los encabezados; y "Cambiar experiencia"
      // quedó en Ajustes, con confirmación.
      await navigator.push(
        CupertinoPageRoute(
          builder: (_) => const EmpresaPublicarVacanteScreen(),
        ),
      );
      return;
    }

    if (_accountType == 'headhunter') {
      await showCupertinoModalPopup<void>(
        context: context,
        builder: (sheetContext) => CupertinoActionSheet(
          title: Text(tr('Acción rápida')),
          message: Text(
            tr('Publicá una búsqueda o saltá a tus herramientas y perfil profesional.'),
          ),
          actions: [
            // Única acción de creación real de esta hoja: va primera y en
            // negrita (isDefaultAction) para separarla del resto, que es
            // navegación pura.
            CupertinoActionSheetAction(
              isDefaultAction: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                navigator.push(
                  CupertinoPageRoute(
                    builder: (_) => const HeadhunterPublishJobScreen(),
                  ),
                );
              },
              child: Text(tr('+ Publicar vacante')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _onTabTap(5);
              },
              child: Text(tr('Ir a Mensajes')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _onTabTap(8);
              },
              child: Text(tr('Ir a Herramientas')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _onTabTap(2);
              },
              child: Text(tr('Ir a Talent Pool')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _onTabTap(9);
              },
              child: Text(tr('Ir a mi perfil')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _chooseExperience();
              },
              child: Text(tr('Cambiar experiencia')),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                showLanguageSheet(context);
              },
              child: Text(tr('Idioma')),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheetContext),
            child: Text(tr('Cancelar')),
          ),
        ),
      );
      return;
    }

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(tr('Crear y explorar')),
        message: Text(
          tr('Primero creá contenido. Tus accesos personales están abajo.'),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              navigator.push(
                CupertinoPageRoute(builder: (_) => const PostComposerScreen()),
              );
            },
            child: Text(tr('Crear publicación')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              navigator.push(
                CupertinoPageRoute(builder: (_) => const CreateStoryScreen()),
              );
            },
            child: Text(tr('Subir historia')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              navigator.push(
                CupertinoPageRoute(
                  builder: (_) => const OnboardingPitchScreen(isCompany: false),
                ),
              );
            },
            child: Text(tr('Actualizar video')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _onTabTap(2);
            },
            child: Text(tr('Abrir mi red')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _onTabTap(9);
            },
            child: Text(tr('Abrir mi perfil')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _chooseExperience();
            },
            child: Text(tr('Cambiar experiencia')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              showLanguageSheet(context);
            },
            child: Text(tr('Idioma')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_suspended) return const SuspendedAccountView();
    final width = MediaQuery.of(context).size.width;
    final isDesktopShell = kIsWeb && width >= 980;
    final navItems = _navItemsForAccount(_accountType);

    // Las tres experiencias usan la misma estructura: cuatro destinos, acción
    // central elevada y el mismo sistema de espaciado. Sólo cambian contenidos
    // y etiquetas según el rol.
    if (!isDesktopShell) {
      final role = switch (_accountType) {
        'empresa' => MpRole.empresa,
        'headhunter' => MpRole.headhunter,
        'confidencial' => MpRole.confidencial,
        _ => MpRole.candidato,
      };
      final slots = switch (_accountType) {
        // Empresa (nov 2026): Talento · Vacantes · (+) · Pipeline · Mensajes,
        // igual que la barra de la web.
        'empresa' => const [0, 6, 1, 5],
        'headhunter' => const [7, 1, 6, 8],
        _ => const [0, 1, 5, 8],
      };
      return EmpresaShell(
        currentIndex: _currentIndex,
        onTap: _onTabTap,
        onPrimaryAction: _openPrimaryAction,
        unreadMessages: _unreadMessages,
        role: role,
        bottomSlots: slots,
        centerButtonKey: cmPlusButtonKey,
        centerLabel:
            _accountType == 'candidato' || _accountType == 'confidencial'
            ? tr('Crear / Más')
            : null,
        overlayNavigation:
            (_accountType == 'candidato' || _accountType == 'confidencial') &&
            _currentIndex == 0,
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(
              child: IndexedStack(index: _currentIndex, children: _screens),
            ),
          ],
        ),
      );
    }

    if (isDesktopShell) {
      return _DesktopShell(
        currentIndex: _currentIndex,
        onTap: _onTabTap,
        onPrimaryAction: _openPrimaryAction,
        screens: _screens,
        accountType: _accountType,
        navItems: navItems,
        unreadNotifications: _unreadNotifications,
        pendingConnections: _pendingConnections,
        unreadMessages: _unreadMessages,
        onToggleRole: _supportsRoleToggle(_accountType)
            ? _toggleDemoRole
            : null,
      );
    }

    return const SizedBox.shrink();
  }
}

List<_NavItemData> _navItemsForAccount(String accountType) {
  final isCompany = accountType == 'empresa';
  final isHeadhunter = accountType == 'headhunter';

  if (isCompany) {
    // Mismo orden que la barra del celular: Talento, Vacantes, Candidatos,
    // Mensajes; después lo secundario.
    return [
      _NavItemData(
        index: 0,
        label: tr('Talento'),
        shortLabel: tr('Talento'),
        icon: CupertinoIcons.play_rectangle_fill,
        inactiveIcon: CupertinoIcons.play_rectangle,
      ),
      _NavItemData(
        index: 6,
        label: tr('Vacantes'),
        shortLabel: tr('Vacantes'),
        icon: CupertinoIcons.briefcase_fill,
        inactiveIcon: CupertinoIcons.briefcase,
      ),
      _NavItemData(
        index: 1,
        label: tr('Mis candidatos'),
        shortLabel: tr('Candidatos'),
        icon: CupertinoIcons.person_3_fill,
        inactiveIcon: CupertinoIcons.person_3,
      ),
      _NavItemData(
        index: 5,
        label: tr('Mensajes'),
        shortLabel: tr('Mensajes'),
        icon: CupertinoIcons.chat_bubble_2_fill,
        inactiveIcon: CupertinoIcons.chat_bubble_2,
      ),
      _NavItemData(
        index: 7,
        label: tr('Panel'),
        shortLabel: tr('Panel'),
        icon: CupertinoIcons.chart_bar_alt_fill,
        inactiveIcon: CupertinoIcons.chart_bar,
      ),
      _NavItemData(
        index: 2,
        label: tr('Mapa'),
        shortLabel: tr('Mapa'),
        icon: CupertinoIcons.map_fill,
        inactiveIcon: CupertinoIcons.map,
      ),
      _NavItemData(
        index: 8,
        label: tr('Herramientas'),
        shortLabel: tr('Herramientas'),
        icon: CupertinoIcons.square_grid_2x2_fill,
        inactiveIcon: CupertinoIcons.square_grid_2x2,
      ),
      _NavItemData(
        index: 3,
        label: tr('Alertas'),
        shortLabel: tr('Alertas'),
        icon: CupertinoIcons.bell_fill,
        inactiveIcon: CupertinoIcons.bell,
      ),
      _NavItemData(
        index: 4,
        label: tr('Perfil y cultura'),
        shortLabel: tr('Perfil'),
        icon: CupertinoIcons.building_2_fill,
        inactiveIcon: CupertinoIcons.building_2_fill,
      ),
    ];
  }

  if (isHeadhunter) {
    return [
      _NavItemData(
        index: 7,
        label: tr('Panel'),
        shortLabel: tr('Panel'),
        icon: CupertinoIcons.square_grid_2x2_fill,
        inactiveIcon: CupertinoIcons.square_grid_2x2,
      ),
      _NavItemData(
        index: 1,
        label: tr('Clientes'),
        shortLabel: tr('Clientes'),
        icon: CupertinoIcons.building_2_fill,
        inactiveIcon: CupertinoIcons.building_2_fill,
      ),
      _NavItemData(
        index: 6,
        label: tr('Búsquedas'),
        shortLabel: tr('Búsquedas'),
        icon: CupertinoIcons.briefcase_fill,
        inactiveIcon: CupertinoIcons.briefcase,
      ),
      _NavItemData(
        index: 2,
        label: tr('Talent Pool'),
        shortLabel: tr('Talent Pool'),
        icon: CupertinoIcons.person_3_fill,
        inactiveIcon: CupertinoIcons.person_3,
      ),
      _NavItemData(
        index: 8,
        label: tr('Herramientas'),
        shortLabel: tr('Herramientas'),
        icon: CupertinoIcons.square_grid_2x2_fill,
        inactiveIcon: CupertinoIcons.square_grid_2x2,
      ),
      _NavItemData(
        index: 9,
        label: tr('Mi perfil'),
        shortLabel: tr('Perfil'),
        icon: CupertinoIcons.person_crop_circle_fill,
        inactiveIcon: CupertinoIcons.person_crop_circle,
      ),
    ];
  }

  // CANDIDATO — navegación canónica de cinco destinos. Los índices son los del
  // array `_screens` compartido y no deben renumerarse.
  return [
    _NavItemData(
      index: 0,
      label: tr('Inicio'),
      shortLabel: tr('Inicio'),
      icon: CupertinoIcons.house_fill,
      inactiveIcon: CupertinoIcons.house,
    ),
    _NavItemData(
      index: 1,
      label: tr('Vacantes'),
      shortLabel: tr('Vacantes'),
      icon: CupertinoIcons.briefcase_fill,
      inactiveIcon: CupertinoIcons.briefcase,
    ),
    _NavItemData(
      index: 2,
      label: tr('Red'),
      shortLabel: tr('Red'),
      icon: CupertinoIcons.person_2_fill,
      inactiveIcon: CupertinoIcons.person_2,
    ),
    _NavItemData(
      index: 5,
      label: tr('Mensajes'),
      shortLabel: tr('Mensajes'),
      icon: CupertinoIcons.chat_bubble_2_fill,
      inactiveIcon: CupertinoIcons.chat_bubble_2,
    ),
    _NavItemData(
      index: 9,
      label: tr('Perfil'),
      shortLabel: tr('Perfil'),
      icon: CupertinoIcons.person_fill,
      inactiveIcon: CupertinoIcons.person,
    ),
  ];
}

String _roleLabel(String accountType) {
  switch (accountType) {
    case 'empresa':
      return tr('Empresa');
    case 'headhunter':
      return 'Headhunter';
    case 'confidencial':
      return tr('Confidencial');
    default:
      return tr('Talento');
  }
}

bool _supportsRoleToggle(String accountType) =>
    accountType == 'empresa' || accountType == 'candidato';

String _roleToggleLabel(String accountType) {
  switch (accountType) {
    case 'empresa':
      return tr('Cambiar experiencia');
    default:
      return tr('Cambiar experiencia');
  }
}

String _screenTitle(String accountType, int currentIndex) {
  final items = _navItemsForAccount(accountType);
  for (final item in items) {
    if (item.index == currentIndex) return item.label;
  }
  return 'Mploya';
}

String _screenSubtitle(String accountType, int currentIndex) {
  final isCompany = accountType == 'empresa';
  final isHeadhunter = accountType == 'headhunter';
  switch (currentIndex) {
    case 0:
      return isCompany || isHeadhunter
          ? isCompany
                ? tr('Mirá los videos de quienes encajan con tu vacante.')
                : tr('Contenido, video y señales en tiempo real.')
          : tr('Descubrí oportunidades en video.');
    case 1:
      return isCompany
          ? tr('Seguí a cada persona desde que se postula hasta que la contratás.')
          : tr('Explorá y descubrí talento.');
    case 2:
      return isCompany
          ? tr('Talento disponible cerca de tu empresa.')
          : isHeadhunter
          ? tr('Talento para tus búsquedas activas.')
          : tr('Compatibilidades, conexiones y recomendaciones.');
    case 3:
      return tr('Novedades de tus vacantes y candidatos.');
    case 4:
      return isCompany
          ? tr('Cómo se presenta tu empresa ante los candidatos.')
          : tr('Tu presencia profesional.');
    case 9:
      return tr('Tu presencia profesional.');
    case 5:
      return tr('Tus conversaciones con candidatos.');
    case 6:
      return isCompany
          ? tr('Tus vacantes publicadas y quiénes se postularon.')
          : isHeadhunter
          ? tr('Búsquedas, oportunidades y puestos activos.')
          : tr('Vacantes y publicaciones.');
    case 7:
      return isHeadhunter
          ? tr('Operación, clientes y avance comercial.')
          : tr('Cómo vienen tus búsquedas, en números.');
    case 8:
      return isCompany
          ? tr('Ayudas con IA para publicar y evaluar más rápido.')
          : tr('Tus herramientas, en un solo lugar.');
    default:
      return tr('Tus herramientas, en un solo lugar.');
  }
}

class _DesktopShell extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Future<void> Function() onPrimaryAction;
  final List<Widget> screens;
  final String accountType;
  final List<_NavItemData> navItems;
  final int unreadNotifications;
  final int pendingConnections;
  final int unreadMessages;
  final Future<void> Function()? onToggleRole;

  const _DesktopShell({
    required this.currentIndex,
    required this.onTap,
    required this.onPrimaryAction,
    required this.screens,
    required this.accountType,
    required this.navItems,
    required this.unreadNotifications,
    required this.pendingConnections,
    required this.unreadMessages,
    this.onToggleRole,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final expandedRail = width >= 1180;
    final d = MpDesk.of(context);

    return ColoredBox(
      color: d.page,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DesktopRail(
            accountType: accountType,
            navItems: navItems,
            currentIndex: currentIndex,
            expanded: expandedRail,
            unreadNotifications: unreadNotifications,
            unreadMessages: unreadMessages,
            pendingConnections: pendingConnections,
            onTap: onTap,
            onPrimaryAction: onPrimaryAction,
            onToggleRole: onToggleRole,
          ),
          Expanded(
            child: Column(
              children: [
                const OfflineBanner(),
                _DesktopTopBar(
                  title: _screenTitle(accountType, currentIndex),
                  subtitle: _screenSubtitle(accountType, currentIndex),
                  accountType: accountType,
                  onTap: onTap,
                  unreadNotifications: unreadNotifications,
                  unreadMessages: unreadMessages,
                  pendingConnections: pendingConnections,
                ),
                Expanded(
                  child: MpShellScope(
                    child: _DesktopContentViewport(
                      currentIndex: currentIndex,
                      screens: screens,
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
}

class _DesktopRail extends StatelessWidget {
  final String accountType;
  final List<_NavItemData> navItems;
  final int currentIndex;
  final bool expanded;
  final int unreadNotifications;
  final int unreadMessages;
  final int pendingConnections;
  final ValueChanged<int> onTap;
  final Future<void> Function() onPrimaryAction;
  final Future<void> Function()? onToggleRole;

  const _DesktopRail({
    required this.accountType,
    required this.navItems,
    required this.currentIndex,
    required this.expanded,
    required this.unreadNotifications,
    required this.unreadMessages,
    required this.pendingConnections,
    required this.onTap,
    required this.onPrimaryAction,
    this.onToggleRole,
  });

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final width = expanded ? 248.0 : 76.0;
    final label = _roleLabel(accountType);
    final hPad = expanded ? 16.0 : 14.0;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: d.surface,
        border: Border(right: BorderSide(color: d.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Marca ──
          Padding(
            padding: EdgeInsets.fromLTRB(hPad + 4, 22, hPad, 18),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: NexTheme.brandGradient,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'm',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      height: 1.05,
                    ),
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Mploya',
                          style: TextStyle(
                            color: d.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          label,
                          style: TextStyle(
                            color: d.text3,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Acción principal ──
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
            child: _RailPrimaryButton(
              label: _primaryActionLabel(accountType),
              expanded: expanded,
              onTap: () => onPrimaryAction(),
            ),
          ),

          // ── Navegación ──
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(hPad - 4, 4, hPad - 4, 12),
              children: [
                for (final item in navItems)
                  _DesktopRailItem(
                    item: item,
                    expanded: expanded,
                    isActive: currentIndex == item.index,
                    badgeCount: _badgeCountFor(
                      item.index,
                      unreadNotifications: unreadNotifications,
                      unreadMessages: unreadMessages,
                      pendingConnections: pendingConnections,
                    ),
                    onTap: () => onTap(item.index),
                  ),
              ],
            ),
          ),

          // ── Pie: idioma y cambio de experiencia ──
          Container(
            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: d.border)),
            ),
            child: expanded
                ? Row(
                    children: [
                      const LanguagePill(),
                      if (onToggleRole != null &&
                          _supportsRoleToggle(accountType)) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SidebarQuietButton(
                            icon: CupertinoIcons.arrow_2_circlepath,
                            label: _roleToggleLabel(accountType),
                            onTap: () => onToggleRole!(),
                          ),
                        ),
                      ],
                    ],
                  )
                : const Center(child: LanguagePill()),
          ),
        ],
      ),
    );
  }
}

/// Botón principal de la barra lateral ("Publicar vacante"): azul sólido,
/// sin brillo; en la barra angosta queda solo el ícono.
class _RailPrimaryButton extends StatefulWidget {
  final String label;
  final bool expanded;
  final VoidCallback onTap;

  const _RailPrimaryButton({
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  @override
  State<_RailPrimaryButton> createState() => _RailPrimaryButtonState();
}

class _RailPrimaryButtonState extends State<_RailPrimaryButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hover ? MpTokens.primaryDeep : MpTokens.primary;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 38,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(MpDesk.radiusSmall),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(CupertinoIcons.add, size: 16, color: Colors.white),
                if (widget.expanded) ...[
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón secundario del pie de la barra lateral oscura: mismo alto y borde
/// que la pastilla de idioma, para que lean como un solo grupo.
class _SidebarQuietButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SidebarQuietButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  State<_SidebarQuietButton> createState() => _SidebarQuietButtonState();
}

class _SidebarQuietButtonState extends State<_SidebarQuietButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hover ? d.hover : d.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: d.borderStrong),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: 14, color: d.text2),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: d.text2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopTopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final String accountType;
  final ValueChanged<int> onTap;
  final int unreadNotifications;
  final int unreadMessages;
  final int pendingConnections;

  const _DesktopTopBar({
    required this.title,
    required this.subtitle,
    required this.accountType,
    required this.onTap,
    required this.unreadNotifications,
    required this.unreadMessages,
    required this.pendingConnections,
  });

  @override
  Widget build(BuildContext context) {
    // Encabezado único de escritorio (24/11/2026): título y descripción de
    // la sección a la izquierda, contadores a la derecha, directo sobre el
    // fondo de la página. Las pantallas ya no repiten su propio encabezado.
    final d = MpDesk.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 26, 32, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: d.text,
                    fontFamily: 'Tinos',
                    fontWeight: FontWeight.w400,
                    fontSize: 30,
                    letterSpacing: -0.6,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: d.text2,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          _UtilityCounter(
            icon: CupertinoIcons.chat_bubble_2,
            count: unreadMessages,
            tooltip: tr('Mensajes'),
            onTap: () => onTap(5),
          ),
          const SizedBox(width: 8),
          _UtilityCounter(
            icon: CupertinoIcons.bell,
            count: unreadNotifications,
            tooltip: tr('Alertas'),
            onTap: () => onTap(3),
          ),
        ],
      ),
    );
  }
}

class _DesktopContentViewport extends StatelessWidget {
  final int currentIndex;
  final List<Widget> screens;

  const _DesktopContentViewport({
    required this.currentIndex,
    required this.screens,
  });

  @override
  Widget build(BuildContext context) {
    final fullBleed =
        currentIndex == 0 || screens[currentIndex] is ExploreScreen;

    // Sin tarjeta envolvente ni bordes de 32 px: cada pantalla se dibuja
    // sobre el fondo de la página con el mismo margen que el encabezado.
    // Las pantallas traen su propio margen de 20 px (screenPadding): con 12
    // más quedan alineadas con el título del encabezado (32 px).
    return Padding(
      padding: fullBleed
          ? const EdgeInsets.fromLTRB(32, 0, 32, 24)
          : const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: fullBleed
          ? IndexedStack(index: currentIndex, children: screens)
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: IndexedStack(index: currentIndex, children: screens),
              ),
            ),
    );
  }
}

class _DesktopRailItem extends StatefulWidget {
  final _NavItemData item;
  final bool expanded;
  final bool isActive;
  final int badgeCount;
  final VoidCallback onTap;

  const _DesktopRailItem({
    required this.item,
    required this.expanded,
    required this.isActive,
    required this.badgeCount,
    required this.onTap,
  });

  @override
  State<_DesktopRailItem> createState() => _DesktopRailItemState();
}

class _DesktopRailItemState extends State<_DesktopRailItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final active = widget.isActive;
    final color = active ? d.accent : d.text2;
    final icon = Icon(
      active ? widget.item.icon : widget.item.inactiveIcon,
      color: color,
      size: 18,
    );

    return Semantics(
      button: true,
      selected: active,
      label: widget.item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 38,
            margin: const EdgeInsets.symmetric(vertical: 1),
            padding: EdgeInsets.symmetric(horizontal: widget.expanded ? 10 : 0),
            decoration: BoxDecoration(
              color: active
                  ? d.accentSoft
                  : (_hovering ? d.hover : const Color(0x00000000)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: widget.expanded
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          widget.item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active ? d.accent : d.text,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w500,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (widget.badgeCount > 0)
                        Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active ? d.accent : d.accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            widget.badgeCount > 99
                                ? '99+'
                                : '${widget.badgeCount}',
                            style: TextStyle(
                              color: active ? Colors.white : d.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  )
                : Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        icon,
                        if (widget.badgeCount > 0)
                          Positioned(
                            right: -4,
                            top: -3,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: d.accent,
                                shape: BoxShape.circle,
                                border: Border.all(color: d.surface, width: 1.5),
                              ),
                            ),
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

class _MobileNavigationBar extends StatelessWidget {
  final List<_NavItemData> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Future<void> Function() onPrimaryAction;
  final String accountType;

  const _MobileNavigationBar({
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onPrimaryAction,
    required this.accountType,
  });

  @override
  Widget build(BuildContext context) {
    final leftItems = items.take(2).toList();
    final rightItems = items.skip(2).take(2).toList();
    return MployaGlassPanel(
      radius: 28,
      blur: 24,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Row(
        children: [
          for (final item in leftItems)
            Expanded(
              child: _MobileNavItem(
                item: item,
                isActive: currentIndex == item.index,
                onTap: () => onTap(item.index),
              ),
            ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPrimaryAction(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      gradient: context.primaryGradient,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: context.primaryAccent.withValues(alpha: 0.28),
                          blurRadius: 22,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Icon(
                      CupertinoIcons.add,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _mobilePrimaryActionShortLabel(accountType),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.textTertiary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final item in rightItems)
            Expanded(
              child: _MobileNavItem(
                item: item,
                isActive: currentIndex == item.index,
                onTap: () => onTap(item.index),
              ),
            ),
        ],
      ),
    );
  }
}

class _MobileNavItem extends StatelessWidget {
  final _NavItemData item;
  final bool isActive;
  final VoidCallback onTap;

  const _MobileNavItem({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: isActive ? context.primaryGradient : null,
              color: isActive ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: context.primaryAccent.withValues(alpha: 0.26),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              isActive ? item.icon : item.inactiveIcon,
              size: 22,
              color: isActive ? Colors.white : context.textTertiary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.shortLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isActive ? context.primaryAccent : context.textTertiary,
              fontSize: 10.5,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _UtilityCounter extends StatelessWidget {
  final IconData icon;
  final int count;
  final String tooltip;
  final VoidCallback? onTap;

  const _UtilityCounter({
    required this.icon,
    required this.count,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: d.surface,
                  borderRadius: BorderRadius.circular(MpDesk.radiusSmall),
                  border: Border.all(color: d.border),
                ),
                child: Icon(icon, size: 18, color: d.text2),
              ),
              if (count > 0)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: d.accent,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: d.page, width: 2),
                    ),
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactRoleToggleButton extends StatelessWidget {
  final String label;
  final Future<void> Function() onTap;

  const _CompactRoleToggleButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(),
      child: MployaGlassPanel(
        radius: 999,
        blur: 20,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.arrow_2_circlepath,
              size: 15,
              color: context.primaryAccent,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: context.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemData {
  final int index;
  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData inactiveIcon;

  const _NavItemData({
    required this.index,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.inactiveIcon,
  });
}

int _badgeCountFor(
  int index, {
  required int unreadNotifications,
  required int unreadMessages,
  required int pendingConnections,
}) {
  switch (index) {
    case 2:
      return pendingConnections;
    case 3:
      return unreadNotifications;
    case 5:
      return unreadMessages;
    default:
      return 0;
  }
}

String _primaryActionLabel(String accountType) {
  switch (accountType) {
    case 'empresa':
      return tr('Publicar vacante');
    case 'headhunter':
      return tr('Nueva búsqueda');
    default:
      return tr('Crear');
  }
}

String _mobilePrimaryActionShortLabel(String accountType) {
  switch (accountType) {
    case 'empresa':
      return tr('Publicar');
    case 'headhunter':
      return tr('Nuevo');
    default:
      return tr('Crear');
  }
}
