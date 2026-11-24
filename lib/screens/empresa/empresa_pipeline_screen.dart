import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../../widgets/ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../services/application_stage_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../../services/job_offer_service.dart';
import '../../widgets/empresa/cambio_etapa_sheet.dart';
import '../chat_inmail_screen.dart';
import 'empresa_candidato_perfil_screen.dart';
import 'empresa_candidatura_historial_screen.dart';
import 'empresa_crear_oferta_screen.dart';
import 'empresa_oferta_detalle_screen.dart';
import '../../navigation/main_navigation.dart'
    show requestEmpresaTabNotifier;
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../l10n/tr.dart';

/// Etapas del pipeline de Empresa.
///
/// ADENDA 30/8/2026 · ETAPA E1 DEL PLAN. Estas etapas eran las cuatro de
/// `connections.ats_status` (new | interviewing | hired | rejected). Se
/// cambian por las SEIS de `job_applications.status`, que es la vía canónica
/// de la migración 029: la anterior no la escribía ninguna ruta productiva
/// —el propio encabezado de esta pantalla lo dejó documentado el 12/8— así
/// que el Pipeline era una lista de lectura sobre una columna muerta y no
/// podía mover a nadie de etapa.
///
/// Son EXACTAMENTE los seis estados que admite el CHECK de la tabla. No se
/// agrupan dos en una columna ni se inventa ninguna: "Con oferta" y
/// "Contratado" son estados distintos en la base, y esa distinción es
/// justamente lo que hacía falta para cerrar el proceso.
enum EtapaPipeline {
  nuevos,
  vistos,
  entrevista,
  oferta,
  contratados,
  descartados,
}

extension EtapaInfo on EtapaPipeline {
  /// Valor real de `job_applications.status`.
  String get status => switch (this) {
        EtapaPipeline.nuevos => 'pending',
        EtapaPipeline.vistos => 'viewed',
        EtapaPipeline.entrevista => 'interviewing',
        EtapaPipeline.oferta => 'accepted',
        EtapaPipeline.contratados => 'hired',
        EtapaPipeline.descartados => 'rejected',
      };

  /// La etiqueta sale del servicio para que Pipeline, historial y
  /// Contrataciones llamen igual a la misma etapa.
  String get etiqueta => applicationStageLabel(status);

  Color get color => switch (this) {
        EtapaPipeline.nuevos => MpTokens.primary,
        EtapaPipeline.vistos => MpTokens.catBlue,
        EtapaPipeline.entrevista => MpTokens.premium,
        EtapaPipeline.oferta => MpTokens.accentDeep,
        EtapaPipeline.contratados => MpTokens.catGreen,
        EtapaPipeline.descartados => MpTokens.danger,
      };

  IconData get icono => switch (this) {
        EtapaPipeline.nuevos => CupertinoIcons.person_badge_plus,
        EtapaPipeline.vistos => CupertinoIcons.eye,
        EtapaPipeline.entrevista => CupertinoIcons.calendar,
        EtapaPipeline.oferta => CupertinoIcons.doc_text,
        EtapaPipeline.contratados => CupertinoIcons.checkmark_seal,
        EtapaPipeline.descartados => CupertinoIcons.xmark_circle,
      };
}

/// La etapa que corresponde a un `status` crudo, o null si no lo conocemos.
EtapaPipeline? etapaDeStatus(String status) {
  for (final e in EtapaPipeline.values) {
    if (e.status == status) return e;
  }
  return null;
}

@immutable
class CandidatoPipeline {
  /// `job_applications.id`. Es lo que necesita `update_application_status`
  /// para mover a esta persona de etapa.
  final String applicationId;

  final NexUser usuario;
  final EtapaPipeline etapa;

  /// Título de la vacante a la que se postuló. Una misma persona puede estar
  /// en el pipeline dos veces si se postuló a dos vacantes: son dos
  /// postulaciones distintas y se muestran por separado.
  final String? vacante;

