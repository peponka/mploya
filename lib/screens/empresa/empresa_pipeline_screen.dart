import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/ds/mp_nav.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import '../../widgets/ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../services/application_stage_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../../services/job_offer_service.dart';
import '../../widgets/empresa/agendar_entrevista_sheet.dart';
import '../../widgets/empresa/cambio_etapa_sheet.dart';
import '../../widgets/empresa/notas_internas.dart';
import '../chat_inmail_screen.dart';
import 'empresa_candidato_perfil_screen.dart';
import 'empresa_candidatura_historial_screen.dart';
import 'empresa_crear_oferta_screen.dart';
import 'empresa_oferta_detalle_screen.dart';
import '../../navigation/main_navigation.dart'
    show requestEmpresaTabNotifier;
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../utils/headhunter_candidate_privacy.dart' show estaDesbloqueado, cargarDesbloqueados;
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

  /// `job_applications.job_id`. Lo usa "Agendar entrevista".
  final String? jobId;

  /// Desde cuándo está en la etapa actual (`stage_changed_at`, 029). Si nunca
  /// se movió, la fecha de postulación.
  final DateTime? enEtapaDesde;

  const CandidatoPipeline({
    required this.applicationId,
    required this.usuario,
    required this.etapa,
    this.vacante,
    this.jobId,
    this.enEtapaDesde,
  });

  /// "Hoy en esta etapa", "Hace 1 día en esta etapa", "Hace 5 días…". Null si
  /// no hay fecha.
  String? get tiempoEnEtapa {
    final d = enEtapaDesde;
    if (d == null) return null;
    final dias = DateTime.now().difference(d.toLocal()).inDays;
    if (dias <= 0) return tr('Hoy en esta etapa');
    if (dias == 1) return tr('Hace 1 día en esta etapa');
    return tr('Hace {1} días en esta etapa', {'1': '$dias'});
  }

  /// Más de una semana esperando en Nuevo o Visto: conviene moverlo.
  bool get demorado {
    final d = enEtapaDesde;
    if (d == null) return false;
    if (etapa != EtapaPipeline.nuevos && etapa != EtapaPipeline.vistos) {
      return false;
    }
    return DateTime.now().difference(d.toLocal()).inDays >= 7;
  }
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
        .select('id, status, job_id, candidate_id, created_at, stage_changed_at')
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
          jobId: jobId.isEmpty ? null : jobId,
          enEtapaDesde: DateTime.tryParse(
              (fila['stage_changed_at'] ?? fila['created_at'] ?? '').toString()),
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

  /// Escritorio: false = Lista (afiches), true = Tablero por etapas.
  bool _vistaTablero = false;

  /// Filtro por vacante en la Lista de escritorio; null = todas.
  String? _vacanteFiltro;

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
    await cargarDesbloqueados();
    final data = await loadEmpresaPipeline();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  bool _esConfidencial(CandidatoPipeline c) =>
      c.usuario.accountType.toLowerCase().startsWith('confidenc') &&
      !estaDesbloqueado(c.usuario.id);

  String _nombre(CandidatoPipeline c) =>
      _esConfidencial(c) ? tr('Candidato confidencial') : c.usuario.name;

  /// Lo que se ve en la lista: filtro de etapa + búsqueda por nombre, puesto
  /// o vacante.
  List<CandidatoPipeline> get _visibles {
    final q = _query.trim().toLowerCase();
    return _data.candidatos.where((c) {
      if (_filtro != null && c.etapa != _filtro) return false;
      if (_vacanteFiltro != null && c.vacante != _vacanteFiltro) return false;
      if (q.isEmpty) return true;
      return _nombre(c).toLowerCase().contains(q) ||
          c.usuario.headline.toLowerCase().contains(q) ||
          (c.vacante ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = _loading ? const <CandidatoPipeline>[] : _visibles;

    // Escritorio: Lista de afiches o Tablero por etapas (26/11/2026).
    if (MpShellScope.isDesktop(context) && !_loading && _data.total > 0) {
      return MpSurface(style: MpSurfaceStyle.light, child: _escritorio());
    }
    if (!MpShellScope.isDesktop(context) && !_loading) {
      return MpSurface(style: MpSurfaceStyle.light, child: _movil(visibles));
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

  // ── Celular (boceto 43, aprobado 26/11/2026) ────────────────────────────

  Widget _movil(List<CandidatoPipeline> visibles) {
    return ColoredBox(
      color: cpFondo,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _load),
          SliverToBoxAdapter(
            child: cpCabeceraMovil(
              context,
              tr('Candidatos'),
              antes: Navigator.of(context).canPop()
                  ? cpCirculo(CupertinoIcons.chevron_back,
                      () => Navigator.of(context).maybePop(),
                      etiqueta: tr('Volver'))
                  : null,
              acciones: const [EmpresaHeaderActions()],
            ),
          ),
          if (_data.total == 0)
            SliverFillRemaining(hasScrollBody: false, child: _vacio())
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Row(
                  children: [
                    Flexible(child: _filtroVacantePill()),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Container(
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
                          controller: _buscador,
                          placeholder: tr('Buscar por nombre, puesto o vacante…'),
                          placeholderStyle: const TextStyle(
                              fontSize: 14, color: MpTokens.lightTextTertiary),
                          style: const TextStyle(fontSize: 14, color: cpInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  children: [
                    cpFiltro('${tr('Todos')} ${_data.total}', _filtro == null,
                        () => setState(() => _filtro = null)),
                    for (final e in EtapaPipeline.values) ...[
                      const SizedBox(width: 8),
                      cpFiltro('${e.etiqueta} ${_data.de(e).length}',
                          _filtro == e, () => setState(() => _filtro = e)),
                    ],
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 14)),
            if (visibles.isEmpty)
              SliverToBoxAdapter(child: _sinResultados())
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                    18, 0, 18, MpBottomNav.totalHeight(context) + 16),
                sliver: SliverList.separated(
                  itemCount: visibles.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _tarjetaMovil(visibles[i]),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaMovil(CandidatoPipeline c) {
    final confidencial = _esConfidencial(c);
    final nombre = _nombre(c);
    final color = _colorEtapa[c.etapa] ?? const Color(0xFFE8F0FF);
    final foto = (c.usuario.avatarUrl?.isNotEmpty ?? false) && !confidencial;
    final video = (c.usuario.videoUrl ?? '').trim().isNotEmpty && !confidencial;
    return GestureDetector(
      onTap: () => _acciones(c),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: MpTokens.lightBorder),
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 54,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cpInk, width: 1.5),
                    image: foto
                        ? DecorationImage(
                            image: NetworkImage(c.usuario.avatarUrl!),
                            fit: BoxFit.cover)
                        : null,
                  ),
                  child: foto
                      ? null
                      : Text(
                          confidencial ? '🔒' : _iniciales(nombre),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: cpInk,
                          ),
                        ),
                ),
                if (video)
                  Positioned(
                    right: -5,
                    bottom: -5,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: cpInk,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xFFFFFFFF), width: 2),
                      ),
                      child: const Icon(CupertinoIcons.play_fill,
                          size: 10, color: Color(0xFFFFFFFF)),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 19,
                      height: 1.08,
                      color: cpInk,
                    ),
                  ),
                  if (c.usuario.headline.isNotEmpty && !confidencial)
                    Text(
                      c.usuario.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF6B7585)),
                    ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          c.etapa.etiqueta,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                      ),
                      if (c.vacante != null) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            c.vacante!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF6B7585)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (c.tiempoEnEtapa != null) ...[
                    const SizedBox(height: 3),
                    _lineaTiempo(c, 11.5),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            cpPildora('${tr('Mover')} ›', () => _moverEtapa(c, nombre),
                alto: 34),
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

  // ── Escritorio: Lista (muestra v2 aprobada 26/11/2026) ────────────────────

  static const Map<EtapaPipeline, Color> _colorEtapa = {
    EtapaPipeline.nuevos: Color(0xFF3E8EE8),
    EtapaPipeline.vistos: Color(0xFF62CDE8),
    EtapaPipeline.entrevista: Color(0xFFFFC93C),
    EtapaPipeline.oferta: Color(0xFFB9A7FF),
    EtapaPipeline.contratados: Color(0xFF7FE0B6),
    EtapaPipeline.descartados: Color(0xFFF59B8F),
  };

  static String _iniciales(String nombre) {
    final partes =
        nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (partes.isEmpty) return '?';
    if (partes.length == 1) return partes.first[0].toUpperCase();
    return (partes[0][0] + partes[1][0]).toUpperCase();
  }

  Widget _escritorio() {
    final cabecera = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // El subtítulo ya está en la barra de arriba de la compu.
        const Spacer(),
        SizedBox(
          width: 220,
          child: MpSegmentedFilter(
            options: [
              MpFilterOption(tr('Lista')),
              MpFilterOption(tr('Tablero')),
            ],
            selectedIndex: _vistaTablero ? 1 : 0,
            onChanged: (i) => setState(() => _vistaTablero = i == 1),
          ),
        ),
      ],
    );

    if (_vistaTablero) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MpTokens.screenPadding,
              0,
              MpTokens.screenPadding,
              20,
            ),
            child: cabecera,
          ),
          Expanded(child: _tablero()),
        ],
      );
    }

    final visibles = _visibles;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            MpTokens.screenPadding,
            0,
            MpTokens.screenPadding,
            48,
          ),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              cabecera,
              const SizedBox(height: 24),
              _heroDesk(),
              const SizedBox(height: 22),
              _franjaEtapas(),
              const SizedBox(height: 28),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '${_filtro == null ? tr('Todos') : _filtro!.etiqueta} · '
                      '${tr(visibles.length == 1 ? '{1} candidato' : '{1} candidatos', {'1': visibles.length})}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 26,
                        letterSpacing: -0.4,
                        color: MpTokens.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(width: 320, child: _buscadorDesk()),
                  const SizedBox(width: 12),
                  _filtroVacantePill(),
                ],
              ),
              const SizedBox(height: 16),
              if (visibles.isEmpty)
                _sinResultados()
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = 22.0;
                    final w = (constraints.maxWidth - gap) / 2;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final c in visibles)
                          SizedBox(width: w, child: _tarjetaPoster(c)),
                      ],
                    );
                  },
                ),
            ]),
          ),
        ),
      ],
    );
  }

  /// Bloque azul: cuánta gente hay en el proceso y a quién mirar primero.
  Widget _heroDesk() {
    final nuevos = _data.de(EtapaPipeline.nuevos);
    final destacado =
        nuevos.isNotEmpty ? nuevos.first : _data.candidatos.first;
    final nombre = _nombre(destacado);
    final esperando = destacado.etapa == EtapaPipeline.nuevos;

    // Hasta tres tarjetas de personas reales, de etapas distintas si se puede.
    final muestra = <CandidatoPipeline>[];
    for (final e in EtapaPipeline.values) {
      final g = _data.de(e);
      if (g.isNotEmpty) muestra.add(g.first);
      if (muestra.length == 3) break;
    }
    const angulos = [-0.16, 0.05, 0.19];
    const lefts = [20.0, 120.0, 215.0];
    const tops = [8.0, 0.0, 12.0];

    return Container(
      padding: const EdgeInsets.fromLTRB(40, 34, 40, 34),
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(_data.total == 1
                      ? 'Tenés 1 persona en tu proceso.'
                      : 'Tenés {1} personas en tu proceso.',
                      {'1': _data.total}),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    color: Color(0xFFFFFFFF),
                    fontSize: 42,
                    height: 1.04,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  esperando
                      ? tr('{1} está esperando que mires su video.',
                          {'1': nombre})
                      : tr('Mové a cada persona a su próxima etapa.'),
                  style: const TextStyle(
                    color: Color(0xE0FFFFFF),
                    fontSize: 17,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 22),
                MpSurface(
                  style: MpSurfaceStyle.dark,
                  child: MpButton(
                    label: tr('Ver a {1}', {'1': nombre}),
                    trailingArrow: true,
                    onPressed: () => _verPerfil(destacado),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 30),
          SizedBox(
            width: 360,
            height: 196,
            child: Stack(
              children: [
                for (var i = 0; i < muestra.length; i++)
                  Positioned(
                    left: lefts[i],
                    top: tops[i],
                    child: Transform.rotate(
                      angle: angulos[i],
                      child: Container(
                        width: 140,
                        height: 180,
                        decoration: BoxDecoration(
                          color: _colorEtapa[muestra[i].etapa],
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0xFF0A3A9A),
                              offset: Offset(0, 7),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 62,
                              height: 62,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFFFFF),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                _iniciales(_nombre(muestra[i])),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: MpTokens.ink,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              muestra[i].etapa.etiqueta,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: MpTokens.ink,
                              ),
                            ),
                          ],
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

  /// Siete bloques de color: Todos + una por etapa. Elegir uno filtra.
  Widget _franjaEtapas() {
    Widget bloque({
      required String etiqueta,
      required int valor,
      required Color fondo,
      required bool sel,
      required VoidCallback onTap,
      bool oscuro = false,
    }) {
      final fg = oscuro ? const Color(0xFFFFFFFF) : MpTokens.ink;
      return Expanded(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: BoxDecoration(
                color: fondo,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: sel ? MpTokens.ink : const Color(0x00000000),
                  width: 1.5,
                ),
                boxShadow: sel
                    ? const [
                        BoxShadow(color: MpTokens.primary, offset: Offset(0, 5)),
                      ]
                    : const [],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$valor',
                    style: TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 40,
                      height: 1,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        bloque(
          etiqueta: tr('Todos'),
          valor: _data.total,
          fondo: MpTokens.ink,
          oscuro: true,
          sel: _filtro == null,
          onTap: () => setState(() => _filtro = null),
        ),
        for (final e in EtapaPipeline.values) ...[
          const SizedBox(width: 10),
          bloque(
            etiqueta: e.etiqueta,
            valor: _data.de(e).length,
            fondo: _colorEtapa[e]!,
            sel: _filtro == e,
            onTap: () => setState(() => _filtro = _filtro == e ? null : e),
          ),
        ],
      ],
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
              controller: _buscador,
              placeholder: tr('Buscar por nombre, puesto o vacante…'),
              placeholderStyle: const TextStyle(
                fontSize: 14,
                color: MpTokens.lightTextTertiary,
              ),
              style: const TextStyle(fontSize: 14, color: MpTokens.ink),
              decoration: null,
              padding: EdgeInsets.zero,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filtroVacantePill() {
    final vacantes = <String>{
      for (final c in _data.candidatos)
        if ((c.vacante ?? '').isNotEmpty) c.vacante!,
    }.toList()
      ..sort();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () async {
          final elegida = await showMpMenu<String>(
            context,
            title: tr('Filtrar por vacante'),
            items: [
              MpMenuItem(
                label: tr('Todas las vacantes'),
                value: '',
                selected: _vacanteFiltro == null,
              ),
              for (final v in vacantes)
                MpMenuItem(
                  label: v,
                  value: v,
                  selected: _vacanteFiltro == v,
                ),
            ],
          );
          if (elegida == null || !mounted) return;
          setState(() => _vacanteFiltro = elegida.isEmpty ? null : elegida);
        },
        child: Container(
          height: 44,
          constraints: const BoxConstraints(maxWidth: 240),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: MpTokens.lightCard,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: MpTokens.lightBorderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _vacanteFiltro ?? tr('Todas las vacantes'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: MpTokens.ink,
                  ),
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

  void _verPerfil(CandidatoPipeline c) {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaCandidatoPerfilScreen(candidatoId: c.usuario.id),
      ),
    );
  }

  void _verHistorial(CandidatoPipeline c) {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaCandidaturaHistorialScreen(
          applicationId: c.applicationId,
          nombreCandidato: _nombre(c),
          vacante: c.vacante,
        ),
      ),
    );
  }

  String _textoEtapa(EtapaPipeline e) => switch (e) {
        EtapaPipeline.nuevos =>
          tr('Se postuló y está esperando que mires su video.'),
        EtapaPipeline.vistos =>
          tr('Ya viste su video. ¿La invitás a una entrevista?'),
        EtapaPipeline.entrevista => tr('Está en etapa de entrevista.'),
        EtapaPipeline.oferta => tr('Le enviaste una oferta. Falta su respuesta.'),
        EtapaPipeline.contratados => tr('Ya forma parte de tu equipo.'),
        EtapaPipeline.descartados => tr('No sigue en el proceso.'),
      };

  /// Tarjeta afiche de un candidato: color de su etapa, nombre grande, la
  /// vacante, el recorrido de etapas y la próxima acción.
  /// "Hace 5 días en esta etapa". En naranja si lleva una semana o más
  /// esperando en Nuevo o Visto, para que se note a quién hay que mover.
  Widget _lineaTiempo(CandidatoPipeline c, double tam) {
    final color =
        c.demorado ? const Color(0xFFB45309) : const Color(0xFF6B7585);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(CupertinoIcons.clock, size: tam + 1, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            c.demorado
                ? '${c.tiempoEnEtapa!} · ${tr('conviene moverlo')}'
                : c.tiempoEnEtapa!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: tam,
              fontWeight: c.demorado ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tarjetaPoster(CandidatoPipeline c) {
    final nombre = _nombre(c);
    final confidencial = _esConfidencial(c);
    final color = _colorEtapa[c.etapa]!;
    const pasos = [
      EtapaPipeline.nuevos,
      EtapaPipeline.vistos,
      EtapaPipeline.entrevista,
      EtapaPipeline.oferta,
      EtapaPipeline.contratados,
    ];
    final actual = pasos.indexOf(c.etapa); // -1 = descartado

    final String accion;
    final VoidCallback onAccion;
    switch (c.etapa) {
      case EtapaPipeline.nuevos:
        accion = tr('Pasar a "Visto"');
        onAccion = () => _moverEtapa(c, nombre);
      case EtapaPipeline.vistos:
        accion = tr('Agendar entrevista');
        onAccion = () => _agendar(c, nombre);
      case EtapaPipeline.entrevista:
        accion = tr('Hacer una oferta');
        onAccion = () => _oferta(c, nombre);
      case EtapaPipeline.oferta:
        accion = tr('Ver la oferta');
        onAccion = () => _oferta(c, nombre);
      case EtapaPipeline.contratados:
      case EtapaPipeline.descartados:
        accion = tr('Ver historial');
        onAccion = () => _verHistorial(c);
    }

    final avatarUrl = c.usuario.avatarUrl;
    final tieneFoto = !confidencial && (avatarUrl?.isNotEmpty ?? false);

    return Container(
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: MpTokens.ink, width: 1.5),
        boxShadow: MpTokens.hardShadow(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: ColoredBox(
              color: color,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    right: 60,
                    top: 40,
                    child: Transform.rotate(
                      angle: -0.21,
                      child: Container(
                        width: 120,
                        height: 150,
                        decoration: BoxDecoration(
                          color: const Color(0x40FFFFFF),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -24,
                    top: 10,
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
                  Positioned(
                    left: 22,
                    top: 18,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xEBFFFFFF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '● ${c.etapa.etiqueta}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: MpTokens.ink,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 18,
                    top: 16,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _acciones(c),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xEBFFFFFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.ellipsis,
                              size: 16, color: MpTokens.ink),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 22,
                    right: 22,
                    bottom: 18,
                    child: Row(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            shape: BoxShape.circle,
                            border: Border.all(color: MpTokens.ink, width: 3),
                            image: tieneFoto
                                ? DecorationImage(
                                    image: NetworkImage(avatarUrl!),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: tieneFoto
                              ? null
                              : Text(
                                  _iniciales(nombre),
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    color: MpTokens.ink,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 36,
                                  height: 1,
                                  letterSpacing: -0.7,
                                  color: MpTokens.ink,
                                ),
                              ),
                              if (c.usuario.headline.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  c.usuario.headline,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: MpTokens.ink,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.vacante != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F5F7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.briefcase,
                            size: 13, color: MpTokens.ink),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            c.vacante!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: MpTokens.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  _textoEtapa(c.etapa),
                  maxLines: 2,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: MpTokens.lightTextSecondary,
                  ),
                ),
                if (c.tiempoEnEtapa != null) ...[
                  const SizedBox(height: 6),
                  _lineaTiempo(c, 13),
                ],
                const SizedBox(height: 18),
                // Recorrido de etapas.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < pasos.length; i++) ...[
                      if (i > 0)
                        Expanded(
                          child: Container(
                            height: 2,
                            margin: const EdgeInsets.only(top: 13),
                            color: actual >= i
                                ? const Color(0xFF12A46B)
                                : MpTokens.lightBorder,
                          ),
                        ),
                      _paso(
                        _etiquetaPaso(pasos[i]),
                        hecho: actual > i,
                        actual: actual == i,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Flexible(
                      child: MpButton(
                        label: accion,
                        size: MpButtonSize.small,
                        trailingArrow: true,
                        onPressed: onAccion,
                      ),
                    ),
                    const SizedBox(width: 10),
                    MpButton(
                      label: tr('Mensaje'),
                      icon: CupertinoIcons.chat_bubble,
                      variant: MpButtonVariant.outline,
                      size: MpButtonSize.small,
                      onPressed: () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) =>
                              ChatInmailScreen(targetUser: c.usuario),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    MpButton(
                      label: tr('Ver perfil'),
                      variant: MpButtonVariant.outline,
                      size: MpButtonSize.small,
                      onPressed: () => _verPerfil(c),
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

  String _etiquetaPaso(EtapaPipeline e) => switch (e) {
        EtapaPipeline.nuevos => tr('Nuevo'),
        EtapaPipeline.vistos => tr('Visto'),
        EtapaPipeline.entrevista => tr('Entrevista'),
        EtapaPipeline.oferta => tr('Oferta'),
        EtapaPipeline.contratados => tr('Contratado'),
        EtapaPipeline.descartados => tr('Descartado'),
      };

  Widget _paso(String etiqueta, {required bool hecho, required bool actual}) {
    return SizedBox(
      width: 72,
      child: Column(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hecho
                  ? const Color(0xFF12A46B)
                  : actual
                      ? MpTokens.ink
                      : const Color(0xFFFFFFFF),
              shape: BoxShape.circle,
              border: Border.all(
                color: hecho
                    ? const Color(0xFF12A46B)
                    : actual
                        ? MpTokens.ink
                        : const Color(0xFFC9CED6),
                width: 1.5,
              ),
              boxShadow: actual
                  ? const [
                      BoxShadow(color: Color(0xFFFFC93C), spreadRadius: 5),
                    ]
                  : const [],
            ),
            child: hecho
                ? const Icon(CupertinoIcons.checkmark,
                    size: 13, color: Color(0xFFFFFFFF))
                : null,
          ),
          const SizedBox(height: 6),
          Text(
            etiqueta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: actual ? FontWeight.w700 : FontWeight.w400,
              color: actual ? MpTokens.ink : const Color(0xFF6B7585),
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
                    .clamp(176.0, 320.0)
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
    // Columnas con el color suave de su etapa, como los bloques de
    // mploya.ai; el contador va en píldora negra.
    return Container(
      decoration: BoxDecoration(
        color: a.soft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 12),
            child: Row(
              children: [
                Icon(etapa.icono, size: 16, color: a.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    etapa.etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 19,
                      letterSpacing: -0.2,
                      color: d.text,
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 26),
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: MpTokens.ink,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${gente.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFFFFF),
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
                        color: const Color(0x80FFFFFF),
                        borderRadius: BorderRadius.circular(14),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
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
    final confidencial = _esConfidencial(c);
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
          if (c.etapa != EtapaPipeline.contratados &&
              c.etapa != EtapaPipeline.descartados)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                _agendar(c, nombre);
              },
              child: Text(tr('Agendar entrevista')),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheetContext);
              mostrarNotasInternas(context,
                  candidatoId: c.usuario.id, nombreCandidato: nombre);
            },
            child: Text(tr('Notas internas')),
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
  Future<void> _agendar(CandidatoPipeline c, String nombre) async {
    final ok = await mostrarAgendarEntrevista(
      context,
      candidatoId: c.usuario.id,
      nombreCandidato: nombre,
      applicationId: c.applicationId,
      jobId: c.jobId,
      estadoActual: c.etapa.status,
    );
    if (!ok || !mounted) return;
    await _load();
    if (!mounted) return;
    await _avisar(tr('Entrevista agendada'),
        tr('Le avisamos a {1} con la fecha y el link de la videollamada. La ves en Entrevistas.', {'1': nombre}));
  }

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
