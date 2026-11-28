import 'package:flutter/cupertino.dart';
import '../../navigation/main_navigation.dart' show currentMainTabNotifier;
import 'headhunter_publish_job_screen.dart' show busquedasHeadhunterCambiaron;
import '../../widgets/ds/mp_nav.dart';

import '../../services/headhunter_searches_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import 'headhunter_busqueda_detalle_screen.dart';
import 'headhunter_publish_job_screen.dart';
import '../../l10n/tr.dart';
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Búsquedas activas (Headhunter).
///
/// RECONSTRUCCIÓN de `10_Headhunter_Busquedas_Activas.png`, el mockup
/// canónico. Reemplaza el `JobsScreen` genérico (compartido con Candidato/
/// Empresa) que ocupaba la ranura 6 ("Búsquedas") para Headhunter — ese
/// screen está pensado para navegar/postularse a vacantes ajenas, no para
/// que un headhunter gestione las suyas.
///
/// Cada fila navega a `headhunter_busqueda_detalle_screen.dart` (tabs
/// Candidatos/Pipeline, migración 043) — el Pipeline por búsqueda y
/// Crear shortlist NO reutilizan `job_applications.status` (6 valores fijos,
/// RLS/matriz de transición blindada en la migración 038, compartida con
/// Empresa): se modelan como sourcing propio de Headhunter en
/// `headhunter_pipeline_candidates`, sin tocar esa tabla. Ver el doc-comment
/// de la 043 para el porqué completo.
///
/// `progress` (barra debajo de cada búsqueda) = postulaciones que ya salieron
/// de `pending` sobre el total — es el único progreso derivable de datos
/// reales sin inventar una fórmula (ver `headhunter_searches_service.dart`).
class HeadhunterBusquedasScreen extends StatefulWidget {
  const HeadhunterBusquedasScreen({super.key});

  @override
  State<HeadhunterBusquedasScreen> createState() =>
      _HeadhunterBusquedasScreenState();
}

