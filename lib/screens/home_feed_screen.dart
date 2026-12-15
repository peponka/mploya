import '../utils/headhunter_paywall.dart';
import 'candidato/cand_vacantes_hub_screen.dart' show abrirVacantesCandidato;
import '../widgets/headhunter/hh_menu_cuenta.dart';
import '../services/postulacion_flow.dart';
import '../services/pais_service.dart' show paisCambiado, PaisService, LugarFeed;
import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent, PointerSignalEvent;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../providers/feed_provider.dart';
import '../providers/user_provider.dart';
import '../services/coach_mark_service.dart';
import '../services/feed_service.dart';
import '../services/notification_service.dart';
import '../services/safe_profile_query_service.dart';
import '../services/video_preload_manager.dart';
import '../theme/mploya_tokens.dart';
import '../utils/headhunter_candidate_privacy.dart';
import '../widgets/candidato/cand_inicio.dart';
import '../widgets/candidato/cand_red.dart' show CandPersonaVista;
import '../widgets/candidato/cand_ui.dart';
import '../widgets/candidato/cand_vacantes.dart' show CandVacanteVista;
import '../widgets/feature_hint.dart';
import '../widgets/mploya_toast.dart';
import '../widgets/premium_feed_reel_card.dart';
import 'boost_profile_screen.dart';
import 'chat_inmail_screen.dart';
import 'jobs_screen.dart';
import 'mis_postulaciones_screen.dart';
import 'camera_screen.dart';
import 'stealth_profile_form_screen.dart';
import 'candidate_profile_form_screen.dart';
import 'saved_jobs_screen.dart';
import '../services/social_service.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import '../l10n/tr.dart';
import '../navigation/main_navigation.dart' show currentMainTabNotifier;
import 'explore_screen.dart';
import 'headhunter/headhunter_busquedas_screen.dart';
import 'headhunter/headhunter_publish_job_screen.dart';
import 'headhunter/headhunter_talent_pool_screen.dart';
import 'empresa/empresa_confidenciales_screen.dart';
import '../utils/texto_prolijo.dart';
import '../widgets/historias_fila.dart';

/// Datos ya resueltos para el render aislado. Mismo patrón que
/// `JobsPreviewData`: si llega, la pantalla NO consulta Supabase ni abre video.
@immutable
class HomeFeedPreviewData {
  const HomeFeedPreviewData({
    this.feed = const [],
    this.vacantes = const [],
    this.usuario,
  });

  /// Filas del feed con la forma que devuelve `FeedService`.
  final List<Map<String, dynamic>> feed;

  /// Filas de `jobs` para la columna lateral.
  final List<Map<String, dynamic>> vacantes;

  /// Fila de `users` del propio candidato.
  final Map<String, dynamic>? usuario;
}

class HomeFeedScreen extends ConsumerStatefulWidget {
  /// Sólo lo usan los tests y el generador de capturas. En producción es
  /// `null` y el camino de datos es el real.
  final HomeFeedPreviewData? previewData;

  const HomeFeedScreen({super.key, this.previewData});

  @override
  ConsumerState<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends ConsumerState<HomeFeedScreen> {
  final PageController _pageController = PageController();
  final Set<String> _likedUserIds = {};
  StreamSubscription<List<Map<String, dynamic>>>? _likesSub;

  bool _isRefreshing = false;
  double _overscrollTotal = 0;
  int _currentPage = 0;
  List<String> _preloadUrls = const [];
  String _selectedCategory = 'todos';

  /// Últimas postulaciones del candidato para la columna del Inicio
  /// (29/11/2026). null = todavía no se pidieron.
  List<Map<String, dynamic>>? _misPostulaciones;
  bool _pidiendoPostulaciones = false;

  Future<void> _cargarPostulaciones() async {
    if (_pidiendoPostulaciones) return;
    _pidiendoPostulaciones = true;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      final filas = await client
          .from('job_applications')
          .select('id, status, created_at, jobs(title)')
          .eq('candidate_id', uid)
          .order('created_at', ascending: false)
          .limit(3);
      if (!mounted) return;
      setState(() => _misPostulaciones =
          List<Map<String, dynamic>>.from(filas as List));
    } catch (e) {
      debugPrint('Inicio · postulaciones: $e');
      if (mounted) setState(() => _misPostulaciones = const []);
    } finally {
      _pidiendoPostulaciones = false;
    }
  }

  static Map<String, String> get _categoryLabels => {
    'todos': tr('Para vos'),
    'candidatos': tr('Candidatos'),
    'freelancers': tr('Freelancers'),
    'empresas': 'Empresas',
    'headhunter': 'Headhunters',
    'tecnologia': 'Tecnología',
    'finanzas': 'Finanzas',
    'marketing': 'Marketing',
    'ventas': 'Ventas',
    'administracion': tr('Administración'),
    'diseno': 'Diseño',
  };

  /// Filtros por tipo de cuenta; el resto son áreas.
  static const _categoriasTipo = {
    'todos',
    'candidatos',
    'freelancers',
    'empresas',
    'headhunter',
  };

  bool _esPrimeraArea(
      String key, List<MapEntry<String, String>> entradas) {
    if (_categoriasTipo.contains(key)) return false;
    final i = entradas.indexWhere((e) => e.key == key);
    return i > 0 && _categoriasTipo.contains(entradas[i - 1].key);
  }

  static const Map<String, List<String>> _categoryKeywords = {
    'tecnologia': [
      'flutter',
      'react',
      'developer',
      'software',
      'engineer',
      'backend',
      'frontend',
      'fullstack',
      'devops',
      'data',
      'python',
      'java',
      'node',
      'sql',
      'aws',
      'cloud',
      'tech',
      'it',
    ],
    'finanzas': ['finanzas', 'contab', 'cfo', 'contador', 'financial'],
    'marketing': [
      'marketing',
      'growth',
      'seo',
      'ads',
      'contenido',
      'social media',
      'comunicaci',
    ],
    'ventas': ['ventas', 'sales', 'comercial', 'account manager'],
    'administracion': [
      'administra',
      'operaciones',
      'rrhh',
      'recursos humanos',
      'hr',
      'people',
    ],
    'diseno': ['disen', 'design', 'ux', 'ui', 'product designer', 'creativ'],
  };

  /// Vacantes de la columna lateral. Son filas reales de `jobs`; si la consulta
  /// falla o no trae nada, el bloque no se dibuja.
  List<Map<String, dynamic>> _vacantesPanel = const [];