  const CandidatoPipeline({
    required this.applicationId,
    required this.usuario,
    required this.etapa,
    this.vacante,
  });
}

@immutable
class PipelineData {
  final List<CandidatoPipeline> candidatos;
  final bool error;

  /// Postulaciones cuyo `status` no pertenece al vocabulario de la app.
  ///
  /// Con la vía canónica esto debería ser siempre cero —el CHECK de la tabla
  /// no admite otro valor—, pero la guarda se conserva: si alguna vez se
  /// agrega un estado en la base antes que en la app, la pantalla lo dice en
  /// vez de meter esas filas en la primera columna como si fueran nuevas.
  final int sinSoporte;

  const PipelineData({
    required this.candidatos,
    this.error = false,
    this.sinSoporte = 0,
  });

  static const empty = PipelineData(candidatos: []);

  /// No hay ni una fila ubicable en una etapa real.
  bool get sinPipelineSoportado => candidatos.isEmpty;

  List<CandidatoPipeline> de(EtapaPipeline etapa) =>
      candidatos.where((c) => c.etapa == etapa).toList();

  int get total => candidatos.length;
}

/// Carga el pipeline real desde `job_applications` — la vía canónica de la
/// migración 029.
///
/// TRES CONSULTAS, Y CADA UNA POR UN MOTIVO:
///
///   1. `jobs` — las vacantes propias. Da los ids con los que acotar las
///      postulaciones y, de paso, el título de cada vacante.
///   2. `job_applications` — el ESTADO y, sobre todo, el `id` de cada
///      postulación, que es lo único que permite moverla de etapa.
///   3. `get_company_candidates` — el perfil del candidato ya resuelto, con
///      la confidencialidad aplicada. Se usa esta RPC y no un SELECT sobre
///      `users` para no rehacer a mano las reglas de perfiles confidenciales.
///
/// POR QUÉ NO SE SACA TODO DE LA RPC. El contrato de columnas de
/// `get_company_candidates` no vive en ninguna migración: se escribió a mano
/// contra la base (ver la nota de la 038), así que no se asume que devuelva
/// el id de la postulación. Se une por (candidato, vacante), que es la clave
/// real de una postulación.
///
/// Si el perfil de alguien no aparece en la RPC, la fila se muestra igual con
/// el nombre en blanco: perder una postulación del tablero por no tener el
/// nombre sería peor que mostrarla incompleta.
Future<PipelineData> loadEmpresaPipeline() async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return PipelineData.empty;

  try {
    // ── 1. Vacantes propias ──
    final vacantes = await client
        .from('jobs')
        .select('id, title')
        .eq('company_id', uid);

    final titulos = <String, String>{};
    for (final raw in vacantes as List<dynamic>) {
      final v = raw as Map;
      final id = v['id']?.toString();
      if (id == null || id.isEmpty) continue;
      titulos[id] = v['title']?.toString() ?? tr('Vacante');
    }
    if (titulos.isEmpty) return PipelineData.empty;

    // ── 2. Postulaciones a esas vacantes ──
    final postulaciones = await client
        .from('job_applications')
        .select('id, status, job_id, candidate_id, created_at')
        .inFilter('job_id', titulos.keys.toList())
        .order('created_at', ascending: false);

    // ── 3. Perfiles, indexados por (candidato, vacante) ──
    final perfiles = <String, Map>{};
    try {
      final filas = await client.rpc('get_company_candidates') as List<dynamic>;
      for (final raw in filas) {
        final f = raw as Map;
        final clave =
            '${f['candidate_id']}|${f['job_id']}';
        perfiles[clave] = f;
      }
    } catch (e) {
      // El perfil es adorno; el proceso no. Si la RPC falla, el tablero
      // igual se dibuja con los estados reales.
      debugPrint('pipeline · get_company_candidates: $e');
    }

    final candidatos = <CandidatoPipeline>[];
    var sinSoporte = 0;

    for (final raw in postulaciones as List<dynamic>) {
      final fila = raw as Map;
      final estado = fila['status']?.toString() ?? '';

      // NO se adivina la etapa: un estado desconocido se cuenta aparte y se
      // dice en pantalla, en vez de caer en la primera columna.
      final etapa = etapaDeStatus(estado);
      if (etapa == null) {
        sinSoporte++;
        continue;
      }

      final candidatoId = fila['candidate_id']?.toString() ?? '';
      final jobId = fila['job_id']?.toString() ?? '';
      final perfil = perfiles['$candidatoId|$jobId'];

      final confidencial = perfil?['is_confidential'] == true;
      final tags = perfil?['candidate_tags'];

      candidatos.add(
        CandidatoPipeline(
          applicationId: fila['id']?.toString() ?? '',
          etapa: etapa,
          vacante: titulos[jobId],
          usuario: NexUser.fromJson({
            'id': candidatoId,
            'name': perfil?['candidate_name']?.toString() ?? tr('Candidato'),
            'headline': perfil?['candidate_headline'],
            'avatar_url': perfil?['candidate_avatar_url'],
            'account_type': confidencial ? 'confidencial' : 'candidato',
            'tags': tags is List ? List<String>.from(tags.map((t) => '$t')) : <String>[],
          }),
        ),
      );
    }

    return PipelineData(candidatos: candidatos, sinSoporte: sinSoporte);
  } catch (e) {
    debugPrint('pipeline · job_applications: $e');
    return const PipelineData(candidatos: [], error: true);
  }
}