class _HeadhunterBusquedasScreenState extends State<HeadhunterBusquedasScreen> {
  bool _loading = true;
  bool _error = false;
  List<Map<String, dynamic>> _searches = const [];
  int _filter = 0;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    // Recarga al volver a la pestaña (p. ej. después de publicar).
    currentMainTabNotifier.addListener(_alVolver);
    busquedasHeadhunterCambiaron.addListener(_load);
  }

  void _alVolver() {
    if (currentMainTabNotifier.value == 6 && mounted) _load();
  }

  @override
  void dispose() {
    currentMainTabNotifier.removeListener(_alVolver);
    busquedasHeadhunterCambiaron.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final searches = await listHeadhunterSearches();
      if (!mounted) return;
      setState(() {
        _searches = searches;
        _loading = false;
        _error = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<void> _nuevaBusqueda() async {
    final creada = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(builder: (_) => const HeadhunterPublishJobScreen()),
    );
    if (creada == true) _load();
  }

  static const _statusByFilter = [
    null,
    'abierta',
    'en_proceso',
    'en_pausa',
    'cerrada',
  ];

  List<Map<String, dynamic>> get _filtrados {
    final status = _statusByFilter[_filter];
    final byStatus = status == null
        ? _searches
        : _searches.where((s) => s['search_status'] == status);
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return byStatus.toList();
    return byStatus.where((s) {
      final title = (s['title'] as String?)?.toLowerCase() ?? '';
      final client = (s['client_name'] as String?)?.toLowerCase() ?? '';
      return title.contains(query) || client.contains(query);
    }).toList();
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  static const _emojis = ['💼', '💻', '📈', '🧾', '🍇', '🛠️', '📦', '🎯'];

  Widget _desk() {
    final total = _searches.length;
    final filtros = [
      (tr('Todas'), total),
      (tr('Abiertas'), countBySearchStatus(_searches, 'abierta')),
      (tr('En proceso'), countBySearchStatus(_searches, 'en_proceso')),
      (tr('En pausa'), countBySearchStatus(_searches, 'en_pausa')),
      (tr('Cerradas'), countBySearchStatus(_searches, 'cerrada')),
    ];
    final lista = _filtrados;

    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 28),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  right: 40,
                  top: -50,
                  child: hhCarta(const Color(0x73FFFFFF), 0.24),
                ),
                Positioned(
                  right: 190,
                  top: 30,
                  child: Transform.rotate(
                    angle: -0.14,
                    child: Container(
                      width: 120,
                      height: 160,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: cpInk, width: 1.5),
                      ),
                      child: const Text('🔎', style: TextStyle(fontSize: 44)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(36, 32, 36, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cpTitular(
                        tr('Tus búsquedas'),
                        bajada: tr('Seguí el avance de cada búsqueda y encontrá al mejor talento para tus clientes.'),
                        tamano: 46,
                      ),
                      const SizedBox(height: 20),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 840),
                        child: Row(
                          children: [
                            Expanded(
                              child: hhBuscador(
                                controller: _search,
                                placeholder: tr('Buscar por cliente o puesto…'),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 12),
                            cpPildora('+ ${tr('Nueva búsqueda')}', _nuevaBusqueda,
                                lleno: true, alto: 54),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < filtros.length; i++)
                hhNumero('${filtros[i].$2}', filtros[i].$1,
                    activo: _filter == i,
                    onTap: () => setState(() => _filter = i)),
            ],
          ),
          const SizedBox(height: 18),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error)
            _deskVacio('⚠️', tr('No pudimos cargar tus búsquedas'),
                tr('Revisá tu conexión y volvé a intentarlo.'),
                accion: tr('Reintentar'), onAccion: _load)
          else if (_searches.isEmpty)
            _deskVacio('🔎', tr('Sin búsquedas todavía'),
                tr('Creá una búsqueda y empezá a encontrar el mejor talento para tus clientes.'),
                accion: '+ ${tr('Nueva búsqueda')}', onAccion: _nuevaBusqueda)
          else if (lista.isEmpty)
            _deskVacio('🗂️', tr('Ninguna búsqueda coincide con este filtro.'),
                tr('Probá con otro filtro o buscá otra palabra.'))
          else
            for (var i = 0; i < lista.length; i++) ...[
              _deskFila(lista[i], i),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }

  Widget _deskVacio(String emoji, String titulo, String detalle,
          {String? accion, VoidCallback? onAccion}) =>
      Container(
        padding: const EdgeInsets.all(36),
        decoration: cpTarjeta(),
        child: Column(
          children: [
            cpIcono(emoji, tam: 60, fondo: const Color(0xFFFFF4D6)),
            const SizedBox(height: 14),
            Text(titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: MpTokens.serif, fontSize: 28, color: cpInk)),
            const SizedBox(height: 6),
            Text(detalle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: cpTexto2)),
            if (accion != null) ...[
              const SizedBox(height: 18),
              // Botón a su medida, no estirado a todo el ancho.
              Row(mainAxisSize: MainAxisSize.min, children: [
                cpPildora(accion, onAccion, lleno: true),
              ]),
            ],
          ],
        ),
      );

  String _publicada(Object? raw) {
    final d = raw == null ? null : DateTime.tryParse(raw.toString());
    if (d == null) return '';
    final dias = DateTime.now().difference(d).inDays;
    if (dias <= 0) return tr('Publicada hoy');
    if (dias == 1) return tr('Publicada ayer');
    return tr('Publicada hace {1} días', {'1': dias});
  }

  Widget _deskFila(Map<String, dynamic> s, int i) {
    final titulo = (s['title'] as String?)?.trim().isNotEmpty == true
        ? s['title'] as String
        : tr('Búsqueda sin título');
    final cliente = (s['client_name'] as String?)?.trim() ?? '';
    final lugar = (s['location'] as String?)?.trim() ?? '';
    final estado = hhEstadoBusqueda(s['search_status'] as String?, tr);
    final n = (s['candidate_count'] as int?) ?? 0;
    final avance = ((s['progress'] as num?) ?? 0).toDouble();
    final color = hhPoster[i % hhPoster.length];

    void abrir() async {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => HeadhunterBusquedaDetalleScreen(job: s),
        ),
      );
      _load();
    }

    return cpClic(
      onTap: abrir,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 22, 16),
        decoration: cpTarjeta(radio: 22),
        child: Row(
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(18),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    right: -14,
                    bottom: -24,
                    child: hhCarta(const Color(0x66FFFFFF), 0.3, w: 46, h: 70),
                  ),
                  Text(_emojis[i % _emojis.length],
                      style: const TextStyle(fontSize: 34)),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: MpTokens.serif,
                            fontSize: 28,
                            height: 1.05,
                            color: cpInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      hhChip(estado.$1, estado.$2, estado.$3),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [if (cliente.isNotEmpty) cliente, if (lugar.isNotEmpty) lugar]
                        .join(' · '),
                    style: const TextStyle(fontSize: 14, color: Color(0xFF6B7585)),
                  ),
                  Text(
                    _publicada(s['created_at']),
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7585)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Text(
              tr(n == 1 ? '1 candidato' : '{1} candidatos', {'1': n}),
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: cpInk),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: 200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Avance {1}%', {'1': (avance * 100).round()}),
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: cpInk),
                  ),
                  const SizedBox(height: 6),
                  hhBarra(avance),
                ],
              ),
            ),
            const SizedBox(width: 20),
            cpPildora('${tr('Ver búsqueda')} →', abrir, lleno: true, alto: 44),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MpShellScope.isDesktop(context)) return _desk();
    return _movil();
  }

  // ── Celular (boceto 44, aprobado 26/11/2026) ────────────────────────────

  Widget _movil() {
    final total = _searches.length;
    final filtros = [
      (tr('Todas'), total),
      (tr('Abiertas'), countBySearchStatus(_searches, 'abierta')),
      (tr('En proceso'), countBySearchStatus(_searches, 'en_proceso')),
      (tr('En pausa'), countBySearchStatus(_searches, 'en_pausa')),
      (tr('Cerradas'), countBySearchStatus(_searches, 'cerrada')),
    ];
    final lista = _filtrados;
    return ColoredBox(
      color: cpFondo,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _load),
          SliverToBoxAdapter(
            child: cpCabeceraMovil(
              context,
              tr('Búsquedas'),
              acciones: [
                cpCirculo(CupertinoIcons.add, _nuevaBusqueda,
                    etiqueta: tr('Nueva búsqueda'), fondo: cpInk),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                18, 0, 18, MpBottomNav.totalHeight(context) + 16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration:
                      cpTarjeta(poster: true, color: cpAmarillo, radio: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr('Seguí el avance de cada búsqueda.'),
                        style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: cpInk),
                      ),
                      const SizedBox(height: 10),
                      hhBuscador(
                        controller: _search,
                        placeholder: tr('Cliente o puesto…'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: filtros.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => cpFiltro(
                        '${filtros[i].$1} ${filtros[i].$2}',
                        _filter == i,
                        () => setState(() => _filter = i)),
                  ),
                ),
                const SizedBox(height: 14),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CupertinoActivityIndicator()),
                  )
                else if (_error)
                  _deskVacio('⚠️', tr('No pudimos cargar tus búsquedas'),
                      tr('Revisá tu conexión y volvé a intentarlo.'),
                      accion: tr('Reintentar'), onAccion: _load)
                else if (_searches.isEmpty)
                  _deskVacio('🔎', tr('Sin búsquedas todavía'),
                      tr('Creá una búsqueda y empezá a encontrar el mejor talento para tus clientes.'),
                      accion: '+ ${tr('Nueva búsqueda')}',
                      onAccion: _nuevaBusqueda)
                else if (lista.isEmpty)
                  _deskVacio('🗂️', tr('Ninguna búsqueda coincide con este filtro.'),
                      tr('Probá con otro filtro o buscá otra palabra.'))
                else
                  for (var i = 0; i < lista.length; i++) ...[
                    _filaMovil(lista[i], i),
                    const SizedBox(height: 10),
                  ],
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filaMovil(Map<String, dynamic> s, int i) {
    final titulo = (s['title'] as String?)?.trim().isNotEmpty == true
        ? s['title'] as String
        : tr('Búsqueda sin título');
    final cliente = (s['client_name'] as String?)?.trim() ?? '';
    final estado = hhEstadoBusqueda(s['search_status'] as String?, tr);
    final n = (s['candidate_count'] as int?) ?? 0;
    final avance = ((s['progress'] as num?) ?? 0).toDouble();
    final color = hhPoster[i % hhPoster.length];

    void abrir() async {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => HeadhunterBusquedaDetalleScreen(job: s),
        ),
      );
      _load();
    }

    return GestureDetector(
      onTap: abrir,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: cpTarjeta(radio: 20),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(_emojis[i % _emojis.length],
                  style: const TextStyle(fontSize: 26)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 19,
                      height: 1.1,
                      color: cpInk,
                    ),
                  ),
                  Text(
                    [
                      if (cliente.isNotEmpty) cliente,
                      tr(n == 1 ? '1 candidato' : '{1} candidatos', {'1': n}),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF6B7585)),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      hhChip(estado.$1, estado.$2, estado.$3),
                      const SizedBox(width: 8),
                      Expanded(child: hhBarra(avance)),
                      const SizedBox(width: 8),
                      Text(
                        '${(avance * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: cpInk,
                        ),
                      ),
                    ],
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
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space8,
                  MpTokens.screenPadding,
                  0,
                ),
                child: MpHeader(
                  title: tr('Búsquedas activas'),
                  subtitle:
                      tr('Gestioná todas tus búsquedas, seguí su progreso y encontrá al mejor talento.'),
                  actions: [
                    MpIconButton(
                      icon: CupertinoIcons.add,
                      solid: true,
                      onPressed: _nuevaBusqueda,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CupertinoActivityIndicator(radius: 15),
                      )
                    : CustomScrollView(
                        slivers: [
                          CupertinoSliverRefreshControl(onRefresh: _load),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(
                              MpTokens.screenPadding,
                              MpTokens.space8,
                              MpTokens.screenPadding,
                              MpTokens.space32,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildListDelegate(_content()),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_error) {
      return [
        const SizedBox(height: MpTokens.space32),
        MpEmptyState(
          icon: CupertinoIcons.exclamationmark_triangle,
          title: tr('No pudimos cargar tus búsquedas'),
          message: tr('Revisá tu conexión y volvé a intentarlo.'),
          actionLabel: tr('Reintentar'),
          onAction: _load,
        ),
      ];
    }
    if (_searches.isEmpty) {
      return [
        const SizedBox(height: MpTokens.space32),
        MpEmptyState(
          icon: CupertinoIcons.scope,
          title: tr('Sin búsquedas todavía'),
          message:
              tr('Creá una búsqueda y empezá a encontrar el mejor talento para tus clientes.'),
          actionLabel: tr('Nueva búsqueda'),
          onAction: _nuevaBusqueda,
        ),
      ];
    }

    final s = context.mp;

    return [
      MpTextField(
        controller: _search,
        placeholder: tr('Buscar por cliente o puesto…'),
        icon: CupertinoIcons.search,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: MpTokens.space16),
      MpSegmentedFilter(
        scrollable: true,
        options: [
          MpFilterOption('Todas', count: countBySearchStatus(_searches, null)),
          MpFilterOption(
            tr('Abiertas'),
            count: countBySearchStatus(_searches, 'abierta'),
          ),
          MpFilterOption(
            tr('En proceso'),
            count: countBySearchStatus(_searches, 'en_proceso'),
          ),
          MpFilterOption(
            tr('En pausa'),
            count: countBySearchStatus(_searches, 'en_pausa'),
          ),
          MpFilterOption(
            tr('Cerradas'),
            count: countBySearchStatus(_searches, 'cerrada'),
          ),
        ],
        selectedIndex: _filter,
        onChanged: (i) => setState(() => _filter = i),
      ),
      const SizedBox(height: MpTokens.space16),
      // ADENDA 11/9/2026, con OK de Pedro: mismo criterio que ya se aplicó en
      // Empresa — ver `_metrica` en empresa_vacantes_screen.dart, que deja
      // "Activas" y "Pausadas" en `MpTokens.primary` pese a ser estados
      // distintos. La tarjeta acá es un CONTADOR, no un indicador de estado
      // de UN registro puntual; el estado real de cada búsqueda lo sigue
      // marcando su propio chip en la lista, no esta fila de métricas.
      Row(
        children: [
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.briefcase_fill,
              color: MpTokens.primary,
              value: '${_searches.length}',
              label: tr('Totales'),
              compact: true,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.play_circle_fill,
              color: MpTokens.primary,
              value: '${countBySearchStatus(_searches, 'abierta')}',
              label: tr('Abiertas'),
              compact: true,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.person_2_fill,
              color: MpTokens.primary,
              value: '${countBySearchStatus(_searches, 'en_proceso')}',
              label: tr('En proceso'),
              compact: true,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.pause_circle_fill,
              color: MpTokens.primary,
              value: '${countBySearchStatus(_searches, 'en_pausa')}',
              label: tr('En pausa'),
              compact: true,
            ),
          ),
        ],
      ),
      const SizedBox(height: MpTokens.space20),
      Text(tr('Todas las búsquedas'), style: MpTokens.h2.copyWith(color: s.text)),
      const SizedBox(height: MpTokens.space12),
      if (_filtrados.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
          child: Center(
            child: Text(
              tr('Ninguna búsqueda coincide con este filtro.'),
              style: MpTokens.body.copyWith(color: s.textSecondary),
            ),
          ),
        )
      else
        for (final search in _filtrados) ...[
          _searchCard(search),
          const SizedBox(height: MpTokens.space12),
        ],
    ];
  }

  Widget _searchCard(Map<String, dynamic> job) {
    final s = context.mp;
    final title = (job['title'] as String?)?.trim() ?? '';
    final clientName = (job['client_name'] as String?)?.trim();
    final location = (job['location'] as String?)?.trim();
    final status = (job['search_status'] as String?) ?? 'abierta';
    final candidateCount = (job['candidate_count'] as int?) ?? 0;
    final progress = (job['progress'] as double?) ?? 0.0;
    final daysAgo = _daysAgo(job['created_at'] as String?);

    return MpCard(
      onTap: () => Navigator.of(context)
          .push(
            CupertinoPageRoute(
              builder: (_) => HeadhunterBusquedaDetalleScreen(job: job),
            ),
          )
          .then((_) => _load()),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SearchLogo(name: clientName ?? title),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title.isEmpty ? tr('Búsqueda sin título') : title,
                        style: MpTokens.title.copyWith(color: s.text),
                      ),
                    ),
                    const SizedBox(width: MpTokens.space8),
                    MpStatusBadge(
                      label: _statusLabel(status),
                      status: _statusToMpStatus(status),
                    ),
                  ],
                ),
                if (clientName != null && clientName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    clientName,
                    style: MpTokens.caption.copyWith(color: s.textSecondary),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: MpTokens.space12,
                  runSpacing: 2,
                  children: [
                    if (location != null && location.isNotEmpty)
                      _metaChip(CupertinoIcons.location_solid, location),
                    if (daysAgo != null)
                      _metaChip(CupertinoIcons.clock, daysAgo),
                    _metaChip(
                      CupertinoIcons.person_2,
                      tr('{1} candidatos', {'1': candidateCount}),
                    ),
                  ],
                ),
                const SizedBox(height: MpTokens.space12),
                MpProgressBar(value: progress),
                const SizedBox(height: 4),
                Text(
                  tr('{1}% evaluado', {'1': (progress * 100).round()}),
                  style: MpTokens.micro.copyWith(color: s.textTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    final s = context.mp;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: s.textTertiary),
        const SizedBox(width: 4),
        Text(text, style: MpTokens.caption.copyWith(color: s.textTertiary)),
      ],
    );
  }

  String? _daysAgo(String? iso) {
    if (iso == null) return null;
    final date = DateTime.tryParse(iso);
    if (date == null) return null;
    final days = DateTime.now().difference(date).inDays;
    if (days <= 0) return tr('Hoy');
    if (days == 1) return tr('Hace 1 día');
    return tr('Hace {1} días', {'1': days});
  }

  String _statusLabel(String status) => switch (status) {
    'en_proceso' => tr('En proceso'),
    'en_pausa' => tr('En pausa'),
    'cerrada' => tr('Cerrada'),
    _ => tr('Abierta'),
  };

  MpStatus _statusToMpStatus(String status) => switch (status) {
    'en_proceso' => MpStatus.info,
    'en_pausa' => MpStatus.paused,
    'cerrada' => MpStatus.finished,
    _ => MpStatus.active,
  };
}

/// Mismo espíritu que `_ClientLogo` de `headhunter_clients_screen.dart`:
/// cuadrado con inicial, coloreado a partir del nombre — acá del cliente si
/// tiene, o del puesto si la búsqueda todavía no está vinculada a uno.
class _SearchLogo extends StatelessWidget {
  const _SearchLogo({required this.name});

  final String name;

  static const _palette = [
    Color(0xFF0A0A14),
    MpTokens.info,
    MpTokens.success,
    MpTokens.premium,
    MpTokens.catPurple,
    MpTokens.catIndigo,
  ];

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
    final color =
        _palette[trimmed.isEmpty ? 0 : trimmed.codeUnitAt(0) % _palette.length];

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(MpTokens.radiusMD),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
