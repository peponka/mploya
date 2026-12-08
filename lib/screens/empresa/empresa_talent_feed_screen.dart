import 'package:share_plus/share_plus.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'empresa_proceso_screen.dart' show empresaProcesoPestanaNotifier;
import '../../widgets/ds/adaptive_sheet.dart';
import '../../widgets/historias_fila.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../navigation/main_navigation.dart';
import '../../providers/feed_provider.dart';
import '../../services/ai_match_service.dart';
import '../../services/block_user_service.dart';
import '../../services/coach_mark_service.dart';
import '../../services/video_preload_manager.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/empresa/talent_reel_card.dart';
import '../../widgets/empresa/talent_candidate_panel.dart';
import '../../widgets/moderation_sheet.dart';
import 'empresa_pipeline_screen.dart';
import 'empresa_publicar_vacante_screen.dart';
import 'empresa_mapa_screen.dart';
import 'empresa_guardados_screen.dart';
import 'empresa_busqueda_screen.dart';
import '../../l10n/tr.dart';
import '../../services/pais_service.dart';

/// Feed de Talento de Empresa — descubrimiento de CANDIDATOS por video pitch.
///
/// Derivado de `video pantalla completa candidato.png`. Video-first, una
/// persona por vez, swipe vertical.
///
/// La empresa acá es RECRUITER: el objeto del feed es el candidato. No existe
/// "Postularme" ni un CTA principal "Ver vacante".
///
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// Auditada el 12/8/2026: se eliminaron de la tarjeta los "N+ años" (que eran
/// `experience.length * 2`) y la modalidad inferida de tags. El porcentaje de
/// Match sale de la RPC `match_candidates_for_job` y sin match no se dibuja.
///
/// ADENDA 29/8/2026: dispose() no pausaba `VideoPreloadManager` — bug
/// funcional concreto y demostrable (audio de fondo tras salir de la
/// pantalla). Ver comentario en dispose().
///
/// ADENDA 29/8/2026 (2): se agrega un coach mark en el primer card
/// (cmEmpresaFeedMatchKey / showEmpresaTalentFeedTour) que explica que el
/// Match IA necesita una vacante elegida — a Pedro le costó entender esto
/// mismo hoy y llegó a pensar que el feed estaba roto. No cambia diseño ni
/// comportamiento aprobado, solo agrega una capa explicativa opcional.
///
/// ADENDA 30/8/2026: bug funcional concreto y demostrable — en "Para ti"
/// (sin vacante elegida) se pintaba el estado vacío ("Todavía no hay
/// talento con video pitch") ANTES de que terminara de cargar el feed
/// general, porque el spinner de carga sólo miraba _loadingJobs/
/// _loadingMatches y nunca el isInitialLoading de feedProvider. Ver
/// comentario en build().
class EmpresaTalentFeedScreen extends ConsumerStatefulWidget {
  /// `true` cuando vive como pestaña del shell (índice 0). En ese caso la
  /// reproducción depende de la pestaña activa; si se abre como ruta, no.
  final bool embedded;

  const EmpresaTalentFeedScreen({super.key, this.embedded = false});

  @override
  ConsumerState<EmpresaTalentFeedScreen> createState() =>
      _EmpresaTalentFeedScreenState();
}

/// Sombra para leer texto suelto sobre cualquier video (modelo D).
const List<Shadow> _sombraTexto = [
  Shadow(color: Color(0x73000000), blurRadius: 8),
];

