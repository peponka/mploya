import '../../widgets/bienvenida/bienvenida.dart' show PrimerosPasosCard;
import 'package:flutter/cupertino.dart';
import '../../widgets/ds/mp_nav.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import 'headhunter_publish_job_screen.dart';
import 'headhunter_talent_pool_screen.dart';
import '../../services/my_profile_service.dart';
import 'headhunter_analytics_screen.dart';
import 'headhunter_interviews_screen.dart';
import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart'
    show requestEmpresaTabNotifier, currentMainTabNotifier;
import '../../services/headhunter_searches_service.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';
import 'headhunter_analytics_data.dart';
import 'headhunter_busqueda_detalle_screen.dart';
import 'headhunter_client_form_screen.dart';
import 'headhunter_plan_screen.dart';

/// Dashboard de Headhunter.
///
/// RECONSTRUIDO contra `headhunter dashboard.png`, primera pantalla migrada
/// al sistema de diseño (18/8/2026) — el resto de las 8 pantallas medianas
/// de Headhunter deberían copiar este mismo patrón en vez de remapear
/// widget por widget:
///
///   · Banda hero          → [MpHeroBand] + [MpHeroMetric] (violeta,
///     `MpTokens.heroGradient`, ya trae el degradado y los divisores).
///   · Grilla de stats      → [MpStatTile] (ícono + número grande + label +
///     enlace opcional). Este widget ya estaba documentado contra ESTE
///     mockup antes de este cambio (ver el doc-comment de la clase).
///   · Encabezado de sección → [MpSectionHeader].
///   · Lista de vacantes    → [MpRowGroup] de [MpListRow] (leading
///     [MpIconTile], sin chevron: no hay pantalla de detalle de vacante
///     para Headhunter todavía).
///   · Estado vacío inline  → tarjeta compacta ([MpCard] + [MpIconTile]
///     circular + texto), NO [MpEmptyState] (ese widget es para vacíos de
///     pantalla completa; acá es un bloque más dentro de una lista).
///
/// DIFERENCIAS DELIBERADAS CONTRA EL MOCKUP (dato real no alcanza, no se
/// inventa — misma regla que Empresa):
///   · El mockup muestra 6 tarjetas en la grilla ("Clientes activos",
///     "Shortlists enviadas", etc.). Se dibujan 3: Vacantes publicadas,
///     Entrevistas, Colocaciones (con enlace a Analytics, agregado el
///     19/8 cuando se construyó `headhunter_analytics_screen.dart`). Las
///     otras 3 dependen de conceptos que no tienen una cifra propia
///     todavía — "Shortlists enviadas" existe como feature pero no como
///     conteo agregado en el dashboard, y un conteo de "candidatos en
///     proceso" DISTINTO de "candidatos presentados" sería el mismo dato
///     real, `_applications.length`, así que se muestra una sola vez, en
///     la banda hero, y no se duplica en la grilla con otra etiqueta. Un
///     test existente (`dashboard muestra sólo conteos derivados`) frenó
///     exactamente ese intento la primera vez).
///   · Los deltas ("+2 vs. semana pasada") del mockup no se muestran: no
///     hay dato de período anterior sin agregar una consulta nueva, y este
///     cambio es sólo visual.
///   · El selector de rango de fechas ("12 – 18 May, 2025") del mockup no
///     se implementó: no filtra nada hoy en el equivalente de Empresa
///     tampoco (ver `_pickPeriod` en `empresa_dashboard_screen.dart`, es
///     cosmético) y agregarlo acá sería UI nueva sin dato real detrás.
///   · "Entrevistas" quedó con enlace ("Ver agenda") porque apunta a una
///     pantalla de Headhunter que ya existe — mismo patrón que los KPI de
///     `empresa_dashboard_screen.dart`. "Vacantes publicadas" quedó sin
///     enlace: no hay una pantalla de "mis vacantes" propia de Headhunter
///     todavía.
class HeadhunterDashboardData {
  const HeadhunterDashboardData({
    this.name = '',
    this.jobs = const [],
    this.applications = const [],
    this.interviews = const [],
  });

