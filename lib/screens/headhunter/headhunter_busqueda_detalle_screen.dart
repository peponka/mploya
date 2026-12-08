import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../../widgets/ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../services/headhunter_pipeline_candidates_service.dart';
import '../../services/headhunter_placements_service.dart';
import '../../services/headhunter_shortlist_service.dart';
import '../../utils/headhunter_candidate_privacy.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/headhunter/headhunter_candidate_thumb.dart';
import '../profile_screen.dart';
import 'headhunter_shortlist_screen.dart';
import '../../l10n/tr.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Detalle de una búsqueda (Headhunter) — tabs Candidatos y Pipeline.
///
/// RECONSTRUCCIÓN de `Headhunter_Detalle_Busqueda.png` (tab Candidatos) y
/// `_Headhunter_Pipeline_Busqueda.png` (tab Pipeline). No existen mockups
/// canónicos para las tabs "Resumen/Actividades/Notas/Configuración" (no
/// hay archivo 11 ni 14 en FINAL_SCREENS) — no se construyen, no se inventa
/// contenido para ellas.
///
/// DESVIACIONES DELIBERADAS CONTRA EL MOCKUP:
///   · El Kanban SÍ tiene drag-and-drop (`LongPressDraggable`/`DragTarget`):
///     mantener presionado y arrastrar a otra columna. El botón "···" de
///     cada tarjeta abre el mismo cambio de etapa por menú — respaldo
///     accesible para quien no pueda arrastrar (y evita el choque de gestos
///     entre "arrastrar" y "scroll horizontal de las columnas").
///   · [HeadhunterCandidateThumb] (`widgets/headhunter/`) muestra un frame
///     REAL del video del candidato vía `video_thumbnail` en móvil — nunca
///     una duración inventada como el "0:52" del mockup (eso exigiría
///     cargar el video entero con `video_player` por tarjeta, carísimo para
///     una lista; un frame es barato y es dato real). En Flutter Web cae al
///     avatar de siempre: `video_thumbnail` no tiene implementación web.
///   · Sin la tarjeta de "Métricas del pipeline" aparte: los contadores por
///     columna del Kanban ya son esa métrica, mostrarla dos veces es
///     redundante.
class HeadhunterBusquedaDetalleScreen extends StatefulWidget {
  const HeadhunterBusquedaDetalleScreen({super.key, required this.job});

  /// Fila de `listHeadhunterSearches()` (headhunter_searches_service.dart):
  /// trae id/title/client_name/search_status/location/created_at.
  final Map<String, dynamic> job;

  @override
  State<HeadhunterBusquedaDetalleScreen> createState() =>
      _HeadhunterBusquedaDetalleScreenState();
}

