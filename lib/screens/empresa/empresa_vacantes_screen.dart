import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/ds/mp_nav.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import '../../widgets/ds/adaptive_sheet.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import 'empresa_publicar_vacante_screen.dart';
import 'empresa_vacante_detalle_screen.dart';
import 'empresa_vacantes_data.dart';
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../l10n/tr.dart';

/// Vacantes de la Empresa.
///
/// DERIVACIÓN CONTROLADA: no existe un PNG de "Vacantes Empresa" entre los 87.
/// La jerarquía visual se toma de `10_Headhunter_Busquedas_Activas.png`
/// —encabezado con marca, título grande, buscador + filtros, chips de estado
/// con contador, fila de métricas, listado y banner de creación— y se adapta a
/// Empresa: acá la vacante es propia, así que desaparece todo lo de cliente,
/// mandato y búsqueda para terceros.
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
class EmpresaVacantesScreen extends StatefulWidget {
  /// Datos ya resueltos, para renderizar sin backend en los golden tests.
  final VacantesData? previewData;

  const EmpresaVacantesScreen({super.key, this.previewData});

  @override
  State<EmpresaVacantesScreen> createState() => _EmpresaVacantesScreenState();
}

class _EmpresaVacantesScreenState extends State<EmpresaVacantesScreen> {
  VacantesData _data = VacantesData.empty;
  bool _loading = true;

