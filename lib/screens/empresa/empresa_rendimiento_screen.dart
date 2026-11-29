import 'package:flutter/cupertino.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/candidato/cand_pagina.dart';
import 'empresa_proceso_data.dart';
import 'empresa_publicar_vacante_screen.dart';
import '../../l10n/tr.dart';

/// Rendimiento comparado de las vacantes de la Empresa.
///
/// DERIVACIÓN CONTROLADA del bloque "Vacantes con mejor rendimiento" de
/// `analytics de vacantes.png` (24, escritorio), llevado a una columna.
///
/// POR QUÉ NO DUPLICA NADA. El Dashboard mira el embudo AGREGADO (cuántos en
/// cada etapa) y el Analytics de una vacante mira UNA en profundidad. Acá la
/// unidad es la comparación ENTRE vacantes: cuál atrae y cuál no. Es la única
/// de las tres que responde "¿qué vacante hay que corregir?".
///
/// OMITIDO del mockup: visualizaciones, tasa de conversión sobre visitas, costo
/// por contratación, tiempo promedio para contratar e índice de calidad. No hay
/// tracking de vistas ni registro de fechas de contratación, así que ninguno se
/// puede calcular.
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
class EmpresaRendimientoScreen extends StatefulWidget {
  /// Datos ya resueltos, para los golden tests.
  final RendimientoData? previewData;

  const EmpresaRendimientoScreen({super.key, this.previewData});

  @override
  State<EmpresaRendimientoScreen> createState() =>
      _EmpresaRendimientoScreenState();
}

class _EmpresaRendimientoScreenState extends State<EmpresaRendimientoScreen> {
  RendimientoData _data = RendimientoData.empty;
  bool _loading = true;

  /// Período elegido: 7 o 30 días, o null = desde siempre.
  int? _dias = 30;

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

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    final data = await loadRendimiento(
      desde: _dias == null
          ? null
          : DateTime.now().subtract(Duration(days: _dias!)),
    );
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  double _margen(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w > 900 + MpTokens.screenPadding * 2
        ? (w - 900) / 2
        : MpTokens.screenPadding;
  }

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: SafeArea(
          bottom: false,
          child: _loading
              ? const Center(child: CupertinoActivityIndicator(radius: 15))
              : CustomScrollView(
                  slivers: [
                    CupertinoSliverRefreshControl(onRefresh: _load),
                    SliverPadding(
                      // En compu, columna centrada de 900 px (29/11/2026).
                      padding: EdgeInsets.fromLTRB(
                        _margen(context),
                        MpTokens.space8,
                        _margen(context),
                        MpTokens.space32,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate(_cuerpo()),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _cuerpo() {
    final s = context.mp;

    if (_data.vacantes.isEmpty) return [_encabezado(), _vacio()];

    final sinPostulaciones = _data.sinPostulaciones;

    return [
      _encabezado(),
      const SizedBox(height: MpTokens.space16),
      _periodo(),
      const SizedBox(height: MpTokens.space16),
      _resumen(),
      const SizedBox(height: MpTokens.space24),
      Text(
        tr('Vacantes por postulaciones'),
        style: MpTokens.h2.copyWith(color: s.text, fontSize: 17),
      ),
      const SizedBox(height: MpTokens.space12),
      MpCard(
        radius: MpTokens.radiusXL,
        child: Column(
          children: [
            for (var i = 0; i < _data.vacantes.length; i++) ...[
              if (i > 0) ...[
                const SizedBox(height: MpTokens.space16),
                Container(height: 1, color: s.border),
                const SizedBox(height: MpTokens.space16),
              ],
              _fila(_data.vacantes[i]),
            ],
          ],
        ),
      ),
      if (sinPostulaciones.isNotEmpty) ...[
        const SizedBox(height: MpTokens.space24),
        _avisoSinPostulaciones(sinPostulaciones.length),
      ],
      const SizedBox(height: MpTokens.space16),
      _queNoSeMide(),
    ];
  }

  Widget _encabezado() {
    final s = context.mp;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (Navigator.of(context).canPop()) ...[
          MpIconButton(
            icon: CupertinoIcons.chevron_left,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: MpTokens.space12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Rendimiento'), style: MpTokens.h1.copyWith(color: s.text)),
              const SizedBox(height: MpTokens.space4),
              Text(
                tr('Qué vacantes atraen candidatos y cuáles no.'),
                style: MpTokens.body.copyWith(
                  color: s.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: MpTokens.space8),
        MpIconButton(icon: CupertinoIcons.refresh, onPressed: _load),
      ],
    );
  }

  Widget _vacio() {
    return Padding(
      padding: const EdgeInsets.only(top: MpTokens.space32),
      child: MpEmptyState(
        icon: _data.error
            ? CupertinoIcons.exclamationmark_triangle
            : CupertinoIcons.chart_bar,
        title: _data.error
            ? tr('No pudimos cargar el rendimiento')
            : tr('Todavía no publicaste vacantes'),
        message: _data.error
            ? tr('Revisá tu conexión y volvé a intentar.')
            : tr('Con dos o más vacantes vas a poder compararlas y ver cuál funciona mejor.'),
        actionLabel: _data.error ? tr('Reintentar') : tr('Publicar vacante'),
        onAction: _data.error
            ? _load
            : () => Navigator.of(context)
                .push(
                  CupertinoPageRoute(
                    builder: (_) => const EmpresaPublicarVacanteScreen(),
                  ),
                )
                .then((_) => _load()),
      ),
    );
  }

  /// Ancho de cada casilla para que entren en una fila en compu y en dos
  /// filas en el celular.
  double _anchoNumero(int n) {
    final total = MediaQuery.sizeOf(context).width - _margen(context) * 2;
    final porFila = total > 600 ? n : 3;
    return (total - 8 * (porFila - 1)) / porFila - 0.5;
  }

  Widget _periodo() {
    const opciones = <(int?, String)>[
      (7, 'Últimos 7 días'),
      (30, 'Últimos 30 días'),
      (null, 'Desde siempre'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in opciones)
          // cpFiltro se estira a todo el ancho si nadie lo limita.
          IntrinsicWidth(
            child: cpFiltro(tr(o.$2), _dias == o.$1, () {
              if (_dias == o.$1) return;
              setState(() => _dias = o.$1);
              _load();
            }),
          ),
      ],
    );
  }

  Widget _resumen() {

    final items = <({String valor, String etiqueta})>[
      (valor: '${_data.vacantes.length}', etiqueta: tr('Vacantes')),
      (valor: '${_data.activas}', etiqueta: tr('Activas')),
      if (_data.totalVistas != null)
        (valor: '${_data.totalVistas}', etiqueta: tr('Vistas')),
      (valor: '${_data.totalPostulaciones}', etiqueta: tr('Postulaciones')),
      if (!_data.entrevistasNoDisponibles)
        (valor: '${_data.totalEntrevistas}', etiqueta: tr('Entrevistas')),
      (valor: '${_data.contratados}', etiqueta: tr('Contratados')),
    ];

    // Boceto: casillas de color separadas, número en serif.
    const colores = [
      Color(0xFFFFE7A3),
      Color(0xFFCDEFE0),
      Color(0xFFE3DCFF),
      Color(0xFFCFE2FA),
      Color(0xFFFFD6E0),
      Color(0xFFFDE1C8),
    ];
    final dias = _data.diasHastaContratar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: _anchoNumero(items.length),
                child: cpNumeroChico(items[i].valor, items[i].etiqueta,
                    colores[i % colores.length]),
              ),
          ],
        ),
        if (dias != null) ...[
          const SizedBox(height: MpTokens.space12),
          Text(
            dias < 1
                ? tr('Tiempo hasta contratar: menos de un día en promedio.')
                : tr('Tiempo hasta contratar: {1} días en promedio, desde que se postulan.',
                    {'1': dias.round().toString()}),
            style: MpTokens.body.copyWith(
                color: context.mp.textSecondary, fontSize: 14),
          ),
        ],
      ],
    );
  }

