import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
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
                          // Escritorio: métricas arriba, una barra con
                          // filtro + búsqueda + orden, y la grilla.
                          _metricas(),
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              MpSegmentedFilter(
                                options: _filtros,
                                selectedIndex: _filtro,
                                onChanged: (i) => setState(() => _filtro = i),
                              ),
                              const Spacer(),
                              SizedBox(width: 340, child: _buscador()),
                            ],
                          ),
                          const SizedBox(height: 18),
                          ..._listado(),
                          const SizedBox(height: 24),
                          _bannerIa(),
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
      // Escritorio: grilla de tarjetas (3 columnas en pantallas grandes).
      return [
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 16.0;
            final cols = constraints.maxWidth >= 1050 ? 3 : 2;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final v in visibles)
                  SizedBox(width: w, child: _tarjetaVacante(v)),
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

  Future<void> _abrirVacante(Vacante vacante) async {
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaVacanteDetalleScreen(vacante: vacante),
      ),
    );
    await _load();
  }

  /// Tarjeta de vacante de escritorio: ícono de color, estado, título,
  /// etiquetas de modalidad y lugar, salario y, abajo, cuántos candidatos hay.
  Widget _tarjetaVacante(Vacante v) {
    final d = MpDesk.of(context);
    final accent = v.confidencial ? MpAccent.violet : MpAccent.forText(v.titulo);
    final activa = v.estado == VacanteEstado.activa;

    return MpDeskCard(
      onTap: () => _abrirVacante(v),
      accentOnHover: accent.color,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.soft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        v.confidencial
                            ? CupertinoIcons.lock_fill
                            : CupertinoIcons.briefcase_fill,
                        size: 19,
                        color: accent.color,
                      ),
                    ),
                    const Spacer(),
                    if (v.confidencial) ...[
                      MpTag(
                        label: tr('Confidencial'),
                        accent: MpAccent.violet,
                        icon: CupertinoIcons.eye_slash,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (v.estado != VacanteEstado.desconocido)
                      MpTag(
                        label: activa ? tr('Activa') : tr('Pausada'),
                        accent: activa ? MpAccent.teal : MpAccent.amber,
                        dot: true,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  v.titulo.isEmpty
                      ? v.titulo
                      : v.titulo[0].toUpperCase() + v.titulo.substring(1),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.3,
                    color: d.text,
                  ),
                ),
                if (v.antiguedad != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    v.antiguedad!,
                    style: TextStyle(fontSize: 12.5, color: d.text3),
                  ),
                ],
                const SizedBox(height: 12),
                // Una sola línea de etiquetas: así todas las tarjetas de la
                // grilla tienen la misma altura.
                SizedBox(
                  height: 25,
                  child: ClipRect(
                    child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (v.modalidad != null)
                      MpTag(
                        label: v.modalidad!,
                        accent: MpAccent.sky,
                        icon: CupertinoIcons.globe,
                      ),
                    if (v.ubicacion != null)
                      MpTag(
                        label: v.ubicacion!,
                        icon: CupertinoIcons.placemark,
                      ),
                    if (v.jornada != null)
                      MpTag(label: v.jornada!, icon: CupertinoIcons.clock),
                  ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  v.salario ?? tr('Salario no informado'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                        v.salario != null ? FontWeight.w600 : FontWeight.w400,
                    color: v.salario != null ? d.text : d.text3,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: d.page,
              border: Border(top: BorderSide(color: d.border)),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.person_2_fill,
                  size: 15,
                  color: v.candidatos > 0 ? accent.color : d.text3,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _data.conteoNoDisponible
                        ? tr('Candidatos no disponibles')
                        : '${v.candidatos} '
                            '${tr(v.candidatos == 1 ? 'candidato' : 'candidatos')}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: v.candidatos > 0 ? d.text : d.text2,
                    ),
                  ),
                ),
                Text(
                  tr('Ver detalle'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: d.accent,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(CupertinoIcons.chevron_right, size: 12, color: d.accent),
              ],
            ),
          ),
        ],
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

  /// Bloque azul de escritorio, como las tarjetas de pasos de Glassdoor
  /// Recruiter: la IA de "Publicar vacante" redacta la descripción.
  Widget _bannerIa() {
    Widget paso(String texto, String negrita) => Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: MpTokens.ink, width: 1.5),
            boxShadow: MpTokens.hardShadow(y: 4),
          ),
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 15, height: 1.4, color: MpTokens.ink),
              children: [
                TextSpan(text: texto),
                TextSpan(text: negrita, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(40, 36, 36, 36),
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final texto = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Dejá que Mploya escriba tu próxima vacante'),
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  color: Color(0xFFFFFFFF),
                  fontSize: 38,
                  height: 1.05,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr('Contanos el puesto y la IA arma la descripción completa. Después la podés editar.'),
                style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 16, height: 1.5),
              ),
            ],
          );
          final pasos = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              paso(tr('Decime '), tr('qué puesto buscás.')),
              const SizedBox(height: 12),
              paso(tr('Redacto '), tr('la descripción y los requisitos.')),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: MpSurface(
                  style: MpSurfaceStyle.light,
                  child: MpButton(
                    label: tr('Empezar'),
                    trailingArrow: true,
                    onPressed: _nuevaVacante,
                  ),
                ),
              ),
            ],
          );
          if (c.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [texto, const SizedBox(height: 24), pasos],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: texto),
              const SizedBox(width: 40),
              SizedBox(width: 360, child: pasos),
            ],
          );
        },
      ),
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