  final String name;
  final List<Map<String, dynamic>> jobs;
  final List<Map<String, dynamic>> applications;
  final List<Map<String, dynamic>> interviews;
}

class HeadhunterDashboardScreen extends StatefulWidget {
  const HeadhunterDashboardScreen({super.key, this.previewData});

  final HeadhunterDashboardData? previewData;

  @override
  State<HeadhunterDashboardScreen> createState() =>
      _HeadhunterDashboardScreenState();
}

class _HeadhunterDashboardScreenState extends State<HeadhunterDashboardScreen> {
  bool _loading = true;
  String _name = '';
  List<Map<String, dynamic>> _jobs = const [];
  List<Map<String, dynamic>> _applications = const [];
  List<Map<String, dynamic>> _interviews = const [];

  @override
  void initState() {
    super.initState();
    final preview = widget.previewData;
    if (preview != null) {
      _assign(preview);
      _loading = false;
    } else {
      _load();
      // Al volver a esta pestaña se recarga: antes, después de publicar una
      // búsqueda, el panel seguía en 0 hasta recargar la página.
      currentMainTabNotifier.addListener(_alVolver);
      busquedasHeadhunterCambiaron.addListener(_load);
    }
  }

  void _alVolver() {
    if (currentMainTabNotifier.value == 6 && mounted) _load();
  }

  @override
  void dispose() {
    currentMainTabNotifier.removeListener(_alVolver);
    busquedasHeadhunterCambiaron.removeListener(_load);
    super.dispose();
  }