class _HeadhunterBusquedaDetalleScreenState
    extends State<HeadhunterBusquedaDetalleScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _candidates = const [];
  int _tab = 0;
  int _stageFilter = -1; // -1 = todos
  final _search = TextEditingController();

  String get _jobId => widget.job['id'].toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final candidates = await listPipelineCandidates(_jobId);
      if (!mounted) return;
      setState(() {
        _candidates = candidates;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// Busca candidatos parecidos a la búsqueda con IA y los suma a
  /// "Descubiertos". Antes lo hacía en silencio y sorprendía (informe del
  /// 1/12/2026): ahora avisa antes qué va a pasar y después cuántos sumó.
  Future<void> _descubrirMatches() async {
    final seguir = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Buscar candidatos con IA')),
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Buscamos perfiles parecidos a esta búsqueda y los sumamos a "Descubiertos". El % es una afinidad orientativa según el perfil: revisalos antes de contactarlos. Los que no te sirvan los podés quitar.')),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Buscar y sumar')),
          ),
        ],
      ),
    );
    if (seguir != true) return;
    final antes = _candidates.length;
    try {
      await discoverMatchesForJob(jobId: _jobId);
    } catch (e) {
      debugPrint('descubrir matches: $e');
    }
    await _load();
    if (!mounted) return;
    final sumados = _candidates.length - antes;
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(sumados > 0
            ? tr(sumados == 1
                ? 'Sumamos 1 candidato'
                : 'Sumamos {1} candidatos', {'1': sumados})
            : tr('No encontramos candidatos nuevos')),
        content: Text(sumados > 0
            ? tr('Están en "Descubiertos". Revisalos y mové a los que te interesen.')
            : tr('Probá más tarde o agregá candidatos a mano desde Talento.')),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  Future<void> _agregarCandidato() async {
    final added = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(builder: (_) => _AgregarCandidatoScreen(jobId: _jobId)),
    );
    if (added == true) _load();
  }

  Future<void> _crearShortlist() async {
    if (_candidates.isEmpty) return;
    final creada = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => HeadhunterShortlistScreen.crear(
          jobId: _jobId,
          clientId: widget.job['client_id']?.toString(),
          pipelineCandidates: _candidates,
        ),
      ),
    );
    if (creada == true && mounted) _verShortlists();
  }

  Future<void> _verShortlists() async {
    final shortlists = await listShortlists(jobId: _jobId);
    if (!mounted) return;
    if (shortlists.isEmpty) {
      showCupertinoDialog(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('Sin shortlists')),
          content: Text(tr('Todavía no creaste una shortlist para esta búsqueda.')),
          actions: [
            CupertinoDialogAction(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      return;
    }
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => HeadhunterShortlistScreen.ver(shortlistId: shortlists.first['id'].toString()),
      ),
    );
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  Widget _desk() {
    final title = (widget.job['title'] as String?)?.trim() ?? '';
    final cliente = (widget.job['client_name'] as String?)?.trim() ?? '';
    final lugar = (widget.job['location'] as String?)?.trim() ?? '';
    final estado = hhEstadoBusqueda(widget.job['search_status'] as String?, tr);
    final avance = ((widget.job['progress'] as num?) ?? 0).toDouble();
    final creada = DateTime.tryParse('${widget.job['created_at'] ?? ''}');
    final dias = creada == null ? null : DateTime.now().difference(creada).inDays;
    final publicada = dias == null
        ? null
        : dias <= 0
            ? tr('Publicada hoy')
            : dias == 1
                ? tr('Publicada ayer')
                : tr('Publicada hace {1} días', {'1': dias});
    final visibles = _visibleCandidates;

    Widget filtro(String t, int idx, int n) {
      final on = _stageFilter == idx;
      return cpClic(
        onTap: () => setState(() => _stageFilter = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? cpInk : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? cpInk : const Color(0xFFD6DAE1)),
          ),
          child: Text('$t $n',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: on ? const Color(0xFFFFFFFF) : cpInk)),
        ),
      );
    }

    return CandPaginaCompu(
      titulo: tr('Búsqueda'),
      anchoMax: 1440,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: cpTarjeta(poster: true, radio: 28),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: cpAmarillo,
                  padding: const EdgeInsets.fromLTRB(32, 26, 32, 26),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                          right: 50,
                          top: -76,
                          child: hhCarta(const Color(0x66FFFFFF), 0.24, w: 180, h: 200)),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              hhLogo(cliente.isEmpty ? title : cliente),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (cliente.isNotEmpty)
                                    Text(cliente,
                                        style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: cpInk)),
                                  Text(
                                    [if (lugar.isNotEmpty) lugar, if (publicada != null) publicada]
                                        .join(' · '),
                                    style: const TextStyle(fontSize: 14, color: cpInk),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            title.isEmpty ? tr('Búsqueda') : title,
                            style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 44.5,
                              height: 1,
                              letterSpacing: -1.2,
                              color: cpInk,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 16, 32, 16),
                  child: Row(
                    children: [
                      hhChip('● ${estado.$1}', estado.$2, estado.$3),
                      const SizedBox(width: 8),
                      hhChip(
                          tr(_candidates.length == 1 ? '1 candidato' : '{1} candidatos',
                              {'1': _candidates.length}),
                          const Color(0xFFE8F0FF),
                          const Color(0xFF1E40AF)),
                      if (widget.job['progress'] != null) ...[
                        const SizedBox(width: 8),
                        hhChip(tr('Avance {1}%', {'1': (avance * 100).round()}),
                            const Color(0xFFFFF4D6), const Color(0xFF7A4B00)),
                      ],
                      const Spacer(),
                      cpPildora('✦ ${tr('Buscar con IA')}', _descubrirMatches, alto: 46),
                      const SizedBox(width: 10),
                      cpPildora('+ ${tr('Agregar candidato')}', _agregarCandidato, alto: 46),
                      const SizedBox(width: 10),
                      cpPildora('${tr('Crear shortlist')} →',
                          _candidates.isEmpty ? null : _crearShortlist,
                          lleno: true, alto: 46),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    filtro(tr('Todos'), -1, _candidates.length),
                    for (var i = 0; i < kPipelineStages.length; i++)
                      filtro(
                          pipelineStageLabel(kPipelineStages[i]),
                          i,
                          _candidates
                              .where((c) => c['stage'] == kPipelineStages[i])
                              .length),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 300,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F2F4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.search,
                          size: 16, color: MpTokens.lightTextTertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _search,
                          placeholder: tr('Buscar candidato por nombre…'),
                          placeholderStyle: const TextStyle(
                              fontSize: 14, color: MpTokens.lightTextTertiary),
                          style: const TextStyle(fontSize: 14, color: cpInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator(radius: 15)),
            )
          else if (_candidates.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              decoration: cpTarjeta(),
              child: Column(
                children: [
                  cpIcono('👥', tam: 60, fondo: const Color(0xFFE8F0FF)),
                  const SizedBox(height: 14),
                  Text(tr('Todavía no hay candidatos en esta búsqueda'),
                      style: const TextStyle(
                          fontFamily: MpTokens.serif, fontSize: 24, color: cpInk)),
                  const SizedBox(height: 6),
                  Text(tr('Buscá candidatos con IA o agregalos a mano.'),
                      style: const TextStyle(fontSize: 15, color: cpTexto2)),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      cpPildora('✦ ${tr('Buscar con IA')}', _descubrirMatches,
                          lleno: true),
                      const SizedBox(width: 10),
                      cpPildora('+ ${tr('Agregar candidato')}', _agregarCandidato),
                    ],
                  ),
                ],
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < kPipelineStages.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: _deskColumna(kPipelineStages[i], visibles, i)),
                ],
              ],
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: cpTarjeta(radio: 22),
                  child: Row(
                    children: [
                      cpIcono('📋', fondo: const Color(0xFFEDE7FF), tam: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Shortlists'),
                                style: const TextStyle(
                                    fontFamily: MpTokens.serif,
                                    fontSize: 20.5,
                                    color: cpInk)),
                            Text(tr('Los candidatos que elegís para presentarle al cliente.'),
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF6B7585))),
                          ],
                        ),
                      ),
                      cpPildora(tr('Ver shortlists'), _verShortlists, alto: 42),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: cpTarjeta(poster: true, color: cpVerde, radio: 22),
                  child: Row(
                    children: [
                      cpIcono('🎉', tam: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('¿Contrataron a alguien?'),
                                style: const TextStyle(
                                    fontFamily: MpTokens.serif,
                                    fontSize: 20.5,
                                    color: cpInk)),
                            Text(
                                tr('Arrastrá su tarjeta a «Colocado» y registrás la colocación con el fee.'),
                                style: const TextStyle(fontSize: 13.5, color: cpInk)),
                          ],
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

  Widget _deskColumna(String stage, List<Map<String, dynamic>> visibles, int i) {
    final rows = visibles.where((c) => c['stage'] == stage).toList();
    return DragTarget<Map<String, dynamic>>(
      onWillAcceptWithDetails: (d) => d.data['stage'] != stage,
      onAcceptWithDetails: (d) => _cambiarEtapa(d.data, stage),
      builder: (context, cand, _) {
        final sobre = cand.isNotEmpty;
        return Container(
          constraints: const BoxConstraints(minHeight: 420),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: sobre ? const Color(0xFFE8F0FF) : const Color(0xFFEFF0F2),
            borderRadius: BorderRadius.circular(18),
            border: sobre ? Border.all(color: MpTokens.primary, width: 1.5) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(pipelineStageLabel(stage),
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: cpInk)),
                    ),
                    Text('${rows.length}',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF6B7585))),
                  ],
                ),
              ),
              if (rows.isEmpty && stage == 'colocado')
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFB8BEC8), width: 1.5),
                  ),
                  child: Text(tr('Arrastrá acá al candidato contratado'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF6B7585))),
                ),
              for (var j = 0; j < rows.length; j++) ...[
                _deskTarjeta(rows[j], i + j),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _deskTarjeta(Map<String, dynamic> c, int k) {
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : tr('Candidato');
    final headline = (profile['headline'] as String?)?.trim() ?? '';
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final match = c['match_score'] as num?;
    final tarjeta = Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E5EA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              hhAvatar(name,
                  foto: avatar, tam: 34, fondo: hhSuaves[k % hhSuaves.length]),
              const Spacer(),
              Semantics(
                button: true,
                label: tr('Mover a etapa'),
                child: cpClic(
                  onTap: () => _moverEtapa(c),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(CupertinoIcons.ellipsis,
                        size: 16, color: Color(0xFF8A93A3)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700, color: cpInk)),
          if (headline.isNotEmpty)
            Text(headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7585))),
          if (match != null) ...[
            const SizedBox(height: 8),
            hhChip('✦ ${tr('{1}% match', {'1': (match * 100).round()})}',
                const Color(0xFFDDF6EA), const Color(0xFF065F46)),
          ],
        ],
      ),
    );
    return Draggable<Map<String, dynamic>>(
      data: c,
      feedback: SizedBox(width: 160, child: tarjeta),
      childWhenDragging: Opacity(opacity: 0.35, child: tarjeta),
      child: cpClic(onTap: () => _openProfile(c), child: tarjeta),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).size.width >= 1100) return _desk();
    return _movil();
  }

  // ── Celular (boceto 49, aprobado 26/11/2026) ────────────────────────────
  Widget _movil() {
    final title = (widget.job['title'] as String?)?.trim() ?? '';
    final cliente = (widget.job['client_name'] as String?)?.trim() ?? '';
    final lugar = (widget.job['location'] as String?)?.trim() ?? '';
    final estado = hhEstadoBusqueda(widget.job['search_status'] as String?, tr);
    final avance = ((widget.job['progress'] as num?) ?? 0).toDouble();
    final visibles = _visibleCandidates;
    final top = MediaQuery.paddingOf(context).top;

    Widget accion(String t, VoidCallback? onTap, {bool lleno = false}) =>
        Expanded(child: cpPildora(t, onTap, lleno: lleno, alto: 40));

    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: _loading
          ? const Center(child: CupertinoActivityIndicator(radius: 15))
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  color: cpAmarillo,
                  padding: EdgeInsets.fromLTRB(18, top + 8, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          cpCirculo(CupertinoIcons.chevron_back,
                              () => Navigator.of(context).maybePop(),
                              etiqueta: tr('Volver'),
                              fondo: const Color(0xFFFFFFFF)),
                          const Spacer(),
                          hhChip(estado.$1, estado.$2, estado.$3),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (cliente.isNotEmpty || lugar.isNotEmpty)
                        Text(
                          [if (cliente.isNotEmpty) cliente, if (lugar.isNotEmpty) lugar]
                              .join(' · '),
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cpInk),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        title.isEmpty ? tr('Búsqueda') : title,
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 27.5,
                          height: 1.02,
                          letterSpacing: -0.5,
                          color: cpInk,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          hhChip(
                              tr(_candidates.length == 1
                                  ? '1 candidato'
                                  : '{1} candidatos',
                                  {'1': _candidates.length}),
                              const Color(0xFFFFFFFF),
                              cpInk),
                          hhChip(tr('Avance {1}%', {'1': (avance * 100).round()}),
                              const Color(0xFFFFFFFF), cpInk),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          accion('✦ ${tr('Matches')}', _descubrirMatches),
                          const SizedBox(width: 8),
                          accion('+ ${tr('Agregar')}', _agregarCandidato),
                          const SizedBox(width: 8),
                          accion(tr('Shortlist'),
                              _candidates.isEmpty ? null : _crearShortlist,
                              lleno: true),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            cpFiltro('${tr('Todos')} ${_candidates.length}',
                                _stageFilter == -1,
                                () => setState(() => _stageFilter = -1)),
                            for (var i = 0; i < kPipelineStages.length; i++) ...[
                              const SizedBox(width: 8),
                              cpFiltro(
                                '${pipelineStageLabel(kPipelineStages[i])} ${_candidates.where((c) => c['stage'] == kPipelineStages[i]).length}',
                                _stageFilter == i,
                                () => setState(() => _stageFilter = i),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_candidates.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: cpTarjeta(radio: 20),
                          child: Text(
                            tr('Todavía no hay candidatos en esta búsqueda. Agregalos o descubrí matches.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13.5, color: cpTexto2),
                          ),
                        )
                      else if (visibles.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(tr('Sin candidatos en este filtro.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 13.5, color: cpTexto2)),
                        )
                      else
                        for (var k = 0; k < visibles.length; k++) ...[
                          _tarjetaMovil(visibles[k], k),
                          const SizedBox(height: 9),
                        ],
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cpVerde,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: cpInk, width: 1.5),
                        ),
                        child: Text(
                          '🎉 ${tr('¿Contrataron a alguien? Movelo a Colocado y registrás el fee.')}',
                          style: const TextStyle(fontSize: 12.5, color: cpInk),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _tarjetaMovil(Map<String, dynamic> c, int k) {
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : tr('Candidato');
    final headline = (profile['headline'] as String?)?.trim() ?? '';
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final match = c['match_score'] as num?;
    return GestureDetector(
      onTap: () => _openProfile(c),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: cpTarjeta(radio: 18),
        child: Row(
          children: [
            hhAvatar(name, foto: avatar, tam: 44, fondo: hhSuaves[k % hhSuaves.length]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: cpInk)),
                  if (headline.isNotEmpty)
                    Text(headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7585))),
                  if (match != null) ...[
                    const SizedBox(height: 5),
                    hhChip('✦ ${tr('{1}% match', {'1': (match * 100).round()})}',
                        const Color(0xFFDDF6EA), const Color(0xFF065F46)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            cpPildora('${tr('Mover')} ›', () => _moverEtapa(c), alto: 34),
          ],
        ),
      ),
    );
  }

  // Versión anterior de celular (se deja por si hay que volver atrás).
  // ignore: unused_element
  Widget _movilAnterior(BuildContext context) {
    final s = context.mp;
    final title = (widget.job['title'] as String?)?.trim() ?? '';
    final clientName = (widget.job['client_name'] as String?)?.trim();
    final status = (widget.job['search_status'] as String?) ?? 'abierta';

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
                  title: title.isEmpty ? tr('Búsqueda') : title,
                  subtitle: clientName,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
                child: Row(
                  children: [
                    MpStatusBadge(label: _statusLabel(status), status: _statusToMpStatus(status)),
                    const Spacer(),
                    Text('${_candidates.length} candidatos',
                        style: MpTokens.caption.copyWith(color: s.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(height: MpTokens.space12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
                child: MpSegmentedFilter(
                  options: [MpFilterOption(tr('Candidatos')), MpFilterOption('Pipeline')],
                  selectedIndex: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              const SizedBox(height: MpTokens.space12),
              Expanded(
                child: _loading
                    ? const Center(child: CupertinoActivityIndicator(radius: 15))
                    : _tab == 0
                        ? _candidatosTab()
                        : _pipelineTab(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab Candidatos ─────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _visibleCandidates {
    var rows = _candidates;
    if (_stageFilter >= 0) {
      final stage = kPipelineStages[_stageFilter];
      rows = rows.where((c) => c['stage'] == stage).toList();
    }
    final query = _search.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      rows = rows.where((c) {
        final profile = c['profile'] as Map<String, dynamic>?;
        final name = (profile?['name'] as String?)?.toLowerCase() ?? '';
        return name.contains(query);
      }).toList();
    }
    return rows;
  }

  Widget _candidatosTab() {
    final s = context.mp;
    if (_candidates.isEmpty) return _emptyPipeline();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            MpTokens.screenPadding, 0, MpTokens.screenPadding, MpTokens.space32,
          ),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              MpTextField(
                controller: _search,
                placeholder: tr('Buscar candidato por nombre…'),
                icon: CupertinoIcons.search,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: MpTokens.space12),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _stageChip('Todos', -1, _candidates.length),
                    for (var i = 0; i < kPipelineStages.length; i++)
                      _stageChip(
                        pipelineStageLabel(kPipelineStages[i]),
                        i,
                        _candidates.where((c) => c['stage'] == kPipelineStages[i]).length,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: MpTokens.space16),
              if (_visibleCandidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
                  child: Center(
                    child: Text(tr('Sin candidatos en este filtro.'),
                        style: MpTokens.body.copyWith(color: s.textSecondary)),
                  ),
                )
              else
                MpRowGroup(rows: [for (final c in _visibleCandidates) _candidateRow(c)]),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _stageChip(String label, int index, int count) {
    final s = context.mp;
    final selected = _stageFilter == index;
    return Padding(
      padding: const EdgeInsets.only(right: MpTokens.space8),
      child: GestureDetector(
        onTap: () => setState(() => _stageFilter = index),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: MpTokens.space12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? s.accent : s.fill,
            borderRadius: BorderRadius.circular(MpTokens.radiusPill),
          ),
          child: Text(
            '$label ($count)',
            style: MpTokens.label.copyWith(
              color: selected ? const Color(0xFFFFFFFF) : s.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _candidateRow(Map<String, dynamic> c) {
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : 'Candidato';
    final headline = (profile['headline'] as String?)?.trim();
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final video = (profile['video_url'] as String?)?.trim();
    final matchScore = c['match_score'] as num?;
    final stage = (c['stage'] as String?) ?? 'descubierto';

    return MpListRow(
      leading: HeadhunterCandidateThumb(name: name, avatarUrl: avatar, videoUrl: video, size: 46),
      title: name,
      subtitle: headline?.isEmpty ?? true ? null : headline,
      badge: MpTypeChip(label: pipelineStageLabel(stage), color: MpTokens.primary),
      trailingText: matchScore == null ? null : '${(matchScore * 100).round()}%',
      onTap: () => _openProfile(c),
    );
  }

  Future<void> _openProfile(Map<String, dynamic> c) async {
    final profile = c['profile'] as Map<String, dynamic>?;
    if (profile == null) return;
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ProfileScreen(
          user: NexUser.fromJson(profile),
          viewerAccountType: 'headhunter',
        ),
      ),
    );
  }

  // ── Tab Pipeline (Kanban) ──────────────────────────────────────────────

  Widget _pipelineTab() {
    return Column(
      children: [
        Expanded(
          child: _candidates.isEmpty
              ? _emptyPipeline()
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final stage in kPipelineStages) ...[
                        _stageColumn(stage),
                        const SizedBox(width: MpTokens.space12),
                      ],
                    ],
                  ),
                ),
        ),
        _quickActions(),
      ],
    );
  }

  Widget _emptyPipeline() {
    return MpEmptyState(
      icon: CupertinoIcons.person_3,
      title: tr('Sin candidatos todavía'),
      message: tr('Buscá candidatos con IA o agregalos desde Talento para armar esta búsqueda.'),
      actionLabel: tr('Buscar con IA'),
      onAction: _descubrirMatches,
    );
  }

  /// Columna del Kanban + destino de arrastre. Soltar una tarjeta acá cambia
  /// su etapa a `stage` (mismo `setPipelineCandidateStage` que usa el menú
  /// de respaldo en `_moverEtapa`).
  Widget _stageColumn(String stage) {
    final s = context.mp;
    final rows = _candidates.where((c) => c['stage'] == stage).toList();

    return DragTarget<Map<String, dynamic>>(
      onWillAcceptWithDetails: (details) => details.data['stage'] != stage,
      onAcceptWithDetails: (details) => _cambiarEtapa(details.data, stage),
      builder: (context, candidateData, rejectedData) {
        final hovering = candidateData.isNotEmpty;
        return Container(
          width: 168,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: hovering ? s.tint(s.accent, alpha: 0.08) : null,
            borderRadius: BorderRadius.circular(MpTokens.radiusMD),
            border: hovering ? Border.all(color: s.accent, width: 1.5) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: MpTokens.space12, vertical: 8),
                decoration: BoxDecoration(
                  color: s.fill,
                  borderRadius: BorderRadius.circular(MpTokens.radiusPill),
                ),
                child: Text(
                  '${pipelineStageLabel(stage)} (${rows.length})',
                  style: MpTokens.label.copyWith(color: s.text),
                ),
              ),
              const SizedBox(height: MpTokens.space8),
              for (final c in rows) ...[
                _kanbanCard(c),
                const SizedBox(height: MpTokens.space8),
              ],
            ],
          ),
        );
      },
    );
  }

  /// Long-press arrastra la tarjeta a otra columna (mismo gesto no choca con
  /// el tap corto, que abre el perfil). El botón "···" abre el mismo cambio
  /// de etapa por menú — respaldo accesible para quien no pueda arrastrar.
  Widget _kanbanCard(Map<String, dynamic> c) {
    final card = _kanbanCardContent(c);

    return LongPressDraggable<Map<String, dynamic>>(
      data: c,
      feedback: SizedBox(width: 152, child: card),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: GestureDetector(
        onTap: () => _openProfile(c),
        behavior: HitTestBehavior.opaque,
        child: card,
      ),
    );
  }

  Widget _kanbanCardContent(Map<String, dynamic> c) {
    final s = context.mp;
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : 'Candidato';
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final video = (profile['video_url'] as String?)?.trim();
    final matchScore = c['match_score'] as num?;

    return MpCard(
      padding: const EdgeInsets.all(MpTokens.space8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HeadhunterCandidateThumb(name: name, avatarUrl: avatar, videoUrl: video, size: 40),
              const Spacer(),
              GestureDetector(
                onTap: () => _moverEtapa(c),
                behavior: HitTestBehavior.opaque,
                child: Icon(CupertinoIcons.ellipsis, size: 16, color: s.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: MpTokens.space8),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: MpTokens.label.copyWith(color: s.text)),
          if (matchScore != null) ...[
            const SizedBox(height: 2),
            Text(tr('{1}% match', {'1': (matchScore * 100).round()}),
                style: MpTokens.micro.copyWith(color: MpTokens.successDeep)),
          ],
        ],
      ),
    );
  }

  Future<void> _moverEtapa(Map<String, dynamic> c) async {
    final stage = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(tr('Mover a etapa')),
        actions: [
          for (final st in kPipelineStages)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(ctx, st),
              child: Text(pipelineStageLabel(st)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
    if (stage == null) return;
    await _cambiarEtapa(c, stage);
  }

  /// Cambia la etapa de un candidato. Si el destino es `colocado`, primero
  /// abre "Registrar colocación" (fee opcional) — mover a colocado sin
  /// registrar la colocación dejaría el KPI de Analytics desalineado con el
  /// Kanban, así que el registro es automático y sólo el fee es opcional
  /// (Guardar/Omitir crean el `headhunter_placements` igual).
  Future<void> _cambiarEtapa(Map<String, dynamic> c, String stage) async {
    await setPipelineCandidateStage(c['id'].toString(), stage);
    if (stage == 'colocado') await _registrarColocacion(c);
    _load();
  }

  Future<void> _registrarColocacion(Map<String, dynamic> c) async {
    final feeController = TextEditingController();
    final feeText = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Registrar colocación')),
        content: Column(
          children: [
            const SizedBox(height: MpTokens.space8),
            Text(tr('Fee acordado (opcional, se puede cargar después)')),
            const SizedBox(height: MpTokens.space8),
            CupertinoTextField(
              controller: feeController,
              placeholder: tr('Monto en USD'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Omitir')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, feeController.text),
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
    final fee = double.tryParse((feeText ?? '').replaceAll(',', '.'));
    try {
      await registerPlacement(
        pipelineCandidateId: c['id'].toString(),
        jobId: _jobId,
        candidateId: c['candidate_id'].toString(),
        clientId: widget.job['client_id']?.toString(),
        feeAmount: fee,
      );
    } catch (_) {
      // El candidato ya quedó en 'colocado' aunque el registro de la
      // colocación falle (p.ej. sin red) — no revertimos la etapa por eso.
    }
  }

  Widget _quickActions() {
    return Padding(
      padding: const EdgeInsets.all(MpTokens.screenPadding),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: MpButton(
                  label: tr('Agregar candidato'),
                  icon: CupertinoIcons.person_add,
                  variant: MpButtonVariant.neutral,
                  expand: true,
                  onPressed: _agregarCandidato,
                ),
              ),
              const SizedBox(width: MpTokens.space8),
              Expanded(
                child: MpButton(
                  label: tr('Buscar con IA'),
                  icon: CupertinoIcons.sparkles,
                  variant: MpButtonVariant.neutral,
                  expand: true,
                  onPressed: _descubrirMatches,
                ),
              ),
            ],
          ),
          const SizedBox(height: MpTokens.space8),
          Row(
            children: [
              Expanded(
                child: MpButton(
                  label: tr('Crear shortlist'),
                  icon: CupertinoIcons.star,
                  variant: MpButtonVariant.outline,
                  expand: true,
                  onPressed: _candidates.isEmpty ? null : _crearShortlist,
                ),
              ),
              const SizedBox(width: MpTokens.space8),
              Expanded(
                child: MpButton(
                  label: tr('Ver shortlist'),
                  icon: CupertinoIcons.list_bullet,
                  expand: true,
                  onPressed: _verShortlists,
                ),
              ),
            ],
          ),
        ],
      ),
    );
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

/// Picker simple para "Agregar candidato" — mismo dato/filtro que
/// `headhunter_talent_pool_screen.dart` (`get_explore_pins`, excluye
/// empresa/headhunter/confidencial), acotado a esta búsqueda.
class _AgregarCandidatoScreen extends StatefulWidget {
  const _AgregarCandidatoScreen({required this.jobId});
  final String jobId;

  @override
  State<_AgregarCandidatoScreen> createState() => _AgregarCandidatoScreenState();
}

class _AgregarCandidatoScreenState extends State<_AgregarCandidatoScreen> {
  final _search = TextEditingController();
  bool _loading = true;
  List<Map<String, dynamic>> _rows = const [];
  final _adding = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await Supabase.instance.client.rpc('get_explore_pins', params: {
        'p_lat': -25.2867, 'p_lng': -57.3333, 'p_radius_km': 500.0,
      });
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(result ?? const []).where((row) {
          final type = (row['pin_type'] ?? 'candidato').toString();
          return type != 'empresa' && type != 'headhunter' && !isConfidentialAccountType(type);
        }).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _add(Map<String, dynamic> row) async {
    final id = (row['pin_id'] ?? row['id']).toString();
    setState(() => _adding.add(id));
    await addCandidateToPipeline(jobId: widget.jobId, candidateId: id);
    if (!mounted) return;
    setState(() => _adding.remove(id));
  }

  List<Map<String, dynamic>> get _visible {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _rows;
    return _rows.where((r) => (r['pin_name'] ?? '').toString().toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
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
                  MpTokens.screenPadding, MpTokens.space8, MpTokens.screenPadding, 0,
                ),
                child: MpHeader(
                  title: tr('Agregar candidato'),
                  subtitle: tr('Del talento público'),
                  onBack: () => Navigator.of(context).pop(true),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding, MpTokens.space12, MpTokens.screenPadding, MpTokens.space12,
                ),
                child: CupertinoSearchTextField(
                  controller: _search,
                  placeholder: tr('Buscar por nombre'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CupertinoActivityIndicator())
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          MpTokens.screenPadding, 0, MpTokens.screenPadding, MpTokens.space32,
                        ),
                        children: [
                          MpRowGroup(rows: [for (final r in _visible) _row(r)]),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> row) {
    final id = (row['pin_id'] ?? row['id']).toString();
    final name = (row['pin_name'] ?? '').toString();
    final headline = (row['pin_headline'] ?? '').toString();
    final adding = _adding.contains(id);

    return MpListRow(
      leading: MpAvatar(name: name, size: 44),
      title: name,
      subtitle: headline.isEmpty ? null : headline,
      showChevron: false,
      trailing: MpButton(
        label: adding ? '' : tr('Agregar'),
        icon: adding ? null : CupertinoIcons.add,
        size: MpButtonSize.small,
        loading: adding,
        onPressed: adding ? null : () => _add(row),
      ),
    );
  }
}