  Widget _fila(RendimientoVacante v) {
    final s = context.mp;
    final maximo = _data.maxPostulaciones;
    final fraccion = maximo == 0 ? 0.0 : v.postulaciones / maximo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                v.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MpTokens.label.copyWith(color: s.text),
              ),
            ),
            if (!v.activa) ...[
              const SizedBox(width: MpTokens.space8),
              MpStatusBadge(label: tr('Pausada'), status: MpStatus.paused),
            ],
          ],
        ),
        const SizedBox(height: MpTokens.space8),
        Row(
          children: [
            Expanded(
              child: MpProgressBar(
                value: fraccion,
                color: v.postulaciones == 0
                    ? MpTokens.danger
                    : MpTokens.primary,
              ),
            ),
            const SizedBox(width: MpTokens.space12),
            Text(
              '${v.postulaciones}',
              style: MpTokens.label.copyWith(
                color: v.postulaciones == 0 ? MpTokens.danger : s.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: MpTokens.space4),
        Text(
          [
            if (v.vistas != null)
              '${v.vistas} ${tr(v.vistas == 1 ? 'vista' : 'vistas')}',
            '${v.postulaciones} '
                '${tr(v.postulaciones == 1 ? 'postulación' : 'postulaciones')}',
            // De cada 100 que la vieron, cuántos se postularon. Solo con
            // suficientes vistas para que el porcentaje diga algo.
            if (v.vistas != null && v.vistas! >= 10)
              tr('{1}% se postuló', {
                '1': (v.postulaciones * 100 / v.vistas!).clamp(0, 100).round().toString()
              }),
            if (!_data.entrevistasNoDisponibles)
              '${v.entrevistas} '
                  '${tr(v.entrevistas == 1 ? 'entrevista' : 'entrevistas')}',
          ].join('  ·  '),
          style: MpTokens.micro.copyWith(color: s.textTertiary),
        ),
      ],
    );
  }

  Widget _avisoSinPostulaciones(int cuantas) {
    return MpBanner(
      icon: CupertinoIcons.exclamationmark_circle,
      title: cuantas == 1
          ? tr('Una vacante sin postulaciones')
          : tr('{1} vacantes sin postulaciones', {'1': cuantas}),
      message: tr('Puede ser que les falten descripción o habilidades: sin esos datos el match no las recomienda. También puede ser que todavía no las vio nadie.'),
      color: MpTokens.premium,
    );
  }

  Widget _queNoSeMide() {
    final s = context.mp;

    return MpBanner(
      icon: CupertinoIcons.info,
      title: tr('Sobre estos números'),
      message: tr('Las vistas se cuentan desde el 30/11/2026: lo anterior no quedó registrado. El porcentaje de postulación aparece cuando una vacante llega a 10 vistas. El costo por contratación todavía no se calcula.'),
      color: s.textTertiary,
    );
  }
}