  void _assign(HeadhunterDashboardData data) {
    _name = data.name;
    _jobs = data.jobs;
    _applications = data.applications;
    _interviews = data.interviews;
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    // Cada consulta tiene tope de tiempo y la que falla no frena a las demás:
    // antes, si una se colgaba, el Panel quedaba cargando para siempre
    // (informe del 1/12/2026).
    const tope = Duration(seconds: 12);
    Future<List<Map<String, dynamic>>> filas(Future<dynamic> f, String que) async {
      try {
        return List<Map<String, dynamic>>.from(await f.timeout(tope) as List);
      } catch (e) {
        debugPrint('Headhunter dashboard · $que: $e');
        return <Map<String, dynamic>>[];
      }
    }

    try {
      Map<String, dynamic>? me;
      try {
        me = await loadMyProfile(client: db).timeout(tope);
      } catch (e) {
        debugPrint('Headhunter dashboard · perfil: $e');
      }
      final jobs = await filas(
        db
            .from('jobs')
            .select('id, title, search_status, created_at')
            .eq('company_id', uid)
            .order('created_at', ascending: false),
        'búsquedas',
      );
      final ids = jobs.map((row) => row['id'].toString()).toList();
      final applications = ids.isEmpty
          ? <Map<String, dynamic>>[]
          : await filas(
              db
                  .from('job_applications')
                  .select('job_id, status')
                  .inFilter('job_id', ids),
              'postulaciones',
            );
      final interviews = ids.isEmpty
          ? <Map<String, dynamic>>[]
          : await filas(
              db
                  .from('interviews')
                  .select('id, job_id, status')
                  .inFilter('job_id', ids),
              'entrevistas',
            );
      if (!mounted) return;
      setState(() {
        _assign(
          HeadhunterDashboardData(
            name: me?['name']?.toString() ?? '',
            jobs: jobs,
            applications: applications,
            interviews: interviews,
          ),
        );
        _loading = false;
      });
      _cargarDesk();
    } catch (error) {
      debugPrint('Headhunter dashboard: $error');
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _hired => _applications.where((row) {
    final status = row['status']?.toString().toLowerCase();
    return status == 'hired' || status == 'accepted';
  }).length;

  /// Búsquedas abiertas. `jobs.search_status` es la columna real (migración
  /// 042; no existe `jobs.status`, y `is_active`/`paused_at` no alcanzan
  /// para distinguir Abierta/En proceso/En pausa/Cerrada).
  int get _activeJobs =>
      _jobs.where((row) => row['search_status'] == 'abierta').length;

  void _push(Widget screen) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  List<Map<String, dynamic>> _busquedasDesk = const [];
  double _cobrado = 0;
  double _pendiente = 0;
  bool _hayColocaciones = false;

  Future<void> _cargarDesk() async {
    if (widget.previewData != null) return;
    try {
      final b = await listHeadhunterSearches()
          .timeout(const Duration(seconds: 12));
      if (mounted) setState(() => _busquedasDesk = b);
    } catch (e) {
      debugPrint('Panel headhunter · búsquedas: $e');
    }
    try {
      final a = await loadHeadhunterAnalytics()
          .timeout(const Duration(seconds: 12));
      if (mounted) {
        setState(() {
          _cobrado = a.comisionesCobradas;
          _pendiente = a.pendienteDeCobro;
          _hayColocaciones = a.placements.isNotEmpty;
        });
      }
    } catch (e) {
      debugPrint('Panel headhunter · comisiones: $e');
    }
  }

  void _irA(int tab) => requestEmpresaTabNotifier.value = tab;

  String _usd(double v) {
    final entero = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < entero.length; i++) {
      if (i > 0 && (entero.length - i) % 3 == 0) b.write('.');
      b.write(entero[i]);
    }
    return 'US\$${b.toString()}';
  }

  Widget _panelDesk() {
    final h = DateTime.now().hour;
    final saludo = h < 12
        ? tr('Buen día')
        : (h < 20 ? tr('Buenas tardes') : tr('Buenas noches'));
    final nombre = _name.trim().split(RegExp(r'\s+')).first;
    final entrevistasPorJob = <String, int>{};
    for (final it in _interviews) {
      final j = it['job_id']?.toString() ?? '';
      entrevistasPorJob[j] = (entrevistasPorJob[j] ?? 0) + 1;
    }
    final recientes = (_busquedasDesk.isNotEmpty ? _busquedasDesk : _jobs)
        .take(5)
        .toList();

    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Saludo y números ──
          Container(
            decoration: BoxDecoration(
              color: MpTokens.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(right: -40, top: -120, child: hhCarta(cpAmarillo, 0.24, w: 230, h: 250)),
                Positioned(right: 150, top: -140, child: hhCarta(cpVerde, -0.17, w: 190, h: 200)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(40, 34, 40, 34),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        nombre.isEmpty ? saludo : '$saludo, $nombre',
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 43,
                          height: 1,
                          letterSpacing: -1.2,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('Así vienen tus búsquedas hoy.'),
                        style: const TextStyle(fontSize: 17, color: Color(0xE6FFFFFF)),
                      ),
                      const SizedBox(height: 26),
                      Row(
                        children: [
                          for (final (i, d) in [
                            ('$_activeJobs', tr('búsquedas activas'),
                                tr('de {1} publicadas', {'1': _jobs.length}), cpAmarillo, null),
                            ('${_applications.length}', tr('candidatos presentados'),
                                tr('en todas tus búsquedas'), cpVerde, null),
                            ('${_interviews.length}', tr('entrevistas'),
                                tr('Ver agenda'), cpVioleta,
                                () => _push(const HeadhunterInterviewsScreen())),
                            ('$_hired', tr('colocaciones'),
                                tr('candidatos contratados'), const Color(0xFFFFFFFF),
                                () => _push(const HeadhunterAnalyticsScreen())),
                          ].indexed) ...[
                            if (i > 0) const SizedBox(width: 14),
                            Expanded(
                              child: hhNumero(d.$1, d.$2,
                                  fondo: d.$4, bajada: d.$3, poster: true, onTap: d.$5),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Primeros pasos de una cuenta nueva (3/12/2026).
          const PrimerosPasosCard(padding: EdgeInsets.only(top: 28)),
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Tus búsquedas ──
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(tr('Tus búsquedas'),
                                    style: const TextStyle(
                                        fontFamily: MpTokens.serif,
                                        fontSize: 24,
                                        color: cpInk)),
                              ),
                              cpPildora('${tr('Ver todas')} →', () => _irA(6), alto: 40),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (recientes.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Column(
                                children: [
                                  Text(tr('Todavía no publicaste vacantes'),
                                      style: const TextStyle(
                                          fontFamily: MpTokens.serif,
                                          fontSize: 20.5,
                                          color: cpInk)),
                                  const SizedBox(height: 12),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    cpPildora('+ ${tr('Publicar búsqueda')}',
                                        () => _push(const HeadhunterPublishJobScreen()),
                                        lleno: true),
                                  ]),
                                ],
                              ),
                            )
                          else
                            for (var i = 0; i < recientes.length; i++)
                              _filaBusqueda(recientes[i], i,
                                  entrevistasPorJob[recientes[i]['id']?.toString()] ?? 0),
                        ],
                      ),
                    ),
                    if (_hayColocaciones) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: cpTarjeta(radio: 22),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Tus comisiones'),
                                      style: const TextStyle(
                                          fontFamily: MpTokens.serif,
                                          fontSize: 24,
                                          color: cpInk)),
                                  Text(tr('De las colocaciones que cargaste'),
                                      style: const TextStyle(
                                          fontSize: 13.5, color: Color(0xFF6B7585))),
                                ],
                              ),
                            ),
                            hhNumero(_usd(_cobrado), tr('Cobrado'),
                                fondo: const Color(0xFFDDF6EA)),
                            const SizedBox(width: 12),
                            hhNumero(_usd(_pendiente), tr('Pendiente de cobro'),
                                fondo: const Color(0xFFFFF4D6)),
                            const SizedBox(width: 16),
                            cpPildora('${tr('Ver métricas')} →',
                                () => _push(const HeadhunterAnalyticsScreen()),
                                alto: 42),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HhTarjetaPlan(onVer: () => _push(const HeadhunterPlanScreen())),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(tr('Atajos'),
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
                          const SizedBox(height: 14),
                          GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 1.35,
                            children: [
                              _atajo('➕', tr('Publicar búsqueda'), const Color(0xFFFFF4D6),
                                  () => _push(const HeadhunterPublishJobScreen())),
                              _atajo('📅', tr('Ver agenda'), const Color(0xFFEDE7FF),
                                  () => _push(const HeadhunterInterviewsScreen())),
                              _atajo('📊', tr('Ver métricas'), const Color(0xFFDDF6EA),
                                  () => _push(const HeadhunterAnalyticsScreen())),
                              _atajo('👥', tr('Ver talento'), const Color(0xFFE8F0FF),
                                  () => _irA(2)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(tr('Sumá un cliente'),
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
                          const SizedBox(height: 6),
                          Text(tr('Cargá la empresa y creá sus búsquedas desde un mismo lugar.'),
                              style: const TextStyle(
                                  fontSize: 14, height: 1.45, color: Color(0xFF3A2A00))),
                          const SizedBox(height: 14),
                          cpPildora('${tr('Agregar cliente')} →',
                              () => _push(const HeadhunterClientFormScreen()),
                              lleno: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Celular (boceto 44, aprobado 26/11/2026) ────────────────────────────

  Widget _panelMovil() {
    final h = DateTime.now().hour;
    final saludo = h < 12
        ? tr('Buen día')
        : (h < 20 ? tr('Buenas tardes') : tr('Buenas noches'));
    final nombre = _name.trim().split(RegExp(r'\s+')).first;
    final recientes = (_busquedasDesk.isNotEmpty ? _busquedasDesk : _jobs)
        .take(5)
        .toList();
    final top = MediaQuery.paddingOf(context).top;

    Widget numero(String n, String t, Color fondo, {VoidCallback? onTap}) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cpInk, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n,
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 26,
                        height: 1,
                        color: cpInk)),
                const SizedBox(height: 3),
                Text(t,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cpInk)),
              ],
            ),
          ),
        );

    final ini = _name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();

    return ColoredBox(
      color: cpFondo,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _load),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                18, top + 8, 18, MpBottomNav.totalHeight(context) + 16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => _irA(9),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F0FF),
                          shape: BoxShape.circle,
                          border: Border.all(color: cpInk, width: 1.5),
                        ),
                        child: Text(ini.isEmpty ? '?' : ini,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: MpTokens.primary)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('Plan Headhunter'),
                          style: const TextStyle(
                              fontSize: 13.5, color: cpTexto2)),
                    ),
                    cpCirculo(CupertinoIcons.bell, () => _irA(3),
                        etiqueta: tr('Alertas'), fondo: cpAmarillo),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: MpTokens.primary,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        nombre.isEmpty ? saludo : '$saludo, $nombre',
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 26,
                          height: 1.04,
                          letterSpacing: -0.5,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(tr('Así vienen tus búsquedas hoy.'),
                          style: const TextStyle(
                              fontSize: 13.5, color: Color(0xE6FFFFFF))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                              child: numero('$_activeJobs',
                                  tr('búsquedas activas'), cpAmarillo,
                                  onTap: () => _irA(6))),
                          const SizedBox(width: 8),
                          Expanded(
                              child: numero('${_applications.length}',
                                  tr('presentados'), cpVerde)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                              child: numero('${_interviews.length}',
                                  tr('entrevistas'), cpVioleta,
                                  onTap: () => _push(
                                      const HeadhunterInterviewsScreen()))),
                          const SizedBox(width: 8),
                          Expanded(
                              child: numero('$_hired', tr('colocaciones'),
                                  const Color(0xFFFFFFFF))),
                        ],
                      ),
                    ],
                  ),
                ),
                // Primeros pasos de una cuenta nueva (3/12/2026).
                const PrimerosPasosCard(padding: EdgeInsets.only(top: 20)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(tr('Tus búsquedas'),
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 20.5,
                              color: cpInk)),
                    ),
                    GestureDetector(
                      onTap: () => _irA(6),
                      child: Text('${tr('Ver todas')} →',
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: MpTokens.primary)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (recientes.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: cpTarjeta(radio: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('Todavía no publicaste vacantes'),
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: cpInk)),
                        const SizedBox(height: 12),
                        cpPildora('+ ${tr('Publicar búsqueda')}',
                            () => _push(const HeadhunterPublishJobScreen()),
                            lleno: true, alto: 42),
                      ],
                    ),
                  )
                else
                  Container(
                    decoration: cpTarjeta(radio: 20),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < recientes.length; i++)
                          _filaBusquedaMovil(recientes[i], i),
                      ],
                    ),
                  ),
                if (_hayColocaciones) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: cpTarjeta(radio: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('Tus comisiones'),
                            style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 18,
                                color: cpInk)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                                child: cpNumeroChico(_usd(_cobrado),
                                    tr('Cobrado'), const Color(0xFFDDF6EA))),
                            const SizedBox(width: 8),
                            Expanded(
                                child: cpNumeroChico(
                                    _usd(_pendiente),
                                    tr('Pendiente de cobro'),
                                    const Color(0xFFFFF4D6))),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                HhTarjetaPlan(
                    onVer: () => _push(const HeadhunterPlanScreen())),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.7,
                  children: [
                    _atajo('➕', tr('Publicar búsqueda'), const Color(0xFFFFF4D6),
                        () => _push(const HeadhunterPublishJobScreen())),
                    _atajo('📅', tr('Ver agenda'), const Color(0xFFEDE7FF),
                        () => _push(const HeadhunterInterviewsScreen())),
                    _atajo('📊', tr('Ver métricas'), const Color(0xFFDDF6EA),
                        () => _push(const HeadhunterAnalyticsScreen())),
                    _atajo('👥', tr('Ver talento'), const Color(0xFFE8F0FF),
                        () => _irA(2)),
                  ],
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filaBusquedaMovil(Map<String, dynamic> j, int i) {
    const emojis = ['💼', '💻', '📈', '🧾', '📦'];
    const fondos = [
      Color(0xFFFFF4D6),
      Color(0xFFE8F0FF),
      Color(0xFFEDE7FF),
      Color(0xFFFFE4DA),
      Color(0xFFDDF6EA),
    ];
    final titulo = j['title']?.toString().trim().isNotEmpty == true
        ? j['title'].toString()
        : tr('Búsqueda sin título');
    final cliente = (j['client_name'] ?? '').toString().trim();
    final estado = hhEstadoBusqueda(j['search_status'] as String?, tr);
    final avance = ((j['progress'] as num?) ?? 0).toDouble();
    return GestureDetector(
      onTap: () => _push(HeadhunterBusquedaDetalleScreen(job: j)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(emojis[i % emojis.length],
                  style: const TextStyle(fontSize: 19)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 17.5,
                          color: cpInk)),
                  if (cliente.isNotEmpty)
                    Text(cliente,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7585))),
                  const SizedBox(height: 5),
                  hhBarra(avance),
                ],
              ),
            ),
            const SizedBox(width: 10),
            hhChip(estado.$1, estado.$2, estado.$3),
          ],
        ),
      ),
    );
  }

  Widget _atajo(String emoji, String t, Color fondo, VoidCallback onTap) => cpClic(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              cpIcono(emoji, tam: 42),
              Text(t,
                  maxLines: 2,
                  style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 18,
                      height: 1.05,
                      color: cpInk)),
            ],
          ),
        ),
      );

  Widget _filaBusqueda(Map<String, dynamic> j, int i, int entrevistas) {
    const emojis = ['💼', '💻', '📈', '🧾', '📦'];
    const fondos = [
      Color(0xFFFFF4D6),
      Color(0xFFE8F0FF),
      Color(0xFFEDE7FF),
      Color(0xFFFFE4DA),
      Color(0xFFDDF6EA),
    ];
    final titulo = j['title']?.toString().trim().isNotEmpty == true
        ? j['title'].toString()
        : tr('Vacante sin título');
    final cliente = (j['client_name'] as String?)?.trim() ?? '';
    final estado = hhEstadoBusqueda(j['search_status'] as String?, tr);
    final postulados = (j['candidate_count'] as int?) ??
        _applications.where((a) => a['job_id']?.toString() == j['id']?.toString()).length;
    final avance = ((j['progress'] as num?) ?? 0).toDouble();
    return cpClic(
      onTap: () => _push(HeadhunterBusquedaDetalleScreen(job: j)),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: BoxDecoration(
          border: i == 0
              ? null
              : const Border(top: BorderSide(color: Color(0xFFEEF0F3))),
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fondos[i % fondos.length],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(emojis[i % emojis.length],
                  style: const TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 19,
                                height: 1.1,
                                color: cpInk)),
                      ),
                      const SizedBox(width: 10),
                      hhChip(estado.$1, estado.$2, estado.$3),
                    ],
                  ),
                  if (cliente.isNotEmpty)
                    Text(cliente,
                        style: const TextStyle(fontSize: 13, color: Color(0xFF6B7585))),
                ],
              ),
            ),
            for (final (n, t) in [(postulados, tr('postulados')), (entrevistas, tr('entrevistas'))])
              SizedBox(
                width: 78,
                child: Column(
                  children: [
                    Text('$n',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700, color: cpInk)),
                    Text(t,
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7585))),
                  ],
                ),
              ),
            const SizedBox(width: 10),
            SizedBox(
              width: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  hhBarra(avance),
                  const SizedBox(height: 4),
                  Text(tr('{1}% del proceso', {'1': (avance * 100).round()}),
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7585))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(CupertinoIcons.chevron_right, size: 16, color: Color(0xFFA0A8B4)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MpShellScope.isDesktop(context)) {
      return _loading
          ? const ColoredBox(
              color: cpFondo,
              child: Center(child: CupertinoActivityIndicator(radius: 15)),
            )
          : _panelDesk();
    }
    if (!_loading) return _panelMovil();
    final wide = mpIsWide(context);

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : CustomScrollView(
                slivers: [
                  CupertinoSliverRefreshControl(onRefresh: _load),
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? 1180 : double.infinity,
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? MpTokens.space32 : MpTokens.screenPadding,
                            MpTokens.space8,
                            wide ? MpTokens.space32 : MpTokens.screenPadding,
                            MpTokens.space32,
                          ),
                          child: _content(wide),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _content(bool wide) {
    if (MpShellScope.isDesktop(context)) return _escritorio();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _greeting(),
        SizedBox(height: wide ? MpTokens.space24 : MpTokens.space20),
        _heroBand(),
        SizedBox(height: wide ? MpTokens.space32 : MpTokens.space24),
        MpSectionHeader(title: tr('Resumen general')),
        const SizedBox(height: MpTokens.space12),
        _statGrid(wide),
        SizedBox(height: wide ? MpTokens.space32 : MpTokens.space24),
        MpSectionHeader(title: tr('Vacantes recientes')),
        const SizedBox(height: MpTokens.space12),
        _recentJobs(),
      ],
    );
  }

  // ── Escritorio (25/11/2026): mismo lenguaje que el panel de empresa ─────

  Widget _escritorio() {
    final d = MpDesk.of(context);
    final h = DateTime.now().hour;
    final saludo = h < 12
        ? tr('Buen día')
        : (h < 20 ? tr('Buenas tardes') : tr('Buenas noches'));
    final nombre = _name.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MpHeroBanner(
            title: nombre.isEmpty ? saludo : '$saludo, $nombre',
            subtitle: tr('Tenés {1} búsquedas abiertas y {2} candidatos presentados.', {
              '1': _activeJobs,
              '2': _applications.length,
            }),
            primaryLabel: tr('Publicar búsqueda'),
            primaryIcon: CupertinoIcons.add,
            onPrimary: () => _push(const HeadhunterPublishJobScreen()),
            secondaryLabel: tr('Ver talento'),
            onSecondary: () => _push(const HeadhunterTalentPoolScreen()),
          ),
          const SizedBox(height: 24),
          MpStatRow(cards: [
            MpStatCard(
              label: tr('Búsquedas activas'),
              value: '$_activeJobs',
              icon: CupertinoIcons.briefcase,
              accent: MpAccent.blue,
            ),
            MpStatCard(
              label: tr('Entrevistas'),
              value: '${_interviews.length}',
              icon: CupertinoIcons.calendar,
              accent: MpAccent.amber,
              link: tr('Ver agenda'),
              onTap: () => _push(const HeadhunterInterviewsScreen()),
            ),
            MpStatCard(
              label: tr('Colocaciones'),
              value: '$_hired',
              icon: CupertinoIcons.checkmark_alt_circle,
              accent: MpAccent.teal,
              link: tr('Ver métricas'),
              onTap: () => _push(const HeadhunterAnalyticsScreen()),
            ),
          ]),
          const SizedBox(height: 28),
          MpDeskSection(title: tr('Vacantes recientes')),
          const SizedBox(height: 14),
          _jobs.isEmpty
                ? _emptyJobsCard()
                : Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final job in _jobs.take(6))
                        SizedBox(
                          width: 360,
                          child: MpDeskCard(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: MpAccent.blue.soft,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(CupertinoIcons.briefcase,
                                      size: 20, color: MpTokens.primary),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    job['title']?.toString().trim().isNotEmpty == true
                                        ? job['title'].toString()
                                        : tr('Vacante sin título'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: d.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
        ],
      ),
    );
  }

  // ── Saludo ────────────────────────────────────────────────────────────────

  Widget _greeting() {
    final s = context.mp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _name.trim().isEmpty ? tr('Hola 👋') : tr('Hola, {1} 👋', {'1': _name.trim()}),
          style: MpTokens.h1.copyWith(color: s.text, letterSpacing: -1.0),
        ),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('Bienvenido a tu panel de headhunter'),
          style: MpTokens.body.copyWith(color: s.textSecondary),
        ),
      ],
    );
  }

  // ── Banda hero ────────────────────────────────────────────────────────────

  Widget _heroBand() {
    return MpHeroBand(
      metrics: [
        MpHeroMetric(
          icon: CupertinoIcons.briefcase,
          label: tr('Búsquedas\nactivas'),
          value: '$_activeJobs',
        ),
        MpHeroMetric(
          icon: CupertinoIcons.person_2,
          label: tr('Candidatos\npresentados'),
          value: '${_applications.length}',
        ),
        MpHeroMetric(
          icon: CupertinoIcons.checkmark_alt_circle,
          label: tr('Colocaciones'),
          value: '$_hired',
        ),
      ],
    );
  }

  // ── Grilla de stats ───────────────────────────────────────────────────────

  Widget _statGrid(bool wide) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.briefcase_fill,
              color: MpTokens.primary,
              value: '${_jobs.length}',
              label: tr('Vacantes\npublicadas'),
              compact: !wide,
            ),
          ),
          SizedBox(width: wide ? MpTokens.space16 : MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.calendar,
              // ADENDA 11/9/2026: mismo criterio que ya se aplicó en
              // Empresa (ver `_kpiRow` en empresa_dashboard_screen.dart y
              // `_metrica` en empresa_vacantes_screen.dart) — tres métricas
              // del mismo tipo (contadores lado a lado) usan un único acento
              // violeta en vez de un color distinto por tarjeta sin ningún
              // significado detrás.
              color: MpTokens.primary,
              value: '${_interviews.length}',
              label: tr('Entrevistas'),
              linkLabel: tr('Ver agenda'),
              onLinkTap: () => _push(const HeadhunterInterviewsScreen()),
              compact: !wide,
            ),
          ),
          SizedBox(width: wide ? MpTokens.space16 : MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.checkmark_alt_circle,
              color: MpTokens.primary,
              value: '$_hired',
              label: tr('Colocaciones'),
              linkLabel: tr('Ver métricas'),
              onLinkTap: () => _push(const HeadhunterAnalyticsScreen()),
              compact: !wide,
            ),
          ),
        ],
      ),
    );
  }

  // ── Vacantes recientes ────────────────────────────────────────────────────

  Widget _recentJobs() {
    if (_jobs.isEmpty) return _emptyJobsCard();

    return MpRowGroup(
      rows: [
        for (final job in _jobs.take(4))
          MpListRow(
            leading: const MpIconTile(
              icon: CupertinoIcons.briefcase_fill,
              color: MpTokens.primary,
              size: 36,
            ),
            title: job['title']?.toString().trim().isNotEmpty == true
                ? job['title'].toString()
                : tr('Vacante sin título'),
            showChevron: false,
          ),
      ],
    );
  }

  Widget _emptyJobsCard() {
    final s = context.mp;
    return MpCard(
      padding: const EdgeInsets.symmetric(
        horizontal: MpTokens.space16,
        vertical: MpTokens.space24,
      ),
      child: Column(
        children: [
          MpIconTile(
            icon: CupertinoIcons.briefcase,
            color: s.textTertiary,
            size: 40,
            circular: true,
          ),
          const SizedBox(height: MpTokens.space12),
          Text(
            tr('Todavía no publicaste vacantes'),
            style: MpTokens.title.copyWith(color: s.text),
          ),
        ],
      ),
    );
  }
}
