import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../utils/headhunter_candidate_privacy.dart';
import '../../utils/user_columns.dart';
import '../../widgets/ds/mploya_ds.dart';
import 'headhunter_interview_flow_screen.dart';
import '../../l10n/tr.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Lista de entrevistas de Headhunter.
///
/// Migrada al sistema de diseño (18/8/2026), 4ª pantalla — mismo patrón de
/// `headhunter_dashboard_screen.dart`. Primera de la "familia de
/// entrevistas" (ésta, `headhunter_interview_flow_screen.dart`,
/// `headhunter_interview_report_screen.dart`), migradas juntas para
/// reusar decisiones.
///
/// SIN mockup 1:1 (mismo motivo que Pipeline/Talent Pool: "entrevistas
/// nuevas.png"/"entrevistas video.png" son genéricos, no de Headhunter, y
/// no coinciden con el modelo real de datos). Patrón:
///
///   · 3 métricas (Pendientes/En curso/Completadas) → [MpStatTile], igual
///     que la grilla de Dashboard.
///   · Tarjeta de entrevista → [MpRowGroup] de [MpListRow]: `badge` con
///     [MpTypeChip] para el estado (reemplaza el pill manual), `subtitle`
///     con el puesto (o "Perfil protegido"), `trailingText` con la fecha.
///     `showChevron` queda TRUE a propósito, a diferencia de Pipeline: acá
///     cada fila SÍ navega a un detalle (`HeadhunterInterviewFlowScreen`).
///
/// IMPORTANTE PARA LAS OTRAS DOS: `headhunterProtectedCandidateName`
/// ('Talento confidencial') es el nombre, 'Perfil protegido' es el
/// subtítulo — dos strings fijos que los tests verifican literal
/// (`headhunter_polish_4_test.dart`/`headhunter_polish_6_test.dart`). No
/// cambiar ninguno de los dos en las próximas pantallas.
class HeadhunterInterviewItem {
  const HeadhunterInterviewItem({
    required this.id,
    required this.candidate,
    required this.jobTitle,
    required this.status,
    required this.createdAt,
    this.completedAt,
  });

  final String id;
  final NexUser candidate;
  final String jobTitle;
  final String status;
  final DateTime createdAt;
  final DateTime? completedAt;

  bool get isConfidential => isConfidentialCandidate(candidate);
}

class HeadhunterInterviewsData {
  const HeadhunterInterviewsData({required this.items, this.error = false});

  final List<HeadhunterInterviewItem> items;
  final bool error;

  static const empty = HeadhunterInterviewsData(items: []);
}

class HeadhunterInterviewsScreen extends StatefulWidget {
  const HeadhunterInterviewsScreen({super.key, this.previewData});

  final HeadhunterInterviewsData? previewData;

  @override
  State<HeadhunterInterviewsScreen> createState() =>
      _HeadhunterInterviewsScreenState();
}

