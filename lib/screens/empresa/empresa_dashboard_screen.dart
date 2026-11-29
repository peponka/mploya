import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../../widgets/ds/adaptive_sheet.dart';

import 'package:flutter/services.dart' show SystemMouseCursors;
import '../../services/coach_mark_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import 'empresa_actividad_screen.dart';
import 'empresa_busqueda_screen.dart';
import 'empresa_video_pitch_screen.dart';
import 'empresa_dashboard_data.dart';
import 'empresa_entrevistas_screen.dart';
import 'empresa_mensajes_screen.dart';
import 'empresa_perfil_screen.dart';
import 'empresa_pipeline_screen.dart';
import 'empresa_publicar_vacante_screen.dart';
import 'empresa_rendimiento_screen.dart';
import 'empresa_talent_feed_screen.dart';
import 'empresa_vacantes_screen.dart';
import '../../l10n/tr.dart';
import 'empresa_contrataciones_screen.dart';
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;

/// Dashboard de Empresa.
///
/// RECONSTRUIDO desde `dashboard empresa.png` (09. Dashboard Empresa).
/// La composición nace del PNG, no de la pantalla anterior.
///
/// Orden exacto del mockup, de arriba hacia abajo:
///   1. Saludo "Hola, {empresa} 👋" + subtítulo, campana suelta con badge
///   2. Cuatro KPI en una fila: ícono tenue, número grande, etiqueta 2 líneas, enlace
///   3. "Pipeline general" + enlace  →  tarjeta de 5 etapas con chevrons,
///      barra de píldoras y porcentajes
///   4. "Rendimiento" + selector de período  →  DOS tarjetas lado a lado
///   5. "Evolución de contrataciones" con eje y curva
///   6. "Accesos rápidos": 5 tarjetas, sólo la primera con círculo relleno
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// Auditada y contenida el 12/8/2026, POLISH VISUAL el 15/8/2026. El KPI dice
/// "Ofertas aceptadas" porque eso es lo que cuenta
/// (`job_applications.status = accepted`): el sistema no puede registrar
/// contrataciones. El "Pipeline general" SÍ se muestra, con 4 de las 5 etapas
/// del mockup — todas columnas reales; "Contratados" queda afuera porque
/// ningún dato real la respalda. La evolución de contrataciones, las fuentes
/// y los tiempos por etapa siguen OCULTOS (backend inexistente) pero ahora con
/// un estado vacío que explica qué falta en vez de desaparecer sin más.
///
/// ADENDA 29/8/2026: se agregó un coach mark (no está en el mockup) sobre
/// "Publicar vacante" y "Buscar candidatos" — reemplaza al viejo tour de 5
/// pantallas que se sacó de la app entera (ver `CoachMarkService`). No cambia
/// el diseño de esta pantalla, sólo señala dos tarjetas ya existentes la
/// primera vez que la empresa entra.
///
/// ADENDA 10/9/2026, con OK explícito de Pedro: se agrega un banner de
/// "Completá tu perfil" entre el saludo y los KPI cuando `about` o `headline`
/// están vacíos (mismo criterio que `PerfilEmpresa.perfilIncompleto`). Antes
/// ese aviso sólo vivía dentro de "Mi perfil" — una pantalla escondida en el
/// menú "+" — así que una empresa nueva podía no verlo nunca. El resto de la
/// pantalla sigue congelado.
///
class EmpresaDashboardScreen extends StatefulWidget {
  final int unreadNotifications;

  /// Datos ya resueltos. Sirve para renderizar la pantalla sin backend
  /// (comparación visual contra el PNG en los golden tests). En producción va
  /// nulo y los datos se cargan de Supabase.
  final EmpresaDashboardData? previewData;

  const EmpresaDashboardScreen({
    super.key,
    this.unreadNotifications = 0,
    this.previewData,
  });

  @override
  State<EmpresaDashboardScreen> createState() => _EmpresaDashboardScreenState();
}

class _EmpresaDashboardScreenState extends State<EmpresaDashboardScreen> {
  EmpresaDashboardData _data = EmpresaDashboardData.empty;
  bool _loading = true;
  String _period = tr('Este mes');

  /// Colores de las 4 etapas reales del embudo (Postulados/Screening/
  /// Entrevistas/Oferta), en el orden del mockup. La 5ª etapa del PNG
  /// ("Contratados") no tiene dato real que la respalde — ver
  /// `empresa_dashboard_data.dart`.
  static const _stageColors = <Color>[
    MpTokens.primary,
    MpTokens.catBlue,
    MpTokens.catOrange,
    MpTokens.catGreen,
  ];