/// Pipeline de candidatos de Empresa.
///
/// DERIVACIÓN CONTROLADA de `_Headhunter_Pipeline_Busqueda.png`: se conserva su
/// estructura —columnas por etapa con contador, tarjetas de candidato, fila de
/// métricas y acciones rápidas— y se adapta al rol Empresa, quitando las etapas
/// de cliente externo y usando los cuatro estados que la base soporta.
///
/// No se muestra porcentaje de Match: el Match es candidato ↔ vacante y el
/// pipeline no está acotado a una vacante.
/// DESCONGELADA el 12/8/2026 para contención. Se comprobó contra la base que
/// el vocabulario de estados que esta pantalla asume —new/interviewing/hired/
/// rejected— NO lo escribe ninguna ruta productiva: el único código que lo
/// hacía (`ats_kanban_screen`) es inalcanzable, y las filas reales tienen
/// `ats_status = pendiente`. La pantalla ya no afirma que hay un pipeline por
/// etapas cuando no lo hay.
///
/// ADENDA 30/8/2026 · ETAPA E1 DEL PLAN — se cierra aquella contención. La
/// pantalla deja de leer `connections.ats_status` (la columna muerta) y pasa
/// a `job_applications`, la vía canónica de la migración 029, que sí tiene
/// una ruta de escritura productiva: la RPC `update_application_status`. Con
/// eso el tablero recupera lo que nunca pudo hacer —mover a alguien de
/// etapa— y cada movimiento queda registrado con actor y motivo en el
/// historial de la migración 050.
///
/// Tres consecuencias visibles, todas deliberadas:
///   · Las columnas pasan de cuatro a seis, porque ése es el vocabulario
///     real de la base ("Con oferta" y "Contratado" son estados distintos).
///   · La unidad del tablero pasa a ser la POSTULACIÓN, no la conexión: una
///     persona que se postuló a dos vacantes aparece dos veces, que es lo
///     correcto porque cada proceso avanza por su cuenta.
///   · Tocar una tarjeta abre un menú en vez de ir directo al perfil.
///
/// POLISH VISUAL 2 (15/8/2026): se agregó "Acciones rápidas" (Buscar
/// candidatos / Mensajes) entre las columnas y las métricas — el mockup tiene
/// un bloque equivalente ("Agregar candidato / Enviar mensaje / Crear
/// shortlist / Ver shortlist"), pero acá sólo se llevan las DOS acciones que
/// no requieren elegir antes un candidato o una vacante (Shortlist pide una
/// vacante; "enviar mensaje" desde acá no tiene destinatario). También llena
/// el hueco visual que dejaba una columna de 316pt con 2-3 tarjetas cortas.
///
/// REDISEÑO 13/11/2026 (pedido de Pedro: "medio desprolija, no se entiende").
/// La pantalla pasa a llamarse "Mis candidatos" ("Pipeline" es jerga de
/// reclutamiento) y deja el tablero de columnas horizontales, que en un
/// teléfono mostraba menos de dos etapas y escondía al resto:
///   · las seis etapas son ahora una fila de filtros con su contador
///     (reemplaza a las columnas Y a la tarjeta de métricas);
///   · los candidatos van en UNA lista vertical; cada tarjeta dice la vacante
///     y la etapa, y tiene "Mover de etapa" a la vista;
///   · ya no hay tope de 2 tarjetas por etapa ("+N más" no llevaba a nada);
///   · se quitan "Buscar candidatos" y "Mensajes": ambos están en la barra.
/// La capa de datos y las acciones (mover, historial, oferta) no cambian.
class EmpresaPipelineScreen extends StatefulWidget {
  final PipelineData? previewData;