class _EmpresaTalentFeedScreenState
    extends ConsumerState<EmpresaTalentFeedScreen> {
  final PageController _pageController = PageController();

  List<Map<String, dynamic>> _jobs = [];
  List<Map<String, dynamic>> _jobMatches = [];
  String? _selectedJobId;
  bool _loadingJobs = true;
  bool _loadingMatches = false;
  int _currentPage = 0;

  /// 0 = Para ti · 1 = Explorar
  int _tab = 0;

  /// Silencio del feed. Vive acá y no en cada reel para que no se reinicie al
  /// pasar de candidato.
  bool _muted = kIsWeb;
  // Si la fila de historias se ve en el celular, el botón de sonido baja.
  bool _historiasVisibles = false;

  /// La barra superior se atenúa junto con la información del card activo
  /// (feed limpio, nov 2026).
  bool _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(feedProvider.notifier).refreshFeed('empresa');
      _loadJobs();
      BlockUserService.instance.loadBlockedUsers().then((_) {
        if (mounted) setState(() {});
      });
      // Coach mark (29/8/2026): explica que el Match IA necesita una
      // vacante elegida. Se ancla en el primer card, así que se dispara
      // recién cuando el feed ya renderizó al menos una fila.
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) CoachMarkService.showEmpresaTalentFeedTour(context);
      });
    });
    // ADENDA (Pedro, 29/8/2026, segunda vuelta): el fix anterior (pauseAll
    // en dispose) no alcanzaba porque esta pantalla vive dentro del
    // IndexedStack de main_navigation.dart — al cambiar de pestaña (ej. a
    // "Mi Perfil") este widget NUNCA se dispone, solo queda oculto. El
    // `visible` que se le pasa a TalentReelCard se calculaba leyendo
    // `currentMainTabNotifier.value` una sola vez en build, sin escucharlo,
    // así que quedaba pegado en `true` y el video seguía sonando de fondo
    // aunque main_navigation ya había llamado a pauseAll(). Ahora esta
    // pantalla escucha el notifier y se reconstruye cuando cambia la
    // pestaña, para que `screenVisible` (ver _pager) refleje la realidad.
    currentMainTabNotifier.addListener(_onMainTabChanged);
    paisCambiado.addListener(_alCambiarLugar);
  }

  void _onMainTabChanged() {
    if (widget.embedded && mounted) setState(() {});
  }

  /// Cambió la ubicación del feed (GPS o ciudad elegida): el talento se
  /// vuelve a ordenar desde ahí, primero lo cercano.
  void _alCambiarLugar() {
    if (!mounted) return;
    ref.read(feedProvider.notifier).refreshFeed('empresa');
  }

  @override
  void dispose() {
    currentMainTabNotifier.removeListener(_onMainTabChanged);
    paisCambiado.removeListener(_alCambiarLugar);
    _pageController.dispose();
    // Bug real (Pedro, 29/8/2026): "se filtra el sonido del feed" — al salir
    // de esta pantalla el video que estaba activo seguía sonando de fondo.
    // Causa: TalentReelCard NO dispone los controllers precargados (son del
    // VideoPreloadManager, se reutilizan entre cards) y esta pantalla nunca
    // llamaba a pauseAll() al salir — el mismo patrón que sí tiene
    // home_feed_screen.dart (el feed de Candidato) en su propio dispose().
    VideoPreloadManager.instance.pauseAll();
    super.dispose();
  }

  // ── Vacantes y Match ──────────────────────────────────────────────────────

  Future<void> _loadJobs() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loadingJobs = false);
      return;
    }

    try {
      final res = await Supabase.instance.client
          .from('jobs')
          .select('id, title, location, salary_range, tags, is_active')
          .eq('company_id', uid)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _jobs = List<Map<String, dynamic>>.from(res);
        _loadingJobs = false;
      });
      // Arranca con la primera vacante elegida (pedido de Pedro, 26/11/2026),
      // así el match aparece de entrada. Si esa vacante todavía no tiene
      // candidatos compatibles, se vuelve al talento general para que el
      // feed no quede vacío.
      if (_selectedJobId == null && _jobs.isNotEmpty) {
        final primera = _jobs.first['id']?.toString();
        if (primera != null) {
          await _selectJob(primera);
          if (mounted && _selectedJobId == primera && _jobMatches.isEmpty) {
            await _selectJob(null);
          }
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loadingJobs = false);
    }
  }

  /// El Match de Empresa es candidato ↔ vacante. Sin vacante no hay porcentaje.
  Future<void> _selectJob(String? jobId) async {
    if (!mounted) return;
    setState(() {
      _selectedJobId = jobId;
      _loadingMatches = jobId != null;
      _jobMatches = [];
      _currentPage = 0;
    });
    if (jobId == null) return;

    final rows = await AIMatchService.instance.getCandidatesForJob(
      jobId,
      limit: 30,
    );
    if (!mounted) return;
    setState(() {
      _jobMatches = rows;
      _loadingMatches = false;
    });
    if (_pageController.hasClients) _pageController.jumpToPage(0);
    _primeVideoPreload(_activeRows());
  }

  Future<void> _openJobSelector() async {
    if (_jobs.isEmpty) {
      await Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => const EmpresaPublicarVacanteScreen()),
      );
      await _loadJobs();
      return;
    }

    // 2/12/2026: hoja propia con la vacante elegida tildada, el lugar de
    // cada una y scroll si son muchas (antes era una lista gris larguísima).
    const sinVacante = '__ninguna__';
    final elegido = await showMpMenu<String>(
      context,
      title: tr('¿Contra qué vacante comparamos?'),
      message: tr('El Match IA se calcula siempre contra una vacante concreta.'),
      cancelLabel: tr('Cancelar'),
      items: [
        MpMenuItem(
          label: tr('Ver talento sin comparar vacante'),
          value: sinVacante,
          icon: CupertinoIcons.person_3,
          selected: _selectedJobId == null,
        ),
        for (final job in _jobs)
          MpMenuItem(
            label: job['title']?.toString() ?? tr('Vacante'),
            detail: (job['location']?.toString().trim().isNotEmpty ?? false)
                ? job['location'].toString()
                : null,
            value: job['id']?.toString() ?? '',
            icon: CupertinoIcons.briefcase,
            selected: job['id']?.toString() == _selectedJobId,
          ),
      ],
    );
    if (elegido == null || !mounted) return;
    _selectJob(elegido == sinVacante ? null : elegido);
  }

  Map<String, dynamic>? _selectedJob() {
    if (_selectedJobId == null) return null;
    for (final job in _jobs) {
      if (job['id']?.toString() == _selectedJobId) return job;
    }
    return null;
  }

  String? _selectedJobTitle() => _selectedJob()?['title']?.toString();

  /// Línea de contexto de la vacante ("Remoto · Buenos Aires"), con los campos
  /// que realmente existen en `jobs`. Sin datos no se muestra nada.
  String? _selectedJobMeta() {
    final job = _selectedJob();
    if (job == null) return null;
    final parts = <String>[];
    final location = job['location']?.toString();
    final salary = job['salary_range']?.toString();
    if (location != null && location.isNotEmpty) parts.add(location);
    if (salary != null && salary.isNotEmpty) parts.add(salary);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  // ── Filas del feed ────────────────────────────────────────────────────────

  /// Sólo candidatos con video: el feed es video-first, una fila sin pitch no
  /// tiene nada que mostrar.
  List<Map<String, dynamic>> _candidatesWithVideo() {
    return ref
        .read(feedProvider)
        .items
        .where((row) {
          final type = row['account_type']?.toString().toLowerCase() ?? '';
          final video = row['video_url']?.toString() ?? '';
          final isCandidate = type == 'candidato' ||
              type.startsWith('confidenc') ||
              type == 'stealth';
          final blocked =
              BlockUserService.instance.isBlocked(row['id']?.toString() ?? '');
          return isCandidate && video.isNotEmpty && !blocked;
        })
        .toList();
  }

  List<Map<String, dynamic>> _activeRows() {
    if (_tab == 0 && _selectedJobId != null && _jobMatches.isNotEmpty) {
      return _jobMatches;
    }
    return _candidatesWithVideo();
  }

  void _primeVideoPreload(List<Map<String, dynamic>> rows) {
    VideoPreloadManager.instance.updateFeedUrls(
      rows
          .map((row) => row['video_url']?.toString() ?? '')
          .where((url) => url.isNotEmpty)
          .toList(),
    );
  }

  int? _matchFor(List<Map<String, dynamic>> rows, int index) {
    if (_selectedJobId == null || rows.isEmpty) return null;
    if (index < 0 || index >= rows.length) return null;
    return (rows[index]['match_percentage'] as num?)?.round();
  }

  /// Nombre a mostrar al denunciar o bloquear: los confidenciales no
  /// muestran el suyo.
  String _moderationName(Map<String, dynamic> row) {
    final type = row['account_type']?.toString().toLowerCase() ?? '';
    final name = row['name']?.toString().trim() ?? '';
    if (type.startsWith('confidenc') || type == 'stealth' || name.isEmpty) {
      return tr('este candidato');
    }
    return name;
  }

  /// Después de bloquear: la persona desaparece del feed y se queda en la
  /// misma posición (o en la última si era la última).
  void _afterBlock() {
    setState(() {
      final total = _activeRows().length;
      if (_currentPage >= total) _currentPage = total == 0 ? 0 : total - 1;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(_currentPage);
    }
  }

  Future<void> _openMenu() async {
    final rows = _activeRows();
    final current = rows.isNotEmpty && _currentPage < rows.length
        ? rows[_currentPage]
        : null;
    final currentId = current?['id']?.toString() ?? '';
    // 2/12/2026: hoja propia con íconos; las acciones de moderación van
    // separadas y en rojo.
    final accion = await showMpMenu<String>(
      context,
      title: tr('Opciones'),
      cancelLabel: tr('Cancelar'),
      items: [
        MpMenuItem(
          label: _selectedJobId == null
              ? tr('Elegir vacante para el Match')
              : tr('Cambiar vacante del Match'),
          detail: _selectedJobTitle(),
          value: 'vacante',
          icon: CupertinoIcons.scope,
        ),
        MpMenuItem(
          label: tr('Ver mis candidatos'),
          value: 'candidatos',
          icon: CupertinoIcons.person_2,
        ),
        MpMenuItem(
          label: tr('Actualizar feed'),
          value: 'actualizar',
          icon: CupertinoIcons.arrow_clockwise,
        ),
        if (current != null) ...[
          MpMenuItem(
            label: tr('Denunciar este video'),
            value: 'denunciar',
            icon: CupertinoIcons.flag,
            destructive: true,
          ),
          MpMenuItem(
            label: tr('Bloquear a este candidato'),
            value: 'bloquear',
            icon: CupertinoIcons.nosign,
            destructive: true,
          ),
        ],
      ],
    );
    if (accion == null || !mounted) return;
    switch (accion) {
      case 'vacante':
        await _openJobSelector();
      case 'candidatos':
        // A la pestaña Candidatos de la barra, no a una copia suelta.
        empresaProcesoPestanaNotifier.value = 1;
        requestEmpresaTabNotifier.value = 1;
      case 'actualizar':
        ref.read(feedProvider.notifier).refreshFeed('empresa');
      case 'denunciar':
        showReportSheet(context, userId: currentId, contentType: 'video');
      case 'bloquear':
        final ok = await confirmAndBlock(
          context,
          userId: currentId,
          displayName: _moderationName(current!),
        );
        if (ok && mounted) _afterBlock();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Se observa el feed para reconstruir cuando llegan filas nuevas.
    final feedState = ref.watch(feedProvider);
    final rows = _activeRows();
    final wide = mpIsWide(context);

    // FIX (Pedro, 30/8/2026): en "Para ti" (sin vacante elegida) esta
    // pantalla mostraba el estado vacío ("Todavía no hay talento con video
    // pitch") ANTES de que terminara de llegar el feed general, porque acá
    // sólo se esperaba _loadingJobs/_loadingMatches — el propio
    // isInitialLoading de feedProvider (que puede tardar varios segundos:
    // resuelve el usuario actual y reintenta hasta 3 veces) no se
    // consultaba. Como _activeRows() cae en _candidatesWithVideo() cuando
    // no hay vacante elegida, mientras el feed seguía cargando `rows` daba
    // vacío igual y se pintaba el estado vacío antes de tiempo.
    final showingGeneralFeed = _selectedJobId == null;
    final loading = _loadingJobs ||
        _loadingMatches ||
        (showingGeneralFeed && feedState.isInitialLoading);

    final feed = MpSurface(
      style: MpSurfaceStyle.dark,
      child: ColoredBox(
        color: MpTokens.darkBg,
        child: Stack(
          children: [
            if (loading)
              const Center(
                child: CupertinoActivityIndicator(
                  radius: 15,
                  color: Color(0xFFFFFFFF),
                ),
              )
            else if (rows.isEmpty)
              _empty()
            else
              _pager(rows),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(bottom: false, child: _topBar()),
            ),
          ],
        ),
      ),
    );

    if (!wide) return feed;

    // ── Escritorio (muestra aprobada 26/11/2026) ──
    // Cuatro columnas: "Tu vacante" con la lista de vacantes y accesos a
    // Guardados / Buscar con IA, el video, flechas grandes para pasar de
    // candidato y la ficha del candidato con borde marcado.
    final hasPrev = !loading && rows.isNotEmpty && _currentPage > 0;
    final hasNext =
        !loading && rows.isNotEmpty && _currentPage < rows.length - 1;
    final current = !loading && rows.isNotEmpty && _currentPage < rows.length
        ? rows[_currentPage]
        : null;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _goTo(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _goTo(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _goTo(1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _goTo(-1),
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              MpTokens.screenPadding, 0, MpTokens.screenPadding, 16),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _deskToolbar(),
            const SizedBox(height: 20),
            // Historias de candidatos arriba del video, como Instagram
            // (8/12/2026, Pedro): en la columna izquierda no se veían.
            LayoutBuilder(
              builder: (context, c) => Padding(
                padding: EdgeInsets.only(
                    left: c.maxWidth >= 1180 ? 280 : 0, bottom: 18),
                child: const HistoriasFila(tamano: 64),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final videoWidth = (constraints.maxHeight * 9 / 16)
                      .clamp(280.0, 380.0)
                      .toDouble();
                  final showSide = constraints.maxWidth >= 1180;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showSide) ...[
                        SizedBox(width: 260, child: _deskSide()),
                        const SizedBox(width: 20),
                      ],
                      SizedBox(
                        width: videoWidth,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: MpSurface(
                            style: MpSurfaceStyle.dark,
                            child: ColoredBox(
                              color: const Color(0xFF13203A),
                              child: loading
                                  ? const Center(
                                      child: CupertinoActivityIndicator(
                                        radius: 15,
                                        color: Color(0xFFFFFFFF),
                                      ),
                                    )
                                  : rows.isEmpty
                                      ? _empty()
                                      : _pager(rows, overlay: false),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      SizedBox(
                        width: 64,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _stepButton(
                              icon: CupertinoIcons.arrow_up,
                              label: tr('Candidato anterior'),
                              enabled: hasPrev,
                              onTap: () => _goTo(-1),
                            ),
                            const SizedBox(height: 14),
                            if (rows.isNotEmpty && !loading) ...[
                              Text(
                                '${_currentPage + 1}',
                                style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 22.5,
                                  height: 1,
                                  color: MpTokens.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tr('de {1}', {'1': rows.length}),
                                style: MpTokens.caption.copyWith(
                                  color: MpTokens.lightTextSecondary,
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            _stepButton(
                              icon: CupertinoIcons.arrow_down,
                              label: tr('Candidato siguiente'),
                              enabled: hasNext,
                              primary: true,
                              onTap: () => _goTo(1),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '↑ ↓\n${tr('teclado')}',
                              textAlign: TextAlign.center,
                              style: MpTokens.caption.copyWith(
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
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: current == null
                                ? const SizedBox.shrink()
                                : TalentCandidatePanel(
                                    key: ValueKey(current['id']),
                                    candidate: NexUser.fromJson(current),
                                    position: _currentPage + 1,
                                    total: rows.length,
                                    selectedJobTitle: _selectedJobTitle(),
                                    matchPercentage:
                                        _matchFor(rows, _currentPage),
                                    jobTags: _selectedJobTags(),
                                    onSelectJob: _openJobSelector,
                                    onMore: _openMenu,
                                  ),
                          ),
                        ),
                      ),
                    ],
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

  List<String> _selectedJobTags() {
    final raw = _selectedJob()?['tags'];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .replaceAll(RegExp(r'[{}\[\]"]'), '')
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// Columna izquierda: "Tu vacante" (radio) y accesos rápidos.
  Widget _deskSide() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: cmEmpresaFeedMatchKey,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: MpTokens.lightCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: MpTokens.lightBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr('Tu vacante'),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 20.5,
                      height: 1.1,
                      color: MpTokens.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('Elegí con qué vacante comparar a cada candidato. Así ves cuánto encaja y por qué.'),
                    style: MpTokens.caption.copyWith(
                      fontSize: 13,
                      height: 1.45,
                      color: MpTokens.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_loadingJobs)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: CupertinoActivityIndicator(),
                    )
                  else if (_jobs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: MpButton(
                        label: tr('Publicar vacante'),
                        icon: CupertinoIcons.add,
                        size: MpButtonSize.small,
                        expand: true,
                        onPressed: _openJobSelector,
                      ),
                    )
                  else ...[
                    for (final job in _jobs.take(6)) _jobRadio(job),
                    if (_selectedJobId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: MpButton(
                          label: tr('Ver sin comparar'),
                          variant: MpButtonVariant.ghost,
                          size: MpButtonSize.small,
                          onPressed: () => _selectJob(null),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            decoration: BoxDecoration(
              color: MpTokens.lightCard,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: MpTokens.lightBorder),
            ),
            child: Column(
              children: [
                _sideLink(
                  icon: CupertinoIcons.bookmark,
                  soft: const Color(0xFFFFF4D6),
                  color: const Color(0xFF7A5300),
                  label: tr('Guardados'),
                  action: tr('Ver'),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                        builder: (_) => const EmpresaGuardadosScreen()),
                  ),
                ),
                const SizedBox(
                  height: 1,
                  child: ColoredBox(color: Color(0xFFEEF0F3)),
                ),
                _sideLink(
                  icon: CupertinoIcons.sparkles,
                  soft: const Color(0xFFE8F0FF),
                  color: MpTokens.primary,
                  label: tr('Buscar con IA'),
                  action: tr('Abrir'),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                        builder: (_) => const EmpresaBusquedaScreen()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _jobRadio(Map<String, dynamic> job) {
    final id = job['id']?.toString();
    final on = id != null && id == _selectedJobId;
    final location = (job['location'] ?? '').toString().trim();
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectJob(on ? null : id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: on ? const Color(0xFFFFF4D6) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: MpTokens.ink, width: 1.5),
                  ),
                  child: on
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: MpTokens.ink,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job['title']?.toString() ?? tr('Vacante'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.bodyStrong.copyWith(
                          fontSize: 14,
                          color: MpTokens.ink,
                        ),
                      ),
                      if (location.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MpTokens.caption.copyWith(
                            color: MpTokens.lightTextSecondary,
                          ),
                        ),
                      ],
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

  Widget _sideLink({
    required IconData icon,
    required Color soft,
    required Color color,
    required String label,
    required String action,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: soft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: MpTokens.bodyStrong.copyWith(
                    fontSize: 14,
                    color: MpTokens.ink,
                  ),
                ),
              ),
              Text(
                '$action →',
                style: MpTokens.caption.copyWith(
                  color: MpTokens.lightTextTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Barra de herramientas del feed en escritorio: vista, sonido y menú.
  Widget _deskToolbar() {
    return Row(
      children: [
        SizedBox(
          width: 340,
          child: MpSegmentedFilter(
            options: [
              MpFilterOption(tr('Para vos')),
              MpFilterOption(tr('Explorar')),
              MpFilterOption(tr('Mapa')),
            ],
            selectedIndex: _tab.clamp(0, 1),
            onChanged: (i) {
              if (i == 2) {
                Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const EmpresaMapaScreen()),
                );
                return;
              }
              if (_tab == i) return;
              setState(() {
                _tab = i;
                _currentPage = 0;
                _chromeVisible = true;
              });
              if (_pageController.hasClients) _pageController.jumpToPage(0);
              _primeVideoPreload(_activeRows().take(4).toList());
            },
          ),
        ),
        const SizedBox(width: MpTokens.space12),
        _lugarPill(claro: true),
        const Spacer(),
        MpButton(
          label: _muted ? tr('Activar sonido') : tr('Silenciar'),
          icon: _muted
              ? CupertinoIcons.volume_off
              : CupertinoIcons.volume_up,
          variant: MpButtonVariant.outline,
          size: MpButtonSize.small,
          onPressed: () => setState(() => _muted = !_muted),
        ),
        const SizedBox(width: MpTokens.space8),
        MpButton(
          label: tr('Opciones'),
          icon: CupertinoIcons.ellipsis,
          variant: MpButtonVariant.outline,
          size: MpButtonSize.small,
          onPressed: _openMenu,
        ),
      ],
    );
  }

  /// Avanza (+1) o retrocede (-1) un candidato. Lo usan las flechas de
  /// escritorio y el teclado.
  void _goTo(int delta) {
    if (!_pageController.hasClients) return;
    final total = _activeRows().length;
    final target = _currentPage + delta;
    if (target < 0 || target >= total) return;
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Flecha grande redonda. La de "siguiente" va en negro con sombra azul.
  Widget _stepButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: AnimatedOpacity(
            opacity: enabled ? 1 : 0.3,
            duration: const Duration(milliseconds: 150),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: primary ? MpTokens.ink : MpTokens.lightCard,
                shape: BoxShape.circle,
                border: Border.all(color: MpTokens.ink, width: 1.5),
                boxShadow: primary
                    ? const [
                        BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6)),
                      ]
                    : const [],
              ),
              child: Icon(
                icon,
                size: 22,
                color: primary ? const Color(0xFFFFFFFF) : MpTokens.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pager(List<Map<String, dynamic>> rows, {bool overlay = true}) {
    final visible = widget.embedded
        ? currentMainTabNotifier.value == 0
        : true;

    return PageView.builder(
      controller: _pageController,
      // Swipe arriba = siguiente candidato, swipe abajo = anterior.
      scrollDirection: Axis.vertical,
      itemCount: rows.length,
      onPageChanged: (index) {
        setState(() {
          _currentPage = index;
          _chromeVisible = true;
        });
        // Se precargan los próximos para que el siguiente arranque sin espera.
        _primeVideoPreload(rows.skip(index).take(4).toList());
      },
      itemBuilder: (context, index) {
        return TalentReelCard(
          key: ValueKey(rows[index]['id'] ?? index),
          candidate: NexUser.fromJson(rows[index]),
          isActive: index == _currentPage,
          screenVisible: visible,
          muted: _muted,
          isFirstCard: index == 0,
          showOverlay: overlay,
          selectedJobTitle: _selectedJobTitle(),
          selectedJobMeta: _selectedJobMeta(),
          matchPercentage: _matchFor(rows, index),
          onSelectJob: _openJobSelector,
          onToggleMute: () => setState(() => _muted = !_muted),
          extraArriba: _historiasVisibles ? 90 : 0,
          onChromeVisibleChanged: (visible) {
            if (index == _currentPage && mounted) {
              setState(() => _chromeVisible = visible);
            }
          },
        );
      },
    );
  }

  /// Barra superior del feed limpio (nov 2026): pestañas a la izquierda,
  /// píldora de vacante y menú a la derecha. El sonido se maneja tocando el
  /// video y la flecha de volver sólo aparece si se entró desde otra pantalla.
  Widget _topBar() {
    final canPop = !widget.embedded && Navigator.of(context).canPop();
    // Sin candidatos (vacío o cargando) la barra no se oculta nunca.
    final show = _chromeVisible || _activeRows().isEmpty;
    final angosto = MediaQuery.sizeOf(context).width < 480;

    return IgnorePointer(
      ignoring: !show,
      child: AnimatedOpacity(
        opacity: show ? 1 : 0.0,
        duration: const Duration(milliseconds: 350),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MpTokens.space16,
            MpTokens.space8,
            MpTokens.space8,
            MpTokens.space8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
          Row(
            children: [
              if (canPop) ...[
                _plainIcon(
                  CupertinoIcons.chevron_back,
                  () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: MpTokens.space8),
              ],
              _tabLabel(tr('Para vos'), 0),
              const SizedBox(width: MpTokens.space16),
              _tabLabel(tr('Explorar'), 1),
              const SizedBox(width: MpTokens.space16),
              // El Mapa dejó la barra de abajo (navegación nueva, nov 2026):
              // es otra forma de ver talento, así que vive junto a las
              // pestañas del feed.
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const EmpresaMapaScreen()),
                ),
                behavior: HitTestBehavior.opaque,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('Mapa'),
                      style: MpTokens.bodyStrong.copyWith(
                        color: const Color(0x99FFFFFF),
                        fontWeight: FontWeight.w600,
                        shadows: const [
                          Shadow(color: Color(0x73000000), blurRadius: 8),
                        ],
                      ),
                    ),
                    // Mismo alto que las pestañas (texto + raya de 2.5).
                    const SizedBox(height: 7.5),
                  ],
                ),
              ),
              const Spacer(),
              if (!angosto) ...[
                _lugarPill(),
                const SizedBox(width: MpTokens.space8),
                _jobPill(),
                const SizedBox(width: MpTokens.space4),
              ],
              _plainIcon(CupertinoIcons.ellipsis, _openMenu),
            ],
          ),
              // Celular (28/11/2026): en una sola fila la píldora de vacante
              // quedaba apretada contra las pestañas; va en su propia fila.
              if (angosto) ...[
                const SizedBox(height: MpTokens.space8),
                Row(
                  children: [
                    Flexible(child: _jobPill()),
                    const SizedBox(width: MpTokens.space8),
                    Flexible(child: _lugarPill()),
                  ],
                ),
              ],
              // Historias de candidatos, sólo en el celular (en la compu van
              // arriba del video). Siempre visible, como Instagram.
              if (!mpIsWide(context))
                Padding(
                  padding: const EdgeInsets.only(top: MpTokens.space12),
                  child: HistoriasFila(
                    sobreVideo: true,
                    ocultarSiVacia: true,
                    tamano: 52,
                    alCambiarVisible: (v) {
                      if (mounted && v != _historiasVisibles) {
                        setState(() => _historiasVisibles = v);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// "📍 Asunción ▾": desde dónde se ordena el talento, como Tinder. Por
  /// defecto el GPS; tocando se elige otra ciudad (Passport).
  Widget _lugarPill({bool claro = false}) {
    return ValueListenableBuilder<LugarFeed?>(
      valueListenable: PaisService.instance.lugar,
      builder: (context, lugar, _) {
        final viajando = PaisService.instance.passport != null;
        final texto =
            lugar == null ? tr('Mi ubicación') : lugar.nombre.split(',').first;
        return GestureDetector(
          onTap: () => PaisService.instance.elegirLugar(context),
          behavior: HitTestBehavior.opaque,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 190),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            // Sobre el video, sólo texto con sombra (modelo D).
            decoration: claro
                ? BoxDecoration(
                    color: viajando
                        ? const Color(0xFFEDE7FF)
                        : const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(MpTokens.radiusPill),
                    border: Border.all(color: MpTokens.lightBorder),
                  )
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (claro || viajando) ...[
                  Icon(
                    viajando
                        ? CupertinoIcons.airplane
                        : CupertinoIcons.location_solid,
                    size: 13,
                    color: claro ? MpTokens.primary : const Color(0xFFFFFFFF),
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.micro.copyWith(
                      color: claro
                          ? const Color(0xFF0B1220)
                          : const Color(0xFFFFFFFF),
                      fontSize: claro ? 13 : 14.5,
                      fontWeight: FontWeight.w700,
                      shadows: claro ? null : _sombraTexto,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(CupertinoIcons.chevron_down,
                    size: 11,
                    color: claro
                        ? const Color(0xFF0B1220)
                        : const Color(0xFFFFFFFF)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Píldora "Vacante: elegir ▾" — reemplaza a la tarjeta grande de vacante
  /// que tapaba el video. Con vacante elegida muestra su título.
  Widget _jobPill() {
    final title = _selectedJobTitle();

    return KeyedSubtree(
      key: cmEmpresaFeedMatchKey,
      child: GestureDetector(
        onTap: _openJobSelector,
        behavior: HitTestBehavior.opaque,
        child: Container(
          // Boceto 43: píldora blanca con texto tinta.
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width < 480 ? 260 : 170,
          ),
          // Modelo D (8/12/2026): sobre el video, texto suelto con sombra.
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                title == null
                    ? CupertinoIcons.sparkles
                    : CupertinoIcons.briefcase_fill,
                size: 14,
                color: const Color(0xFFFFFFFF),
                shadows: _sombraTexto,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  title ?? tr('Elegir vacante'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MpTokens.micro.copyWith(
                    color: const Color(0xFFFFFFFF),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    shadows: _sombraTexto,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              const Icon(
                CupertinoIcons.chevron_down,
                size: 11,
                color: Color(0xFFFFFFFF),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _plainIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Icon(
          icon,
          size: 22,
          color: const Color(0xFFFFFFFF),
          shadows: const [
            Shadow(color: Color(0x73000000), blurRadius: 8),
          ],
        ),
      ),
    );
  }

  Widget _tabLabel(String label, int index) {
    final active = _tab == index;

    return GestureDetector(
      onTap: () {
        if (_tab == index) return;
        setState(() {
          _tab = index;
          _currentPage = 0;
          _chromeVisible = true;
        });
        if (_pageController.hasClients) _pageController.jumpToPage(0);
        _primeVideoPreload(_activeRows().take(4).toList());
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: MpTokens.bodyStrong.copyWith(
              color: active ? const Color(0xFFFFFFFF) : const Color(0x99FFFFFF),
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
              shadows: const [
                Shadow(color: Color(0x73000000), blurRadius: 8),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 2.5,
            width: 26,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFFFFFFFF)
                  : const Color(0x00000000),
              borderRadius: BorderRadius.circular(MpTokens.radiusPill),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    final job = _selectedJobId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MpEmptyState(
          icon: CupertinoIcons.videocam,
          title: job != null
              ? tr('Sin candidatos para esta vacante')
              : tr('Todavía no hay talento con video'),
          message: job != null
              ? tr('Todavía no hay candidatos con video que coincidan. Compartí la vacante: tiene su propia página pública y se puede encontrar en Google.')
              : tr('Cuando los candidatos suban su video los vas a descubrir acá.'),
          actionLabel: _jobs.isEmpty
              ? tr('Publicar vacante')
              : (job != null ? tr('Compartir vacante') : tr('Elegir otra vacante')),
          onAction: _jobs.isEmpty
              ? () => Navigator.of(context).push(
                    CupertinoPageRoute(builder: (_) => const EmpresaPublicarVacanteScreen()),
                  )
              : (job != null ? () => _compartirVacante(job) : _openJobSelector),
        ),
        if (job != null)
          CupertinoButton(
            onPressed: _openJobSelector,
            child: Text(tr('Elegir otra vacante')),
          ),
      ],
    );
  }

  /// Link público de la vacante (mploya.ai/empleos/<id>, con datos para Google).
  Future<void> _compartirVacante(String jobId) async {
    final url = 'https://mploya.ai/empleos/$jobId';
    try {
      await Share.share(tr('Estamos buscando gente. Postulate con tu video en Mploya: {1}', {'1': url}));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
    }
  }
}