  final _searchCtrl = TextEditingController();
  String _query = '';
  int _filtro = 0;
  String _orden = 'Más recientes';

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData!;
      _loading = false;
      return;
    }
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    final data = await loadEmpresaVacantes();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  /// Filtros disponibles. Sin campo de estado en la base, sólo "Todas".
  List<MpFilterOption> get _filtros {
    if (!_data.soportaEstados) {
      return [MpFilterOption(tr('Todas'), count: _data.total)];
    }
    return [
      MpFilterOption(tr('Todas'), count: _data.total),
      MpFilterOption(tr('Activas'), count: _data.activas),
      MpFilterOption(tr('Pausadas'), count: _data.pausadas),
    ];
  }

  List<Vacante> get _visibles {
    var lista = _data.vacantes;

    if (_data.soportaEstados) {
      if (_filtro == 1) {
        lista = lista.where((v) => v.estado == VacanteEstado.activa).toList();
      } else if (_filtro == 2) {
        lista = lista.where((v) => v.estado == VacanteEstado.pausada).toList();
      }
    }

    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      lista = lista.where((v) {
        return v.titulo.toLowerCase().contains(q) ||
            (v.ubicacion?.toLowerCase().contains(q) ?? false) ||
            v.tags.any((t) => t.toLowerCase().contains(q));
      }).toList();
    }

    final ordenada = [...lista];
    if (_orden == 'Más candidatos') {
      ordenada.sort((a, b) => b.candidatos.compareTo(a.candidatos));
    } else {
      ordenada.sort((a, b) {
        final da = a.creada;
        final db = b.creada;
        if (da == null || db == null) return 0;
        return db.compareTo(da);
      });
    }
    return ordenada;
  }

  Future<void> _nuevaVacante() async {
    final creada = await Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => const EmpresaPublicarVacanteScreen()),
    );
    if (creada == true) await _load();
  }

  Future<void> _pickOrden() async {
    const opciones = ['Más recientes', 'Más candidatos'];
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(tr('Ordenar por')),
        actions: [
          for (final opcion in opciones)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                setState(() => _orden = opcion);
              },
              child: Text(tr(opcion)),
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
    if (!MpShellScope.isDesktop(context) && !_loading && !_data.error) {
      return _movil();
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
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
                      delegate: SliverChildListDelegate([
                        // En escritorio el título ya está en la barra de
                        // arriba del shell: no se repite.
                        if (!MpShellScope.isDesktop(context)) ...[
                          _topBar(),
                          const SizedBox(height: MpTokens.space20),
                          _titulo(),
                        ],
                        if (_data.error) ...[
                          const SizedBox(height: MpTokens.space32),
                          ..._listado(),
                        ] else if (MpShellScope.isDesktop(context)) ...[
                          // Escritorio: resumen, barra con filtro +
                          // búsqueda + orden, y la grilla de afiches.
                          // Una sola barra: los filtros ya muestran cuántas
                          // activas y pausadas hay; al lado, las postulaciones.
                          Row(
                            children: [
                              MpSegmentedFilter(
                                options: _filtros,
                                selectedIndex: _filtro,
                                onChanged: (i) => setState(() => _filtro = i),
                              ),
                              const SizedBox(width: 12),
                              _chipPostulaciones(),
                              const Spacer(),
                              SizedBox(width: 300, child: _buscadorDesk()),
                              const SizedBox(width: 12),
                              _ordenPill(),
                            ],
                          ),
                          const SizedBox(height: 20),
                          ..._listado(),
                        ] else ...[
                          const SizedBox(height: MpTokens.space16),
                          _buscador(),
                          const SizedBox(height: MpTokens.space12),
                          MpSegmentedFilter(
                            options: _filtros,
                            selectedIndex: _filtro,
                            onChanged: (i) => setState(() => _filtro = i),
                            scrollable: _filtros.length > 2,
                          ),
                          const SizedBox(height: MpTokens.space16),
                          _metricas(),
                          const SizedBox(height: MpTokens.space24),
                          _encabezadoLista(),
                          const SizedBox(height: MpTokens.space12),
                          ..._listado(),
                          const SizedBox(height: MpTokens.space20),
                          _bannerCrear(),
                        ],
                      ]),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Celular (boceto 43, aprobado 26/11/2026) ────────────────────────────

  static const _mColores = [
    Color(0xFFFFC93C),
    Color(0xFF7FE0B6),
    Color(0xFFB9A7FF),
    Color(0xFF9CC3F5),
    Color(0xFFF7A27F),
  ];

  Widget _movil() {
    final visibles = _visibles;
    final sinVer = _data.vacantes.fold<int>(0, (a, v) => a + v.etapa('pending'));
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: ColoredBox(
        color: cpFondo,
        child: CustomScrollView(
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _load),
            SliverToBoxAdapter(
              child: cpCabeceraMovil(
                context,
                tr('Vacantes'),
                acciones: const [EmpresaHeaderActions()],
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
                        child: cpNumeroChico('${_data.activas}',
                            tr('activas'), const Color(0xFFDDF6EA)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: cpNumeroChico(
                            _data.conteoNoDisponible ? '—' : '${_data.candidatos}',
                            tr('postulaciones'),
                            const Color(0xFFFFF4D6)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: cpNumeroChico('$sinVer', tr('sin ver'),
                            const Color(0xFFE8F0FF)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFD6DAE1)),
                    ),
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.search,
                            size: 16, color: MpTokens.lightTextTertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: CupertinoTextField(
                            controller: _searchCtrl,
                            placeholder: tr('Buscar vacante…'),
                            placeholderStyle: const TextStyle(
                                fontSize: 14, color: MpTokens.lightTextTertiary),
                            style: const TextStyle(fontSize: 14, color: cpInk),
                            decoration: null,
                            padding: EdgeInsets.zero,
                            onChanged: (v) => setState(() => _query = v),
                          ),
                        ),
                        GestureDetector(
                          onTap: _pickOrden,
                          child: const Icon(CupertinoIcons.slider_horizontal_3,
                              size: 18, color: cpInk),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _filtros.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => cpFiltro(
                        _filtros[i].count == null
                            ? _filtros[i].label
                            : '${_filtros[i].label} ${_filtros[i].count}',
                        _filtro == i,
                        () => setState(() => _filtro = i),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (visibles.isEmpty)
                    ..._listado()
                  else
                    for (var i = 0; i < visibles.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _filaMovil(
                            visibles[i], _mColores[i % _mColores.length]),
                      ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaMovil(Vacante v, Color color) {
    final sinVer = v.etapa('pending');
    final meta = [
      if ((v.ubicacion ?? '').trim().isNotEmpty) v.ubicacion!.trim(),
      if ((v.modalidad ?? '').trim().isNotEmpty) v.modalidad!.trim(),
    ].join(' · ');
    final (estadoTxt, estadoFondo, estadoTinta) = switch (v.estado) {
      VacanteEstado.activa => (
          '● ${tr('Activa')}',
          const Color(0xFFDDF6EA),
          const Color(0xFF065F46)
        ),
      VacanteEstado.pausada => (
          tr('Pausada'),
          const Color(0xFFFFF4D6),
          const Color(0xFF7A4B00)
        ),
      VacanteEstado.desconocido => ('', const Color(0x00000000), cpInk),
    };
    Future<void> abrir() async {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => EmpresaVacanteDetalleScreen(vacante: v),
        ),
      );
      await _load();
    }

    return GestureDetector(
      onTap: abrir,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: MpTokens.lightBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 7, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              v.titulo,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 18,
                                height: 1.08,
                                color: cpInk,
                              ),
                            ),
                          ),
                          if (v.confidencial) ...[
                            const SizedBox(width: 6),
                            const Text('🔒', style: TextStyle(fontSize: 14)),
                          ],
                          if (estadoTxt.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: estadoFondo,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                estadoTxt,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: estadoTinta,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12.5, color: Color(0xFF6B7585)),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            _data.conteoNoDisponible
                                ? '—'
                                : tr(v.candidatos == 1
                                        ? '1 postulado'
                                        : '{1} postulados',
                                    {'1': v.candidatos}),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cpInk,
                            ),
                          ),
                          if (sinVer > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFE4DA),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tr('{1} sin ver', {'1': sinVer}),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF9A3412),
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          cpPildora(tr('Ver candidatos'), abrir,
                              lleno: true, alto: 36),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Encabezado ────────────────────────────────────────────────────────────

  Widget _topBar() {
    // Como pestaña de la barra no hay a dónde volver: la flecha sólo aparece
    // si Vacantes se abrió encima de otra pantalla (navegación nueva, nov 2026).
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        if (canPop)
          MpIconButton(
            icon: CupertinoIcons.chevron_left,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        if (canPop) const SizedBox(width: MpTokens.space8),
        const MpWordmark(fontSize: 24),
        const Spacer(),
        const EmpresaHeaderActions(),
      ],
    );
  }

  Widget _titulo() {
    final s = context.mp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Vacantes'), style: MpTokens.h1.copyWith(color: s.text)),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('Gestioná tus vacantes, seguí su progreso y encontrá al mejor talento.'),
          style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14.5),
        ),
      ],
    );
  }

  Widget _buscador() {
    final s = context.mp;

    return Row(
      children: [
        Expanded(
          child: MpTextField(
            controller: _searchCtrl,
            placeholder: tr('Buscar vacante…'),
            icon: CupertinoIcons.search,
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        const SizedBox(width: MpTokens.space8),
        GestureDetector(
          onTap: _pickOrden,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              color: s.card,
              borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              border: Border.all(color: s.borderStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.slider_horizontal_3,
                  size: 18,
                  color: s.text,
                ),
                const SizedBox(width: 7),
                Text(tr('Orden'), style: MpTokens.label.copyWith(color: s.text)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Métricas ──────────────────────────────────────────────────────────────

  Widget _metricas() {
    // Sólo se muestran métricas derivables de datos reales.
    final tiles = <Widget>[
      _metrica(
        icon: CupertinoIcons.briefcase,
        color: MpTokens.primary,
        valor: '${_data.total}',
        etiqueta: tr('Vacantes'),
        pie: tr('Totales'),
      ),
      if (_data.soportaEstados)
        _metrica(
          icon: CupertinoIcons.play_circle,
          color: MpTokens.primary,
          valor: '${_data.activas}',
          etiqueta: tr('Activas'),
          pie: tr('{1} del total', {'1': _porcentaje(_data.activas)}),
        ),
      if (_data.soportaEstados)
        _metrica(
          icon: CupertinoIcons.pause_circle,
          color: MpTokens.primary,
          valor: '${_data.pausadas}',
          etiqueta: tr('Pausadas'),
          pie: tr('{1} del total', {'1': _porcentaje(_data.pausadas)}),
        ),
      _metrica(
        icon: CupertinoIcons.person_2,
        color: MpTokens.primary,
        valor: _data.conteoNoDisponible ? '—' : '${_data.candidatos}',
        etiqueta: tr('Candidatos'),
        pie: _data.conteoNoDisponible ? tr('Sin acceso') : tr('Postulaciones'),
      ),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0)
              SizedBox(
                width: MpShellScope.isDesktop(context) ? 14 : MpTokens.space8,
              ),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }

  String _porcentaje(int valor) {
    if (_data.total == 0) return '0%';
    return '${(valor / _data.total * 100).round()}%';
  }

  Widget _metrica({
    required IconData icon,
    required Color color,
    required String valor,
    required String etiqueta,
    required String pie,
  }) {
    if (MpShellScope.isDesktop(context)) {
      final accent = icon == CupertinoIcons.play_circle
          ? MpAccent.teal
          : icon == CupertinoIcons.pause_circle
              ? MpAccent.amber
              : icon == CupertinoIcons.person_2
                  ? MpAccent.violet
                  : MpAccent.blue;
      return MpStatCard(
        label: etiqueta,
        value: valor,
        icon: icon,
        accent: accent,
        note: pie,
      );
    }
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.symmetric(
        horizontal: MpTokens.space8,
        vertical: MpTokens.space12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MpIconTile(icon: icon, color: color, size: 34, circular: true),
          const SizedBox(height: MpTokens.space8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valor,
              style: MpTokens.stat.copyWith(color: s.text, fontSize: 22),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              etiqueta,
              style: MpTokens.micro.copyWith(color: s.text, fontSize: 11.5),
            ),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              pie,
              style: MpTokens.micro.copyWith(
                color: s.textTertiary,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Listado ───────────────────────────────────────────────────────────────

  Widget _encabezadoLista() {
    final s = context.mp;

    return Row(
      children: [
        Expanded(
          child: Text(
            tr('Todas las vacantes'),
            style: MpTokens.h2.copyWith(color: s.text, fontSize: 18),
          ),
        ),
        GestureDetector(
          onTap: _pickOrden,
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(_orden),
                style: MpTokens.label.copyWith(color: s.textSecondary),
              ),
              const SizedBox(width: 4),
              Icon(
                CupertinoIcons.chevron_down,
                size: 13,
                color: s.textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _listado() {
    if (_data.error) {
      return [
        MpCard(
          padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
          child: MpEmptyState(
            icon: CupertinoIcons.exclamationmark_triangle,
            title: tr('No pudimos cargar tus vacantes'),
            message: tr('Revisá tu conexión y volvé a intentarlo.'),
            actionLabel: tr('Reintentar'),
            onAction: _load,
          ),
        ),
      ];
    }
    final visibles = _visibles;

    if (visibles.isEmpty) {
      return [
        MpCard(
          padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
          child: MpEmptyState(
            icon: CupertinoIcons.briefcase,
            title: _data.total == 0
                ? tr('Todavía no publicaste vacantes')
                : tr('Sin resultados'),
            message: _data.total == 0
                ? tr('Publicá tu primera vacante y empezá a recibir candidatos.')
                : tr('Probá con otra búsqueda o cambiá el filtro.'),
            actionLabel: _data.total == 0 ? tr('Publicar vacante') : null,
            onAction: _data.total == 0 ? _nuevaVacante : null,
          ),
        ),
      ];
    }

    if (MpShellScope.isDesktop(context)) {
      // Escritorio: grilla de afiches + tarjeta para publicar una nueva.
      return [
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 22.0;
            final cols = constraints.maxWidth >= 1050 ? 3 : 2;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < visibles.length; i++)
                  SizedBox(width: w, child: _tarjetaPoster(visibles[i], i)),
                SizedBox(width: w, child: _tarjetaNueva()),
              ],
            );
          },
        ),
      ];
    }

    return [
      for (final vacante in visibles) ...[
        _fila(vacante),
        const SizedBox(height: MpTokens.space8),
      ],
    ];
  }

  Future<void> _editarVacante(Vacante vacante) async {
    final ok = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => EmpresaPublicarVacanteScreen(editarJobId: vacante.id),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _abrirVacante(Vacante vacante) async {
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaVacanteDetalleScreen(vacante: vacante),
      ),
    );
    await _load();
  }

  // ── Escritorio (muestra v2 aprobada 26/11/2026) ───────────────────────────

  /// Postulaciones totales, al lado de los filtros.
  Widget _chipPostulaciones() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            _data.conteoNoDisponible ? '—' : '${_data.candidatos}',
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 20.5,
              height: 1,
              color: MpTokens.ink,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            tr('postulaciones'),
            style: const TextStyle(
              fontSize: 13.5,
              color: MpTokens.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _ordenPill() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _pickOrden,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: MpTokens.lightCard,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: MpTokens.lightBorderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(_orden),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: MpTokens.ink,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(CupertinoIcons.chevron_down,
                  size: 13, color: MpTokens.ink),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buscadorDesk() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: MpTokens.lightBorderStrong),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.search,
              size: 17, color: MpTokens.lightTextTertiary),
          const SizedBox(width: 8),
          Expanded(
            child: CupertinoTextField(
              controller: _searchCtrl,
              placeholder: tr('Buscar vacante…'),
              placeholderStyle: const TextStyle(
                fontSize: 14,
                color: MpTokens.lightTextTertiary,
              ),
              style: const TextStyle(fontSize: 14, color: MpTokens.ink),
              decoration: null,
              padding: EdgeInsets.zero,
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        ],
      ),
    );
  }

  static const _posterColores = [
    Color(0xFFFFC93C),
    Color(0xFF7FE0B6),
    Color(0xFF3E8EE8),
    Color(0xFFF26B3A),
    Color(0xFFB9A7FF),
  ];

  static const double _altoTarjeta = 424;

  /// Tarjeta "afiche": arriba un bloque de color con el título en serif y el
  /// número de candidatos grande; abajo modalidad, sueldo, las cuatro etapas
  /// y el botón. Las que tienen candidatos llevan borde y sombra marcados.
  Widget _tarjetaPoster(Vacante v, int index) {
    final color = v.confidencial
        ? const Color(0xFFB9A7FF)
        : _posterColores[index % _posterColores.length];
    final hot = v.candidatos > 0 && !_data.conteoNoDisponible;
    final activa = v.estado == VacanteEstado.activa;
    final titulo = v.titulo.isEmpty
        ? v.titulo
        : v.titulo[0].toUpperCase() + v.titulo.substring(1);
    final meta = [
      if (v.modalidad != null) v.modalidad!,
      if (v.ubicacion != null) v.ubicacion!,
      if (v.jornada != null) v.jornada!,
    ];

    Widget chip(String label, {bool dot = false, IconData? icon}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xE6FFFFFF),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: activa
                        ? const Color(0xFF0E7A4F)
                        : const Color(0xFFB7791F),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              if (icon != null) ...[
                Icon(icon, size: 12, color: MpTokens.ink),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MpTokens.ink,
                ),
              ),
            ],
          ),
        );

    Widget etapa(String status, String etiqueta) {
      final n = v.etapa(status);
      final has = n > 0;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          decoration: BoxDecoration(
            color: has ? MpTokens.ink : const Color(0xFFF4F5F7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$n',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: has ? const Color(0xFFFFFFFF) : MpTokens.ink,
                ),
              ),
              Text(
                etiqueta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: has
                      ? const Color(0xBFFFFFFF)
                      : const Color(0xFF6B7585),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _abrirVacante(v),
        child: Container(
          height: _altoTarjeta,
          decoration: BoxDecoration(
            color: MpTokens.lightCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: hot ? MpTokens.ink : MpTokens.lightBorder,
              width: hot ? 1.5 : 1,
            ),
            boxShadow: hot
                ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))]
                : const [],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Afiche ──
              SizedBox(
                height: 200,
                child: ColoredBox(
                  color: color,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        right: 70,
                        top: 60,
                        child: Transform.rotate(
                          angle: -0.21,
                          child: Container(
                            width: 120,
                            height: 150,
                            decoration: BoxDecoration(
                              color: const Color(0x47FFFFFF),
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: -20,
                        top: 20,
                        child: Transform.rotate(
                          angle: 0.24,
                          child: Container(
                            width: 90,
                            height: 120,
                            decoration: BoxDecoration(
                              color: const Color(0x2EFFFFFF),
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (v.estado != VacanteEstado.desconocido) ...[
                                  chip(activa ? tr('Activa') : tr('Pausada'),
                                      dot: true),
                                  const SizedBox(width: 8),
                                ],
                                if (v.confidencial)
                                  chip(tr('Confidencial'),
                                      icon: CupertinoIcons.eye_slash),
                                const Spacer(),
                                // Antes era solo un adorno: ahora edita la
                                // vacante (29/11/2026).
                                Semantics(
                                  button: true,
                                  label: tr('Editar vacante'),
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      onTap: () => _editarVacante(v),
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        decoration: const BoxDecoration(
                                          color: Color(0xE6FFFFFF),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(CupertinoIcons.pencil,
                                            size: 16, color: MpTokens.ink),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            FractionallySizedBox(
                              widthFactor: 0.72,
                              child: Text(
                                titulo,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 27.5,
                                  height: 1.02,
                                  letterSpacing: -0.6,
                                  color: MpTokens.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 20,
                        bottom: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _data.conteoNoDisponible
                                  ? '—'
                                  : '${v.candidatos}',
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 55,
                                height: 0.9,
                                color: MpTokens.ink,
                              ),
                            ),
                            Text(
                              tr(v.candidatos == 1 ? 'candidato' : 'candidatos'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: MpTokens.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Datos ──
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        meta.isEmpty
                            ? tr('Sin modalidad cargada')
                            : meta.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: MpTokens.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Dos renglones fijos (29/11/2026): un sueldo largo
                      // ("USD 1.500 – 2.800 mensuales, dependiendo…") se
                      // cortaba; con alto fijo las tarjetas quedan parejas.
                      SizedBox(
                        height: 42,
                        child: Text(
                        v.salario ?? tr('Sin sueldo publicado'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: v.salario != null
                            ? const TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: MpTokens.ink,
                              )
                            : const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: MpTokens.lightTextTertiary,
                              ),
                      ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          etapa('pending', tr('Nuevos')),
                          const SizedBox(width: 6),
                          etapa('viewed', tr('Vistos')),
                          const SizedBox(width: 6),
                          etapa('interviewing', tr('Entrevista')),
                          const SizedBox(width: 6),
                          etapa('accepted', tr('Oferta')),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              v.antiguedad == null
                                  ? ''
                                  : '${tr('Publicada')} ${v.antiguedad!.toLowerCase()}',
                              maxLines: 2,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF6B7585),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          hot
                              ? MpButton(
                                  label: v.candidatos == 1
                                      ? tr('Ver 1 candidato')
                                      : tr('Ver {1} candidatos',
                                          {'1': v.candidatos}),
                                  size: MpButtonSize.small,
                                  trailingArrow: true,
                                  onPressed: () => _abrirVacante(v),
                                )
                              : MpButton(
                                  label: tr('Ver detalle'),
                                  variant: MpButtonVariant.outline,
                                  size: MpButtonSize.small,
                                  onPressed: () => _abrirVacante(v),
                                ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Última tarjeta de la grilla: borde punteado y "Publicar con IA".
  Widget _tarjetaNueva() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _nuevaVacante,
        child: CustomPaint(
          painter: const _BordePunteado(
            color: Color(0xFFB8C0CC),
            radius: 24,
          ),
          child: Container(
            height: _altoTarjeta,
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: MpTokens.primary,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(CupertinoIcons.add,
                      size: 30, color: Color(0xFFFFFFFF)),
                ),
                const SizedBox(height: 20),
                Text(
                  tr('Publicá una vacante nueva'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 26,
                    height: 1.05,
                    color: MpTokens.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Contale a la IA qué puesto buscás y arma la descripción por vos.'),
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: MpTokens.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                MpButton(
                  label: tr('Publicar con IA'),
                  icon: CupertinoIcons.sparkles,
                  size: MpButtonSize.small,
                  trailingArrow: true,
                  onPressed: _nuevaVacante,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fila(Vacante vacante) {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.all(MpTokens.space12),
      // Detalle de vacante de EMPRESA (no el `JobDetailScreen` del repo, que es
      // la vista de Candidato y lleva "Postularme").
      onTap: () async {
        await Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => EmpresaVacanteDetalleScreen(vacante: vacante),
          ),
        );
        // El detalle puede pausar o reactivar la vacante: al volver se refresca
        // para que la lista no muestre un estado viejo.
        await _load();
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sin logo de cliente: la vacante es de la propia empresa.
          MpIconTile(
            icon: vacante.confidencial
                ? CupertinoIcons.lock_fill
                : CupertinoIcons.briefcase_fill,
            color: vacante.confidencial ? MpTokens.catIndigo : MpTokens.primary,
            size: 46,
          ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      // Dos líneas: títulos como "Especialista en Marketing
                      // Digital" no entran en una sola junto al chip de estado.
                      child: Text(
                        vacante.titulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.title.copyWith(
                          color: s.text,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    if (vacante.estado != VacanteEstado.desconocido) ...[
                      const SizedBox(width: MpTokens.space8),
                      MpStatusBadge(
                        label: vacante.estado == VacanteEstado.activa
                            ? tr('Activa')
                            : tr('Pausada'),
                        status: vacante.estado == VacanteEstado.activa
                            ? MpStatus.active
                            : MpStatus.paused,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                // El salario va en el Wrap y no en la fila de candidatos: ahí
                // competía por el ancho y se cortaba ("USD 2.200 –…").
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (vacante.ubicacion != null)
                      _meta(CupertinoIcons.placemark, vacante.ubicacion!),
                    if (vacante.modalidad != null)
                      _meta(CupertinoIcons.globe, vacante.modalidad!),
                    if (vacante.antiguedad != null)
                      _meta(CupertinoIcons.clock, vacante.antiguedad!),
                    if (vacante.salario != null)
                      _meta(CupertinoIcons.money_dollar, vacante.salario!),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      CupertinoIcons.person_2,
                      size: 14,
                      color: vacante.candidatos > 0
                          ? MpTokens.primary
                          : s.textTertiary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        _data.conteoNoDisponible
                            ? tr('Candidatos no disponibles')
                            : '${vacante.candidatos} '
                                  '${tr(vacante.candidatos == 1 ? 'candidato' : 'candidatos')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.label.copyWith(
                          color: vacante.candidatos > 0
                              ? MpTokens.primary
                              : s.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: MpTokens.space4),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Icon(
              CupertinoIcons.chevron_right,
              size: 15,
              color: s.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String label) {
    final s = context.mp;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: s.textTertiary),
        const SizedBox(width: 4),
        // Flexible + elipsis: un salario largo ("USD 1.500 – 2.800
        // mensuales, dependiendo…") desbordaba la tarjeta (franja amarilla).
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MpTokens.caption.copyWith(
              color: s.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _bannerCrear() {
    return MpBanner(
      icon: CupertinoIcons.briefcase,
      title: tr('¿Querés publicar una nueva vacante?'),
      message: tr('Creá una vacante y encontrá al talento ideal más rápido.'),
      actionLabel: tr('Nueva vacante'),
      onAction: _nuevaVacante,
    );
  }
}

/// Borde punteado redondeado para la tarjeta "Publicá una vacante nueva".
class _BordePunteado extends CustomPainter {
  final Color color;
  final double radius;
  const _BordePunteado({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 8), paint);
        d += 14;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BordePunteado old) =>
      old.color != color || old.radius != radius;
}