  const EmpresaPipelineScreen({super.key, this.previewData});

  @override
  State<EmpresaPipelineScreen> createState() => _EmpresaPipelineScreenState();
}

class _EmpresaPipelineScreenState extends State<EmpresaPipelineScreen> {
  PipelineData _data = PipelineData.empty;
  bool _loading = true;

  /// Etapa elegida en la fila de filtros; null = "Todos".
  EtapaPipeline? _filtro;

  final TextEditingController _buscador = TextEditingController();
  String _query = '';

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
    _buscador.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    final data = await loadEmpresaPipeline();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  bool _esConfidencial(CandidatoPipeline c) =>
      c.usuario.accountType.toLowerCase().startsWith('confidenc');

  String _nombre(CandidatoPipeline c) =>
      _esConfidencial(c) ? tr('Candidato confidencial') : c.usuario.name;

  /// Lo que se ve en la lista: filtro de etapa + búsqueda por nombre, puesto
  /// o vacante.
  List<CandidatoPipeline> get _visibles {
    final q = _query.trim().toLowerCase();
    return _data.candidatos.where((c) {
      if (_filtro != null && c.etapa != _filtro) return false;
      if (q.isEmpty) return true;
      return _nombre(c).toLowerCase().contains(q) ||
          c.usuario.headline.toLowerCase().contains(q) ||
          (c.vacante ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = _loading ? const <CandidatoPipeline>[] : _visibles;

    // Escritorio: tablero por etapas (rediseño 24/11/2026).
    if (MpShellScope.isDesktop(context) && !_loading && _data.total > 0) {
      return MpSurface(style: MpSurfaceStyle.light, child: _tablero());
    }

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  CupertinoSliverRefreshControl(onRefresh: _load),
                  if (!MpShellScope.isDesktop(context))
                    SliverToBoxAdapter(child: _encabezado()),
                  if (_data.total == 0)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _vacio(),
                    )
                  else ...[
                    SliverToBoxAdapter(child: _buscadorWidget()),
                    SliverToBoxAdapter(child: _filtros()),
                    if (visibles.isEmpty)
                      SliverToBoxAdapter(child: _sinResultados())
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          MpTokens.screenPadding,
                          MpTokens.space4,
                          MpTokens.screenPadding,
                          MpTokens.space32,
                        ),
                        sliver: SliverList.separated(
                          itemCount: visibles.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: MpTokens.space12),
                          itemBuilder: (context, i) => _tarjeta(visibles[i]),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }

  // ── Encabezado ────────────────────────────────────────────────────────────

  Widget _encabezado() {
    final s = context.mp;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MpTokens.space16,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Como pestaña no hay a dónde volver; la flecha sólo aparece si la
          // pantalla se abrió encima de otra (Herramientas, una vacante).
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
                Text(
                  tr('Mis candidatos'),
                  style: MpTokens.h1.copyWith(color: s.text),
                ),
                const SizedBox(height: MpTokens.space4),
                Text(
                  tr('Seguí a cada persona desde que se postula hasta que la contratás.'),
                  style: MpTokens.body.copyWith(
                    color: s.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          const EmpresaHeaderActions(),
        ],
      ),
    );
  }

  Widget _buscadorWidget() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
      child: MpTextField(
        controller: _buscador,
        placeholder: tr('Buscar por nombre, puesto o vacante…'),
        icon: CupertinoIcons.search,
        onChanged: (value) => setState(() => _query = value),
      ),
    );
  }

  // ── Filtros por etapa ─────────────────────────────────────────────────────

  Widget _filtros() {
    return SizedBox(
      height: 62,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: MpTokens.screenPadding,
          vertical: MpTokens.space12,
        ),
        children: [
          _chip(label: tr('Todos'), cantidad: _data.total, etapa: null),
          for (final etapa in EtapaPipeline.values) ...[
            const SizedBox(width: MpTokens.space8),
            _chip(
              label: etapa.etiqueta,
              cantidad: _data.de(etapa).length,
              etapa: etapa,
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required int cantidad,
    required EtapaPipeline? etapa,
  }) {
    final s = context.mp;
    final activo = _filtro == etapa;
    final color = etapa?.color ?? MpTokens.primary;

    return GestureDetector(
      onTap: () => setState(() => _filtro = etapa),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: activo ? color : const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(MpTokens.radiusPill),
          border: Border.all(color: activo ? color : s.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (etapa != null && !activo) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
            ],
            Text(
              label,
              style: MpTokens.label.copyWith(
                color: activo ? const Color(0xFFFFFFFF) : s.text,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$cantidad',
              style: MpTokens.label.copyWith(
                color: activo
                    ? const Color(0xCCFFFFFF)
                    : (cantidad == 0 ? s.textTertiary : s.textSecondary),
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Estados vacíos ────────────────────────────────────────────────────────

  Widget _sinResultados() {
    final s = context.mp;
    final buscando = _query.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space32,
        MpTokens.screenPadding,
        MpTokens.space32,
      ),
      child: Column(
        children: [
          Icon(
            buscando ? CupertinoIcons.search : (_filtro?.icono ?? CupertinoIcons.person_2),
            size: 34,
            color: s.textTertiary,
          ),
          const SizedBox(height: MpTokens.space12),
          Text(
            buscando
                ? tr('Sin resultados')
                : tr('Nadie en "{1}" por ahora', {'1': tr(_filtro?.etiqueta ?? 'Todos')}),
            textAlign: TextAlign.center,
            style: MpTokens.title.copyWith(color: s.text),
          ),
          const SizedBox(height: MpTokens.space4),
          Text(
            buscando
                ? tr('Probá con otro nombre o cambiá de etapa.')
                : tr('Cuando muevas a alguien a esta etapa va a aparecer acá.'),
            textAlign: TextAlign.center,
            style: MpTokens.body.copyWith(
              color: s.textSecondary,
              fontSize: 14,
            ),
          ),
          if (_filtro != null || buscando) ...[
            const SizedBox(height: MpTokens.space16),
            MpButton(
              label: tr('Ver todos'),
              variant: MpButtonVariant.outline,
              onPressed: () {
                _buscador.clear();
                setState(() {
                  _filtro = null;
                  _query = '';
                });
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _vacio() {
    if (_data.error) {
      return MpEmptyState(
        icon: CupertinoIcons.exclamationmark_triangle,
        title: tr('No pudimos cargar tus candidatos'),
        message: tr('Revisá tu conexión y volvé a intentar.'),
        actionLabel: tr('Reintentar'),
        onAction: _load,
      );
    }

    // HAY GENTE, PERO NO HAY ETAPAS. La RPC devolvió filas con un estado que
    // esta app no sabe interpretar: se dice lo que pasa en vez de fabricar
    // una etapa.
    if (_data.sinSoporte > 0) {
      return MpEmptyState(
        icon: CupertinoIcons.exclamationmark_circle,
        title: tr('Hay postulaciones que la app no sabe ubicar'),
        message: 'Tenés ${_data.sinSoporte} '
            '${tr(_data.sinSoporte == 1 ? 'postulación' : 'postulaciones')} '
            'con un estado que esta versión no reconoce. Actualizá la app '
            'para verlas.',
      );
    }

    return MpEmptyState(
      icon: CupertinoIcons.person_2,
      title: tr('Todavía no hay candidatos en proceso'),
      message: tr('Cuando alguien se postule a una de tus vacantes va a aparecer acá, y desde esta pantalla lo movés de etapa.'),
      // Sólo como pestaña: lleva al feed de talento de la barra.
      actionLabel: Navigator.of(context).canPop() ? null : tr('Descubrir talento'),
      onAction: Navigator.of(context).canPop()
          ? null
          : () => requestEmpresaTabNotifier.value = 0,
    );
  }

  // ── Tarjeta de candidato ──────────────────────────────────────────────────

  Widget _tarjeta(CandidatoPipeline c) {
    final s = context.mp;
    final confidencial = _esConfidencial(c);
    final nombre = _nombre(c);

    return MpCard(
      radius: MpTokens.radiusXL,
      padding: EdgeInsets.zero,
      onTap: () => _acciones(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MpTokens.space16,
              MpTokens.space16,
              MpTokens.space16,
              MpTokens.space12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MpAvatar(
                  name: c.usuario.name,
                  size: 46,
                  image: (c.usuario.avatarUrl?.isNotEmpty ?? false) &&
                          !confidencial
                      ? NetworkImage(c.usuario.avatarUrl!)
                      : null,
                ),
                const SizedBox(width: MpTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.bodyStrong.copyWith(
                          color: s.text,
                          fontSize: 16,
                        ),
                      ),
                      if (c.usuario.headline.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          c.usuario.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MpTokens.body.copyWith(
                            color: s.textSecondary,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                      if (c.vacante != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              CupertinoIcons.briefcase,
                              size: 13,
                              color: s.textTertiary,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                c.vacante!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MpTokens.caption.copyWith(
                                  color: s.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: MpTokens.space8),
                _etiquetaEtapa(c.etapa),
              ],
            ),
          ),
          SizedBox(height: 1, child: ColoredBox(color: s.border)),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MpTokens.space8,
              vertical: MpTokens.space4,
            ),
            child: Row(
              children: [
                _accionTarjeta(
                  icon: CupertinoIcons.arrow_right_arrow_left,
                  label: tr('Mover de etapa'),
                  destacada: true,
                  onTap: () => _moverEtapa(c, nombre),
                ),
                const Spacer(),
                _accionTarjeta(
                  icon: CupertinoIcons.chat_bubble,
                  label: tr('Mensaje'),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                      builder: (_) => ChatInmailScreen(targetUser: c.usuario),
                    ),
                  ),
                ),
                _accionTarjeta(
                  icon: CupertinoIcons.ellipsis,
                  onTap: () => _acciones(c),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tablero de escritorio ─────────────────────────────────────────────────

  static MpAccent _acentoEtapa(EtapaPipeline e) => switch (e) {
        EtapaPipeline.nuevos => MpAccent.blue,
        EtapaPipeline.vistos => MpAccent.sky,
        EtapaPipeline.entrevista => MpAccent.amber,
        EtapaPipeline.oferta => MpAccent.violet,
        EtapaPipeline.contratados => MpAccent.teal,
        EtapaPipeline.descartados => MpAccent.rose,
      };

  /// Una columna por etapa, como un tablero de selección: de un vistazo se ve
  /// cuánta gente hay en cada paso y se la mueve desde su tarjeta.
  Widget _tablero() {
    final d = MpDesk.of(context);
    final q = _query.trim().toLowerCase();
    final filtrados = _data.candidatos.where((c) {
      if (q.isEmpty) return true;
      return _nombre(c).toLowerCase().contains(q) ||
          c.usuario.headline.toLowerCase().contains(q) ||
          (c.vacante ?? '').toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        MpTokens.space16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 360,
                child: MpTextField(
                  controller: _buscador,
                  placeholder: tr('Buscar por nombre, puesto o vacante…'),
                  icon: CupertinoIcons.search,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const Spacer(),
              Text(
                tr(_data.total == 1 ? '{1} candidato en total' : '{1} candidatos en total', {'1': _data.total}),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: d.text2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gap = 14.0;
                final etapas = EtapaPipeline.values;
                final ancho = ((constraints.maxWidth - gap * (etapas.length - 1)) /
                        etapas.length)
                    .clamp(230.0, 320.0)
                    .toDouble();
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < etapas.length; i++) ...[
                        if (i > 0) const SizedBox(width: gap),
                        SizedBox(
                          width: ancho,
                          height: constraints.maxHeight,
                          child: _columna(
                            etapas.elementAt(i),
                            filtrados
                                .where((c) => c.etapa == etapas.elementAt(i))
                                .toList(),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _columna(EtapaPipeline etapa, List<CandidatoPipeline> gente) {
    final d = MpDesk.of(context);
    final a = _acentoEtapa(etapa);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEF1F5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 3,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            decoration: BoxDecoration(
              color: a.color,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(3),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
            child: Row(
              children: [
                Icon(etapa.icono, size: 15, color: a.color),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    etapa.etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: d.text,
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: a.soft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    '${gente.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: a.color,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: gente.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Container(
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: d.borderStrong),
                      ),
                      child: Text(
                        tr('Nadie en esta etapa'),
                        style: TextStyle(fontSize: 12.5, color: d.text3),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    itemCount: gente.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => _tarjetaTablero(gente[i], a),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaTablero(CandidatoPipeline c, MpAccent a) {
    final d = MpDesk.of(context);
    final confidencial = _esConfidencial(c);
    final nombre = _nombre(c);
    return MpDeskCard(
      onTap: () => _acciones(c),
      accentOnHover: a.color,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MpInitialsAvatar(
                name: nombre,
                size: 34,
                imageUrl: confidencial ? null : c.usuario.avatarUrl,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: d.text,
                      ),
                    ),
                    if (c.usuario.headline.isNotEmpty)
                      Text(
                        c.usuario.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: d.text2),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (c.vacante != null) ...[
            const SizedBox(height: 10),
            MpTag(label: c.vacante!, icon: CupertinoIcons.briefcase),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _miniAccion(
                CupertinoIcons.arrow_right_arrow_left,
                tr('Mover'),
                a.color,
                () => _moverEtapa(c, nombre),
              ),
              const Spacer(),
              _miniAccion(
                CupertinoIcons.chat_bubble,
                null,
                d.text2,
                () => Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (_) => ChatInmailScreen(targetUser: c.usuario),
                  ),
                ),
              ),
              _miniAccion(
                CupertinoIcons.ellipsis,
                null,
                d.text2,
                () => _acciones(c),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniAccion(
    IconData icon,
    String? label,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            if (label != null) ...[
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _etiquetaEtapa(EtapaPipeline etapa) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: etapa.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(MpTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(etapa.icono, size: 12, color: etapa.color),
          const SizedBox(width: 4),
          Text(
            etapa.etiqueta,
            style: MpTokens.micro.copyWith(
              color: etapa.color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _accionTarjeta({
    required IconData icon,
    required VoidCallback onTap,
    String? label,
    bool destacada = false,
  }) {
    final s = context.mp;
    final color = destacada ? MpTokens.primary : s.textSecondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MpTokens.space8,
          vertical: 10,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            if (label != null) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: MpTokens.label.copyWith(
                  color: color,
                  fontSize: 13.5,
                  fontWeight: destacada ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Acciones sobre una postulación ────────────────────────────────────────

  /// Menú de la tarjeta. Antes la tarjeta abría el perfil directo; ahora
  /// desde acá también se mueve de etapa, que es lo que este tablero no podía
  /// hacer (ver la adenda del 30/8 arriba).
  Future<void> _acciones(CandidatoPipeline c) async {
    final confidencial =
        c.usuario.accountType.toLowerCase().startsWith('confidenc');
    final nombre = confidencial ? tr('Candidato confidencial') : c.usuario.name;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(nombre),
        message: Text(
          c.vacante == null
              ? tr('Está en {1}', {'1': c.etapa.etiqueta})
              : '${c.vacante} · ${c.etapa.etiqueta}',
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _moverEtapa(c, nombre);
            },
            child: Text(tr('Mover de etapa')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => EmpresaCandidaturaHistorialScreen(
                    applicationId: c.applicationId,
                    nombreCandidato: nombre,
                    vacante: c.vacante,
                  ),
                ),
              );
            },
            child: Text(tr('Ver historial')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) =>
                      EmpresaCandidatoPerfilScreen(candidatoId: c.usuario.id),
                ),
              );
            },
            child: Text(tr('Ver perfil')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              _oferta(c, nombre);
            },
            child: Text(tr('Oferta')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }

  /// Abre la oferta de esta postulación si ya existe, o el formulario para
  /// crear una si no. La empresa no tiene que saber cuál es: acá se
  /// consulta y se decide (migración 051, bloque E2).
  Future<void> _oferta(CandidatoPipeline c, String nombre) async {
    setState(() => _loading = true);
    JobOffer? existente;
    try {
      existente = await loadOfferForApplication(c.applicationId);
    } catch (_) {
      existente = null;
    }
    if (!mounted) return;
    setState(() => _loading = false);

    final vacante = c.vacante ?? tr('Vacante');
    if (existente == null) {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => EmpresaCrearOfertaScreen(
            applicationId: c.applicationId,
            candidatoNombre: nombre,
            vacante: vacante,
          ),
        ),
      );
    } else {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => EmpresaOfertaDetalleScreen(
            applicationId: c.applicationId,
            candidatoNombre: nombre,
            vacante: vacante,
          ),
        ),
      );
    }
    if (!mounted) return;
    _load();
  }

  /// El estado nuevo lo decide el servidor: acá no se toca `_data` a mano.
  /// Si la RPC acepta el cambio se recarga el tablero completo, así el
  /// contador de cada etapa y la etiqueta quedan siempre como los ve la base.
  Future<void> _moverEtapa(CandidatoPipeline c, String nombre) async {
    final eleccion = await mostrarCambioEtapa(
      context,
      nombreCandidato: nombre,
      estadoActual: c.etapa.status,
    );
    if (eleccion == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await setApplicationStage(
        applicationId: c.applicationId,
        status: eleccion.status,
        reason: eleccion.reason,
        notes: eleccion.notes,
      );
    } on StageChangeException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      await _avisar(tr('No se pudo mover'), e.mensaje);
      return;
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;

    // Si se estaba mirando una etapa puntual, la vista sigue a la persona a
    // su etapa nueva; en "Todos" la tarjeta sólo cambia de etiqueta.
    final destino = etapaDeStatus(eleccion.status);
    if (destino != null && _filtro != null) {
      setState(() => _filtro = destino);
    }
  }

  Future<void> _avisar(String titulo, String mensaje) {
    return showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(titulo),
        content: Padding(
          padding: const EdgeInsets.only(top: MpTokens.space8),
          child: Text(mensaje),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }
}
