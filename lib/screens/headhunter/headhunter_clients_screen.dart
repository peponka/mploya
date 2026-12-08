import 'package:flutter/cupertino.dart';
import '../../widgets/ds/mp_nav.dart';

import '../../services/headhunter_clients_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import 'headhunter_client_form_screen.dart';
import 'headhunter_publish_job_screen.dart' show busquedasHeadhunterCambiaron;
import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Mis clientes (Headhunter).
///
/// RECONSTRUCCIÓN de `headhunter clientes.png` (05_Headhunter_Mis_Clientes),
/// el mockup canónico — no del canvas de Claude Design armado antes en la
/// sesión, que era una referencia de trabajo, no la fuente de verdad.
///
/// Reemplaza el passthrough a `HeadhunterPipelineScreen` que había quedado
/// acá (sin commitear, ver git diff previo a este cambio): esa versión hacía
/// que la pestaña "Clientes" del nav abriera una pantalla de candidatos, no
/// de clientes — confusión real, ya en el working tree. Antes de esta
/// versión, el screen tenía un estado vacío honesto ("Mploya todavía no
/// tiene un registro de clientes") porque la tabla no existía; ahora existe
/// (`headhunter_clients`, migraciones 039/041) así que se construye la
/// pantalla real.
///
/// `search_count`/`in_process_count` por cliente salen de
/// `listHeadhunterClientsWithStats` (join en Dart contra `jobs`/
/// `job_applications`, ver el service) — son 0 hasta que el headhunter
/// vincule vacantes a este cliente, cosa que todavía no tiene pantalla
/// propia (queda para la siguiente etapa, junto con "Búsquedas activas").
class HeadhunterClientsScreen extends StatefulWidget {
  const HeadhunterClientsScreen({super.key});

  @override
  State<HeadhunterClientsScreen> createState() =>
      _HeadhunterClientsScreenState();
}

