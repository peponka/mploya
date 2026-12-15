import '../services/event_analytics_service.dart';
import '../services/pagos_service.dart';
import '../services/deep_link_service.dart';
import '../services/pais_service.dart';
import '../services/primeros_pasos_service.dart';
import '../widgets/bienvenida/bienvenida.dart';
import 'dart:async';

import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/boost_profile_screen.dart';
import '../screens/create_story_screen.dart';
import '../screens/empresa/empresa_actividad_screen.dart';
import '../screens/empresa/empresa_dashboard_screen.dart';
import '../screens/empresa/empresa_herramientas_screen.dart';
import '../screens/empresa/empresa_mapa_screen.dart';
import '../screens/empresa/empresa_mensajes_screen.dart';
import '../screens/empresa/empresa_perfil_screen.dart';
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
import '../services/my_profile_service.dart';
import '../services/coach_mark_service.dart';
import '../widgets/suspended_account_view.dart';
import '../widgets/ds/mp_desk.dart';
import '../theme/mploya_tokens.dart';
import '../services/connectivity_service.dart';
import '../services/revenuecat_service.dart';
import '../services/cerrar_sesion.dart';
import '../screens/headhunter/headhunter_trabajo_screen.dart';
import '../screens/empresa/empresa_proceso_screen.dart';
import '../screens/candidato/cand_vacantes_hub_screen.dart';
import '../widgets/headhunter/hh_menu_cuenta.dart';
import '../services/video_preload_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/ds/mp_roles.dart';
import '../widgets/mploya_shell.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';
import '../widgets/language_picker.dart';
import '../widgets/ds/mp_brand.dart';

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
  static const _notifications = NotificationsScreen();
  static const _profile = ProfileScreen();
  static const _messages = MessagingScreen();
  static const _tools = ToolsHubEntryScreen();
  // TANDA 3 — Vacantes de Empresa rediseñada. `VacantesScreen` (legacy) queda
  // en el repo para los otros roles hasta que les toque su tanda.
  static const _companyVacantes = EmpresaVacantesScreen();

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
    // Empresa (1/12/2026): "Candidatos" junta Resumen · Candidatos ·
    // Entrevistas.
    _accountType == 'empresa'
        ? EmpresaProcesoScreen(unreadNotifications: _unreadNotifications)
        : (_accountType == 'headhunter'
              // Clientes vive ahora como pestaña dentro de Búsquedas
              // (navegación nueva, 1/12/2026).
              ? const SizedBox.shrink()
              // Candidato (1/12/2026): Vacantes junta Buscar · Postulaciones ·
              // Ofertas · Guardadas.
              : const CandVacantesHubScreen()),
    // 2 · Empresa: Mapa · Headhunter: Explorar · Candidato: Red
    _accountType == 'empresa'
        ? const EmpresaMapaScreen()
        : (_accountType == 'headhunter'
              ? const HeadhunterTalentoScreen()
              : _network),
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
    // 5 · Mensajes. El headhunter en la compu usa la bandeja nueva (la de
    // Empresa: lista, conversación y ficha); en el celular sigue la suya,
    // porque la cabecera móvil de Empresa trae el acceso "Tu empresa".
    _accountType == 'empresa' ||
            (_accountType == 'headhunter' &&
                kIsWeb &&
                MediaQuery.sizeOf(context).width >= 980)
        ? const EmpresaMensajesScreen()
        : _messages,
    // 6 · Empresa: Vacantes · Headhunter: Búsquedas · Candidato: vacía, porque
    //     sus Vacantes pasaron a la ranura 1 y montar `JobsScreen` dos veces
    //     dispararía dos veces la carga de vacantes.
    _accountType == 'empresa'
        ? _companyVacantes
        : (_accountType == 'headhunter'
              ? const HeadhunterTrabajoScreen()
              : const SizedBox.shrink()),
    // 7 · Empresa: Dashboard · Headhunter: hub · Candidato: vacía (era una
    //     pantalla de Empresa en la ranura de un candidato).
    // El Panel de la empresa es la pestaña "Resumen" de Candidatos.
    _accountType == 'empresa'
        ? const SizedBox.shrink()
        : (_accountType == 'headhunter'
              // El Panel es la pestaña "Resumen" de Búsquedas.
              ? const SizedBox.shrink()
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
    hitoLogrado.addListener(_alLograrHito);

    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      RevenueCatService.instance.initialize(uid);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      EventAnalyticsService.instance.screenView('feed');
      if (mounted) CoachMarkService.showNavTour(context);
      // Primero el país (una vez), después la vuelta del checkout de
      // dLocal Go y el aviso de plan por vencer. Con una pausa para no
      // chocar con el tour de la barra.
      Future<void>.delayed(const Duration(seconds: 2), () async {
        if (!mounted) return;
        // Bienvenida a cuentas nuevas (una sola vez), antes de pedir la
        // ubicación.
        await bienvenidaAlAbrir(context);
        if (!mounted) return;
        await PaisService.instance.alAbrir(context);
        if (mounted) await PagosService.instance.alAbrir(context);
        // Perfil que llegó por un link compartido (?p=<id>), si hay.
        if (mounted) DeepLinkService.instance.resolvePendingDeepLink();
      });
    });
  }

  /// Reacciona a `requestRoleSwitchNotifier` — la tarjeta contextual de
  /// "Cambiar experiencia" en `profile_screen.dart` y la fila del mismo
  /// nombre en `settings_screen.dart` no pueden llamar a `_chooseExperience`
  /// directo porque viven en otro archivo, así que piden esto y el diálogo se
  /// abre acá, con el `_accountType` real.
  void _onRoleSwitchRequested() {
    // "Cambiar experiencia" se quitó el 26/11/2026 (una cuenta, un rol):
    // ya nada dispara este aviso; queda escuchado por compatibilidad.
  }

  void _onEmpresaTabRequested() {
    final index = requestEmpresaTabNotifier.value;
    if (index < 0) return;
    requestEmpresaTabNotifier.value = -1;
    if (!mounted) return;
    // Si el pedido llega desde una pantalla empujada encima del shell (por
    // ejemplo el Mapa), se vuelve al shell antes de cambiar de pestaña.
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Headhunter (navegación nueva, 1/12/2026): Clientes y el Panel pasaron
    // a ser pestañas de Búsquedas.
    // Empresa en el celular: Vacantes es una pestaña de Candidatos.
    if (_accountType == 'empresa' &&
        index == 6 &&
        !(kIsWeb && MediaQuery.sizeOf(context).width >= 980)) {
      empresaProcesoPestanaNotifier.value = 3;
      _onTabTap(1);
      return;
    }
    // Empresa: el Panel es la pestaña Resumen de Candidatos.
    if (_accountType == 'empresa' && (index == 1 || index == 7)) {
      empresaProcesoPestanaNotifier.value = index == 7 ? 0 : 1;
      _onTabTap(1);
      return;
    }
    // Headhunter en el celular: Talento es una pestaña de Búsquedas.
    if (_accountType == 'headhunter' &&
        index == 2 &&
        !(kIsWeb && MediaQuery.sizeOf(context).width >= 980)) {
      hhTrabajoPestanaNotifier.value = 4;
      _onTabTap(6);
      return;
    }
    if (_accountType == 'headhunter' && (index == 1 || index == 6 || index == 7)) {
      hhTrabajoPestanaNotifier.value = switch (index) {
        1 => 2, // Clientes
        7 => 0, // Resumen (el Panel de antes)
        _ => 1, // Búsquedas
      };
      _onTabTap(6);
      return;
    }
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
      // 26/11/2026 (pedido de Pedro): el headhunter también arranca en los
      // videos tipo TikTok. Su panel sigue en la barra como "Panel".
      case 'headhunter':
        return 0;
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
        // 3 = Alertas (6/12/2026): la campanita de la compu llevaba ahí y,
        // al no estar permitida, no hacía nada.
        return const {0, 1, 2, 3, 5, 8, 9}.contains(index);
    }
  }

  void _applyAccountType(String newType) {
    // Si el rol cambia (al arrancar siempre se parte de 'candidato'), se va
    // a la pestaña de inicio de ESE rol. Antes se conservaba la ranura 0
    // porque también es válida para Headhunter, y el headhunter caía en el
    // feed de videos (sin pestaña marcada) en vez de su Inicio.
    final cambiaRol = newType != _accountType;
    final nextIndex =
        !cambiaRol && _isIndexAllowedForAccount(newType, _currentIndex)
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
      // 28/11/2026: una cuenta = un rol. Manda el rol de la cuenta en el
      // servidor. Lo guardado en el navegador es de todo el dispositivo y
      // podía ser de la cuenta anterior: se vio una cuenta candidata con la
      // barra de Headhunter (y otra confidencial con el feed del headhunter).
      // Lo guardado sólo sirve para pintar rápido mientras llega el servidor.
      final newType = res?['account_type'] != null
          ? serverType
          : (selectedExperience ?? serverType);

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('mploya_account_type', newType);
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
    hitoLogrado.removeListener(_alLograrHito);
    super.dispose();
  }

  /// Primer video, primera vacante, primera búsqueda o primera postulación:
  /// confeti y un mensaje (3/12/2026). Se espera un instante para que se
  /// cierre la pantalla desde donde se logró.
  void _alLograrHito() {
    final h = hitoLogrado.value;
    if (h == null) return;
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (mounted) mostrarFestejo(context, h);
    });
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
    }
    setState(() => _currentIndex = index);
    currentMainTabNotifier.value = index;
    EventAnalyticsService.instance.screenView(_nombrePestana(index));
  }

  /// Nombre de cada ranura para el panel de analytics (mismo contrato que
  /// [_screens]).
  String _nombrePestana(int i) {
    final empresa = _accountType == 'empresa';
    final hh = _accountType == 'headhunter';
    switch (i) {
      case 0: return 'feed';
      case 1: return empresa ? 'candidatos' : (hh ? 'busquedas' : 'vacantes');
      case 2: return empresa ? 'mapa' : (hh ? 'explorar' : 'red');
      case 3: return empresa ? 'actividad' : 'notificaciones';
      case 4: return 'perfil_empresa';
      case 5: return 'mensajes';
      case 6: return empresa ? 'vacantes' : 'herramientas';
      case 9: return 'perfil';
      default: return 'pestana_$i';
    }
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
      // Compu: el botón de arriba crea directo, como en Empresa.
      await navigator.push(
        CupertinoPageRoute(builder: (_) => const HeadhunterPublishJobScreen()),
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
              child: Text(tr('Ir a Talento')),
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

    // Candidato (26/11/2026): sólo lo que crea algo. "Abrir mi red", "Abrir
    // mi perfil" e "Idioma" se sacaron: ya están en la barra.
    final elegido = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('Cerrar'),
      barrierColor: const Color(0x590E1A3D),
      pageBuilder: (ctx, _, __) => _CrearMenu(
        alineadoArriba: MediaQuery.of(ctx).size.width >= 980,
        confidencial: _accountType == 'confidencial',
      ),
    );
    if (elegido == null || !mounted) return;
    switch (elegido) {
      case 'video':
        navigator.push(CupertinoPageRoute(
          builder: (_) => const OnboardingPitchScreen(isCompany: false),
        ));
      case 'post':
        navigator.push(
          CupertinoPageRoute(builder: (_) => const PostComposerScreen()),
        );
      case 'story':
        navigator.push(
          CupertinoPageRoute(builder: (_) => const CreateStoryScreen()),
        );
    }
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
        // Empresa (2/12/2026): Talento · Candidatos · (+ Publicar) ·
        // Mensajes · Perfil. Vacantes es una pestaña de Candidatos.
        'empresa' => const [0, 1, 5, 4],
        // Headhunter (2/12/2026): Inicio · Búsquedas · (+ Publicar) · Mensajes
        // · Perfil, como pidió Pedro. Talento pasó a ser una pestaña de
        // Búsquedas.
        'headhunter' => const [0, 6, 5, 9],
        // Candidato (1/12/2026): Inicio · Vacantes · (+ Crear) · Mensajes ·
        // Perfil, igual que en la compu. Herramientas está en el Perfil.
        _ => const [0, 1, 5, 9],
      };
      // 2/12/2026: el botón atrás de Android, desde cualquier pestaña que no
      // sea la primera, vuelve a la primera en vez de cerrar la app.
      final enInicio = _currentIndex == slots.first;
      return PopScope(
        canPop: enInicio,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onTabTap(slots.first);
        },
        child: EmpresaShell(
        currentIndex: _currentIndex,
        onTap: _onTabTap,
        onPrimaryAction: _openPrimaryAction,
        unreadMessages: _unreadMessages,
        role: role,
        bottomSlots: slots,
        centerButtonKey: cmPlusButtonKey,
        // Una sola palabra en todos los roles (2/12/2026): "Crear / Más" no
        // entraba y quedaba desalineado.
        centerLabel: null,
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
        // "Cambiar experiencia" se quitó (26/11/2026): una cuenta, un rol.
        onToggleRole: null,
      );
    }

    return const SizedBox.shrink();
  }
}