  @override
  void initState() {
    super.initState();
    postulacionesCambiaron.addListener(_cargarPostulaciones);
    paisCambiado.addListener(_alCambiarPais);
    final preview = widget.previewData;
    if (preview != null) {
      // Render aislado: datos ya resueltos, sin tour, sin streams y sin video.
      _vacantesPanel = preview.vacantes;
      return;
    }
    _cargarVacantesPanel();
    currentMainTabNotifier.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // ADENDA (Pedro, 29/8/2026): se saca el tour de 7 pantallas
      // (OnboardingTourOverlay) que aparecía acá al entrar por primera vez
      // al feed — Pedro pidió sacarlo (no pegaba con la app, muy largo) y
      // reemplazarlo por el coach-mark contextual de abajo
      // (CoachMarkService.showFeedTour), que señala los elementos reales
      // de esta misma pantalla en vez de una intro aparte.
      ref.read(feedProvider.notifier).loadInitial();
      if (mounted) CoachMarkService.showFeedTour(context);
    });

    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      try {
        _likesSub = Supabase.instance.client
            .from('pitch_likes')
            .stream(primaryKey: ['liker_id', 'pitch_owner_id'])
            .eq('liker_id', uid)
            .listen((rows) {
              if (!mounted) return;
              setState(() {
                _likedUserIds
                  ..clear()
                  ..addAll(rows.map((r) => r['pitch_owner_id'].toString()));
              });
            }, onError: (e) => debugPrint('pitch_likes stream error: $e'));
      } catch (e) {
        debugPrint('pitch_likes stream init failed: $e');
      }
    }
  }

  void _onTabChanged() {
    if (currentMainTabNotifier.value != 0) {
      VideoPreloadManager.instance.pauseAll();
    }
  }

  /// Eligió o cambió su país: el feed se rearma con su país primero.
  void _alCambiarPais() {
    if (!mounted || widget.previewData != null) return;
    ref.read(feedProvider.notifier).refreshFeed();
  }

  @override
  void dispose() {
    postulacionesCambiaron.removeListener(_cargarPostulaciones);
    paisCambiado.removeListener(_alCambiarPais);
    currentMainTabNotifier.removeListener(_onTabChanged);
    _pageController.dispose();
    _likesSub?.cancel();
    VideoPreloadManager.instance.pauseAll();
    super.dispose();
  }

  /// Últimas vacantes publicadas, para la columna lateral de tablet y desktop.
  Future<void> _cargarVacantesPanel() async {
    try {
      final res = await Supabase.instance.client
          .from('jobs')
          .select()
          .order('created_at', ascending: false)
          .limit(3);
      if (!mounted) return;
      final jobs = await hydrateJobCompanies(res);
      setState(() => _vacantesPanel = jobs);
    } catch (e) {
      debugPrint('feed · vacantes del panel: $e');
    }
  }

  String _haystackFor(Map<String, dynamic> row) => [
    (row['headline'] ?? '').toString(),
    (row['about'] ?? '').toString(),
    ...((row['tags'] as List?) ?? const []).map((e) => e.toString()),
    ...((row['skills'] as List?) ?? const []).map((e) => e.toString()),
  ].join(' ').toLowerCase();

  bool _keywordMatch(String haystack, String keyword) {
    if (keyword.length > 3) return haystack.contains(keyword);
    final re = RegExp('(^|[^a-z])${RegExp.escape(keyword)}([^a-z]|\$)');
    return re.hasMatch(haystack);
  }

  List<Map<String, dynamic>> _filterByCategory(
    List<Map<String, dynamic>> items,
  ) {
    if (_selectedCategory == 'todos') return items;
    if (_selectedCategory == 'empresas') {
      return items
          .where((row) => row['account_type']?.toString() == 'empresa')
          .toList();
    }
    if (_selectedCategory == 'headhunter') {
      return items
          .where((row) => row['account_type']?.toString() == 'headhunter')
          .toList();
    }
    if (_selectedCategory == 'freelancers') {
      return items
          .where((row) => row['account_type']?.toString() == 'freelancer')
          .toList();
    }
    if (_selectedCategory == 'candidatos') {
      return items.where((row) {
        final t = row['account_type']?.toString() ?? '';
        return t == 'candidato' || t == 'confidencial' || t == 'stealth';
      }).toList();
    }
    final keywords = _categoryKeywords[_selectedCategory] ?? const [];
    return items.where((row) {
      final haystack = _haystackFor(row);
      return keywords.any((k) => _keywordMatch(haystack, k));
    }).toList();
  }

  Set<String> _categoriesWithData(List<Map<String, dynamic>> items) {
    final present = <String>{};
    // Al candidato no se le muestran "Empresas" y "Headhunters" como filtros:
    // parecían los tipos de cuenta y confundían (30/11/2026). Ve todas las
    // oportunidades juntas en "Para vos" y filtra por área.
    final tipo = _viewerAccountType?.toLowerCase();
    final esCandidato = tipo != 'empresa' && tipo != 'headhunter';
    if (!esCandidato &&
        items.any((row) => row['account_type']?.toString() == 'empresa')) {
      present.add('empresas');
    }
    if (!esCandidato &&
        items.any((row) => row['account_type']?.toString() == 'headhunter')) {
      present.add('headhunter');
    }
    // El headhunter ve candidatos y empresas mezclados: le damos un filtro
    // para quedarse solo con candidatos (informe del 1/12/2026).
    if (tipo == 'headhunter' &&
        items.any((row) {
          final t = row['account_type']?.toString() ?? '';
          return t == 'candidato' || t == 'confidencial' || t == 'stealth';
        })) {
      present.add('candidatos');
    }
    // Freelancers (14/12/2026): empresa y headhunter los filtran aparte, y
    // la empresa puede quedarse solo con candidatos cuando hay de los dos.
    final hayFreelancers =
        items.any((row) => row['account_type']?.toString() == 'freelancer');
    if (!esCandidato && hayFreelancers) {
      present.add('freelancers');
      if (items.any((row) {
        final t = row['account_type']?.toString() ?? '';
        return t == 'candidato' || t == 'confidencial' || t == 'stealth';
      })) {
        present.add('candidatos');
      }
    }
    for (final entry in _categoryKeywords.entries) {
      final hasMatch = items.any((row) {
        final haystack = _haystackFor(row);
        return entry.value.any((k) => _keywordMatch(haystack, k));
      });
      if (hasMatch) present.add(entry.key);
    }
    return present;
  }

  Iterable<MapEntry<String, String>> _visibleCategoryEntries(
    List<Map<String, dynamic>> items,
  ) {
    final present = _categoriesWithData(items);
    return _categoryLabels.entries.where(
      (entry) => entry.key == 'todos' || present.contains(entry.key),
    );
  }

  Post _userToPost(Map<String, dynamic> row) {
    return FeedService.instance.userRowToPost(row, likedUserIds: _likedUserIds);
  }

  bool get _veSoloEmpresas {
    final t = (_viewerAccountType ?? '').toLowerCase();
    return t.startsWith('confidenc') || t == 'stealth';
  }

  String? get _viewerAccountType {
    final previewType = widget.previewData?.usuario?['account_type']
        ?.toString();
    if (previewType != null) return previewType;
    return ref.read(currentUserProvider).valueOrNull?.accountType;
  }

  List<Map<String, dynamic>> _protectFeedRows(List<Map<String, dynamic>> rows) {
    final viewerType = _viewerAccountType;
    if (viewerType?.toLowerCase() != 'headhunter') return rows;
    return rows
        .map((row) => protectCandidateRowForHeadhunter(row, viewerType))
        .toList(growable: false);
  }

  void _openJobs() {
    HapticFeedback.selectionClick();
    Navigator.of(
      context,
    ).push(CupertinoPageRoute<void>(builder: (_) => const JobsScreen()));
  }

  void _openNotifications() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.previewData;
    // Se redibuja cuando termina de cargar quién está mirando: antes, si el
    // feed se armaba antes, el headhunter veía el panel de candidato
    // ("Mis postulaciones") y le faltaban sus filtros (1/12/2026).
    ref.watch(currentUserProvider);
    final feedState = preview != null
        ? FeedState(items: preview.feed, hasMore: false)
        : ref.watch(feedProvider);
    final items = _protectFeedRows(feedState.items);
    final safeFeedState = preview != null
        ? FeedState(items: items, hasMore: false)
        : feedState;
    final rows = _filterByCategory(items);
    if (preview == null) {
      final urls = rows.map((row) => row['video_url']?.toString() ?? '').toList();
      if (!listEquals(_preloadUrls, urls)) {
        _preloadUrls = urls;
        VideoPreloadManager.instance.updateFeedUrls(urls, currentIndex: _currentPage);
      }
    }

    // Los tres formatos de la tanda. El reel domina en mobile; en tablet y
    // desktop se acota y aparece la columna de contexto.
    final formato = candFormatoDe(context);
    final ancho = formato != CandFormato.mobile;
    // La navegación móvil ahora vive fuera del feed en el shell compartido.
    // Antes el reel reservaba 94 px para una barra superpuesta propia y eso
    // dejaba una franja oscura vacía arriba de la barra nueva.
    final bottomInset = 0.0;

    return CupertinoPageScaffold(
      backgroundColor: ancho ? MpTokens.lightBg : const Color(0xFF07111F),
      child: ancho
          ? SafeArea(
              bottom: false,
              child: _buildBody(
                context: context,
                feedState: safeFeedState,
                rows: rows,
                allItems: items,
                webMode: true,
                bottomInset: 0,
                formato: formato,
              ),
            )
          : DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF09111E),
                    Color(0xFF111B2D),
                    Color(0xFF050814),
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: _buildBody(
                  context: context,
                  feedState: safeFeedState,
                  rows: rows,
                  allItems: items,
                  webMode: false,
                  bottomInset: bottomInset,
                  formato: formato,
                ),
              ),
            ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required FeedState feedState,
    required List<Map<String, dynamic>> rows,
    required List<Map<String, dynamic>> allItems,
    required bool webMode,
    required double bottomInset,
    required CandFormato formato,
  }) {
    if (feedState.isInitialLoading) {
      return _FeedLoadingState(webMode: webMode);
    }

    if (feedState.error != null && allItems.isEmpty) {
      return _FeedEmptyState(
        title: tr('No pudimos abrir el feed'),
        body: feedState.error!,
        primaryLabel: tr('Reintentar'),
        onPrimaryTap: () => ref.read(feedProvider.notifier).refreshFeed(),
      );
    }

    if (allItems.isEmpty) {
      final isCandidate =
          _viewerAccountType?.toLowerCase() != 'empresa' &&
          _viewerAccountType?.toLowerCase() != 'headhunter';
      return _FeedEmptyState(
        title: isCandidate
            ? tr('Todavía no hay empresas para mostrarte')
            : tr('Todavía no hay perfiles para mostrarte'),
        body: isCandidate
            ? tr('Completá tu perfil y preferencias para recibir mejores oportunidades.')
            : tr('Publicá una vacante o ajustá tus filtros para empezar a descubrir perfiles relevantes.'),
        primaryLabel: isCandidate ? tr('Completar mi perfil') : tr('Actualizar feed'),
        onPrimaryTap: isCandidate
            ? () => Navigator.of(
                context,
              ).push(CupertinoPageRoute(builder: (_) => const ProfileScreen()))
            : () => ref.read(feedProvider.notifier).refreshFeed(),
      );
    }

    if (rows.isEmpty) {
      return _FeedEmptyState(
        title: tr('Sin resultados en {1}', {'1': _categoryLabels[_selectedCategory]}),
        body: tr('Probá otra categoría o volvé a Para vos para ver todo el feed.'),
        primaryLabel: tr('Ver todo'),
        onPrimaryTap: () => setState(() => _selectedCategory = 'todos'),
      );
    }

    if (webMode && formato == CandFormato.desktop) {
      return _buildDeskInicio(context, feedState, rows);
    }
    return webMode
        ? _buildAnchoFeed(context, feedState, rows, formato)
        : _buildMobileFeed(context, feedState, rows, bottomInset);
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TABLET Y DESKTOP — composición aprobada de la Tanda 1
  //
  // Referencia: design-reference/Candidato_Tanda1_Final/{tablet,desktop}/
  //             01_inicio.png
  //
  // El reel deja de estirarse a todo el ancho y se acota en proporción
  // vertical, con la columna de contexto al costado. La barra lateral de
  // navegación la pone el shell, así que acá no se repite.
  // ───────────────────────────────────────────────────────────────────────────

  /// Perfil propio para la tarjeta de la columna lateral.
  NexUser? get _miPerfil {
    final preview = widget.previewData;
    if (preview != null) {
      final fila = preview.usuario;
      return fila == null ? null : NexUser.fromJson(Map.of(fila));
    }
    // `valueOrNull` y no `value`: con la sesión en error, `value` relanza.
    return ref.watch(currentUserProvider).valueOrNull;
  }

  /// Vacantes reales de la columna lateral.
  List<CandVacanteVista> get _vacantesVista => _vacantesPanel.map((job) {
    final empresa =
        ((job['users'] as Map?)?['name']?.toString() ??
                job['company']?.toString() ??
                '')
            .trim();
    return CandVacanteVista(
      id: job['id']?.toString() ?? '',
      puesto: job['title'] == null ? tr('Vacante') : prolijo(job['title'].toString()),
      empresa: empresa.isEmpty ? tr('Empresa') : prolijo(empresa, cadaPalabra: true),
      logoEmpresa: (job['users'] as Map?)?['avatar_url']?.toString(),
      modalidad: switch (job['modality']?.toString()) {
        'remote' => 'Remoto',
        'hybrid' => 'Híbrido',
        'onsite' => 'Presencial',
        _ => '',
      },
    );
  }).toList();

  /// Gente del propio feed: son perfiles reales, los mismos que el reel muestra
  /// más adelante. No se inventa ninguno.
  List<CandPersonaVista> _personasVista(
    List<Map<String, dynamic>> rows,
    int activeIndex,
    int cantidad,
  ) {
    final otras = <CandPersonaVista>[];
    // El confidencial busca trabajo sin que se enteren: le sugerimos sólo
    // empresas, nunca otros candidatos.
    final soloEmpresas = _veSoloEmpresas;
    for (var i = 0; i < rows.length && otras.length < cantidad; i++) {
      if (i == activeIndex) continue;
      final autor = _userToPost(rows[i]).author;
      if (soloEmpresas) {
        if (autor.accountType.toLowerCase() != 'empresa') continue;
      } else if (autor.isCompanyAct) {
        continue;
      }
      otras.add(
        CandPersonaVista(
          id: autor.id,
          nombre: prolijo(autor.name, cadaPalabra: true),
          titulo: prolijo(autor.headline),
          ciudad: prolijo(autor.location, cadaPalabra: true),
          avatarUrl: autor.avatarUrl,
          verificado: autor.isVerified,
        ),
      );
    }
    return otras;
  }

  // ── Compu: Inicio del candidato (muestra aprobada 26/11/2026) ────────────
  //
  // Izquierda: tu perfil (con cuánto está completo), Boost y accesos.
  // Centro: el video con flechas grandes. Derecha: la ficha de la persona
  // del video y "Gente que te puede interesar".

  static const _ink = Color(0xFF0E1A3D);

  /// Mismo cálculo que el Perfil (profile_screen_metrics), sin el portfolio,
  /// que acá no se carga.
  int _porcentajePerfil(NexUser? u) {
    if (u == null) return 0;
    final v = 55 +
        ((u.videoUrl ?? '').isNotEmpty ? 16 : 0) +
        (u.skills.isNotEmpty ? 10 : 0) +
        ((u.about ?? '').trim().isNotEmpty ? 8 : 0) +
        (u.education.isNotEmpty ? 6 : 0);
    return v.clamp(0, 100);
  }

  /// Lo primero que le falta al perfil, con el beneficio de completarlo.
  /// Mismo orden de peso que [_porcentajePerfil].
  String? _queFalta(NexUser? u) {
    if (u == null) return null;
    if ((u.videoUrl ?? '').isEmpty) {
      return tr('Grabá tu video de presentación: es lo primero que miran las empresas.');
    }
    if (u.skills.isEmpty) {
      return tr('Agregá tus habilidades para recibir vacantes que encajen con vos.');
    }
    if ((u.about ?? '').trim().isEmpty) {
      return tr('Contá quién sos en «Sobre mí» para que las empresas te entiendan rápido.');
    }
    if (u.education.isEmpty) {
      return tr('Sumá tus estudios y tu perfil queda completo.');
    }
    return null;
  }

  /// Lleva directo a lo que falta: la cámara si no hay video, si no el
  /// formulario de perfil (el del confidencial si corresponde).
  Future<void> _completarPerfil(NexUser? u) async {
    final Widget destino;
    if ((u?.videoUrl ?? '').isEmpty) {
      destino = const CameraScreen();
    } else if (isConfidentialAccountType(u?.accountType)) {
      destino = const StealthProfileFormScreen(editando: true);
    } else {
      destino = const CandidateProfileFormScreen(isEditing: true);
    }
    await Navigator.of(context)
        .push(CupertinoPageRoute<void>(builder: (_) => destino));
    if (mounted) ref.invalidate(currentUserProvider);
  }

  /// Rueda del mouse o trackpad sobre el video (2/12/2026): un video por
  /// gesto, con una pausa corta para que un trackpad no saltee diez.
  DateTime _ultimaRueda = DateTime.fromMillisecondsSinceEpoch(0);

  void _ruedaVideo(PointerSignalEvent e, int total) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
      final dy = (ev as PointerScrollEvent).scrollDelta.dy;
      if (dy.abs() < 4) return;
      final ahora = DateTime.now();
      if (ahora.difference(_ultimaRueda).inMilliseconds < 450) return;
      _ultimaRueda = ahora;
      _irA(dy > 0 ? 1 : -1, total);
    });
  }

  void _irA(int delta, int total) {
    if (!_pageController.hasClients) return;
    final destino = _currentPage + delta;
    if (destino < 0 || destino >= total) return;
    _pageController.animateToPage(
      destino,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildDeskInicio(
    BuildContext context,
    FeedState feedState,
    List<Map<String, dynamic>> rows,
  ) {
    final itemCount = rows.length + (feedState.isLoading ? 1 : 0);
    final visibleEntries = _visibleCategoryEntries(feedState.items).toList();
    final activeIndex = _currentPage.clamp(0, rows.length - 1);
    final perfil = _miPerfil;
    final actual = _userToPost(rows[activeIndex]);
    final personas = _personasVista(rows, activeIndex, 3);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _irA(1, rows.length),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _irA(-1, rows.length),
      },
      child: Focus(
        autofocus: true,
        // Una sola barra de scroll para toda la página (2/12/2026). Antes
        // cada columna tenía la suya y "Empresas que te pueden interesar"
        // quedaba cortado abajo. La rueda sobre el video cambia de video;
        // en el resto de la pantalla mueve la página.
        child: LayoutBuilder(builder: (context, vista) {
        // Video lo más grande posible (6/12/2026, Pedro): con la columna
        // izquierda, el título y los filtros pasan ahí y el video ocupa todo
        // el alto de la pantalla. El ancho sale del alto (9:16) y se recorta
        // sólo si no entra la ficha de la derecha (mínimo 340).
        final conLateral = vista.maxWidth >= 1150;
        // Lo que ocupa la fila de historias de arriba (64 + nombre + aire).
        final double altoHistorias = widget.previewData == null ? 108 : 0;
        final anchoPagina = vista.maxWidth.clamp(0.0, 1440.0).toDouble() - 64;
        final double altoVideo;
        final double anchoVideo;
        if (conLateral) {
          final anchoMax = anchoPagina - 276 - 104 - 340;
          var alto = (vista.maxHeight - 40 - altoHistorias)
              .clamp(560.0, 1200.0)
              .toDouble();
          if (alto * 9 / 16 > anchoMax) alto = anchoMax * 16 / 9;
          altoVideo = alto;
          anchoVideo = alto * 9 / 16;
        } else {
          final anchoMax = anchoPagina - 104 - 320;
          var alto = (vista.maxHeight - 170 - altoHistorias)
              .clamp(520.0, 1000.0)
              .toDouble();
          if (alto * 9 / 16 > anchoMax) alto = (anchoMax * 16 / 9).clamp(480.0, 1000.0).toDouble();
          altoVideo = alto;
          anchoVideo = alto * 9 / 16;
        }
        final filtros = <Widget>[
                      if (visibleEntries.length > 1) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.start,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final e in visibleEntries) ...[
                                // Dos grupos (29/11/2026): tipo de cuenta y,
                                // separado por una raya, el área.
                                if (_esPrimeraArea(e.key, visibleEntries))
                                  Container(
                                    width: 1.5,
                                    height: 30,
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 6),
                                    color: MpTokens.lightBorderStrong,
                                  ),
                                _pildoraCategoria(
                                  e.value,
                                  activa: _selectedCategory == e.key,
                                  onTap: () {
                                    setState(() {
                                      _selectedCategory = e.key;
                                      _currentPage = 0;
                                    });
                                    if (_pageController.hasClients) {
                                      _pageController.jumpToPage(0);
                                    }
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
        ];
        return SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!conLateral) ...[
                  // Filtros debajo del título, en una sola fila (29/11/2026):
                  // a la derecha se apilaban en tres renglones.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Para vos'),
                            style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 34.5,
                              height: 1,
                              letterSpacing: -0.8,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            // Cada video es una persona o empresa (que puede
                            // tener varias búsquedas), no una vacante.
                            tr(rows.length == 1
                                ? '1 video elegido para tu perfil.'
                                : '{1} videos de empresas, headhunters y talento, elegidos para tu perfil.',
                                {'1': rows.length}),
                            style: const TextStyle(
                              fontSize: 15,
                              color: MpTokens.lightTextSecondary,
                            ),
                          ),
                        ],
                      )),
                      // Desde dónde se arma el feed (GPS o Passport).
                      if (widget.previewData == null) ...[
                        const SizedBox(width: 16),
                        _chipLugar(claro: true),
                        const SizedBox(width: 8),
                        _botonMapa(claro: true),
                      ],
                        ],
                      ),
                      ...filtros,
                    ],
                  ),
                  const SizedBox(height: 20),
                  ],
                  // Historias arriba del video, como Instagram (8/12/2026,
                  // Pedro): en la columna izquierda no se veían.
                  if (widget.previewData != null)
                    const SizedBox.shrink()
                  else
                    Padding(
                      padding: EdgeInsets.only(
                          left: conLateral ? 276 : 0, bottom: 18),
                      child: const HistoriasFila(tamano: 64),
                    ),
                  Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (conLateral) ...[
                              SizedBox(
                                width: 256,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      tr('Para vos'),
                                      style: const TextStyle(
                                        fontFamily: MpTokens.serif,
                                        fontSize: 31,
                                        height: 1,
                                        letterSpacing: -0.7,
                                        color: _ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      tr(rows.length == 1
                                          ? '1 video elegido para tu perfil.'
                                          : '{1} videos de empresas, headhunters y talento, elegidos para tu perfil.',
                                          {'1': rows.length}),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        height: 1.35,
                                        color: MpTokens.lightTextSecondary,
                                      ),
                                    ),
                                    ...filtros,
                                    if (widget.previewData == null) ...[
                                      const SizedBox(height: 14),
                                      Row(
                                        children: [
                                          Flexible(child: _chipLugar(claro: true)),
                                          const SizedBox(width: 8),
                                          _botonMapa(claro: true),
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 20),
                                    _columnaYo(perfil),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                            ],
                            SizedBox(
                              width: anchoVideo,
                              height: altoVideo,
                              child: Listener(
                                onPointerSignal: (e) =>
                                    _ruedaVideo(e, rows.length),
                                // Sin marco de celular (8/12/2026): esquinas
                                // redondeadas y una sombra suave, nada más.
                                child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x290E1A3D),
                                      blurRadius: 30,
                                      offset: Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: ColoredBox(
                                  color: const Color(0xFF13203A),
                                  child: ScrollConfiguration(
                                    behavior: ScrollConfiguration.of(context)
                                        .copyWith(dragDevices: {
                                      PointerDeviceKind.touch,
                                      PointerDeviceKind.mouse,
                                      PointerDeviceKind.trackpad,
                                    }),
                                    child: PageView.builder(
                                      controller: _pageController,
                                      scrollDirection: Axis.vertical,
                                      // La rueda la maneja el Listener de
                                      // arriba (un video por gesto).
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      onPageChanged: (index) {
                                        setState(() => _currentPage = index);
                                        VideoPreloadManager.instance
                                            .onPageChanged(index);
                                        if (feedState.hasMore &&
                                            !feedState.isLoading &&
                                            index >= rows.length - 2) {
                                          ref
                                              .read(feedProvider.notifier)
                                              .loadMore();
                                        }
                                      },
                                      itemCount: itemCount,
                                      itemBuilder: (context, index) {
                                        if (index >= rows.length) {
                                          return const Center(
                                            child: CupertinoActivityIndicator(
                                              radius: 14,
                                              color: Color(0xFFFFFFFF),
                                            ),
                                          );
                                        }
                                        return PremiumFeedReelCard(
                                          key: ValueKey(rows[index]['id']),
                                          post: _userToPost(rows[index]),
                                          isActive: index == _currentPage,
                                          webMode: true,
                                          sinAcciones: true,
                                          isFirstCard: index == 0,
                                          esPreview: widget.previewData != null,
                                          viewerAccountType: _viewerAccountType,
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            SizedBox(
                              width: 64,
                              height: altoVideo,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _flechaGrande(
                                    CupertinoIcons.arrow_up,
                                    activa: activeIndex > 0,
                                    onTap: () => _irA(-1, rows.length),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    '${activeIndex + 1}',
                                    style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 22.5,
                                      height: 1,
                                      color: _ink,
                                    ),
                                  ),
                                  Text(
                                    tr('de {1}', {'1': rows.length}),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: MpTokens.lightTextSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  _flechaGrande(
                                    CupertinoIcons.arrow_down,
                                    activa: activeIndex < rows.length - 1,
                                    primaria: true,
                                    onTap: () => _irA(1, rows.length),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    '↑ ↓\n${tr('teclado')}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      height: 1.4,
                                      color: MpTokens.lightTextTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _FichaInicio(
                                      key: ValueKey(actual.author.id),
                                      autor: actual.author,
                                      likeInicial: actual.isLiked,
                                      viewerAccountType: _viewerAccountType,
                                    ),
                                    if (personas.isNotEmpty) ...[
                                      const SizedBox(height: 16),
                                      _gente(personas, rows),
                                    ],
                                  ],
                                ),
                            ),
                          ],
                  ),
                ],
              ),
            ),
          ),
        ),
        );
        }),
      ),
    );
  }

  Widget _pildoraCategoria(String label,
      {required bool activa, required VoidCallback onTap}) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: activa ? _ink : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: activa ? _ink : MpTokens.lightBorderStrong,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: activa
                  ? const Color(0xFFFFFFFF)
                  : MpTokens.lightTextSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _flechaGrande(IconData icon,
      {required bool activa, required VoidCallback onTap, bool primaria = false}) {
    return MouseRegion(
      cursor: activa ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: activa ? onTap : null,
        child: AnimatedOpacity(
          opacity: activa ? 1 : 0.3,
          duration: const Duration(milliseconds: 150),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: primaria ? _ink : const Color(0xFFFFFFFF),
              shape: BoxShape.circle,
              border: Border.all(color: _ink, width: 1.5),
              boxShadow: primaria
                  ? const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))]
                  : const [],
            ),
            child: Icon(icon,
                size: 22, color: primaria ? const Color(0xFFFFFFFF) : _ink),
          ),
        ),
      ),
    );
  }

  Widget _columnaYo(NexUser? perfil) {
    final pct = _porcentajePerfil(perfil);
    // Candidato confidencial (muestra aprobada 26/11/2026): la tarjeta dice
    // cómo lo ven las empresas y qué queda oculto.
    final conf = isConfidentialAccountType(perfil?.accountType);
    // El headhunter ve el mismo diseño, con su contenido: no se postula ni
    // se destaca para que lo contraten; publica búsquedas y arma su pool.
    final hh = [perfil?.accountType, _viewerAccountType]
        .any((t) => (t ?? '').toLowerCase() == 'headhunter');
    final nombre = (perfil?.name ?? '').trim();
    final iniciales = nombre.isEmpty
        ? 'TU'
        : nombre
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join();

    Widget acceso(String emoji, Color fondo, String label, VoidCallback onTap,
            {bool borde = true}) =>
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                border: borde
                    ? const Border(top: BorderSide(color: Color(0xFFEEF0F3)))
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: fondo,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
                  Text(
                    '${tr('Ver')} →',
                    style: const TextStyle(
                      fontSize: 12,
                      color: MpTokens.lightTextTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tu perfil — columna secundaria (2/12/2026): sin borde negro ni
        // sombra, más chica, para no competir con el video.
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: MpTokens.lightBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: conf ? const Color(0xFFA9B0BC) : const Color(0xFFE8F0FF),
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink, width: 1.5),
                      image: !conf && (perfil?.avatarUrl ?? '').isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(perfil!.avatarUrl!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: conf
                        ? const Text('🔒', style: TextStyle(fontSize: 16))
                        : (perfil?.avatarUrl ?? '').isNotEmpty
                        ? null
                        : Text(
                            iniciales,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: MpTokens.primary,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          // El confidencial también ve "Tu perfil": antes decía
                          // "Talento confidencial" y no se entendía que era él.
                          tr('Tu perfil'),
                          style: const TextStyle(
                            fontFamily: MpTokens.serif,
                            fontSize: 17,
                            height: 1,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hh
                              ? tr('Así te ven candidatos y empresas')
                              : conf
                                  ? tr('Las empresas te ven como «Talento confidencial»')
                                  : tr('Así te ven las empresas'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            color: MpTokens.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // El porcentaje mide un perfil de candidato (habilidades,
              // estudios): para el headhunter no significa nada.
              if (!hh) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  height: 8,
                  // fit.expand: sin esto la parte verde medía 0 de alto y la
                  // barra se veía vacía aunque dijera 79%.
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const Positioned.fill(
                        child: ColoredBox(color: Color(0xFFEEF0F3)),
                      ),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: pct / 100,
                        heightFactor: 1,
                        child: const ColoredBox(color: Color(0xFF12A46B)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    tr('Perfil completo'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: MpTokens.lightTextSecondary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
              ],
              // Qué falta y para qué sirve (29/11/2026), en vez de solo el %.
              if (!hh && _queFalta(perfil) != null) ...[
                const SizedBox(height: 8),
                Text(
                  _queFalta(perfil)!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: MpTokens.lightTextSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => pct >= 100 || hh
                      ? Navigator.of(context).push(
                          CupertinoPageRoute<void>(
                              builder: (_) => const ProfileScreen()),
                        )
                      : _completarPerfil(perfil),
                  child: Text(
                    pct >= 100 || hh
                        ? '${tr('Ver mi perfil')} →'
                        : '${tr('Completar ahora')} →',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
              ),
              if (conf) ...[
                const SizedBox(height: 6),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    // Antes decía "Mostrar mi nombre (modo normal)" y solo
                    // abría Herramientas: prometía algo que no hacía. Lleva
                    // al perfil, donde se explica qué ven las empresas.
                    onTap: () => Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                          builder: (_) => const ProfileScreen()),
                    ),
                    child: Text(
                      '${tr('Cómo funciona tu privacidad')} →',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Candidato: sus postulaciones van primero (lo que más consulta).
        if (!hh) _tarjetaPostulaciones(),
        // Headhunter: "Publicá una búsqueda" compacto (1/12/2026). Antes era
        // una tarjeta amarilla grande que competía con el video, y la acción
        // ya está siempre arriba en "Publicar búsqueda".
        if (hh)
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                  builder: (_) => const HeadhunterPublishJobScreen()),
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: MpTokens.lightBorder),
              ),
              child: Row(
                children: [
                  const Text('🎯', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Publicá una búsqueda'),
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ink)),
                        Text(tr('Cargá el puesto y recibí candidatos con video.'),
                            style: const TextStyle(
                                fontSize: 12.5, color: Color(0xFF5A6070))),
                      ],
                    ),
                  ),
                  const Icon(CupertinoIcons.chevron_right,
                      size: 15, color: Color(0xFF9AA1AD)),
                ],
              ),
            ),
          ),
        // Candidato (2/12/2026): sin "Guardados" ni "Alertas" acá; ya están
        // en Vacantes › Guardadas y en la campana de arriba.
        if (hh) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: MpTokens.lightBorder),
          ),
          child: Column(
            children: [
              if (hh) ...[
                acceso('🎯', const Color(0xFFE8F0FF), tr('Mis búsquedas'), () {
                  Navigator.of(context).push(CupertinoPageRoute<void>(
                      builder: (_) => const HeadhunterBusquedasScreen()));
                }, borde: false),
                acceso('👥', const Color(0xFFFFF4D6), tr('Talento'), () {
                  Navigator.of(context).push(CupertinoPageRoute<void>(
                      builder: (_) => const HeadhunterTalentPoolScreen()));
                }),
              ],
              acceso('🔔', const Color(0xFFDDF6EA), tr('Alertas'), () {
                Navigator.of(context).push(CupertinoPageRoute<void>(
                    builder: (_) => const NotificationsScreen()));
              }),
            ],
          ),
        ),
        ],
        // Boost compacto (29/11/2026): antes era una tarjeta amarilla grande
        // que competía con las vacantes.
        if (!hh) ...[
          const SizedBox(height: 12),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  builder: (_) => const BoostProfileScreen(isCompany: false),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4D6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFF2D58A)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.star_fill, size: 18, color: Color(0xFFF5A623)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        conf
                            ? tr('Destacate sin mostrar quién sos')
                            : tr('Destacate: aparecé primero ante las empresas'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ),
                    Text(
                      '${tr('Ver')} →',
                      style: const TextStyle(
                        fontSize: 12,
                        color: MpTokens.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// "Mis postulaciones" con el estado real de las últimas 3 (29/11/2026).
  /// Estados del CHECK de job_applications: pending, viewed, accepted,
  /// rejected (mismos nombres que en Mis postulaciones).
  Widget _tarjetaPostulaciones() {
    if (_misPostulaciones == null && !_pidiendoPostulaciones) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _cargarPostulaciones());
    }
    final lista = _misPostulaciones;

    (String, Color, Color) estado(String? s) => switch (s) {
          'viewed' => (tr('Vista'), const Color(0xFF1D4ED8), const Color(0xFFE8F0FF)),
          'accepted' => (tr('Aceptada'), const Color(0xFF0E7A4F), const Color(0xFFDDF6EA)),
          'rejected' => (tr('No seleccionada'), const Color(0xFF8A2C2C), const Color(0xFFFBE4E4)),
          _ => (tr('Enviada'), const Color(0xFF5C4300), const Color(0xFFFFF4D6)),
        };

    String hace(String? iso) {
      final d = DateTime.tryParse(iso ?? '');
      if (d == null) return '';
      final dias = DateTime.now().difference(d.toLocal()).inDays;
      if (dias <= 0) return tr('hoy');
      if (dias == 1) return tr('ayer');
      return tr('hace {1} días', {'1': dias});
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Mis postulaciones'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 18,
                    height: 1.1,
                    color: _ink,
                  ),
                ),
              ),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => abrirVacantesCandidato(1),
                  child: Text(
                    '${tr('Ver todas')} →',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (lista == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: CupertinoActivityIndicator(),
            )
          else if (lista.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Text(
                tr('Todavía no te postulaste. Tocá «Postularme» en un video o mirá Vacantes.'),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: MpTokens.lightTextSecondary,
                ),
              ),
            )
          else
            for (var i = 0; i < lista.length; i++)
              Builder(builder: (_) {
                final f = lista[i];
                final titulo = ((f['jobs'] as Map?)?['title'] ?? '')
                    .toString()
                    .trim();
                final (etiqueta, color, fondo) =
                    estado(f['status']?.toString());
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : const Border(
                            top: BorderSide(color: Color(0xFFEEF0F3))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titulo.isEmpty ? tr('Vacante') : titulo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                            Text(
                              hace(f['created_at']?.toString()),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: MpTokens.lightTextTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: fondo,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          etiqueta,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
        ],
      ),
    );
  }

  Widget _botonNegro(String label, VoidCallback onTap) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _ink,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      );

  Widget _gente(List<CandPersonaVista> personas, List<Map<String, dynamic>> rows) {
    const fondos = [Color(0xFFDDF6EA), Color(0xFFEDE7FF), Color(0xFFFFF4D6)];
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _veSoloEmpresas
                ? tr('Empresas que te pueden interesar')
                : tr('Gente que te puede interesar'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 19,
              letterSpacing: -0.3,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < personas.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(top: BorderSide(color: Color(0xFFEEF0F3))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: fondos[i % fondos.length],
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink, width: 2),
                      image: (personas[i].avatarUrl ?? '').isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(personas[i].avatarUrl!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: (personas[i].avatarUrl ?? '').isNotEmpty
                        ? null
                        : Text(
                            personas[i].nombre.isEmpty
                                ? '?'
                                : personas[i].nombre[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          personas[i].nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        // Por qué aparece (29/11/2026): tipo de cuenta +
                        // búsquedas abiertas reales, o su puesto y ciudad.
                        _MotivoPersona(
                          autor: _autorPorId(rows, personas[i].id),
                          titulo: personas[i].titulo,
                          ciudad: personas[i].ciudad,
                        ),
                      ],
                    ),
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => ProfileScreen(
                            user: _autorPorId(rows, personas[i].id),
                            viewerAccountType: _viewerAccountType,
                          ),
                        ),
                      ),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _ink, width: 1.5),
                        ),
                        child: Text(
                          _veSoloEmpresas ? tr('Ver empresa') : tr('Ver perfil'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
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

  Widget _buildAnchoFeed(
    BuildContext context,
    FeedState feedState,
    List<Map<String, dynamic>> rows,
    CandFormato formato,
  ) {
    final esDesktop = formato == CandFormato.desktop;
    final itemCount = rows.length + (feedState.isLoading ? 1 : 0);
    final visibleEntries = _visibleCategoryEntries(feedState.items).toList();
    final activeIndex = _currentPage.clamp(0, rows.length - 1);
    final perfil = _miPerfil;

    final panel = CandPanelInicio(
      nombre: perfil?.name ?? '',
      avatarUrl: perfil?.avatarUrl,
      detallePerfil: perfil == null
          ? ''
          : [
              perfil.headline.trim(),
              (perfil.location ?? '').trim(),
            ].where((p) => p.isNotEmpty).join(' · '),
      vacantes: _vacantesVista,
      personas: _personasVista(rows, activeIndex, esDesktop ? 3 : 2),
      // En desktop el tip vive al pie de la barra lateral del shell: repetirlo
      // acá lo duplicaba en la misma pantalla.
      tip: esDesktop
          ? null
          : tr('Completá tu video: los perfiles con video reciben más visitas de empresas.'),
      onPerfil: () => Navigator.of(
        context,
      ).push(CupertinoPageRoute<void>(builder: (_) => const ProfileScreen())),
      onVerVacantes: _openJobs,
      onVacante: (_) => _openJobs(),
      onPersona: (p) => Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => ProfileScreen(
            user: _autorPorId(rows, p.id),
            viewerAccountType: _viewerAccountType,
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        esDesktop ? 28 : 20,
        esDesktop ? 26 : 20,
        esDesktop ? 28 : 20,
        esDesktop ? 26 : 16,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              children: [
                _barraSuperior(claro: true, cantidad: rows.length),
                const SizedBox(height: 14),
                if (visibleEntries.length > 1) ...[
                  CandFilaChips(
                    padding: 0,
                    children: [
                      for (final entry in visibleEntries)
                        CandChip(
                          entry.value,
                          activo: _selectedCategory == entry.key,
                          onTap: () =>
                              setState(() => _selectedCategory = entry.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: esDesktop ? 470 : 520,
                      ),
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(
                          dragDevices: {
                            PointerDeviceKind.touch,
                            PointerDeviceKind.mouse,
                            PointerDeviceKind.trackpad,
                          },
                        ),
                        child: PageView.builder(
                          controller: _pageController,
                          scrollDirection: Axis.vertical,
                          physics: const BouncingScrollPhysics(),
                          onPageChanged: (index) {
                            setState(() => _currentPage = index);
                            VideoPreloadManager.instance.onPageChanged(index);
                            if (feedState.hasMore &&
                                !feedState.isLoading &&
                                index >= rows.length - 2) {
                              ref.read(feedProvider.notifier).loadMore();
                            }
                          },
                          itemCount: itemCount,
                          itemBuilder: (context, index) {
                            if (index >= rows.length) {
                              return const Center(
                                child: CupertinoActivityIndicator(
                                  radius: 14,
                                  color: MpTokens.primary,
                                ),
                              );
                            }
                            // Las esquinas las pone acá la pantalla: la
                            // tarjeta ya no dibuja marco propio (8/12/2026).
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: PremiumFeedReelCard(
                                  key: ValueKey(rows[index]['id']),
                                  post: _userToPost(rows[index]),
                                  isActive: index == _currentPage,
                                  webMode: true,
                                  isFirstCard: index == 0,
                                  esPreview: widget.previewData != null,
                                  viewerAccountType: _viewerAccountType,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 120,
                      child: _DesktopArrow(
                        icon: CupertinoIcons.chevron_up,
                        onTap: activeIndex > 0
                            ? () => _pageController.previousPage(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${activeIndex + 1} de ${rows.length}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: MpTokens.lightTextTertiary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 120,
                      child: _DesktopArrow(
                        icon: CupertinoIcons.chevron_down,
                        onTap: activeIndex < rows.length - 1
                            ? () => _pageController.nextPage(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: esDesktop ? 24 : 16),
          if (esDesktop)
            SizedBox(width: 360, child: panel)
          else
            Expanded(flex: 2, child: panel),
        ],
      ),
    );
  }

  /// Devuelve el autor real de una fila del feed por id, para abrir su perfil.
  NexUser? _autorPorId(List<Map<String, dynamic>> rows, String id) {
    for (final row in rows) {
      final autor = _userToPost(row).author;
      if (autor.id == id) return autor;
    }
    return null;
  }

  /// Barra superior de la pantalla: logotipo, acceso a Vacantes y campana.
  ///
  /// `claro` la pinta para la superficie clara de tablet y desktop; en mobile
  /// va sobre el video, que es oscuro por diseño.
  /// "📍 Asunción ▾": desde dónde se arma el feed. Como Tinder: por
  /// defecto tu GPS; tocando podés mirar otra ciudad (Passport).
  /// 🗺️ al lado de la ciudad (4/12/2026): abre el mapa en esa misma ciudad.
  Widget _botonMapa({required bool claro, bool chico = false}) {
    final tam = chico ? 32.0 : 40.0;
    return Semantics(
      button: true,
      label: tr('Ver en el mapa'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(
              CupertinoPageRoute(builder: (_) => const ExploreScreen())),
          child: Container(
            width: tam,
            height: tam,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: claro
                  ? const Color(0xFFFFFFFF)
                  : Colors.white.withValues(alpha: 0.22),
              shape: BoxShape.circle,
              border:
                  claro ? Border.all(color: MpTokens.lightBorderStrong) : null,
            ),
            child: Icon(CupertinoIcons.map,
                size: chico ? 15 : 18,
                color: claro ? _ink : Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _chipLugar({required bool claro, bool chico = false}) {
    return ValueListenableBuilder<LugarFeed?>(
      valueListenable: PaisService.instance.lugar,
      builder: (context, lugar, _) {
        final texto = lugar == null
            ? tr('Mi ubicación')
            : lugar.nombre.split(',').first;
        final viajando = PaisService.instance.passport != null;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            // Sobre el video (celular) el mapa se abre desde acá: un botón
            // menos arriba (8/12/2026).
            onTap: () => PaisService.instance.elegirLugar(
              context,
              alVerMapa: claro
                  ? null
                  : () => Navigator.of(context).push(CupertinoPageRoute(
                      builder: (_) => const ExploreScreen())),
            ),
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: chico ? 11 : 14,
                  vertical: chico ? (claro ? 7 : 9) : 9),
              // Sobre el video, sólo texto (versión D, 8/12/2026).
              decoration: BoxDecoration(
                color: claro
                    ? (viajando ? const Color(0xFFEDE7FF) : const Color(0xFFFFFFFF))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: claro
                    ? Border.all(color: MpTokens.lightBorderStrong)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Íconos, no emojis (6/12/2026): en la web el emoji salía
                  // como una raya hasta que cargaba su fuente.
                  // Sobre el video (versión D) sólo el nombre; el avión
                  // queda para cuando mirás otra ciudad.
                  if (claro || viajando) ...[
                  Icon(
                      viajando
                          ? CupertinoIcons.airplane
                          : CupertinoIcons.location_solid,
                      size: chico ? 13 : 15,
                      color: claro
                          ? (viajando ? const Color(0xFF6E4BD8) : MpTokens.primary)
                          : Colors.white),
                  const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: claro ? (chico ? 12.5 : 14) : 15.5,
                        fontWeight: FontWeight.w700,
                        color: claro ? _ink : Colors.white,
                        shadows: claro
                            ? null
                            : const [
                                Shadow(color: Color(0x59000000), blurRadius: 6)
                              ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(CupertinoIcons.chevron_down,
                      size: chico ? 11 : 13,
                      color: claro ? _ink : Colors.white),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _barraSuperior({required bool claro, required int cantidad}) {
    return Row(
      children: [
        CandLogotipo(claro: !claro),
        const SizedBox(width: 12),
        if (widget.previewData == null)
          Flexible(child: _chipLugar(claro: claro, chico: true))
        else if (cantidad > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: claro
                  ? MpTokens.lightFill
                  : Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$cantidad ${tr(cantidad == 1 ? 'oportunidad' : 'oportunidades')}',
              style: TextStyle(
                color: claro ? MpTokens.lightTextSecondary : Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const Spacer(),
        _TopCircleButton(
          key: cmFeedJobsBtnKey,
          icon: CupertinoIcons.briefcase,
          onTap: _openJobs,
          claro: claro,
        ),
        const SizedBox(width: 10),
        _campana(claro: claro),
        // Headhunter: menú de la cuenta (perfil, herramientas, plan, salir).
        if ((_viewerAccountType ?? '').toLowerCase() == 'headhunter' &&
            widget.previewData == null) ...[
          const SizedBox(width: 10),
          BotonCuentaHeadhunter(tam: 40, claro: !claro),
        ],
      ],
    );
  }

  /// Campana con el contador real de notificaciones sin leer.
  Widget _campana({required bool claro}) {
    if (widget.previewData != null) {
      return _TopCircleButton(
        key: cmFeedBellBtnKey,
        icon: CupertinoIcons.bell,
        onTap: _openNotifications,
        claro: claro,
      );
    }
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: NotificationService.instance.notificationsStream,
      builder: (context, snap) {
        final uid = Supabase.instance.client.auth.currentUser?.id;
        final unread = (snap.data ?? [])
            .where(
              (n) => n['user_id']?.toString() == uid && n['is_read'] != true,
            )
            .length;
        return _TopCircleButton(
          key: cmFeedBellBtnKey,
          icon: CupertinoIcons.bell,
          badgeCount: unread,
          onTap: _openNotifications,
          claro: claro,
        );
      },
    );
  }

  Widget _buildMobileFeed(
    BuildContext context,
    FeedState feedState,
    List<Map<String, dynamic>> rows,
    double bottomInset,
  ) {
    final itemCount = rows.length + (feedState.isLoading ? 1 : 0);
    final visibleEntries = _visibleCategoryEntries(feedState.items).toList();

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: NotificationListener<OverscrollNotification>(
              onNotification: (notification) {
                if (_pageController.page != null &&
                    _pageController.page! <= 0.0 &&
                    notification.overscroll < 0 &&
                    !_isRefreshing) {
                  _overscrollTotal += notification.overscroll.abs();
                  if (_overscrollTotal > 80) {
                    _overscrollTotal = 0;
                    HapticFeedback.mediumImpact();
                    setState(() => _isRefreshing = true);
                    ref.read(feedProvider.notifier).refreshFeed().then((_) {
                      if (mounted) {
                        setState(() => _isRefreshing = false);
                        MployaToast.success(context, tr('Feed actualizado'));
                      }
                    });
                  }
                } else if (notification.overscroll >= 0) {
                  _overscrollTotal = 0;
                }
                return false;
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: PageView.builder(
                  controller: _pageController,
                  scrollDirection: Axis.vertical,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  onPageChanged: (index) {
                    _overscrollTotal = 0;
                    setState(() => _currentPage = index);
                    VideoPreloadManager.instance.onPageChanged(index);
                    if (feedState.hasMore &&
                        !feedState.isLoading &&
                        index >= rows.length - 3) {
                      ref.read(feedProvider.notifier).loadMore();
                    }
                  },
                  itemCount: itemCount,
                  itemBuilder: (context, index) {
                    if (index >= rows.length) {
                      return const Center(
                        child: CupertinoActivityIndicator(
                          radius: 14,
                          color: MpTokens.primary,
                        ),
                      );
                    }
                    // Sin margen ni padding: el reel es la superficie
                    // principal de la pantalla, no una tarjeta flotando
                    // dentro de otra — así lo muestra la composición
                    // aprobada.
                    final card = PremiumFeedReelCard(
                      key: ValueKey(rows[index]['id']),
                      post: _userToPost(rows[index]),
                      isActive: index == _currentPage,
                      webMode: false,
                      isFirstCard: index == 0,
                      esPreview: widget.previewData != null,
                      viewerAccountType: _viewerAccountType,
                    );
                    // El hint de onboarding lee preferencias del dispositivo;
                    // en render aislado no hay plugin, así que no se monta.
                    if (index == 0 && widget.previewData == null) {
                      return FeatureHints.doubleTapInterest(child: card);
                    }
                    return card;
                  },
                ),
              ),
            ),
          ),
        ),
        // Encabezado sobre el video (boceto 40): filtros, Boost y campana.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(
                0, MediaQuery.paddingOf(context).top + 8, 14, 22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF07111F).withValues(alpha: 0.6),
                  const Color(0xFF07111F).withValues(alpha: 0),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                children: [
                  // 3/12/2026: "📍 Ciudad ▾" también en el celular (antes solo
                  // estaba en la compu): primero lo cercano, como Tinder.
                  if (widget.previewData == null) ...[
                    const SizedBox(width: 16),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: _chipLugar(claro: false, chico: true),
                    ),
                  ],
                  // 4/12/2026 (Pedro): arriba solo ciudad, mapa, Boost y avisos.
                  // Las píldoras de filtro se cortaban y tapaban el mapa.
                  const Spacer(),
                  const SizedBox(width: 8),
                  // Boost es para quien busca trabajo. 2/12/2026: la
                  // comparación ahora ignora mayúsculas (al headhunter le
                  // aparecía Boost y le faltaba el botón de su cuenta).
                  if (!const ['empresa', 'headhunter']
                      .contains((_viewerAccountType ?? '').toLowerCase())) ...[
                    GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) =>
                              const BoostProfileScreen(isCompany: false),
                        ),
                      ),
                      // Versión D (8/12/2026): sólo la estrella amarilla.
                      child: Semantics(
                        button: true,
                        label: tr('Destacate'),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            CupertinoIcons.star_fill,
                            size: 23,
                            color: Color(0xFFFFC531),
                            shadows: [
                              Shadow(color: Color(0x59000000), blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  _campana(claro: false),
                  if ((_viewerAccountType ?? '').toLowerCase() == 'headhunter' &&
                      widget.previewData == null) ...[
                    const SizedBox(width: 8),
                    const BotonCuentaHeadhunter(tam: 40, claro: true),
                  ],
                ],
              ),
                // Historias: candidatos ven las de empresas y
                // headhunters, y al revés. Siempre visible, como Instagram.
                if (widget.previewData == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: HistoriasFila(
                      sobreVideo: true,
                      ocultarSiVacia: true,
                      tamano: 52,
                      padding: EdgeInsets.symmetric(horizontal: 16),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_isRefreshing)
          const Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: CupertinoActivityIndicator(
                radius: 12,
                color: MpTokens.primary,
              ),
            ),
          ),
      ],
    );
  }
}

class _TopCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;

  /// `true` sobre la superficie clara de tablet y desktop; `false` sobre el
  /// video de mobile, que es oscuro por diseño.
  final bool claro;

  const _TopCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
    this.claro = false,
  });

  @override
  Widget build(BuildContext context) {
    final frente = claro ? MpTokens.lightText : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 42,
            // Sobre el video, el ícono suelto con sombra (versión D).
            decoration: claro
                ? BoxDecoration(
                    color: MpTokens.lightFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: MpTokens.lightBorder),
                  )
                : null,
            child: Icon(
              icon,
              color: frente,
              size: claro ? 20 : 24,
              shadows: claro
                  ? null
                  : const [Shadow(color: Color(0x59000000), blurRadius: 6)],
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -1,
              top: -1,
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: MpTokens.danger,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DesktopArrow extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _DesktopArrow({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Las flechas viven sobre la superficie clara de tablet y desktop, no sobre
    // el video: con los blancos translúcidos de antes quedaban invisibles.
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: MpTokens.lightFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: MpTokens.lightBorderStrong),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          color: enabled ? MpTokens.lightText : MpTokens.lightTextTertiary,
          size: 20,
        ),
      ),
    );
  }
}

class _FeedLoadingState extends StatelessWidget {
  final bool webMode;

  const _FeedLoadingState({required this.webMode});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: webMode ? 420 : 260,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoActivityIndicator(radius: 14, color: MpTokens.primary),
            SizedBox(height: 18),
            Text(
              tr('Preparando el feed…'),
              // En la compu el fondo es claro: antes el texto blanco no se veía.
              style: TextStyle(
                color: webMode ? MpTokens.ink : Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 8),
            Text(
              tr('Cargando videos para el próximo deslizamiento.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: webMode ? MpTokens.lightTextSecondary : const Color(0xFFB7C2D4),
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedEmptyState extends StatelessWidget {
  final String title;
  final String body;
  final String primaryLabel;
  final VoidCallback onPrimaryTap;

  const _FeedEmptyState({
    required this.title,
    required this.body,
    required this.primaryLabel,
    required this.onPrimaryTap,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 540),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                CupertinoIcons.play_rectangle_fill,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
      fontFamily: 'Titulos',
                color: Colors.white,
                fontSize: 20.5,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFB7C2D4),
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            CupertinoButton(
              color: MpTokens.primary,
              borderRadius: BorderRadius.circular(18),
              onPressed: onPrimaryTap,
              child: Text(
                primaryLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ficha de la persona del video en el Inicio de compu (26/11/2026).
class _FichaInicio extends StatefulWidget {
  final NexUser autor;
  final bool likeInicial;
  final String? viewerAccountType;

  const _FichaInicio({
    super.key,
    required this.autor,
    required this.likeInicial,
    this.viewerAccountType,
  });

  @override
  State<_FichaInicio> createState() => _FichaInicioState();
}

class _FichaInicioState extends State<_FichaInicio> {
  static const _ink = Color(0xFF0E1A3D);
  late bool _like = widget.likeInicial;
  bool _guardado = false;

  NexUser get a => widget.autor;

  /// Búsquedas abiertas del autor: el candidato se postula desde acá.
  List<BusquedaAbierta> _busquedas = const [];

  @override
  void initState() {
    super.initState();
    _cargarGuardado();
    _cargarBusquedas();
  }

  Future<void> _cargarBusquedas() async {
    final viewer = widget.viewerAccountType?.toLowerCase() ?? '';
    if (viewer == 'empresa' || viewer == 'headhunter') return;
    final tipo = a.accountType.toLowerCase();
    if (tipo != 'empresa' && tipo != 'headhunter') return;
    final lista = await busquedasAbiertasDe(a.id);
    if (mounted && lista.isNotEmpty) setState(() => _busquedas = lista);
  }

  Future<void> _cargarGuardado() async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    try {
      final row = await Supabase.instance.client
          .from('saved_profiles')
          .select('saved_user_id')
          .eq('user_id', me)
          .eq('saved_user_id', a.id)
          .maybeSingle();
      if (mounted) setState(() => _guardado = row != null);
    } catch (_) {}
  }

  Future<void> _toggleLike() async {
    if (!_like && !await puedeContactarComoHeadhunter(context)) return;
    HapticFeedback.lightImpact();
    setState(() => _like = !_like);
    final r = await SocialService.instance.togglePitchLike(a.id);
    if (mounted && r != null) setState(() => _like = r.liked);
  }

  Future<void> _toggleGuardar() async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    final next = !_guardado;
    setState(() => _guardado = next);
    try {
      if (next) {
        await Supabase.instance.client.from('saved_profiles').upsert(
          {'user_id': me, 'saved_user_id': a.id},
          onConflict: 'user_id,saved_user_id',
        );
      } else {
        await Supabase.instance.client
            .from('saved_profiles')
            .delete()
            .eq('user_id', me)
            .eq('saved_user_id', a.id);
      }
    } catch (_) {
      if (mounted) setState(() => _guardado = !next);
    }
  }

  void _push(Widget w) =>
      Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => w));

  Widget _boton(String label, IconData icon, VoidCallback onTap,
      {bool lleno = false}) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          // Modelo D (8/12/2026): la principal amarilla, todas rectangulares.
          decoration: BoxDecoration(
            color: lleno ? const Color(0xFFFFC531) : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(12),
            border: lleno ? null : Border.all(color: _ink, width: 1.5),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: _ink),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombre = prolijo(a.name, cadaPalabra: true);
    final iniciales = nombre.isEmpty
        ? '?'
        : nombre
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join();
    final trabajo = a.experience.isNotEmpty ? a.experience.first : null;
    final lugar = prolijo(a.location, cadaPalabra: true);
    final sobre = prolijo(a.about);
    final foto = (a.avatarUrl ?? '').isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(20),
        // Modelo D: borde suave en vez del negro.
        border: Border.all(color: const Color(0xFFE6E8EC)),
        boxShadow: const [BoxShadow(color: Color(0x140E1A3D), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((a.videoUrl ?? '').isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFDDF6EA),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '● ${a.isCompanyAct ? tr('Tiene video de la empresa') : tr('Tiene video de presentación')}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0E7A4F),
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4D6),
                  shape: BoxShape.circle,
                  border: Border.all(color: _ink, width: 2),
                  image: foto
                      ? DecorationImage(
                          image: NetworkImage(a.avatarUrl!), fit: BoxFit.cover)
                      : null,
                ),
                child: foto
                    ? null
                    : Text(
                        iniciales,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7A5300),
                        ),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 29,
                              height: 1,
                              letterSpacing: -0.7,
                              color: _ink,
                            ),
                          ),
                        ),
                        if (a.isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(CupertinoIcons.checkmark_seal_fill,
                              size: 18, color: MpTokens.primary),
                        ],
                      ],
                    ),
                    if (a.headline.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        prolijo(a.headline),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          color: MpTokens.lightTextSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (trabajo != null || lugar.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (trabajo != null)
                  Text(
                    '💼 ${trabajo.company.isEmpty ? trabajo.role : '${trabajo.role} · ${trabajo.company}'}',
                    style: const TextStyle(
                        fontSize: 13.5, color: MpTokens.lightTextSecondary),
                  ),
                if (lugar.isNotEmpty)
                  Text(
                    '📍 $lugar',
                    style: const TextStyle(
                        fontSize: 13.5, color: MpTokens.lightTextSecondary),
                  ),
              ],
            ),
          ],
          if (a.skills.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              tr('Habilidades'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MpTokens.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in a.skills.take(8))
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: MpTokens.lightBorderStrong),
                    ),
                    child: Text(
                      s,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (sobre.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              a.isCompanyAct ? tr('Sobre la empresa') : tr('Sobre mí'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MpTokens.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              sobre,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, height: 1.55, color: _ink),
            ),
          ],
          // Qué trabajo ofrece, sin tener que mirar el video (29/11/2026):
          // puesto, modalidad y sueldo de sus búsquedas abiertas reales.
          if (_busquedas.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              _busquedas.length == 1
                  ? tr('Busca')
                  : tr('{1} búsquedas abiertas', {'1': _busquedas.length}),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MpTokens.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 8),
            for (final b in _busquedas.take(3))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F7F9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Text('💼', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          Text(
                              b.detalle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: MpTokens.lightTextSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (_busquedas.length > 3)
              Text(
                tr('y {1} más', {'1': _busquedas.length - 3}),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: MpTokens.lightTextSecondary,
                ),
              ),
          ],
          const SizedBox(height: 22),
          // 1/12/2026: la acción principal va sola, a todo el ancho, y abajo
          // las secundarias. En una sola fila "Mensaje" y "Ver perfil" se
          // cortaban ("Mens…", "Ver p…").
          SizedBox(
                width: double.infinity,
                child: _busquedas.isNotEmpty
                    // Buscar trabajo tipo TikTok: postularse sin salir del
                    // video (28/11/2026).
                    ? _boton(
                        // Con varias búsquedas primero se elige: el botón
                        // dice lo que pasa al tocarlo (29/11/2026).
                        _busquedas.length == 1
                            ? tr('Postularme')
                            : tr('Ver {1} búsquedas', {'1': _busquedas.length}),
                        CupertinoIcons.paperplane_fill,
                        () => postularseDesdeFeed(
                          context,
                          autorNombre: a.name,
                          busquedas: _busquedas,
                        ),
                        lleno: true,
                      )
                    : _boton(
                        tr('Me interesa'),
                        _like ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                        _toggleLike,
                        lleno: true,
                      ),
              ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _boton(
                  tr('Mensaje'),
                  CupertinoIcons.chat_bubble,
                  () => _push(ChatInmailScreen(targetUser: a)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                // El headhunter paga por ver quién es un confidencial: en vez
                // de "Ver perfil" (que mostraría la ficha tapada) va directo
                // al catálogo para desbloquearlo con un crédito.
                child: a.isConfidential &&
                        widget.viewerAccountType?.toLowerCase() == 'headhunter'
                    ? _boton(
                        tr('Desbloquear'),
                        CupertinoIcons.lock_open,
                        () => _push(const EmpresaConfidencialesScreen()),
                      )
                    : _boton(
                        a.isCompanyAct ? tr('Ver empresa') : tr('Ver perfil'),
                        a.isCompanyAct
                            ? CupertinoIcons.building_2_fill
                            : CupertinoIcons.person,
                        () => _push(ProfileScreen(
                          user: a,
                          viewerAccountType: widget.viewerAccountType,
                        )),
                      ),
              ),
              const SizedBox(width: 10),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: _toggleGuardar,
                  child: Container(
                    width: 48,
                    height: 50,
                    decoration: BoxDecoration(
                      color: _guardado ? const Color(0xFFFFF4D6) : null,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _ink, width: 1.5),
                    ),
                    child: Icon(
                      _guardado
                          ? CupertinoIcons.bookmark_fill
                          : CupertinoIcons.bookmark,
                      size: 18,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


class _MotivoPersona extends StatelessWidget {
  const _MotivoPersona({
    required this.autor,
    required this.titulo,
    required this.ciudad,
  });

  final NexUser? autor;
  final String titulo;
  final String ciudad;

  static const _estilo = TextStyle(fontSize: 12.5, color: Color(0xFF6B7585));

  @override
  Widget build(BuildContext context) {
    final tipo = (autor?.accountType ?? '').toLowerCase();
    final esEmpleador = tipo == 'empresa' || tipo == 'headhunter';
    final base = [
      if (titulo.trim().isNotEmpty) titulo.trim(),
      if (ciudad.trim().isNotEmpty) ciudad.trim(),
    ].join(' · ');

    if (!esEmpleador || autor == null) {
      return Text(base, maxLines: 1, overflow: TextOverflow.ellipsis, style: _estilo);
    }
    final etiqueta = tipo == 'empresa' ? tr('Empresa') : tr('Headhunter');
    return FutureBuilder<List<BusquedaAbierta>>(
      future: busquedasAbiertasDe(autor!.id),
      builder: (context, snap) {
        final n = snap.data?.length ?? 0;
        final texto = n > 0
            ? '$etiqueta · ${n == 1 ? tr('1 búsqueda abierta') : tr('{1} búsquedas abiertas', {'1': n})}'
            : (base.isEmpty ? etiqueta : '$etiqueta · $base');
        return Text(
          texto,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: n > 0
              ? _estilo.copyWith(
                  color: const Color(0xFF0E7A4F), fontWeight: FontWeight.w600)
              : _estilo,
        );
      },
    );
  }
}