class _HeadhunterClientsScreenState extends State<HeadhunterClientsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _clients = const [];
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    busquedasHeadhunterCambiaron.addListener(_load);
    _load();
  }

  Future<void> _load() async {
    try {
      final clients = await listHeadhunterClientsWithStats();
      if (!mounted) return;
      setState(() {
        _clients = clients;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _agregarCliente() async {
    final creado = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(builder: (_) => const HeadhunterClientFormScreen()),
    );
    if (creado == true) _load();
  }

  Future<void> _editarCliente(Map<String, dynamic> c) async {
    final editado = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => HeadhunterClientFormScreen(existingClient: c),
      ),
    );
    if (editado == true) _load();
  }

  List<Map<String, dynamic>> get _filtrados {
    if (_filter == 0) return _clients;
    final status = switch (_filter) {
      1 => 'active',
      2 => 'paused',
      _ => 'finished',
    };
    return _clients.where((c) => c['status'] == status).toList();
  }

  int _count(String? status) => status == null
      ? _clients.length
      : _clients.where((c) => c['status'] == status).length;

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  final _buscadorDesk = TextEditingController();
  String _qDesk = '';

  @override
  void dispose() {
    busquedasHeadhunterCambiaron.removeListener(_load);
    _buscadorDesk.dispose();
    super.dispose();
  }

  Widget _desk() {
    final q = _qDesk.trim().toLowerCase();
    final lista = _filtrados.where((c) {
      if (q.isEmpty) return true;
      return '${c['company_name'] ?? ''} ${c['industry'] ?? ''} ${c['city'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();
    final busquedas = _clients.fold<int>(
        0, (t, c) => t + ((c['search_count'] as int?) ?? 0));
    final filtros = [
      (tr('Todos'), _count(null)),
      (tr('Activos'), _count('active')),
      (tr('En pausa'), _count('paused')),
      (tr('Finalizados'), _count('finished')),
    ];

    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: cpTitular(
                  tr('Mis clientes'),
                  bajada: tr('Las empresas para las que reclutás y sus búsquedas.'),
                  tamano: 46,
                ),
              ),
              cpPildora('+ ${tr('Agregar cliente')}', _agregarCliente,
                  lleno: true, alto: 50),
            ],
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              hhNumero('${_count('active')}', tr('Activos'),
                  fondo: const Color(0xFFDDF6EA)),
              hhNumero('${_count('paused')}', tr('En pausa'),
                  fondo: const Color(0xFFFFF4D6)),
              hhNumero('${_count('finished')}', tr('Finalizados'),
                  fondo: const Color(0xFFEDEEF1)),
              hhNumero('$busquedas', tr('Búsquedas en total'),
                  fondo: const Color(0xFFE8F0FF)),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              SizedBox(
                width: 420,
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFD6DAE1)),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.search,
                          size: 17, color: MpTokens.lightTextTertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _buscadorDesk,
                          placeholder: tr('Buscar cliente…'),
                          placeholderStyle: const TextStyle(
                              fontSize: 14.5, color: MpTokens.lightTextTertiary),
                          style: const TextStyle(fontSize: 14.5, color: cpInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (v) => setState(() => _qDesk = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              for (var i = 0; i < filtros.length; i++) ...[
                cpClic(
                  onTap: () => setState(() => _filter = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: _filter == i ? cpInk : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: _filter == i
                              ? cpInk
                              : const Color(0xFFD6DAE1)),
                    ),
                    child: Text(
                      '${filtros[i].$1} ${filtros[i].$2}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _filter == i ? const Color(0xFFFFFFFF) : cpInk,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 18),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else
            LayoutBuilder(builder: (context, c) {
              const gap = 20.0;
              final w = (c.maxWidth - gap * 2) / 3;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < lista.length; i++)
                    SizedBox(width: w, child: _deskCliente(lista[i], i)),
                  SizedBox(width: w, height: 350, child: _deskSumar()),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _deskCliente(Map<String, dynamic> c, int i) {
    final nombre = (c['company_name'] as String?)?.trim().isNotEmpty == true
        ? c['company_name'] as String
        : tr('Cliente sin nombre');
    final status = (c['status'] as String?) ?? 'active';
    final estado = switch (status) {
      'paused' => (tr('En pausa'), const Color(0xFFFFF4D6), const Color(0xFF7A4B00)),
      'finished' => (tr('Finalizado'), const Color(0xFFEDEEF1), cpTexto2),
      _ => (tr('Activo'), const Color(0xFFDDF6EA), const Color(0xFF065F46)),
    };
    final detalle = [
      (c['industry'] as String?)?.trim(),
      (c['company_size'] as String?)?.trim(),
      (c['city'] as String?)?.trim(),
    ].whereType<String>().where((e) => e.isNotEmpty).join(' · ');
    final bq = (c['search_count'] as int?) ?? 0;
    final proc = (c['in_process_count'] as int?) ?? 0;

    Widget dato(int n, String t) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F5F7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$n',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, color: cpInk)),
                Text(t,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7585))),
              ],
            ),
          ),
        );

    return Container(
      decoration: cpTarjeta(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 138,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 110,
                  child: Container(
                    color: hhPoster[i % hhPoster.length],
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          right: 30,
                          bottom: -20,
                          child: hhCarta(const Color(0x59FFFFFF), 0.28,
                              w: 70, h: 110),
                        ),
                        Positioned(
                          right: 16,
                          top: 16,
                          child: hhChip('● ${estado.$1}', estado.$2, estado.$3),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(left: 18, bottom: 0, child: hhLogo(nombre, tam: 64)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 24,
                        height: 1.05,
                        color: cpInk)),
                Text(detalle.isEmpty ? ' ' : detalle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5, color: Color(0xFF6B7585))),
                const SizedBox(height: 14),
                Row(children: [
                  dato(bq, tr('búsquedas')),
                  const SizedBox(width: 10),
                  dato(proc, tr('en proceso')),
                ]),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: cpPildora(
                        tr('Ver búsquedas'),
                        () => requestEmpresaTabNotifier.value = 6,
                        lleno: true,
                        alto: 42,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: cpPildora(tr('Editar'), () => _editarCliente(c),
                          alto: 42),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _deskSumar() => cpClic(
        onTap: _agregarCliente,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFB8BEC8), width: 2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              cpIcono('🏢', tam: 64),
              const SizedBox(height: 14),
              Text(tr('Sumá un cliente'),
                  style: const TextStyle(
                      fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
              const SizedBox(height: 6),
              Text(tr('Cargá la empresa y creá sus búsquedas.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: cpTexto2)),
              const SizedBox(height: 16),
              cpPildora('+ ${tr('Agregar cliente')}', _agregarCliente),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (MpShellScope.isDesktop(context)) return _desk();
    return _movil();
  }

  // ── Celular (boceto 44, aprobado 26/11/2026) ────────────────────────────

  Widget _movil() {
    final q = _qDesk.trim().toLowerCase();
    final lista = _filtrados.where((c) {
      if (q.isEmpty) return true;
      return '${c['company_name'] ?? ''} ${c['industry'] ?? ''} ${c['city'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();
    final busquedas = _clients.fold<int>(
        0, (t, c) => t + ((c['search_count'] as int?) ?? 0));
    final filtros = [
      (tr('Todos'), _count(null)),
      (tr('Activos'), _count('active')),
      (tr('En pausa'), _count('paused')),
      (tr('Finalizados'), _count('finished')),
    ];
    return ColoredBox(
      color: cpFondo,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _load),
          SliverToBoxAdapter(
            child: cpCabeceraMovil(
              context,
              tr('Mis clientes'),
              acciones: [
                cpCirculo(CupertinoIcons.add, _agregarCliente,
                    etiqueta: tr('Agregar cliente'), fondo: cpInk),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                18, 0, 18, MpBottomNav.totalHeight(context) + 16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  children: [
                    Expanded(
                        child: cpNumeroChico('${_count('active')}',
                            tr('Activos'), const Color(0xFFDDF6EA))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: cpNumeroChico('${_count('paused')}',
                            tr('En pausa'), const Color(0xFFFFF4D6))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: cpNumeroChico('$busquedas', tr('Búsquedas'),
                            const Color(0xFFE8F0FF))),
                  ],
                ),
                const SizedBox(height: 12),
                hhBuscador(
                  controller: _buscadorDesk,
                  placeholder: tr('Buscar cliente…'),
                  onChanged: (v) => setState(() => _qDesk = v),
                ),
                const SizedBox(height: 12),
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
                else ...[
                  for (var i = 0; i < lista.length; i++) ...[
                    _deskCliente(lista[i], i),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(height: 200, child: _deskSumar()),
                ],
              ]),
            ),
          ),
        ],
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
                  title: tr('Mis clientes'),
                  subtitle: tr('Gestioná las empresas para las que reclutás y sus búsquedas activas.'),
                  actions: [
                    MpIconButton(icon: CupertinoIcons.add, solid: true, onPressed: _agregarCliente),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CupertinoActivityIndicator(radius: 15))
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
    if (_clients.isEmpty) {
      return [
        const SizedBox(height: MpTokens.space32),
        MpEmptyState(
          icon: CupertinoIcons.building_2_fill,
          title: tr('Sin clientes todavía'),
          message: tr('Agregá las empresas para las que reclutás y empezá a crear búsquedas para ellas.'),
          actionLabel: tr('Agregar cliente'),
          onAction: _agregarCliente,
        ),
      ];
    }

    return [
      MpSegmentedFilter(
        options: [
          MpFilterOption('Todos', count: _count(null)),
          MpFilterOption(tr('Activos'), count: _count('active')),
          MpFilterOption(tr('En pausa'), count: _count('paused')),
          MpFilterOption(tr('Finalizados'), count: _count('finished')),
        ],
        selectedIndex: _filter,
        onChanged: (i) => setState(() => _filter = i),
      ),
      const SizedBox(height: MpTokens.space16),
      for (final c in _filtrados) ...[
        _clientCard(c),
        const SizedBox(height: MpTokens.space12),
      ],
      const SizedBox(height: MpTokens.space8),
      MpBanner(
        icon: CupertinoIcons.person_2_fill,
        title: tr('Sumá nuevos clientes'),
        message: tr('Agregá empresas y empezá a crear búsquedas para encontrar el mejor talento.'),
        actionLabel: tr('Agregar cliente'),
        onAction: _agregarCliente,
      ),
    ];
  }

  Widget _clientCard(Map<String, dynamic> c) {
    final s = context.mp;
    final name = (c['company_name'] as String?)?.trim() ?? '';
    final industry = (c['industry'] as String?)?.trim();
    final size = (c['company_size'] as String?)?.trim();
    final city = (c['city'] as String?)?.trim();
    final country = (c['country'] as String?)?.trim();
    final status = (c['status'] as String?) ?? 'active';
    final searchCount = (c['search_count'] as int?) ?? 0;
    final inProcess = (c['in_process_count'] as int?) ?? 0;

    final metaParts = [
      if (industry != null && industry.isNotEmpty) industry,
      if (size != null && size.isNotEmpty) size,
    ].join(' · ');
    final location = [
      if (city != null && city.isNotEmpty) city,
      if (country != null && country.isNotEmpty) country,
    ].join(', ');

    return MpCard(
      onTap: () => _editarCliente(c),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ClientLogo(name: name),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? tr('Cliente sin nombre') : name,
                  style: MpTokens.title.copyWith(color: s.text),
                ),
                if (metaParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(metaParts, style: MpTokens.caption.copyWith(color: s.textSecondary)),
                ],
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(CupertinoIcons.location_solid, size: 12, color: s.textTertiary),
                      const SizedBox(width: 4),
                      Text(location, style: MpTokens.caption.copyWith(color: s.textTertiary)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: MpTokens.space12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MpStatusBadge(label: _statusLabel(status), status: _statusToMpStatus(status)),
              const SizedBox(height: MpTokens.space16),
              Row(
                children: [
                  _statNumero('$searchCount', searchCount == 1 ? tr('Búsqueda') : tr('Búsquedas')),
                  const SizedBox(width: MpTokens.space16),
                  _statNumero('$inProcess', tr('En proceso')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statNumero(String value, String label) {
    final s = context.mp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(value, style: MpTokens.bodyStrong.copyWith(color: s.text, fontSize: 16)),
        Text(label, style: MpTokens.micro.copyWith(color: s.textTertiary)),
      ],
    );
  }

  String _statusLabel(String status) => switch (status) {
        'paused' => tr('En pausa'),
        'finished' => tr('Finalizado'),
        _ => tr('Activo'),
      };

  MpStatus _statusToMpStatus(String status) => switch (status) {
        'paused' => MpStatus.paused,
        'finished' => MpStatus.finished,
        _ => MpStatus.active,
      };
}

/// Logo de cliente: cuadrado con la inicial, coloreado a partir del nombre
/// (paleta fija, no aleatoria por build) — mismo espíritu que el logo de
/// vacante en `headhunter_dashboard_screen.dart`, pero por ahora sin ícono
/// de empresa real: no hay carga de logo en el modelo de datos.
class _ClientLogo extends StatelessWidget {
  const _ClientLogo({required this.name});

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
    final color = _palette[trimmed.isEmpty ? 0 : trimmed.codeUnitAt(0) % _palette.length];

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(MpTokens.radiusMD),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