List<_NavItemData> _navItemsForAccount(String accountType) {
  final isCompany = accountType == 'empresa';
  final isHeadhunter = accountType == 'headhunter';

  if (isCompany) {
    // Navegación nueva (1/12/2026): los 4 lugares de todos los días, iguales
    // que en el celular. Alertas va en la campanita; Perfil y cultura,
    // Herramientas y la cuenta, en el botón de la empresa. Mapa vive como
    // pestaña de Talento.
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
        label: tr('Candidatos'),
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
    ];
  }

  if (isHeadhunter) {
    // Navegación nueva (1/12/2026): los 4 lugares de todos los días, iguales
    // que en el celular. Panel, Clientes y Entrevistas son pestañas de
    // Búsquedas; perfil, alertas, herramientas, plan y cerrar sesión están en
    // el menú de la cuenta (botón redondo arriba a la derecha).
    return [
      _NavItemData(
        index: 0,
        label: tr('Inicio'),
        shortLabel: tr('Inicio'),
        icon: CupertinoIcons.play_rectangle_fill,
        inactiveIcon: CupertinoIcons.play_rectangle,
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
        label: tr('Talento'),
        shortLabel: tr('Talento'),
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
    // Red (1/12/2026) salió de la barra para que sea igual a la del celular:
    // se entra desde Perfil ("Mi red") y desde "Gente que te puede
    // interesar" en Inicio.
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
                : tr('Videos de candidatos, empresas y headhunters.')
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
      return isHeadhunter
          ? tr('Tus conversaciones con candidatos y empresas.')
          : tr('Tus conversaciones con candidatos.');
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
    final d = MpDesk.of(context);
    // Escritorio (25/11/2026): barra superior con íconos y etiquetas, como
    // en las muestras (Glassdoor / LinkedIn), en lugar del menú lateral.
    // Las pantallas del candidato traen su propio encabezado de escritorio.
    final esCandidato =
        accountType == 'candidato' || accountType == 'confidencial';
    final showTitle = !esCandidato &&
        !(accountType == 'empresa' && currentIndex == 7) &&
        // Headhunter (26/11/2026): Panel, Clientes, Búsquedas, Talent Pool,
        // Herramientas y Mi perfil traen su propio encabezado.
        !(accountType == 'headhunter' &&
            const {7, 1, 6, 2, 8, 9}.contains(currentIndex)) &&
        // Alertas y Herramientas (empresa) traen su propio bloque azul con
        // el título (26/11/2026).
        currentIndex != 3 &&
        !(accountType == 'empresa' && (currentIndex == 8 || currentIndex == 4));

    return ColoredBox(
      color: d.page,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DesktopTopNav(
            accountType: accountType,
            navItems: navItems,
            currentIndex: currentIndex,
            unreadNotifications: unreadNotifications,
            unreadMessages: unreadMessages,
            pendingConnections: pendingConnections,
            onTap: onTap,
            onPrimaryAction: onPrimaryAction,
            onToggleRole: onToggleRole,
          ),
          const OfflineBanner(),
          if (showTitle)
            _DesktopTopBar(
              title: _screenTitle(accountType, currentIndex),
              subtitle: _screenSubtitle(accountType, currentIndex),
            ),
          Expanded(
            child: MpShellScope(
              child: _DesktopContentViewport(
                currentIndex: currentIndex,
                screens: screens,
                topGap: !showTitle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Orden de la barra superior de escritorio: lo que no entra va a "Más".
List<int> _topNavOrder(String accountType) => switch (accountType) {
      'empresa' => const [0, 6, 1, 5],
      'headhunter' => const [0, 6, 2, 5],
      _ => const [0, 1, 5, 9],
    };

String _topNavLabel(String accountType, _NavItemData item) {
  if (accountType == 'headhunter') {
    if (item.index == 0) return tr('Inicio');
    if (item.index == 7) return tr('Panel');
  }
  if (accountType == 'empresa' && item.index == 7) {
    return tr('Inicio');
  }
  return item.shortLabel;
}

class _DesktopTopNav extends StatelessWidget {
  final String accountType;
  final List<_NavItemData> navItems;
  final int currentIndex;
  final int unreadNotifications;
  final int unreadMessages;
  final int pendingConnections;
  final ValueChanged<int> onTap;
  final Future<void> Function() onPrimaryAction;
  final Future<void> Function()? onToggleRole;

  const _DesktopTopNav({
    required this.accountType,
    required this.navItems,
    required this.currentIndex,
    required this.unreadNotifications,
    required this.unreadMessages,
    required this.pendingConnections,
    required this.onTap,
    required this.onPrimaryAction,
    this.onToggleRole,
  });

  int _badge(int index) => _badgeCountFor(
        index,
        unreadNotifications: unreadNotifications,
        unreadMessages: unreadMessages,
        pendingConnections: pendingConnections,
      );

  Future<void> _openMore(BuildContext context, List<_NavItemData> rest) async {
    const toggleValue = -100;
    final picked = await showMpMenu<int>(
      context,
      cancelLabel: tr('Cancelar'),
      items: [
        for (final item in rest)
          MpMenuItem<int>(
            label: item.label,
            value: item.index,
            icon: item.inactiveIcon,
            selected: item.index == currentIndex,
          ),
        if (onToggleRole != null && _supportsRoleToggle(accountType))
          MpMenuItem<int>(
            label: _roleToggleLabel(accountType),
            value: toggleValue,
            icon: CupertinoIcons.arrow_2_circlepath,
          ),
      ],
    );
    if (picked == null) return;
    if (picked == toggleValue) {
      await onToggleRole?.call();
    } else {
      onTap(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final width = MediaQuery.of(context).size.width;
    final compact = width < 1240;
    final order = _topNavOrder(accountType);
    final byIndex = {for (final i in navItems) i.index: i};
    final main = [
      for (final i in order)
        if (byIndex[i] != null) byIndex[i]!,
    ];
    final rest = [
      for (final i in navItems)
        if (!order.contains(i.index)) i,
    ];
    final moreActive = rest.any((i) => i.index == currentIndex);

    return Container(
      height: 68,
      decoration: BoxDecoration(
        color: d.surface,
        border: Border(bottom: BorderSide(color: d.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Row(
              children: [
                // ── Marca ──
                const MployaIsotipo(size: 32),
                if (!compact) ...[
                  const SizedBox(width: 9),
                  Text(
                    'mploya',
                    style: TextStyle(
                      color: d.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
                const SizedBox(width: 28),
                // ── Destinos ──
                Expanded(
                  child: Row(
                    children: [
                      for (final item in main)
                        _TopNavItem(
                          icon: currentIndex == item.index
                              ? item.icon
                              : item.inactiveIcon,
                          label: _topNavLabel(accountType, item),
                          active: currentIndex == item.index,
                          badge: _badge(item.index),
                          onTap: () => onTap(item.index),
                        ),
                      if (rest.isNotEmpty || onToggleRole != null)
                        Builder(
                          builder: (ctx) => _TopNavItem(
                            icon: CupertinoIcons.square_grid_2x2,
                            label: tr('Más'),
                            active: moreActive,
                            badge: rest.fold(0, (a, i) => a + _badge(i.index)),
                            onTap: () => _openMore(ctx, rest),
                          ),
                        ),
                    ],
                  ),
                ),
                // ── Boost (candidato): siempre a mano, al lado de Crear ──
                // Al confidencial no: su prioridad es la privacidad y el Boost
                // competía con eso en la barra (30/11/2026).
                if (accountType == 'candidato') ...[
                  const _TopNavBoost(),
                  const SizedBox(width: 10),
                ],
                // ── Acción principal y idioma ──
                _TopNavPrimary(
                  label: _primaryActionLabel(accountType),
                  onTap: () => onPrimaryAction(),
                ),
                const SizedBox(width: 12),
                const LanguagePill(),
                const SizedBox(width: 8),
                if (accountType == 'headhunter' ||
                    accountType == 'empresa') ...[
                  // Alertas a la vista, con contador (1/12/2026).
                  _TopNavCampana(
                    count: unreadNotifications,
                    onTap: () => onTap(3),
                  ),
                  const SizedBox(width: 8),
                  accountType == 'headhunter'
                      ? const BotonCuentaHeadhunter()
                      : const BotonCuentaEmpresa(),
                ] else ...[
                  // Candidato y confidencial (1/12/2026): las Alertas también
                  // a la vista, como en los otros roles.
                  _TopNavCampana(
                    count: unreadNotifications,
                    onTap: () => onTap(3),
                  ),
                  const SizedBox(width: 8),
                  const _TopNavSalir(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _TopNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  @override
  State<_TopNavItem> createState() => _TopNavItemState();
}

class _TopNavItemState extends State<_TopNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final color = widget.active || _hover ? d.text : d.text2;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        button: true,
        selected: widget.active,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 76),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: widget.active ? d.text : const Color(0x00000000),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(widget.icon, size: 22, color: color),
                    if (widget.badge > 0)
                      Positioned(
                        right: -9,
                        top: -5,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 17),
                          height: 17,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: MpTokens.danger,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: d.surface, width: 2),
                          ),
                          child: Text(
                            widget.badge > 99 ? '99+' : '${widget.badge}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight:
                        widget.active ? FontWeight.w600 : FontWeight.w500,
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

/// "+ Publicar vacante": píldora negra, como los botones de mploya.ai.
class _TopNavPrimary extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _TopNavPrimary({required this.label, required this.onTap});

  @override
  State<_TopNavPrimary> createState() => _TopNavPrimaryState();
}

class _TopNavPrimaryState extends State<_TopNavPrimary> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        button: true,
        label: widget.label,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: _hover ? const Color(0xFF253047) : MpTokens.ink,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(CupertinoIcons.add, size: 17, color: Colors.white),
                const SizedBox(width: 7),
                Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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

class _DesktopTopBar extends StatelessWidget {
  final String title;
  final String subtitle;

  const _DesktopTopBar({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    // Título de la sección en serif, alineado con el contenido (máx. 1280).
    final d = MpDesk.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1304, minWidth: 1304),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 30, 32, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: d.text,
                  fontFamily: 'Titulos',
                  fontWeight: FontWeight.w400,
                  fontSize: 29,
                  letterSpacing: -0.7,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(color: d.text2, fontSize: 14.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopContentViewport extends StatelessWidget {
  final int currentIndex;
  final List<Widget> screens;

  final bool topGap;

  const _DesktopContentViewport({
    required this.currentIndex,
    required this.screens,
    this.topGap = false,
  });

  @override
  Widget build(BuildContext context) {
    // Talento (índice 0) ya no va de borde a borde en la compu: su diseño
    // nuevo (26/11/2026) va en la misma columna centrada que el resto.
    final actual = screens[currentIndex];
    final fullBleed = actual is ExploreScreen ||
        (currentIndex == 0 && actual is! EmpresaTalentFeedScreen);

    // Sin tarjeta envolvente ni bordes de 32 px: cada pantalla se dibuja
    // sobre el fondo de la página con el mismo margen que el encabezado.
    // Las pantallas traen su propio margen de 20 px (screenPadding): con 12
    // más quedan alineadas con el título del encabezado (32 px).
    return Padding(
      padding: fullBleed
          ? EdgeInsets.fromLTRB(32, topGap ? 24 : 0, 32, 24)
          : EdgeInsets.fromLTRB(12, topGap ? 24 : 0, 12, 8),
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
                  // "+" como en el teléfono de mploya.ai: rectángulo azul.
                  Container(
                    width: 54,
                    height: 38,
                    decoration: BoxDecoration(
                      color: MpTokens.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      CupertinoIcons.add,
                      color: Colors.white,
                      size: 24,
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
          SizedBox(
            width: 44,
            height: 30,
            child: Icon(
              isActive ? item.icon : item.inactiveIcon,
              size: 24,
              color: isActive ? context.textPrimary : context.textTertiary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.shortLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isActive ? context.textPrimary : context.textTertiary,
              fontSize: 10.5,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: -0.1,
            ),
          ),
        ],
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
      return tr('Publicar búsqueda');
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

/// Menú "¿Qué querés crear?" del candidato (muestra aprobada 26/11/2026).
class _CrearMenu extends StatelessWidget {
  final bool alineadoArriba;

  /// Confidencial (1/12/2026): sólo el video, que ven únicamente las empresas
  /// que lo desbloquean. Publicaciones e historias son públicas y mostrarían
  /// quién es.
  final bool confidencial;
  const _CrearMenu({required this.alineadoArriba, this.confidencial = false});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0E1A3D);
    Widget opcion({
      required String valor,
      required String emoji,
      required String titulo,
      required String detalle,
      required Color fondo,
      String? etiqueta,
    }) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => Navigator.of(context).pop(valor),
          child: Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: ink, width: 2),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            titulo,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          if (etiqueta != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: ink,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                etiqueta,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFFFFF),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detalle,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: Color(0xFF4A5468),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(CupertinoIcons.arrow_right, size: 18, color: ink),
              ],
            ),
          ),
        ),
      );
    }

    final tarjeta = Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ink, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!alineadoArriba)
            Center(
              child: Container(
                width: 40,
                height: 5,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFD6DAE1),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          Text(
            tr('¿Qué querés crear?'),
            style: const TextStyle(
              fontFamily: 'Titulos',
              fontSize: 24,
              letterSpacing: -0.5,
              color: ink,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            confidencial
                ? tr('Tu video solo lo ven las empresas que te desbloquean.')
                : tr('Lo que publiques lo ven las empresas y tu red.'),
            style: const TextStyle(fontSize: 14, color: Color(0xFF4A5468)),
          ),
          const SizedBox(height: 4),
          opcion(
            valor: 'video',
            emoji: '🎥',
            titulo: tr('Mi video de presentación'),
            etiqueta: tr('Lo más importante'),
            detalle: tr('Grabalo o actualizalo. Es lo primero que miran las empresas.'),
            fondo: const Color(0xFFFFC531),
          ),
          if (!confidencial) ...[
          opcion(
            valor: 'post',
            emoji: '✍️',
            titulo: tr('Una publicación'),
            detalle: tr('Contá un logro, un proyecto o qué estás buscando.'),
            fondo: const Color(0xFFE8F0FF),
          ),
          opcion(
            valor: 'story',
            emoji: '⏱️',
            titulo: tr('Una historia'),
            detalle: tr('Un video corto que dura 24 horas en tu perfil.'),
            fondo: const Color(0xFFEDE7FF),
          ),
          ],
        ],
      ),
    );

    return SafeArea(
      child: Align(
        // Celular: sube desde abajo como una hoja (boceto 45).
        alignment:
            alineadoArriba ? Alignment.topRight : Alignment.bottomCenter,
        child: Padding(
          padding: alineadoArriba
              ? const EdgeInsets.only(top: 76, right: 84)
              : const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              decoration: TextDecoration.none,
            ),
            child: tarjeta,
          ),
        ),
      ),
    );
  }
}

/// Campanita con contador de avisos sin leer (barra de compu del headhunter).
class _TopNavCampana extends StatelessWidget {
  const _TopNavCampana({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return Semantics(
      button: true,
      label: count > 0
          ? tr('Alertas, {1} sin leer', {'1': count})
          : tr('Alertas'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: d.border),
                  ),
                  child: Icon(CupertinoIcons.bell, size: 18, color: d.text),
                ),
                if (count > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5484D),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                            color: const Color(0xFFFFFFFF), width: 1.5),
                      ),
                      child: Text(
                        count > 9 ? '9+' : '$count',
                        style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFFFFFF)),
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

/// "Salir" a la vista en la barra de arriba, para los 4 roles (30/11/2026).
/// Antes cerrar sesión estaba escondido dentro de Configuración.
class _TopNavSalir extends StatefulWidget {
  const _TopNavSalir();

  @override
  State<_TopNavSalir> createState() => _TopNavSalirState();
}

class _TopNavSalirState extends State<_TopNavSalir> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    // En pantallas angostas queda solo el ícono, para no empujar la barra.
    final conTexto = MediaQuery.sizeOf(context).width >= 1360;
    return Semantics(
      button: true,
      label: tr('Cerrar sesión'),
      child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: () => confirmarCerrarSesion(context),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 40,
              padding: EdgeInsets.symmetric(horizontal: conTexto ? 14 : 11),
              decoration: BoxDecoration(
                color: _hover ? const Color(0xFFFDECEC) : null,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: _hover ? const Color(0xFFE5484D) : d.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(CupertinoIcons.square_arrow_right,
                      size: 17,
                      color: _hover ? const Color(0xFFC62828) : d.text2),
                  if (conTexto) ...[
                    const SizedBox(width: 6),
                    Text(
                      tr('Salir'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _hover ? const Color(0xFFC62828) : d.text2,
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

/// Botón amarillo "🚀 Boost" de la barra del candidato (26/11/2026).
class _TopNavBoost extends StatelessWidget {
  const _TopNavBoost();

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0E1A3D);
    return Semantics(
      button: true,
      label: tr('Destacate'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(
            CupertinoPageRoute(
              builder: (_) => const BoostProfileScreen(isCompany: false),
            ),
          ),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            // Secundario (6/12/2026): blanco con borde suave, para que
            // "Crear" sea el único botón que llama la atención arriba.
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFE4E7EE)),
            ),
            // "Destacate" con ícono, no emoji (6/12/2026): en la web el emoji
            // se veía como una raya hasta que cargaba su fuente.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(CupertinoIcons.star_fill,
                    size: 15, color: Color(0xFFF5A623)),
                const SizedBox(width: 6),
                Text(
                  tr('Destacate'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ink,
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