class _HeadhunterInterviewsScreenState
    extends State<HeadhunterInterviewsScreen> {
  HeadhunterInterviewsData _data = HeadhunterInterviewsData.empty;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData!;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final jobs =
          await client.from('jobs').select('id,title').eq('company_id', uid)
              as List<dynamic>;
      final titles = <String, String>{
        for (final raw in jobs)
          (raw as Map)['id'].toString():
              raw['title']?.toString() ?? tr('Vacante sin título'),
      };
      if (titles.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final interviews =
          await client
                  .from('interviews')
                  .select(
                    'id,job_id,candidate_id,status,created_at,completed_at',
                  )
                  .inFilter('job_id', titles.keys.toList())
                  .order('created_at', ascending: false)
              as List<dynamic>;
      final candidateIds = {
        for (final raw in interviews)
          if ((raw as Map)['candidate_id'] != null)
            raw['candidate_id'].toString(),
      };
      final users = candidateIds.isEmpty
          ? <dynamic>[]
          : await client
                    .from('accessible_user_profiles')
                    .select(kUserColumns)
                    .inFilter('id', candidateIds.toList())
                as List<dynamic>;
      final protectedUsers = <String, NexUser>{};
      for (final raw in users) {
        final candidate = NexUser.fromJson(
          Map<String, dynamic>.from(raw as Map),
        );
        protectedUsers[candidate.id] = protectCandidateForHeadhunter(
          candidate,
          'headhunter',
        );
      }
      final items = <HeadhunterInterviewItem>[];
      for (final raw in interviews) {
        final row = raw as Map;
        final candidate = protectedUsers[row['candidate_id']?.toString()];
        final createdAt = DateTime.tryParse(
          row['created_at']?.toString() ?? '',
        );
        if (candidate == null || createdAt == null) continue;
        items.add(
          HeadhunterInterviewItem(
            id: row['id']?.toString() ?? '',
            candidate: candidate,
            jobTitle: titles[row['job_id']?.toString()] ?? tr('Vacante sin título'),
            status: row['status']?.toString() ?? 'pending',
            createdAt: createdAt,
            completedAt: DateTime.tryParse(
              row['completed_at']?.toString() ?? '',
            ),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _data = HeadhunterInterviewsData(items: items);
        _loading = false;
      });
    } catch (error) {
      debugPrint('Headhunter interviews: $error');
      if (!mounted) return;
      setState(() {
        _data = const HeadhunterInterviewsData(items: [], error: true);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _data.items
        .where((item) => item.status == 'pending')
        .length;
    final inProgress = _data.items
        .where((item) => item.status == 'in_progress')
        .length;
    final completed = _data.items
        .where((item) => item.status == 'completed')
        .length;

    if (MediaQuery.of(context).size.width >= 1100) {
      return _desk(pending, inProgress, completed);
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (Navigator.of(context).canPop()) cpBarraInterna(context, tr('Entrevistas')), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space20,
                  MpTokens.screenPadding,
                  MpTokens.space4,
                ),
                child: _header(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space16,
                  MpTokens.screenPadding,
                  MpTokens.space16,
                ),
                child: _metricsRow(pending, inProgress, completed),
              ),
              Expanded(child: _body()),
            ],
          ),
        )))]),),
    );
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  String? _filtroDesk; // null = todas

  Widget _desk(int pendientes, int enCurso, int completas) {
    final items = _data.items
        .where((i) => _filtroDesk == null || i.status == _filtroDesk)
        .toList();
    final grupos = <String, List<HeadhunterInterviewItem>>{};
    for (final it in items) {
      grupos.putIfAbsent(it.jobTitle, () => []).add(it);
    }
    final filtros = [
      (null, tr('Todas'), _data.items.length),
      ('pending', tr('Pendientes'), pendientes),
      ('in_progress', tr('En curso'), enCurso),
      ('completed', tr('Completadas'), completas),
    ];
    const fondos = [
      Color(0xFFFFF4D6),
      Color(0xFFDDF6EA),
      Color(0xFFEDE7FF),
      Color(0xFFE8F0FF),
    ];
    const emojis = ['💼', '💻', '📈', '🧾'];

    return CandPaginaCompu(
      titulo: tr('Entrevistas'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cpTitular(tr('Entrevistas'),
              bajada: tr('El seguimiento de las entrevistas de cada búsqueda.')),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in filtros)
                hhNumero('${f.$3}', f.$2,
                    activo: _filtroDesk == f.$1,
                    onTap: () => setState(() => _filtroDesk = f.$1)),
            ],
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_data.error || items.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              decoration: cpTarjeta(),
              child: Column(
                children: [
                  cpIcono(_data.error ? '⚠️' : '📅', tam: 60, fondo: const Color(0xFFEDE7FF)),
                  const SizedBox(height: 14),
                  Text(
                      _data.error
                          ? tr('No pudimos cargar las entrevistas')
                          : tr('Todavía no hay entrevistas'),
                      style: const TextStyle(
                          fontFamily: MpTokens.serif, fontSize: 24, color: cpInk)),
                  const SizedBox(height: 6),
                  Text(
                      _data.error
                          ? tr('Revisá tu conexión y probá de nuevo.')
                          : tr('Las entrevistas de tus búsquedas van a aparecer acá.'),
                      style: const TextStyle(fontSize: 15, color: cpTexto2)),
                ],
              ),
            )
          else
            for (final (gi, e) in grupos.entries.indexed) ...[
              Container(
                decoration: cpTarjeta(radio: 22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: fondos[gi % fondos.length],
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: Row(
                        children: [
                          cpIcono(emojis[gi % emojis.length], tam: 44),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.key,
                                  style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 20.5,
                                      color: cpInk)),
                              Text(
                                  tr(e.value.length == 1
                                          ? '1 entrevista'
                                          : '{1} entrevistas',
                                      {'1': e.value.length}),
                                  style: const TextStyle(fontSize: 13, color: cpTexto2)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < e.value.length; i++) _deskFila(e.value[i], i),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
        ],
      ),
    );
  }

  Widget _deskFila(HeadhunterInterviewItem item, int i) {
    final conf = item.isConfidential;
    final nombre = conf ? headhunterProtectedCandidateName : item.candidate.name;
    final (estado, fondo, tinta) = switch (item.status) {
      'completed' => (tr('Completada'), const Color(0xFFDDF6EA), const Color(0xFF065F46)),
      'in_progress' => (tr('En curso'), const Color(0xFFE8F0FF), const Color(0xFF1E40AF)),
      _ => (tr('Pendiente'), const Color(0xFFFFF4D6), const Color(0xFF7A4B00)),
    };
    void abrir() => Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => HeadhunterInterviewFlowScreen(interviewId: item.id),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFEEF0F3))),
      ),
      child: Row(
        children: [
          conf
              ? Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE7FF),
                    shape: BoxShape.circle,
                    border: Border.all(color: cpInk, width: 2),
                  ),
                  child: const Text('🔒', style: TextStyle(fontSize: 16)),
                )
              : hhAvatar(nombre,
                  foto: item.candidate.avatarUrl,
                  tam: 42,
                  fondo: hhSuaves[i % hhSuaves.length]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nombre,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: cpInk)),
                Text(
                  conf
                      ? tr('Perfil protegido')
                      : (item.candidate.headline.trim().isEmpty
                          ? item.jobTitle
                          : item.candidate.headline),
                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B7585)),
                ),
              ],
            ),
          ),
          Text(
            _dateLabel(item.completedAt ?? item.createdAt,
                completed: item.completedAt != null),
            style: const TextStyle(fontSize: 13, color: Color(0xFF6B7585)),
          ),
          const SizedBox(width: 14),
          hhChip(estado, fondo, tinta),
          const SizedBox(width: 12),
          cpPildora('${tr('Abrir entrevista')} →', item.id.isEmpty ? null : abrir,
              alto: 40),
        ],
      ),
    );
  }

  Widget _header() {
    final s = context.mp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Entrevistas'), style: MpTokens.h2.copyWith(color: s.text, fontSize: 24)),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('Seguimiento de entrevistas por vacante'),
          style: MpTokens.body.copyWith(color: s.textSecondary),
        ),
      ],
    );
  }

  // ADENDA 11/9/2026, con OK de Pedro: mismo criterio de
  // `headhunter_busquedas_screen.dart` — tres contadores del mismo tipo en
  // una fila usan un único acento, no uno por estado.
  Widget _metricsRow(int pending, int inProgress, int completed) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.calendar,
              color: MpTokens.primary,
              value: '$pending',
              label: tr('Pendientes'),
              compact: true,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.calendar,
              color: MpTokens.primary,
              value: '$inProgress',
              label: tr('En curso'),
              compact: true,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            child: MpStatTile(
              icon: CupertinoIcons.calendar,
              color: MpTokens.primary,
              value: '$completed',
              label: tr('Completadas'),
              compact: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CupertinoActivityIndicator());
    if (_data.error) {
      return _empty(
        CupertinoIcons.exclamationmark_triangle,
        tr('No pudimos cargar las entrevistas'),
        tr('Revisá tu conexión y probá de nuevo.'),
      );
    }
    if (_data.items.isEmpty) {
      return _empty(
        CupertinoIcons.calendar_badge_plus,
        tr('Todavía no hay entrevistas'),
        tr('Las entrevistas de tus búsquedas van a aparecer acá.'),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        MpTokens.space32,
      ),
      children: [
        MpRowGroup(
          rows: [for (final item in _data.items) _interviewRow(item)],
        ),
      ],
    );
  }

  Widget _interviewRow(HeadhunterInterviewItem item) {
    final confidential = item.isConfidential;

    return MpListRow(
      leading: MpIconTile(
        icon: confidential ? CupertinoIcons.lock_fill : CupertinoIcons.person_fill,
        color: MpTokens.primary,
        size: 46,
        circular: true,
      ),
      title: confidential ? headhunterProtectedCandidateName : item.candidate.name,
      subtitle: confidential ? tr('Perfil protegido') : item.jobTitle,
      badge: MpTypeChip(
        label: _statusLabel(item.status),
        color: _statusColor(item.status),
      ),
      trailingText: _dateLabel(
        item.completedAt ?? item.createdAt,
        completed: item.completedAt != null,
      ),
      // MpListRow sólo apaga el chevron automáticamente cuando se usa
      // `trailing` (widget); con `trailingText` hay que apagarlo a mano o
      // dibuja los dos y desborda — esto causó un overflow real de 11px en
      // 393pt (visto en headhunter_polish_4_test.dart, "entrevistas
      // normal"). El original tampoco tenía chevron acá.
      showChevron: false,
      onTap: item.id.isEmpty
          ? null
          : () => Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) =>
                    HeadhunterInterviewFlowScreen(interviewId: item.id),
              ),
            ),
    );
  }

  Widget _empty(IconData icon, String title, String subtitle) {
    final s = context.mp;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MpTokens.space32),
        child: MpCard(
          padding: const EdgeInsets.symmetric(
            horizontal: MpTokens.space16,
            vertical: MpTokens.space24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MpIconTile(icon: icon, color: s.textTertiary, size: 40, circular: true),
              const SizedBox(height: MpTokens.space12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: MpTokens.title.copyWith(color: s.text),
              ),
              const SizedBox(height: MpTokens.space4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: MpTokens.caption.copyWith(color: s.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(String status) => switch (status) {
    'in_progress' => tr('En curso'),
    'completed' => tr('Completada'),
    _ => tr('Pendiente'),
  };

  Color _statusColor(String status) => switch (status) {
    'in_progress' => MpTokens.primary,
    'completed' => MpTokens.success,
    _ => MpTokens.premium,
  };

  String _dateLabel(DateTime date, {required bool completed}) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    return '${completed ? 'Completada' : tr('Creada')} el $day/$month/$year';
  }
}