  static const _stageIcons = <IconData>[
    CupertinoIcons.doc_text,
    CupertinoIcons.search,
    CupertinoIcons.person_2,
    CupertinoIcons.check_mark_circled,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      // Render aislado (golden tests): sin coach marks, sin SharedPreferences.
      _data = widget.previewData!;
      _loading = false;
      return;
    }
    _load();
    // Reemplaza al viejo tour de 5 pantallas (ADENDA 29/8/2026, ver
    // CoachMarkService.showEmpresaDashboardTour): señala los dos accesos
    // rápidos reales una sola vez, la primera vez que la empresa entra acá.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) CoachMarkService.showEmpresaDashboardTour(context);
    });
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    final data = await loadEmpresaDashboard();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  void _push(Widget screen) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));
  }

  Future<void> _pickPeriod() async {
    final options = [tr('Esta semana'), tr('Este mes'), tr('Este trimestre'), tr('Este año')];
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(tr('Período')),
        actions: [
          for (final option in options)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                setState(() => _period = option);
              },
              child: Text(option),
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
                        // En escritorio la MISMA composición, centrada y con
                        // más aire. No se convierte en otro dashboard.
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
        if (!MpShellScope.isDesktop(context) && !wide)
          _heroMovil()
        else if (!MpShellScope.isDesktop(context))
          _greeting(wide)
        else
          _heroEscritorio(),
        if (_data.perfilIncompleto) ...[
          SizedBox(height: wide ? MpTokens.space20 : MpTokens.space16),
          _bannerPerfilIncompleto(),
        ],
        if (wide) ...[
          SizedBox(height: wide ? MpTokens.space24 : MpTokens.space20),
          _kpiRow(wide),
        ],
        SizedBox(height: wide ? MpTokens.space32 : MpTokens.space24),
        // PIPELINE GENERAL — oculto mientras el pipeline ATS no esté soportado
        // de punta a punta. El embudo mezclaba etapas confiables
        // (`job_applications`) con una que no lo es: "Contratados" leía
        // `ats_status = 'hired'`, un valor que ninguna ruta productiva escribe.
        // Un embudo con una etapa muerta no es "casi correcto": sus porcentajes
        // salen mal enteros. En producción `funnel` viene vacío y este bloque
        // no se dibuja.
        if (_data.hasFunnel) ...[
          _sectionTitle(tr('Mis candidatos'), tr('Ver todos'),
              () => _push(const EmpresaPipelineScreen())),
          const SizedBox(height: MpTokens.space12),
          _pipelineCard(wide),
          SizedBox(height: wide ? MpTokens.space32 : MpTokens.space24),
        ],
        _performanceHeader(),
        const SizedBox(height: MpTokens.space12),
        // Las dos tarjetas van LADO A LADO también en móvil: así está el PNG.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _sourcesCard(wide)),
              SizedBox(width: wide ? MpTokens.space16 : MpTokens.space12),
              Expanded(child: _stageTimeCard(wide)),
            ],
          ),
        ),
        SizedBox(height: wide ? MpTokens.space16 : MpTokens.space12),
        _trendCard(wide),
        SizedBox(height: wide ? MpTokens.space32 : MpTokens.space24),
        _quickActions(wide),
      ],
    );
  }

  // ── Escritorio (25/11/2026) ───────────────────────────────────────────────
  //
  // Composición de las muestras de Pedro (Glassdoor Recruiter, LinkedIn home,
  // Claro personas): portada azul con saludo en serif, y debajo tres columnas
  // — empresa a la izquierda, lo importante al centro, accesos a la derecha.
  // Sólo datos reales de `EmpresaDashboardData`; nada inventado.

  String _saludoHora() {
    final h = DateTime.now().hour;
    if (h < 12) return tr('Buen día');
    if (h < 20) return tr('Buenas tardes');
    return tr('Buenas noches');
  }

  Widget _escritorio() {
    final d = MpDesk.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _portadaEscritorio(),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, c) {
              final tres = c.maxWidth >= 1080;
              final centro = _columnaCentro(d);
              final derecha = _columnaDerecha(d);
              if (!tres) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [centro, const SizedBox(height: 20), derecha],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 270, child: _columnaIzquierda(d)),
                  const SizedBox(width: 20),
                  Expanded(child: centro),
                  const SizedBox(width: 20),
                  SizedBox(width: 290, child: derecha),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _portadaEscritorio() {
    final name =
        _data.companyName.isEmpty ? tr('tu empresa') : _data.companyName;
    final enProceso = _data.candidatosEnProceso;
    final activas = _data.vacantesActivas;
    return Container(
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      // Más bajo (29/11/2026): deja ver más información sin bajar.
      padding: const EdgeInsets.fromLTRB(44, 28, 32, 28),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_saludoHora()}, $name',
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    color: Color(0xFFFFFFFF),
                    fontSize: 46,
                    height: 1.02,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  enProceso == 0 && activas == 0
                      ? tr('Publicá tu primera vacante y empezá a recibir videos de candidatos.')
                      : tr('Tenés {1} candidatos en proceso y {2} vacantes activas.', {
                          '1': enProceso,
                          '2': activas,
                        }),
                  style: const TextStyle(
                    color: Color(0xE6FFFFFF),
                    fontSize: 17,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _PildoraPortada(
                      label: enProceso > 0
                          ? tr('Ver candidatos')
                          : tr('Buscar candidatos'),
                      relleno: true,
                      onTap: () => _push(enProceso > 0
                          ? const EmpresaPipelineScreen()
                          : const EmpresaTalentFeedScreen()),
                    ),
                    _PildoraPortada(
                      label: tr('Publicar vacante'),
                      relleno: false,
                      onTap: () => _push(const EmpresaPublicarVacanteScreen()),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 24),
          const _IlustracionPortada(),
        ],
      ),
    );
  }

  Widget _tarjeta(MpDesk d, {required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: d.border),
      ),
      child: child,
    );
  }

  Widget _tituloSerif(MpDesk d, String t, {String? accion, VoidCallback? onAccion}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 25,
              letterSpacing: -0.4,
              height: 1.1,
              color: d.text,
            ),
          ),
        ),
        if (accion != null)
          _EnlaceEscritorio(label: accion, onTap: onAccion),
      ],
    );
  }

  Widget _columnaIzquierda(MpDesk d) {
    final name =
        _data.companyName.isEmpty ? tr('Tu empresa') : _data.companyName;
    final inicial = name.trim().isEmpty ? 'M' : name.trim()[0].toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: d.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 64, color: const Color(0xFFFFF4D6)),
              Transform.translate(
                offset: const Offset(20, -28),
                child: Container(
                  width: 58,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: MpTokens.ink,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: d.surface, width: 3),
                  ),
                  child: Text(
                    inicial,
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Transform.translate(
                  offset: const Offset(0, -16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: d.text,
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Cada cifra abre su lista (29/11/2026).
                      _filaDato(d, tr('Vacantes activas'), _data.vacantesActivas,
                          () => requestEmpresaTabNotifier.value = 6),
                      _filaDato(d, tr('Candidatos en proceso'),
                          _data.candidatosEnProceso,
                          () => requestEmpresaTabNotifier.value = 1),
                      const SizedBox(height: 12),
                      _EnlaceEscritorio(
                        label: tr('Ver perfil de empresa'),
                        onTap: () => _push(const EmpresaPerfilScreen()),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _tarjeta(
          d,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Esta semana'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: d.text),
              ),
              const SizedBox(height: 14),
              _numeroGrande(d, _data.entrevistasSemana, tr('Entrevistas esta semana'),
                  () => _push(const EmpresaEntrevistasScreen())),
              const SizedBox(height: 12),
              _numeroGrande(d, _data.contratacionesMes, tr('Ofertas aceptadas este mes'),
                  () => _push(const EmpresaRendimientoScreen())),
            ],
          ),
        ),
      ],
    );
  }

  Widget _filaDato(MpDesk d, String label, int value, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 13.5, color: d.text2)),
              ),
              Text(
                '$value →',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: MpTokens.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numeroGrande(MpDesk d, int value, String label, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(
                '$value',
                style: TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 36,
                  height: 1,
                  color: d.text,
                ),
              ),
            ),
            Expanded(
              child: Text(label, style: TextStyle(fontSize: 13.5, height: 1.35, color: d.text2)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _columnaCentro(MpDesk d) {
    final pasos = <_PasoMejora>[
      _PasoMejora(
        titulo: tr('Completá el perfil de tu empresa'),
        detalle: tr('Los candidatos saben quiénes son antes de postularse.'),
        hecho: !_data.perfilIncompleto,
        accion: tr('Completar'),
        onTap: () => _push(const EmpresaPerfilScreen()),
      ),
      _PasoMejora(
        titulo: tr('Publicá tu primera vacante'),
        detalle: _data.vacantesActivas > 0
            ? tr('Ya tenés {1} activas.', {'1': _data.vacantesActivas})
            : tr('Es gratis y sin tarjeta.'),
        hecho: _data.vacantesActivas > 0,
        accion: tr('Publicar'),
        onTap: () => _push(const EmpresaPublicarVacanteScreen()),
      ),
      _PasoMejora(
        titulo: tr('Subí el video de tu empresa'),
        detalle: tr('Mostrá el equipo y la oficina en 60 segundos.'),
        hecho: false,
        accion: tr('Subir'),
        onTap: () => _push(const EmpresaVideoPitchScreen()),
      ),
    ];
    pasos.sort((a, b) => (a.hecho ? 1 : 0) - (b.hecho ? 1 : 0));

    final etapas = _data.funnel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mejorá tus resultados (como el checklist de Glassdoor).
        Container(
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: MpTokens.ink, width: 1.5),
            boxShadow: MpTokens.hardShadow(),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: const Color(0xFFDDF6EA),
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                child: _tituloSerif(d, tr('Mejorá tus resultados')),
              ),
              for (var i = 0; i < pasos.length; i++)
                _filaPaso(d, pasos[i], i + 1, ultima: i == pasos.length - 1),
            ],
          ),
        ),
        const SizedBox(height: 20),
        MpStatRow(cards: [
          MpStatCard(
            label: tr('Vacantes activas'),
            value: '${_data.vacantesActivas}',
            icon: CupertinoIcons.briefcase,
            accent: MpAccent.blue,
            link: tr('Ver todas'),
            onTap: () => _push(const EmpresaVacantesScreen()),
          ),
          MpStatCard(
            label: tr('Candidatos en proceso'),
            value: '${_data.candidatosEnProceso}',
            icon: CupertinoIcons.person_2,
            accent: MpAccent.teal,
            link: tr('Ver candidatos'),
            onTap: () => _push(const EmpresaPipelineScreen()),
          ),
          MpStatCard(
            label: tr('Entrevistas esta semana'),
            value: '${_data.entrevistasSemana}',
            icon: CupertinoIcons.calendar,
            accent: MpAccent.amber,
            link: tr('Ver agenda'),
            onTap: () => _push(const EmpresaEntrevistasScreen()),
          ),
        ]),
        if (etapas.isNotEmpty) ...[
          const SizedBox(height: 20),
          _tarjeta(
            d,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tituloSerif(d, tr('Tu proceso'),
                    accion: tr('Abrir tablero'),
                    onAccion: () => _push(const EmpresaPipelineScreen())),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (var i = 0; i < etapas.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          decoration: BoxDecoration(
                            color: const [
                              Color(0xFFE8F0FF),
                              Color(0xFFFFF4D6),
                              Color(0xFFDDF6EA),
                              Color(0xFFEDE7FF),
                              Color(0xFFF1F4F8),
                            ][i % 5],
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${etapas[i].value}',
                                style: TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 32,
                                  height: 1,
                                  color: d.text,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                etapas[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: d.text2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        // Barra de "Preguntale a Mploya": abre la búsqueda de talento.
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _push(const EmpresaBusquedaScreen()),
            child: Container(
              height: 58,
              padding: const EdgeInsets.only(left: 22, right: 8),
              decoration: BoxDecoration(
                color: d.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: MpTokens.ink, width: 1.5),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.sparkles, size: 19, color: MpTokens.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr('Buscá talento: "diseñadora UX con inglés en Asunción"'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: d.text3),
                    ),
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: MpTokens.ink,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(CupertinoIcons.arrow_right, size: 18, color: Color(0xFFFFFFFF)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _filaPaso(MpDesk d, _PasoMejora paso, int n, {required bool ultima}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
      decoration: BoxDecoration(
        border: ultima ? null : Border(bottom: BorderSide(color: d.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: paso.hecho ? const Color(0xFF12A46B) : MpTokens.ink,
              shape: BoxShape.circle,
            ),
            child: paso.hecho
                ? const Icon(CupertinoIcons.checkmark, size: 15, color: Color(0xFFFFFFFF))
                : Text(
                    '$n',
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  paso.titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: paso.hecho ? d.text3 : d.text,
                    decoration: paso.hecho ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(paso.detalle, style: TextStyle(fontSize: 13.5, color: d.text2)),
              ],
            ),
          ),
          if (!paso.hecho) ...[
            const SizedBox(width: 12),
            MpButton(
              label: paso.accion,
              size: MpButtonSize.small,
              onPressed: paso.onTap,
            ),
          ],
        ],
      ),
    );
  }

  Widget _columnaDerecha(MpDesk d) {
    final accesos = <(IconData, String, Color, Color, VoidCallback)>[
      (CupertinoIcons.play_rectangle, tr('Ver talento'), const Color(0xFFFFF4D6), const Color(0xFF7A5300),
          () => _push(const EmpresaTalentFeedScreen())),
      (CupertinoIcons.search, tr('Buscar con IA'), const Color(0xFFE8F0FF), MpTokens.primary,
          () => _push(const EmpresaBusquedaScreen())),
      (CupertinoIcons.calendar, tr('Entrevistas'), const Color(0xFFDDF6EA), const Color(0xFF0E7A4F),
          () => _push(const EmpresaEntrevistasScreen())),
      (CupertinoIcons.chart_bar_alt_fill, tr('Informes'), const Color(0xFFEDE7FF), const Color(0xFF5B3FD6),
          () => _push(const EmpresaRendimientoScreen())),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tarjeta(
          d,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Accesos rápidos'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: d.text),
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.15,
                children: [
                  for (final a in accesos)
                    _AccesoRapido(icon: a.$1, label: a.$2, fondo: a.$3, color: a.$4, onTap: a.$5),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4D6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Respondé en 48 horas'),
                style: TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 24,
                  height: 1.1,
                  letterSpacing: -0.3,
                  color: d.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('Los candidatos que reciben respuesta rápido tienen más ganas de seguir en el proceso.'),
                style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF4A3A10)),
              ),
              const SizedBox(height: 16),
              MpButton(
                label: tr('Ver mensajes'),
                size: MpButtonSize.small,
                onPressed: () => _push(const EmpresaMensajesScreen()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── 1. Saludo ─────────────────────────────────────────────────────────────

  /// Portada de escritorio: saludo, un resumen en una frase y las dos
  /// acciones más usadas, sobre el degradado de marca.
  Widget _heroEscritorio() {
    final name =
        _data.companyName.isEmpty ? tr('tu empresa') : _data.companyName;
    final enProceso = _data.candidatosEnProceso;
    final activas = _data.vacantesActivas;
    return MpHeroBanner(
      title: tr('Hola, {1}', {'1': name}),
      subtitle: enProceso == 0 && activas == 0
          ? tr('Publicá tu primera vacante y empezá a recibir videos de candidatos.')
          : tr('Tenés {1} candidatos en proceso y {2} vacantes activas.', {
              '1': enProceso,
              '2': activas,
            }),
      primaryLabel: tr('Publicar vacante'),
      primaryIcon: CupertinoIcons.add,
      onPrimary: () => _push(const EmpresaPublicarVacanteScreen()),
      secondaryLabel: tr('Ver candidatos'),
      onSecondary: () => _push(const EmpresaPipelineScreen()),
    );
  }

  // ── Celular (boceto 60, aprobado 26/11/2026) ────────────────────────────
  Widget _heroMovil() {
    Widget numero(int n, String t, Color fondo, VoidCallback onTap) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$n',
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 30,
                        height: 1,
                        color: MpTokens.ink)),
                const SizedBox(height: 3),
                Text(t,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: MpTokens.ink)),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(tr('Panel'),
                  style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 34,
                      height: 1.05,
                      letterSpacing: -0.6,
                      color: MpTokens.ink)),
            ),
            const EmpresaHeaderActions(),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: MpTokens.primary,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: MpTokens.ink, width: 1.5),
            boxShadow: const [BoxShadow(color: MpTokens.ink, offset: Offset(0, 5))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_saludoHora(),
                  style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 30,
                      height: 1.04,
                      color: Color(0xFFFFFFFF))),
              const SizedBox(height: 4),
              Text(tr('Así va tu proceso de contratación.'),
                  style: const TextStyle(
                      fontSize: 13.5, color: Color(0xE6FFFFFF))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: numero(_data.vacantesActivas, tr('vacantes activas'),
                        const Color(0xFFFFC93C),
                        () => requestEmpresaTabNotifier.value = 6)),
                const SizedBox(width: 8),
                Expanded(
                    child: numero(_data.candidatosEnProceso,
                        tr('candidatos en proceso'), const Color(0xFF7FE0B6),
                        () => requestEmpresaTabNotifier.value = 1)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: numero(_data.entrevistasSemana,
                        tr('entrevistas esta semana'), const Color(0xFFB9A7FF),
                        () => _push(const EmpresaEntrevistasScreen()))),
                const SizedBox(width: 8),
                Expanded(
                    child: numero(_data.contratacionesMes, tr('ofertas aceptadas'),
                        const Color(0xFFFFFFFF),
                        () => _push(const EmpresaContratacionesScreen()))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _greeting(bool wide) {
    final s = context.mp;
    final name = _data.companyName.isEmpty ? tr('tu empresa') : _data.companyName;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Hola, {1} 👋', {'1': name}),
                style: MpTokens.h1.copyWith(
                  color: s.text,
                  fontSize: wide ? 30 : 26,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: MpTokens.space4),
              Text(
                tr('Así va tu proceso de contratación'),
                style: MpTokens.body.copyWith(
                  color: s.textSecondary,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: MpTokens.space12),
        // Campana SUELTA: en el mockup no tiene contenedor ni fondo.
        GestureDetector(
          onTap: () => _push(const EmpresaActividadScreen()),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, right: 2),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(CupertinoIcons.bell, size: 27, color: s.text),
                if (widget.unreadNotifications > 0)
                  Positioned(
                    top: -8,
                    right: -9,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      constraints: const BoxConstraints(minWidth: 22),
                      decoration: BoxDecoration(
                        color: MpTokens.primary,
                        borderRadius: BorderRadius.circular(
                          MpTokens.radiusPill,
                        ),
                        border: Border.all(color: s.bg, width: 2),
                      ),
                      child: Text(
                        '${widget.unreadNotifications}',
                        textAlign: TextAlign.center,
                        style: MpTokens.micro.copyWith(
                          color: const Color(0xFFFFFFFF),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Mismo texto y acción que `EmpresaPerfilScreen._bannerIncompleto()`, pero
  /// visible desde el primer momento: acá es donde la empresa realmente
  /// aterriza, no dentro de "Mi perfil".
  Widget _bannerPerfilIncompleto() {
    return MpBanner(
      icon: CupertinoIcons.pencil_outline,
      title: tr('Tu perfil está incompleto'),
      message: tr('Los candidatos ven esta ficha antes de postularse. Sumá una descripción y un titular para que sepan quién sos.'),
      actionLabel: tr('Completar perfil'),
      onAction: () => _push(const EmpresaPerfilScreen()),
    );
  }

  // ── 2. KPIs ───────────────────────────────────────────────────────────────

  Widget _kpiRow(bool wide) {
    final kpis = <_Kpi>[
      _Kpi(
        icon: CupertinoIcons.briefcase,
        color: MpTokens.primary,
        value: _data.vacantesActivas,
        label: tr('Vacantes\nactivas'),
        link: tr('Ver todas'),
        onTap: () => _push(const EmpresaVacantesScreen()),
      ),
      _Kpi(
        icon: CupertinoIcons.person_2,
        color: MpTokens.primary,
        value: _data.candidatosEnProceso,
        label: tr('Candidatos\nen proceso'),
        link: tr('Ver candidatos'),
        onTap: () => _push(const EmpresaPipelineScreen()),
      ),
      _Kpi(
        icon: CupertinoIcons.calendar,
        color: MpTokens.primary,
        value: _data.entrevistasSemana,
        label: tr('Entrevistas\nesta semana'),
        link: tr('Ver agenda'),
        onTap: () => _push(const EmpresaEntrevistasScreen()),
      ),
      _Kpi(
        icon: CupertinoIcons.check_mark_circled,
        color: MpTokens.primary,
        value: _data.contratacionesMes,
        // `accepted` de job_applications. NO es una contratación: el sistema
        // todavía no puede registrar contrataciones.
        label: tr('Ofertas\naceptadas'),
        link: tr('Ver informes'),
        onTap: () => _push(const EmpresaRendimientoScreen()),
      ),
    ];

    if (MpShellScope.isDesktop(context)) {
      return MpStatRow(cards: [
        for (var i = 0; i < kpis.length; i++)
          MpStatCard(
            label: kpis[i].label.replaceAll('\n', ' '),
            value: '${kpis[i].value}',
            icon: kpis[i].icon,
            accent: MpAccent.at(i),
            link: kpis[i].link,
            onTap: kpis[i].onTap,
          ),
      ]);
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < kpis.length; i++) ...[
            if (i > 0)
              SizedBox(width: wide ? MpTokens.space16 : MpTokens.space8),
            Expanded(child: _kpiCard(kpis[i], wide)),
          ],
        ],
      ),
    );
  }

  Widget _kpiCard(_Kpi kpi, bool wide) {
    final s = context.mp;

    return MpCard(
      onTap: kpi.onTap,
      radius: MpTokens.radiusXL,
      padding: EdgeInsets.all(wide ? MpTokens.space20 : MpTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Ícono de contorno sobre un cuadrado de tinte MUY tenue.
          Container(
            width: wide ? 46 : 40,
            height: wide ? 46 : 40,
            decoration: BoxDecoration(
              color: kpi.color.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(MpTokens.radiusSM),
            ),
            child: Icon(kpi.icon, size: wide ? 24 : 21, color: kpi.color),
          ),
          SizedBox(height: wide ? MpTokens.space16 : MpTokens.space12),
          // El número es el elemento dominante de la tarjeta.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${kpi.value}',
              style: MpTokens.stat.copyWith(
                color: s.text,
                fontSize: wide ? 38 : 30,
                letterSpacing: -1.4,
              ),
            ),
          ),
          SizedBox(height: wide ? MpTokens.space8 : 6),
          // FittedBox y no wrap: con cuatro tarjetas en 393pt, "Contrataciones"
          // no entra y el wrap la partía a mitad de palabra ("Contratac /
          // iones"). Encogerla mantiene las dos líneas del mockup.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              kpi.label,
              style: MpTokens.body.copyWith(
                color: s.text,
                fontSize: wide ? 14.5 : 12.5,
                height: 1.28,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          SizedBox(height: wide ? MpTokens.space16 : MpTokens.space12),
          // El enlace se lee entero ("Ver pipeline", no "Ver pipel…").
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              kpi.link,
              maxLines: 1,
              style: MpTokens.label.copyWith(
                color: MpTokens.primary,
                fontSize: wide ? 14 : 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Encabezado de sección ─────────────────────────────────────────────────

  Widget _sectionTitle(String title, String? action, VoidCallback? onAction) {
    final s = context.mp;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            title,
            style: MpTokens.h2.copyWith(color: s.text, fontSize: 19),
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Text(
              action,
              style: MpTokens.label.copyWith(
                color: MpTokens.primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  // ── 3. Pipeline ───────────────────────────────────────────────────────────

  Widget _pipelineCard(bool wide) {
    final s = context.mp;
    final stages = _data.funnel;
    final total = stages.isEmpty ? 0 : stages.first.value;

    return MpCard(
      radius: MpTokens.radiusXL,
      padding: EdgeInsets.symmetric(
        horizontal: wide ? MpTokens.space24 : MpTokens.space12,
        vertical: wide ? MpTokens.space24 : MpTokens.space20,
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < stages.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 11),
                    child: Icon(
                      CupertinoIcons.chevron_right,
                      size: 12,
                      color: s.textTertiary,
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      // Ícono de contorno SIN fondo: así está en el mockup.
                      Icon(
                        _stageIcons[i],
                        size: wide ? 26 : 22,
                        color: _stageColors[i],
                      ),
                      SizedBox(height: wide ? MpTokens.space12 : MpTokens.space8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${stages[i].value}',
                          style: MpTokens.stat.copyWith(
                            color: s.text,
                            fontSize: wide ? 24 : 19,
                            letterSpacing: -0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tr(stages[i].label),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: MpTokens.caption.copyWith(
                            color: s.textSecondary,
                            fontSize: wide ? 13 : 10.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: wide ? MpTokens.space20 : MpTokens.space16),
          // En el mockup los tramos son de ancho PAREJO: la barra ordena las
          // etapas y el dato cuantitativo lo llevan los porcentajes de abajo.
          // Una etapa sin movimiento no ocupa tramo y deja cola gris.
          MpFunnelBar(
            height: wide ? 10 : 8,
            segments: [
              for (var i = 0; i < stages.length; i++)
                if (stages[i].value > 0)
                  MpFunnelSegment(
                    fraction: 1 / stages.length,
                    color: _stageColors[i],
                  ),
            ],
          ),
          SizedBox(height: wide ? MpTokens.space12 : MpTokens.space8),
          Row(
            children: [
              for (var i = 0; i < stages.length; i++)
                Expanded(
                  child: Text(
                    total <= 0
                        ? '0%'
                        : '${(stages[i].value / total * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: MpTokens.caption.copyWith(
                      color: s.textSecondary,
                      fontSize: wide ? 13 : 11,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 4. Rendimiento ────────────────────────────────────────────────────────

  Widget _performanceHeader() {
    final s = context.mp;

    return Row(
      children: [
        Expanded(
          child: Text(
            tr('Rendimiento'),
            style: MpTokens.h2.copyWith(color: s.text, fontSize: 19),
          ),
        ),
        GestureDetector(
          onTap: _pickPeriod,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: s.card,
              borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              border: Border.all(color: s.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.briefcase, size: 15, color: s.text),
                const SizedBox(width: 7),
                Text(
                  _period,
                  style: MpTokens.label.copyWith(color: s.text, fontSize: 13),
                ),
                const SizedBox(width: 6),
                Icon(
                  CupertinoIcons.chevron_down,
                  size: 12,
                  color: s.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _perfCard(bool wide, String title, Widget child) {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusXL,
      padding: EdgeInsets.all(wide ? MpTokens.space20 : MpTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: MpTokens.title.copyWith(
              color: s.text,
              fontSize: wide ? 16 : 13.5,
            ),
          ),
          SizedBox(height: wide ? MpTokens.space16 : MpTokens.space12),
          child,
        ],
      ),
    );
  }

  Widget _sourcesCard(bool wide) {
    return _perfCard(
      wide,
      tr('Fuentes de candidatos'),
      _data.hasSources
          ? MpDonutChart(
              size: wide ? 130 : 62,
              thickness: wide ? 26 : 14,
              compact: !wide,
              slices: [
                for (var i = 0; i < _data.sources.length; i++)
                  MpDonutSlice(
                    label: _data.sources[i].label,
                    value: _data.sources[i].value.toDouble(),
                    color: _stageColors[i % _stageColors.length],
                  ),
              ],
            )
          : _noData(
              wide,
              CupertinoIcons.chart_pie,
              tr('Todavía no registramos el origen de cada postulación.'),
            ),
    );
  }

  Widget _stageTimeCard(bool wide) {
    final s = context.mp;

    return _perfCard(
      wide,
      tr('Tiempo promedio por etapa'),
      _data.hasStageDays
          ? Column(
              children: [
                for (final entry in _data.stageDays.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MpTokens.space12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.key,
                                style: MpTokens.caption.copyWith(
                                  color: s.text,
                                  fontSize: wide ? 13.5 : 11.5,
                                ),
                              ),
                            ),
                            Text(
                              tr('{1} días', {'1': entry.value.toStringAsFixed(1)}),
                              style: MpTokens.caption.copyWith(
                                color: s.text,
                                fontSize: wide ? 13.5 : 11.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        MpProgressBar(value: (entry.value / 10).clamp(0, 1)),
                      ],
                    ),
                  ),
              ],
            )
          : _noData(
              wide,
              CupertinoIcons.time,
              tr('Necesitamos más movimientos de candidatos para calcularlo.'),
            ),
    );
  }

  /// Estado vacío: mantiene el volumen/jerarquía visual del bloque real (un
  /// ícono destacado + texto), en vez de un simple mensaje suelto, pero sin
  /// inventar ningún número. Explica qué falta, no que "hubo un error".
  Widget _noData(bool wide, IconData icon, String message) {
    final s = context.mp;

    return Container(
      height: wide ? 150 : 118,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 8),
      decoration: BoxDecoration(
        color: s.tint(s.textTertiary, alpha: 0.05),
        borderRadius: BorderRadius.circular(MpTokens.radiusMD),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: wide ? 40 : 34,
            height: wide ? 40 : 34,
            decoration: BoxDecoration(
              color: s.tint(s.textTertiary, alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: wide ? 20 : 17, color: s.textTertiary),
          ),
          const SizedBox(height: MpTokens.space8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: MpTokens.caption.copyWith(
              color: s.textTertiary,
              fontSize: wide ? 12.5 : 11,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  // ── 5. Evolución ──────────────────────────────────────────────────────────

  Widget _trendCard(bool wide) {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusXL,
      padding: EdgeInsets.all(wide ? MpTokens.space20 : MpTokens.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Evolución de contrataciones'),
            style: MpTokens.title.copyWith(
              color: s.text,
              fontSize: wide ? 16 : 15,
            ),
          ),
          SizedBox(height: wide ? MpTokens.space20 : MpTokens.space16),
          if (!_data.hasTrend)
            _noData(
              wide,
              CupertinoIcons.graph_square,
              tr('Sin contrataciones registradas en los últimos 6 meses.'),
            )
          else
            MpLineChart(
              showPointValues: true,
              showAxis: true,
              height: wide ? 200 : 150,
              labels: [for (final point in _data.hiringTrend) point.label],
              series: [
                MpLineSeries(
                  values: [for (final p in _data.hiringTrend) p.value],
                  color: MpTokens.primary,
                  filled: true,
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── 6. Accesos rápidos ────────────────────────────────────────────────────

  Widget _quickActions(bool wide) {
    final actions = <_QuickAction>[
      _QuickAction(
        icon: CupertinoIcons.add,
        label: tr('Publicar\nvacante'),
        color: MpTokens.primary,
        // Sólo la primera lleva círculo relleno, como en el mockup.
        solid: true,
        coachKey: cmEmpresaPublicarKey,
        onTap: () => _push(const EmpresaPublicarVacanteScreen()),
      ),
      _QuickAction(
        icon: CupertinoIcons.person_2,
        label: tr('Buscar\ncandidatos'),
        color: MpTokens.catBlue,
        coachKey: cmEmpresaBuscarKey,
        onTap: () => _push(const EmpresaTalentFeedScreen()),
      ),
      _QuickAction(
        icon: CupertinoIcons.calendar,
        label: tr('Agenda de\nentrevistas'),
        color: MpTokens.catOrange,
        onTap: () => _push(const EmpresaEntrevistasScreen()),
      ),
      _QuickAction(
        icon: CupertinoIcons.chart_bar_alt_fill,
        label: tr('Informes y\nmétricas'),
        color: MpTokens.catGreen,
        onTap: () => _push(const EmpresaRendimientoScreen()),
      ),
      _QuickAction(
        icon: CupertinoIcons.chat_bubble_2,
        label: tr('Mensajes\nrecientes'),
        color: MpTokens.primary,
        onTap: () => _push(const EmpresaMensajesScreen()),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(tr('Accesos rápidos'), null, null),
        const SizedBox(height: MpTokens.space12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0)
                  SizedBox(width: wide ? MpTokens.space16 : MpTokens.space8),
                Expanded(child: _quickActionCard(actions[i], wide)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickActionCard(_QuickAction action, bool wide) {
    final card = _quickActionCardBody(action, wide);
    return action.coachKey == null
        ? card
        : KeyedSubtree(key: action.coachKey, child: card);
  }

  Widget _quickActionCardBody(_QuickAction action, bool wide) {
    final s = context.mp;

    return MpCard(
      onTap: action.onTap,
      radius: MpTokens.radiusLG,
      padding: EdgeInsets.symmetric(
        horizontal: MpTokens.space4,
        vertical: wide ? MpTokens.space20 : MpTokens.space16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (action.solid)
            Container(
              width: wide ? 44 : 36,
              height: wide ? 44 : 36,
              decoration: BoxDecoration(
                color: action.color,
                shape: BoxShape.circle,
              ),
              child: Icon(
                action.icon,
                size: wide ? 24 : 20,
                color: const Color(0xFFFFFFFF),
              ),
            )
          else
            // Ícono desnudo, sin fondo: así están las otras cuatro.
            SizedBox(
              width: wide ? 44 : 36,
              height: wide ? 44 : 36,
              child: Icon(
                action.icon,
                size: wide ? 27 : 24,
                color: action.color,
              ),
            ),
          SizedBox(height: wide ? MpTokens.space12 : MpTokens.space8),
          // Mismo motivo que en los KPI: "entrevistas" no entra en 1/5 del
          // ancho y se partía. Se encoge en vez de romperse.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              action.label,
              textAlign: TextAlign.center,
              style: MpTokens.caption.copyWith(
                color: s.text,
                fontSize: wide ? 13.5 : 11,
                height: 1.28,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Kpi {
  final IconData icon;
  final Color color;
  final int value;
  final String label;
  final String link;
  final VoidCallback onTap;

  const _Kpi({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.link,
    required this.onTap,
  });
}

class _QuickAction {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool solid;

  /// Sólo en las dos primeras (Publicar vacante / Buscar candidatos), para
  /// el coach mark que reemplaza al tour de 5 pantallas — ver
  /// `CoachMarkService.showEmpresaDashboardTour`.
  final Key? coachKey;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.solid = false,
    this.coachKey,
  });
}


class _PasoMejora {
  final String titulo;
  final String detalle;
  final bool hecho;
  final String accion;
  final VoidCallback onTap;

  const _PasoMejora({
    required this.titulo,
    required this.detalle,
    required this.hecho,
    required this.accion,
    required this.onTap,
  });
}

/// Botón tipo píldora sobre la portada azul: blanco relleno o con borde.
class _PildoraPortada extends StatefulWidget {
  final String label;
  final bool relleno;
  final VoidCallback onTap;

  const _PildoraPortada({required this.label, required this.relleno, required this.onTap});

  @override
  State<_PildoraPortada> createState() => _PildoraPortadaState();
}

class _PildoraPortadaState extends State<_PildoraPortada> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
          decoration: BoxDecoration(
            color: widget.relleno
                ? (_hover ? const Color(0xFFF2F4F7) : const Color(0xFFFFFFFF))
                : (_hover ? const Color(0x1FFFFFFF) : const Color(0x00FFFFFF)),
            borderRadius: BorderRadius.circular(999),
            border: widget.relleno
                ? null
                : Border.all(color: const Color(0xFFFFFFFF), width: 1.5),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.relleno ? MpTokens.ink : const Color(0xFFFFFFFF),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjetas de video apiladas de la portada (sin fotos de stock).
class _IlustracionPortada extends StatelessWidget {
  const _IlustracionPortada();

  @override
  Widget build(BuildContext context) {
    Widget tarjeta(Color c, double angulo, {Widget? child}) => Transform.rotate(
          angle: angulo,
          child: Container(
            width: 118,
            height: 168,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(18),
              boxShadow: MpTokens.hardShadow(color: const Color(0xFF0A3A9A), y: 7),
            ),
            child: child,
          ),
        );
    return SizedBox(
      width: 300,
      height: 190,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 10, top: 14, child: tarjeta(const Color(0xFFFFC93C), -0.16)),
          Positioned(
            left: 92,
            top: 0,
            child: tarjeta(
              const Color(0xFFFFFFFF),
              0.05,
              child: Center(
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(color: MpTokens.primary, shape: BoxShape.circle),
                  child: const Icon(CupertinoIcons.play_fill, color: Color(0xFFFFFFFF), size: 22),
                ),
              ),
            ),
          ),
          Positioned(left: 176, top: 20, child: tarjeta(const Color(0xFF7FE0B6), 0.2)),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: MpTokens.ink,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                '92% match',
                style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Enlace de texto con flecha ("Ver todos →").
class _EnlaceEscritorio extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _EnlaceEscritorio({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: d.text),
            ),
            const SizedBox(width: 4),
            Icon(CupertinoIcons.arrow_right, size: 13, color: d.text),
          ],
        ),
      ),
    );
  }
}

/// Mosaico de acceso rápido (estilo Claro personas): ícono en color suave.
class _AccesoRapido extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color fondo;
  final Color color;
  final VoidCallback onTap;

  const _AccesoRapido({
    required this.icon,
    required this.label,
    required this.fondo,
    required this.color,
    required this.onTap,
  });

  @override
  State<_AccesoRapido> createState() => _AccesoRapidoState();
}

class _AccesoRapidoState extends State<_AccesoRapido> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _hover ? MpTokens.ink : d.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: widget.fondo, borderRadius: BorderRadius.circular(13)),
                child: Icon(widget.icon, size: 21, color: widget.color),
              ),
              const SizedBox(height: 8),
              Text(
                widget.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: d.text, height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
