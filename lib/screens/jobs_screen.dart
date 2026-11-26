import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import '../widgets/ds/mp_nav.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../theme/mploya_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/user_provider.dart';
import 'camera_screen.dart';
import '../widgets/candidato/cand_ui.dart';
import '../widgets/candidato/cand_postular_dialog.dart';
import '../widgets/candidato/cand_vacantes.dart';
import '../services/ghost_apply_service.dart';
import '../services/saved_jobs_service.dart';
import '../services/safe_profile_query_service.dart';
import '../services/my_profile_service.dart';
import '../widgets/coach_mark.dart';
import '../services/coach_mark_service.dart';
import '../widgets/web_ui.dart';
import '../widgets/mploya_toast.dart';
import 'saved_jobs_screen.dart';
import 'create_job_screen.dart';
import 'job_detail_screen.dart';
import 'explore_screen.dart';
import '../l10n/tr.dart';

/// Datos ya resueltos para el modo preview local. Mismo patrón que usan las
/// pantallas de Empresa: si llega, la pantalla NO consulta Supabase.
@immutable
class JobsPreviewData {
  const JobsPreviewData({
    required this.vacantes,
    this.matchScores = const {},
    this.viewerAccountType = 'candidato',
  });

  final List<Map<String, dynamic>> vacantes;
  final Map<String, int> matchScores;
  final String viewerAccountType;
}

/// Acción compacta que se repite sobre los feeds inmersivos de candidato.
/// El texto evita que iconos importantes queden crípticos para quien recién
/// empieza a usar la app.
class _FeedTopAction extends StatelessWidget {
  const _FeedTopAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minWidth: 43),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F4EE),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE2DFD5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF22211F), size: 18),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF22211F),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Una vacante por pantalla, diseñada para leer primero y decidir después.
/// Usa únicamente los datos que hoy devuelve `jobs`, por lo que no inventa ni
/// depende de imágenes remotas para poder verse bien si una empresa aún no
/// cargó video o logo.
class _VacanteFeedReel extends StatelessWidget {
  const _VacanteFeedReel({
    required this.vacante,
    required this.indice,
    required this.total,
    required this.guardada,
    required this.postulada,
    required this.onGuardar,
    required this.onDetalle,
    required this.onPostularme,
  });

  final CandVacanteVista vacante;
  final int indice;
  final int total;
  final bool guardada;
  final bool postulada;
  final VoidCallback onGuardar;
  final VoidCallback onDetalle;
  final VoidCallback onPostularme;

  @override
  Widget build(BuildContext context) {
    final v = vacante;
    final accent = v.match != null && v.match! >= 85
        ? const Color(0xFF3B6D11)
        : context.brandAccent;
    final tags = <String>[
      if (v.modalidad.isNotEmpty) v.modalidad,
      ...v.etiquetas,
    ].take(4).toList();

    return Container(
      decoration: const BoxDecoration(color: Color(0xFFFAF8F5)),
      child: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 180, 22, 104),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: v.logoEmpresa == null
                            ? Text(
                                v.empresa.isEmpty
                                    ? 'M'
                                    : v.empresa[0].toUpperCase(),
                                style: const TextStyle(
                                  color: Color(0xFF1A2B4A),
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: CachedNetworkImage(
                                  imageUrl: v.logoEmpresa!,
                                  width: 50,
                                  height: 50,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Center(
                                    child: Text(
                                      v.empresa.isEmpty
                                          ? 'M'
                                          : v.empresa[0].toUpperCase(),
                                      style: const TextStyle(
                                        color: Color(0xFF1A2B4A),
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              v.empresa.isEmpty
                                  ? tr('Empresa en Mploya')
                                  : v.empresa,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF22211F),
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              tr('Vacante publicada en Mploya'),
                              style: TextStyle(
                                color: Color(0xFF6C6C70),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (v.match != null)
                        _MatchBadge(valor: v.match!, color: accent),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    v.nueva ? tr('Nueva oportunidad') : tr('Oportunidad para vos'),
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      letterSpacing: 0.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    v.puesto,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF22211F),
                      fontSize: 31,
                      height: 1.08,
                      letterSpacing: -1.0,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    [
                      v.ubicacion,
                      v.modalidad,
                      v.publicada,
                    ].where((item) => item.trim().isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF6C6C70),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (v.descripcion.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      v.descripcion,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF6C6C70),
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                  ],
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: tags
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF6F4EE),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: const Color(0xFFE2DFD5),
                                ),
                              ),
                              child: Text(
                                tag,
                                style: const TextStyle(
                                  color: Color(0xFF6C6C70),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      _ReelAction(
                        icon: guardada
                            ? CupertinoIcons.bookmark_fill
                            : CupertinoIcons.bookmark,
                        label: guardada ? tr('Guardada') : tr('Guardar'),
                        onTap: onGuardar,
                      ),
                      const SizedBox(width: 10),
                      _ReelAction(
                        icon: CupertinoIcons.doc_text_search,
                        label: tr('Ver más'),
                        onTap: onDetalle,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: postulada ? null : onPostularme,
                          child: Container(
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: postulada
                                  ? CupertinoColors.systemGrey4
                                  : context.brandAccent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              postulada ? 'Postulación enviada' : 'Postularme',
                              style: TextStyle(
                                color: postulada
                                    ? CupertinoColors.systemGrey
                                    : Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      tr('{1} de {2} · deslizá para continuar', {'1': indice + 1, '2': total}),
                      style: const TextStyle(
                        color: Color(0xFF9797A5),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchBadge extends StatelessWidget {
  const _MatchBadge({required this.valor, required this.color});
  final int valor;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 66,
    height: 66,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 3),
      color: color.withValues(alpha: 0.08),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$valor%',
          style: TextStyle(
            color: color,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
        const Text(
          'MATCH',
          style: TextStyle(
            color: Color(0xFF6C6C70),
            fontSize: 8,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class _ReelAction extends StatelessWidget {
  const _ReelAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F4EE),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2DFD5)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: const Color(0xFF22211F), size: 18),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF22211F),
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class JobsScreen extends ConsumerStatefulWidget {
  /// Sólo lo usa `lib/preview/` (kDebugMode + MPLOYA_PREVIEW). En producción es
  /// `null` y el comportamiento es exactamente el de antes.
  final JobsPreviewData? previewData;

  const JobsScreen({super.key, this.previewData});

  @override
  ConsumerState<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends ConsumerState<JobsScreen> {
  // `late` a propósito: `Supabase.instance.client` LANZA si Supabase no está
  // inicializado, y un inicializador de campo se evalúa al construir el State.
  // El modo preview corre sin inicializar Supabase, así que el cliente debe
  // resolverse recién en el primer uso —que en preview nunca ocurre—.
  // En producción el comportamiento es idéntico.
  late final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _jobs = [];
  String _selectedFilter = 'Para Ti';
  Map<String, int> _matchScores = {};
  final Set<String> _appliedJobIds = {};

  /// Vacantes guardadas. Se leen una vez con el listado en lugar de una
  /// consulta por tarjeta, que era lo que hacía la tarjeta vieja.
  final Set<String> _savedJobIds = {};

  /// Vacante abierta en el panel de detalle de desktop.
  String? _selectedJobId;

  /// Buscador de la composición aprobada. Escribe sobre `_titleSearch`, el
  /// mismo filtro que ya usaba la barra web.
  final TextEditingController _searchController = TextEditingController();

  /// Guard de doble envío de `_applyToJob`. No se lee en `build`, así que se
  /// asigna sin `setState`: sirve para bloquear reentradas, no para pintar.
  bool _isApplying = false;

  // ── Filtros avanzados (solo panel web) — aplicados en cliente sobre _jobs,
  // igual que _selectedFilter, sin pegarle de nuevo al backend. ──
  final Set<String> _skillsFilter = {};
  String _companyFilter = '';
  bool _onlySalary = false;

  // ── Barra de filtros web (Ubicación / Tipo / Seniority / Buscar) — mismos
  // valores reales que usa create_job_screen.dart al publicar una vacante. ──
  String? _locationFilter;
  String? _modalityFilter;
  String? _seniorityFilter;
  String _titleSearch = '';

  static const Map<String, String> _modalityLabels = {
    'remote': 'Remoto',
    'hybrid': 'Híbrido',
    'onsite': 'Presencial',
  };

  String _jobModality(Map<String, dynamic> job) {
    final direct = _modalityLabels[job['modality']?.toString()];
    if (direct != null) return direct;
    final tags = job['tags'];
    if (tags is List) {
      for (final tag in tags) {
        switch (tag.toString().trim().toLowerCase()) {
          case 'remoto':
          case 'remote':
            return 'Remoto';
          case 'híbrido':
          case 'hibrido':
          case 'hybrid':
            return 'Híbrido';
          case 'presencial':
          case 'onsite':
            return 'Presencial';
        }
      }
    }
    return job['is_remote'] == true ? 'Remoto' : '';
  }

  static const Map<String, String> _seniorityLabels = {
    'junior': 'Junior',
    'mid': 'Mid-Level',
    'senior': 'Senior',
    'lead': 'Lead / Manager',
    'clevel': 'C-Level / Director',
  };

  List<Map<String, dynamic>> get _visibleJobs {
    var jobs = _jobs;
    if (_skillsFilter.isNotEmpty) {
      jobs = jobs.where((j) {
        final tags = ((j['tags'] as List?) ?? [])
            .map((t) => t.toString().toLowerCase())
            .toSet();
        return tags.intersection(_skillsFilter).isNotEmpty;
      }).toList();
    }
    if (_companyFilter.trim().isNotEmpty) {
      final q = _companyFilter.trim().toLowerCase();
      jobs = jobs.where((j) {
        final companyName =
            ((j['users'] as Map?)?['name']?.toString() ??
                    j['company']?.toString() ??
                    '')
                .toLowerCase();
        return companyName.contains(q);
      }).toList();
    }
    if (_onlySalary) {
      jobs = jobs.where((j) {
        final s =
            j['salary_range']?.toString() ?? j['salary']?.toString() ?? '';
        return s.trim().isNotEmpty;
      }).toList();
    }
    if (_locationFilter != null) {
      jobs = jobs
          .where((j) => j['location']?.toString() == _locationFilter)
          .toList();
    }
    if (_modalityFilter != null) {
      jobs = jobs
          .where((j) => j['modality']?.toString() == _modalityFilter)
          .toList();
    }
    if (_seniorityFilter != null) {
      jobs = jobs
          .where((j) => j['seniority']?.toString() == _seniorityFilter)
          .toList();
    }
    if (_titleSearch.trim().isNotEmpty) {
      final q = _titleSearch.trim().toLowerCase();
      jobs = jobs
          .where(
            (j) => (j['title']?.toString().toLowerCase() ?? '').contains(q),
          )
          .toList();
    }
    return jobs;
  }

  List<String> get _availableSkills {
    final counts = <String, int>{};
    for (final j in _jobs) {
      for (final t in ((j['tags'] as List?) ?? [])) {
        final tag = t.toString().toLowerCase().trim();
        if (tag.isNotEmpty) counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(12).map((e) => e.key).toList();
  }

  List<String> get _availableLocations {
    final set = <String>{};
    for (final j in _jobs) {
      final loc = j['location']?.toString().trim() ?? '';
      if (loc.isNotEmpty) set.add(loc);
    }
    final list = set.toList()..sort();
    return list;
  }

  List<String> get _availableCompanies {
    final set = <String>{};
    for (final j in _jobs) {
      final name =
          ((j['users'] as Map?)?['name']?.toString() ??
                  j['company']?.toString() ??
                  '')
              .trim();
      if (name.isNotEmpty) set.add(name);
    }
    final list = set.toList()..sort();
    return list;
  }

  @override
  void initState() {
    super.initState();
    final preview = widget.previewData;
    if (preview != null) {
      // Preview local: los datos ya vienen resueltos y no se toca la red.
      _jobs = preview.vacantes;
      _matchScores = preview.matchScores;
      _isLoading = false;
      return;
    }
    _fetchJobs();
    _loadSavedJobs();
    // Coach mark (29/8/2026): tour nuevo que reemplaza al tutorial de 7
    // pantallas que se sacó del feed — explica cómo buscar y postularse acá,
    // en Vacantes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted) CoachMarkService.showCandVacantesTour(context);
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Ids guardados del usuario. Sin sesión devuelve vacío y las tarjetas se
  /// dibujan sin marcar, que es lo honesto.
  Future<void> _loadSavedJobs() async {
    final rows = await SavedJobsService.instance.fetchSavedJobs();
    if (!mounted) return;
    setState(() {
      _savedJobIds
        ..clear()
        ..addAll(
          rows
              .map((r) => r['job_id']?.toString() ?? '')
              .where((id) => id.isNotEmpty),
        );
    });
  }

  Future<void> _toggleSaved(String jobId) async {
    HapticFeedback.selectionClick();
    final estaba = _savedJobIds.contains(jobId);
    setState(() {
      if (estaba) {
        _savedJobIds.remove(jobId);
      } else {
        _savedJobIds.add(jobId);
      }
    });
    // En render aislado no hay sesión: se cambia sólo el estado visual.
    if (widget.previewData != null) return;
    await SavedJobsService.instance.toggleSave(jobId);
    if (!mounted) return;
    if (estaba) {
      MployaToast.removed(context, tr('Vacante eliminada de guardados'));
    } else {
      MployaToast.saved(context, tr('Vacante guardada'));
    }
  }

  // Token anti-carrera: si el usuario cambia de filtro rápido, solo el último
  // fetch tiene derecho a escribir el resultado (evita que una respuesta vieja
  // pise a una nueva y las vacantes "aparezcan y desaparezcan").
  int _fetchSeq = 0;

  Future<void> _fetchJobs() async {
    final int seq = ++_fetchSeq;
    setState(() => _isLoading = true);

    // Una sola consulta confiable: no depende de columnas que la tabla puede no
    // tener (antes filtraba por is_active/modality/seniority, inexistentes, y la
    // query fallaba). El filtrado Remoto/Presencial/C-Level se hace del lado del
    // cliente sobre los datos que sí existen.
    List<Map<String, dynamic>> jobs = [];
    try {
      final res = await _supabase
          .from('jobs')
          .select()
          .order('created_at', ascending: false)
          .limit(50);
      jobs = await hydrateJobCompanies(res, client: _supabase);
    } catch (e) {
      debugPrint('Error fetch jobs (con join): $e');
      try {
        final res = await _supabase
            .from('jobs')
            .select()
            .order('created_at', ascending: false)
            .limit(50);
        jobs = List<Map<String, dynamic>>.from(res);
      } catch (e2) {
        debugPrint('Error fetch jobs (fallback): $e2');
        jobs = [];
      }
    }

    jobs = _applyClientFilter(jobs);

    if (_selectedFilter == 'Para Ti') {
      jobs = await _rankJobsForUser(jobs);
    }

    // Solo el fetch más reciente escribe el resultado.
    if (mounted && seq == _fetchSeq) {
      setState(() {
        _jobs = jobs;
        _isLoading = false;
      });
    }
  }

  // Filtro best-effort sobre campos que sí existen (location, tags, title).
  List<Map<String, dynamic>> _applyClientFilter(
    List<Map<String, dynamic>> jobs,
  ) {
    bool isRemote(Map<String, dynamic> j) =>
        (j['location']?.toString().toLowerCase() ?? '').contains('remoto');
    bool isClevel(Map<String, dynamic> j) {
      final hay = '${j['title'] ?? ''} ${(j['tags'] as List?)?.join(' ') ?? ''}'
          .toLowerCase();
      return [
        'c-level',
        'clevel',
        'cto',
        'cfo',
        'ceo',
        'director',
        'lead',
        'head',
      ].any(hay.contains);
    }

    switch (_selectedFilter) {
      case 'Remoto':
        return jobs.where(isRemote).toList();
      case 'Presencial':
        return jobs.where((j) => !isRemote(j)).toList();
      case 'C-Level':
        return jobs.where(isClevel).toList();
      default:
        return jobs;
    }
  }

  Future<List<Map<String, dynamic>>> _rankJobsForUser(
    List<Map<String, dynamic>> jobs,
  ) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return jobs;

    try {
      final userData = await loadMyProfile(client: _supabase);

      final userTags = List<String>.from(userData?['tags'] ?? []);
      final userSkills = List<String>.from(userData?['skills'] ?? []);

      if (userTags.isEmpty && userSkills.isEmpty) return jobs;

      final scores = <String, int>{};
      for (final job in jobs) {
        final jobId = job['id']?.toString() ?? '';
        final jobTags = List<String>.from(job['tags'] ?? []);
        final jobTitle = job['title']?.toString().toLowerCase() ?? '';

        int score = 0;
        for (final t in userTags) {
          if (jobTags.any((jt) => jt.toLowerCase() == t.toLowerCase()))
            score += 20;
          if (jobTitle.contains(t.toLowerCase())) score += 10;
        }
        for (final s in userSkills) {
          if (jobTags.any((jt) => jt.toLowerCase() == s.toLowerCase()))
            score += 15;
        }
        scores[jobId] = score.clamp(0, 100);
      }

      if (mounted) setState(() => _matchScores = scores);

      jobs.sort((a, b) {
        final sa = scores[a['id']?.toString() ?? ''] ?? 0;
        final sb = scores[b['id']?.toString() ?? ''] ?? 0;
        return sb.compareTo(sa);
      });
    } catch (e) {
      debugPrint('Error ranking jobs: $e');
    }

    return jobs;
  }

  /// Aviso simple, con el mismo formato que los demás diálogos de la pantalla.
  /// El llamador debe haber comprobado `mounted`.
  void _aviso(String titulo, String mensaje) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          CupertinoDialogAction(
            child: const Text('OK'),
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }

  /// Guard de doble envío. El flujo real vive en `_applyToJobFlow` para no
  /// tener que envolver todo su cuerpo en un try/finally.
  ///
  /// ADENDA 31/8/2026. Antes devolvía void, y por eso la ficha de la
  /// vacante se ponía en "✓ Postulación enviada" en cuanto se tocaba el
  /// botón, sin saber si se había enviado algo. El flujo tiene varias
  /// salidas donde legítimamente NO se postula a nadie —cancelar el
  /// diálogo de video, cancelar la cámara, cancelar el Ghost Apply, o un
  /// error leyendo el perfil— y en todas ellas la pantalla igual
  /// afirmaba que la postulación estaba enviada.
  ///
  /// Devuelve `true` sólo si la postulación quedó registrada de verdad.
  /// No hace falta tocar cada salida: `_appliedJobIds` ya es la señal
  /// confiable —sólo se escribe cuando el INSERT (o el Ghost Apply) lo
  /// confirmó—, así que se informa eso.
  Future<bool> _applyToJob(String jobId, String jobTitle) async {
    if (_isApplying) return _appliedJobIds.contains(jobId);
    _isApplying = true;
    try {
      await _applyToJobFlow(jobId, jobTitle);
    } catch (e) {
      debugPrint('jobs · postulación: $e');
      if (mounted) {
        _aviso(
          tr('No pudimos continuar'),
          tr('Algo salió mal. Probá de nuevo en un momento.'),
        );
      }
    } finally {
      _isApplying = false;
    }
    return _appliedJobIds.contains(jobId);
  }

  Future<void> _applyToJobFlow(String jobId, String jobTitle) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) {
      if (!mounted) return;
      _aviso(
        tr('Iniciá sesión'),
        tr('Necesitás iniciar sesión para postularte a esta vacante.'),
      );
      return;
    }

    // Perfil del candidato: una sola consulta para el Video-Pitch y el tipo de
    // cuenta. Antes eran dos viajes a `users` para leer una columna cada uno.
    Map<String, dynamic>? userData;
    try {
      userData = await loadMyProfile(client: _supabase);
    } catch (e) {
      debugPrint('jobs · perfil del candidato: $e');
      if (!mounted) return;
      _aviso(
        tr('No pudimos continuar'),
        tr('No pudimos leer tu perfil. Revisá tu conexión y probá de nuevo.'),
      );
      return;
    }

    final hasPitch =
        userData != null &&
        userData['video_url'] != null &&
        userData['video_url'].toString().isNotEmpty;

    // Check if the user is a confidential candidate → offer Ghost Apply
    final accountType = userData?['account_type'];
    final isConfidential =
        accountType == 'confidencial' || accountType == 'stealth';

    bool forceCamera = false;
    bool anonimoCompu = false;

    if (!mounted) return;
    // Compu y celular usan el mismo diálogo (en celular sube como hoja).
    const esCompu = true;
    if (esCompu) {
      // Un solo diálogo para elegir video y modo anónimo.
      String? empresa;
      for (final j in _jobs) {
        if (j['id']?.toString() == jobId) {
          empresa = (j['users'] as Map?)?['name']?.toString() ??
              j['company_name']?.toString();
          break;
        }
      }
      final eleccion = await mostrarEleccionPostulacion(
        context,
        puesto: jobTitle,
        empresa: empresa,
        tieneVideo: hasPitch,
        esConfidencial: isConfidential,
      );
      if (eleccion == null) return;
      forceCamera = eleccion.videoNuevo;
      anonimoCompu = eleccion.anonimo;
    } else if (hasPitch) {
      final reuse = await showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('¿Cómo querés postularte?')),
          content: Text(
            tr('Ya tenés un video en tu perfil. ¿Querés enviarlo o preferís grabar uno nuevo para esta vacante?'),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx, false), // Grabar Nuevo
              child: Text(tr('Grabar nuevo')),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx, true), // Usar Guardado
              child: Text(tr('Usar el guardado')),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(ctx, null), // Cancelar
              child: Text(tr('Cancelar')),
            ),
          ],
        ),
      );

      if (reuse == null) return; // Canceló
      if (reuse == false) forceCamera = true;
    } else {
      forceCamera = true; // No tiene pitch, obligar cámara
    }

    // Offer Ghost Apply for confidential candidates
    if (!mounted) return;
    if (isConfidential && !forceCamera) {
      final ghostChoice = esCompu
          ? (anonimoCompu ? 'ghost' : 'normal')
          : await showCupertinoModalPopup<String>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          title: Text(tr('Cómo postularte')),
          message: Text(
            tr('Como candidato confidencial, podés aplicar de forma anónima.'),
          ),
          actions: [
            CupertinoActionSheetAction(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('👻 '),
                  Text(
                    tr('Postularme en anónimo'),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              onPressed: () => Navigator.pop(ctx, 'ghost'),
            ),
            CupertinoActionSheetAction(
              child: Text(tr('Postularme con mi identidad')),
              onPressed: () => Navigator.pop(ctx, 'normal'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, null),
            child: Text(tr('Cancelar')),
          ),
        ),
      );

      if (ghostChoice == null) return;
      if (ghostChoice == 'ghost') {
        // Ghost Apply flow. Escribe en `ghost_applications`, NO en
        // `job_applications`: insertar ahí expondría el candidate_id a la
        // empresa y rompería el anonimato. Por lo mismo no puede apoyarse en
        // `trg_notify_job_application` (ese aviso lleva el nombre del
        // candidato) y conserva su llamada a `create_system_notification`,
        // autorizada por la migración 028 vía la fila de ghost_applications
        // que el servicio acaba de crear.
        final error = await GhostApplyService.instance.ghostApply(
          jobId: jobId,
          jobTitle: jobTitle,
        );
        // Sólo se marca como aplicada si el servicio confirmó el envío.
        if (mounted && error == null) {
          setState(() => _appliedJobIds.add(jobId));
        }
        if (mounted) {
          showCupertinoDialog(
            context: context,
            builder: (ctx) => CupertinoAlertDialog(
              title: Text(error == null ? tr('👻 Postulación anónima enviada') : tr('Aviso')),
              content: Text(
                error ??
                    tr('Tu perfil anónimo fue enviado a la empresa. Solo van a ver tu identidad si la desbloquean.'),
              ),
              actions: [
                CupertinoDialogAction(
                  child: const Text('OK'),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          );
        }
        return;
      }
    }

    if (forceCamera) {
      // Fricción Estratégica: Grabar/Confirmar Video-Pitch
      if (!mounted) return;
      final result = await Navigator.push(
        context,
        CupertinoPageRoute(builder: (_) => const CameraScreen()),
      );

      // Si el usuario cancela o no graba/sube el pitch, abortamos la postulación
      if (result != true) return;
    }

    // POSTULACIÓN NORMAL. Se insertan SÓLO estas dos columnas: la migración 029
    // revoca el INSERT de tabla y otorga `INSERT (job_id, candidate_id)`, así
    // que nombrar `status` —aunque sea con su propio default 'pending'— haría
    // fallar la escritura con "permission denied for column". `status`, `id`,
    // `created_at` e `is_favorite` los resuelve el default.
    //
    // Acá NO se notifica a la empresa: de eso se encarga el trigger
    // `trg_notify_job_application` (AFTER INSERT sobre job_applications), que
    // arma el aviso del lado del servidor. Antes esta pantalla llamaba a
    // `create_system_notification` SIN insertar nada: la empresa recibía el
    // aviso y la postulación no quedaba registrada en ningún lado.
    try {
      await _supabase.from('job_applications').insert({
        'job_id': jobId,
        'candidate_id': uid,
      });

      if (!mounted) return;
      setState(() => _appliedJobIds.add(jobId));
      showCupertinoDialog(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('¡Postulación enviada!')),
          content: Text(
            tr('Tu perfil fue enviado para "{1}". La empresa va a recibir tu video.', {'1': jobTitle}),
          ),
          actions: [
            CupertinoDialogAction(
              child: const Text('OK'),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      // 23505 = unique_violation contra `job_applications_uniq (job_id,
      // candidate_id)`. No es un error: ya estaba postulado. `_appliedJobIds`
      // es estado local y se vacía al reiniciar la app, así que este caso
      // aparece de forma perfectamente normal al reintentar.
      if (e.code == '23505') {
        setState(() => _appliedJobIds.add(jobId));
        _aviso(tr('Ya te postulaste'), tr('Ya te postulaste a esta vacante.'));
      } else {
        debugPrint('jobs · insert postulación: ${e.code} ${e.message}');
        _aviso(
          tr('No pudimos enviar tu postulación'),
          tr('Algo salió mal al enviarla. Probá de nuevo en un momento.'),
        );
      }
    } catch (e) {
      debugPrint('jobs · insert postulación: $e');
      if (!mounted) return;
      _aviso(
        tr('No pudimos enviar tu postulación'),
        tr('Algo salió mal al enviarla. Probá de nuevo en un momento.'),
      );
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // VACANTES DE CANDIDATO — composición aprobada de la Tanda 1
  //
  // Referencia: design-reference/Candidato_Tanda1_Final/*/02_vacantes.png
  //
  // Empresa y Headhunter conservan intacto el cuerpo anterior: esta tanda es
  // sólo de Candidato y sus pantallas no se tocan.
  // ───────────────────────────────────────────────────────────────────────────

  bool get _esCandidato {
    if (widget.previewData != null) {
      return widget.previewData!.viewerAccountType.toLowerCase() !=
          'headhunter';
    }
    // `valueOrNull` y no `value`: con la sesión en error, `value` relanza.
    final tipo = ref
        .watch(currentUserProvider)
        .valueOrNull
        ?.accountType
        .toLowerCase();
    // Sin tipo resuelto todavía se asume candidato: es el rol para el que esta
    // pantalla es la pestaña «Vacantes» de la barra canónica.
    return tipo != 'empresa' && tipo != 'headhunter';
  }

  bool get _esHeadhunter {
    if (widget.previewData != null) {
      return widget.previewData!.viewerAccountType.toLowerCase() ==
          'headhunter';
    }
    return ref
            .watch(currentUserProvider)
            .valueOrNull
            ?.accountType
            .toLowerCase() ==
        'headhunter';
  }

  /// Cuánto hace que se publicó, a partir del `created_at` real. Sin fecha,
  /// cadena vacía: la tarjeta simplemente no muestra la línea.
  String _publicada(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final fecha = DateTime.tryParse(iso);
    if (fecha == null) return '';
    final d = DateTime.now().toUtc().difference(fecha.toUtc());
    if (d.inMinutes < 60) return tr('Hace {1} min', {'1': d.inMinutes.clamp(1, 59)});
    if (d.inHours < 24) return tr('Hace {1} h', {'1': d.inHours});
    if (d.inDays == 1) return tr('Ayer');
    if (d.inDays < 30) return tr('Hace {1} días', {'1': d.inDays});
    final meses = (d.inDays / 30).floor();
    return trAgo(meses, 'mes', 'meses');
  }

  bool _esNueva(String? iso) {
    if (iso == null || iso.isEmpty) return false;
    final fecha = DateTime.tryParse(iso);
    if (fecha == null) return false;
    return DateTime.now().toUtc().difference(fecha.toUtc()).inHours < 48;
  }

  /// Traduce una fila real de `jobs` a lo que la tarjeta necesita. Ningún campo
  /// se completa con un valor de ejemplo: lo que no está, viaja vacío.
  CandVacanteVista _vista(Map<String, dynamic> job) {
    final id = job['id']?.toString() ?? '';
    final empresa =
        ((job['users'] as Map?)?['name']?.toString() ??
                job['company']?.toString() ??
                '')
            .trim();
    final logo = (job['users'] as Map?)?['avatar_url']?.toString();
    final tagsRaw = job['tags'];
    final match = _matchScores[id];
    final creado = job['created_at']?.toString();

    return CandVacanteVista(
      id: id,
      puesto: job['title']?.toString().trim() ?? tr('Sin título'),
      empresa: empresa.isEmpty ? 'Empresa' : empresa,
      logoEmpresa: (logo != null && logo.isNotEmpty) ? logo : null,
      ubicacion: job['location']?.toString().trim() ?? '',
      modalidad: _jobModality(job),
      salario:
          (job['salary_range']?.toString() ?? job['salary']?.toString() ?? '')
              .trim(),
      match: (match != null && match > 0) ? match : null,
      etiquetas: tagsRaw is List
          ? tagsRaw
                .map((t) => t.toString().trim())
                .where((t) => t.isNotEmpty)
                .toList()
          : const [],
      publicada: _publicada(creado),
      nueva: _esNueva(creado),
      descripcion: job['description']?.toString().trim() ?? '',
    );
  }

  void _abrirDetalle(Map<String, dynamic> job) {
    final jobId = job['id']?.toString() ?? '';
    final score = _matchScores[jobId];
    final isHeadhunter = _esHeadhunter;
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => JobDetailScreen(
          job: job,
          matchScore: !isHeadhunter && score != null && score > 0
              ? score
              : null,
          isApplied: !isHeadhunter && _appliedJobIds.contains(jobId),
          isSaved: !isHeadhunter && _savedJobIds.contains(jobId),
          onApply: isHeadhunter
              ? null
              : () => _applyToJob(jobId, job['title']?.toString() ?? tr('Vacante')),
          onToggleSaved: isHeadhunter ? null : () => _toggleSaved(jobId),
          viewerAccountType: isHeadhunter ? 'headhunter' : null,
          previewMode: widget.previewData != null,
        ),
      ),
    );
  }

  /// Chips de la fila superior. Cada uno mueve un filtro real que ya existía.
  List<Widget> _chipsFiltro() {
    Widget chip(String texto, bool activo, VoidCallback onTap) =>
        CandChip(texto, activo: activo, onTap: onTap);

    return [
      chip(tr('Para vos'), _selectedFilter == 'Para Ti', () {
        setState(() => _selectedFilter = 'Para Ti');
        if (widget.previewData == null) _fetchJobs();
      }),
      chip('Remoto', _modalityFilter == 'remote', () {
        setState(
          () => _modalityFilter = _modalityFilter == 'remote' ? null : 'remote',
        );
      }),
      chip('Híbrido', _modalityFilter == 'hybrid', () {
        setState(
          () => _modalityFilter = _modalityFilter == 'hybrid' ? null : 'hybrid',
        );
      }),
      chip('Con salario', _onlySalary, () {
        setState(() => _onlySalary = !_onlySalary);
      }),
      chip('Senior', _seniorityFilter == 'senior', () {
        setState(
          () =>
              _seniorityFilter = _seniorityFilter == 'senior' ? null : 'senior',
        );
      }),
    ];
  }

  /// Grupos del panel persistente de desktop, con conteos reales sobre las
  /// vacantes cargadas.
  List<CandGrupoFiltro> _gruposFiltro() {
    int contar(bool Function(Map<String, dynamic>) test) =>
        _jobs.where(test).length;

    final modalidades = _modalityLabels.entries
        .map(
          (e) => CandOpcionFiltro(
            etiqueta: e.value,
            cantidad: contar((j) => j['modality']?.toString() == e.key),
            activo: _modalityFilter == e.key,
            onTap: () => setState(
              () => _modalityFilter = _modalityFilter == e.key ? null : e.key,
            ),
          ),
        )
        .where((o) => o.cantidad > 0 || o.activo)
        .toList();

    final seniorities = _seniorityLabels.entries
        .map(
          (e) => CandOpcionFiltro(
            etiqueta: e.value,
            cantidad: contar((j) => j['seniority']?.toString() == e.key),
            activo: _seniorityFilter == e.key,
            onTap: () => setState(
              () => _seniorityFilter = _seniorityFilter == e.key ? null : e.key,
            ),
          ),
        )
        .where((o) => o.cantidad > 0 || o.activo)
        .toList();

    final skills = _availableSkills
        .take(6)
        .map(
          (s) => CandOpcionFiltro(
            etiqueta: s,
            cantidad: contar(
              (j) => ((j['tags'] as List?) ?? [])
                  .map((t) => t.toString().toLowerCase())
                  .contains(s),
            ),
            activo: _skillsFilter.contains(s),
            onTap: () => setState(
              () => _skillsFilter.contains(s)
                  ? _skillsFilter.remove(s)
                  : _skillsFilter.add(s),
            ),
          ),
        )
        .toList();

    return [
      CandGrupoFiltro(titulo: tr('Modalidad'), opciones: modalidades),
      CandGrupoFiltro(titulo: tr('Experiencia'), opciones: seniorities),
      CandGrupoFiltro(titulo: tr('Habilidades'), opciones: skills),
    ];
  }

  bool get _hayFiltrosActivos =>
      _skillsFilter.isNotEmpty ||
      _companyFilter.isNotEmpty ||
      _onlySalary ||
      _locationFilter != null ||
      _modalityFilter != null ||
      _seniorityFilter != null ||
      _titleSearch.isNotEmpty;

  void _limpiarFiltros() {
    setState(() {
      _skillsFilter.clear();
      _companyFilter = '';
      _onlySalary = false;
      _locationFilter = null;
      _modalityFilter = null;
      _seniorityFilter = null;
      _titleSearch = '';
      _searchController.clear();
    });
  }

  void _abrirCerca() => Navigator.of(context).push(
    CupertinoPageRoute(
      builder: (_) => const ExploreScreen(filtroInicial: 'empresa'),
    ),
  );

  void _abrirGuardados() => Navigator.of(
    context,
  ).push(CupertinoPageRoute(builder: (_) => const SavedJobsScreen()));

  Widget _tarjeta(Map<String, dynamic> job, {bool ancha = false}) {
    final vista = _vista(job);
    return CandTarjetaVacante(
      vacante: vista,
      ancha: ancha,
      guardada: _savedJobIds.contains(vista.id),
      postulada: _appliedJobIds.contains(vista.id),
      seleccionada: _selectedJobId == vista.id,
      onTap: () {
        if (candFormatoDe(context) == CandFormato.desktop) {
          setState(() => _selectedJobId = vista.id);
        } else {
          _abrirDetalle(job);
        }
      },
      onGuardar: () => _toggleSaved(vista.id),
      onPostularme: () => _applyToJob(vista.id, vista.puesto),
    );
  }

  /// Cuántas empresas distintas están contratando en el listado cargado.
  String _detalleCerca() {
    final empresas = <String>{};
    for (final j in _jobs) {
      final nombre =
          ((j['users'] as Map?)?['name']?.toString() ??
                  j['company']?.toString() ??
                  '')
              .trim();
      if (nombre.isNotEmpty) empresas.add(nombre);
    }
    if (empresas.isEmpty) return tr('Explorá el mapa de empresas');
    return '${empresas.length} '
        '${empresas.length == 1 ? 'empresa contratando' : tr('empresas contratando')}';
  }

  Widget _buildCandidato(BuildContext context) {
    final formato = candFormatoDe(context);
    return CupertinoPageScaffold(
      backgroundColor: MpTokens.lightBg,
      child: _isLoading
          ? _cargandoCandidato(formato)
          : switch (formato) {
              CandFormato.desktop => _candidatoDesktopNuevo(),
              CandFormato.tablet => _candidatoAncho(padding: 24),
              // Descubrir vacantes es un feed, no una lista de formularios.
              // En móvil se navega una oportunidad por vez, con swipe vertical
              // igual que Inicio. Tablet conserva la grilla, que aprovecha
              // mejor el ancho adicional.
              CandFormato.mobile => _candidatoMovil(),
            },
    );
  }

  Widget _cargandoCandidato(CandFormato formato) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!formato.esDesktop) SizedBox(height: candTopInset(context)),
        CandEncabezado(titulo: tr('Vacantes'), subtitulo: tr('Buscando…')),
        const Expanded(child: CandCargandoLista(cantidad: 3)),
      ],
    );
  }

  /// Feed móvil de oportunidades. Mantiene los datos, acciones y filtros de
  /// la lista clásica, pero cambia la jerarquía: primero se descubre una
  /// vacante completa; luego se decide guardar, ver el detalle o postularse.
  Widget _candidatoFeedInmersivo() {
    final visible = _visibleJobs;
    if (visible.isEmpty) {
      return Column(
        children: [
          SizedBox(height: candTopInset(context)),
          CandEncabezado(titulo: tr('Vacantes')),
          Expanded(child: _vacioCandidato()),
        ],
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: PageView.builder(
            scrollDirection: Axis.vertical,
            physics: const BouncingScrollPhysics(),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final job = visible[index];
              final vista = _vista(job);
              return _VacanteFeedReel(
                vacante: vista,
                indice: index,
                total: visible.length,
                guardada: _savedJobIds.contains(vista.id),
                postulada: _appliedJobIds.contains(vista.id),
                onGuardar: () => _toggleSaved(vista.id),
                onDetalle: () => _abrirDetalle(job),
                onPostularme: () => _applyToJob(vista.id, vista.puesto),
              );
            },
          ),
        ),
        Positioned(
          top: candTopInset(context),
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Vacantes para vos'),
                              style: TextStyle(
                                color: Color(0xFF22211F),
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              tr('Deslizá para descubrir oportunidades'),
                              style: TextStyle(
                                color: Color(0xFF6C6C70),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _FeedTopAction(
                        icon: CupertinoIcons.bookmark,
                        label: tr('Guardados'),
                        onTap: _abrirGuardados,
                      ),
                      const SizedBox(width: 8),
                      _FeedTopAction(
                        icon: CupertinoIcons.map_pin_ellipse,
                        label: tr('Mapa'),
                        onTap: _abrirCerca,
                      ),
                    ],
                  ),
                ),
                CandFilaChips(padding: 20, children: _chipsFiltro()),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Celular: Vacantes del candidato (boceto 40, aprobado 26/11/2026) ────

  Widget _candidatoMovil() {
    final visible = _visibleJobs;
    final abajo = MpBottomNav.totalHeight(context) + 16;
    return ListView(
      padding: EdgeInsets.only(bottom: abajo),
      children: [
        SizedBox(height: candTopInset(context)),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Vacantes'),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 34,
                      height: 1.05,
                      letterSpacing: -0.6,
                      color: _vInk,
                    ),
                  ),
                ),
                _vRedondo(CupertinoIcons.bookmark, _abrirGuardados),
                const SizedBox(width: 8),
                _vRedondo(CupertinoIcons.map_pin_ellipse, _abrirCerca),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: _vHeroMovil(),
        ),
        const SizedBox(height: 12),
        CandFilaChips(padding: 18, children: _chipsFiltro()),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: _vacioCandidato(),
          )
        else
          for (var i = 0; i < visible.length; i++)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: _vTarjetaMovil(visible[i], _vColores[i % _vColores.length]),
            ),
      ],
    );
  }

  Widget _vHeroMovil() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1F5ED9),
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -24,
            bottom: -40,
            child: Transform.rotate(
              angle: -0.35,
              child: Container(
                width: 80,
                height: 100,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC93C),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Encontrá tu próximo trabajo'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 27,
                    height: 1.05,
                    letterSpacing: -0.4,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _vInk, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.search,
                          size: 17, color: MpTokens.lightTextTertiary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _searchController,
                          placeholder: tr('Puesto, empresa o habilidad'),
                          placeholderStyle: const TextStyle(
                            fontSize: 15,
                            color: MpTokens.lightTextTertiary,
                          ),
                          style: const TextStyle(fontSize: 15, color: _vInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          textInputAction: TextInputAction.search,
                          onChanged: (v) => setState(() => _titleSearch = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _vTarjetaMovil(Map<String, dynamic> job, Color color) {
    final v = _vista(job);
    final guardada = _savedJobIds.contains(v.id);
    final postulada = _appliedJobIds.contains(v.id);
    final sal = v.salario;
    final meta = [
      v.empresa,
      if (v.ubicacion.isNotEmpty) v.ubicacion,
      if (v.publicada.isNotEmpty) v.publicada,
    ].join(' · ');
    return GestureDetector(
      onTap: () => _abrirDetalle(job),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: MpTokens.lightBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: color,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  _vLogo(v, 38),
                  const Spacer(),
                  if (sal.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        sal,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _vInk,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v.puesto,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 23,
                      height: 1.05,
                      letterSpacing: -0.3,
                      color: _vInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF6B7585),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (v.match != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDDF6EA),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '✦ ${tr('{1}% match', {'1': v.match})}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        )
                      else if (v.modalidad.isNotEmpty)
                        _vEtiqueta(v.modalidad, 0),
                      const Spacer(),
                      _vPildora(
                        postulada ? tr('Ya te postulaste') : tr('Postularme'),
                        postulada ? null : () => _applyToJob(v.id, v.puesto),
                        lleno: !postulada,
                        alto: 38,
                      ),
                      const SizedBox(width: 8),
                      _vRedondo(
                        guardada
                            ? CupertinoIcons.bookmark_fill
                            : CupertinoIcons.bookmark,
                        () => _toggleSaved(v.id),
                        activo: guardada,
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

  /// Mobile y tablet comparten la columna; cambian el padding y la grilla.
  Widget _candidatoAncho({required double padding}) {
    final visible = _visibleJobs;
    final esTablet = padding == 24;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(height: candTopInset(context)),
        CandEncabezado(
          titulo: tr('Vacantes'),
          subtitulo: _subtitulo(visible.length),
          padding: EdgeInsets.fromLTRB(padding, 12, padding, 12),
          acciones: [
            CandAccion(
              icono: CupertinoIcons.map_pin_ellipse,
              onTap: _abrirCerca,
            ),
            CandAccion(
              icono: CupertinoIcons.bookmark_fill,
              onTap: _abrirGuardados,
            ),
            CandAccion(icono: CupertinoIcons.refresh, onTap: _fetchJobs),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 0, padding, 12),
          child: KeyedSubtree(
            key: cmCandVacantesBuscarKey,
            child: CandBuscador(
              controller: _searchController,
              placeholder: tr('Buscar puesto, empresa o habilidad'),
              onChanged: (v) => setState(() => _titleSearch = v),
            ),
          ),
        ),
        CandFilaChips(padding: padding, children: _chipsFiltro()),
        CandBannerCerca(
          padding: padding,
          detalle: _detalleCerca(),
          onTap: _abrirCerca,
        ),
        const SizedBox(height: 4),
        if (visible.isEmpty)
          _vacioCandidato()
        else if (esTablet)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: Column(
              children: [
                for (var i = 0; i < visible.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _tarjeta(visible[i])),
                        const SizedBox(width: 14),
                        Expanded(
                          child: i + 1 < visible.length
                              ? _tarjeta(visible[i + 1])
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          )
        else
          for (final job in visible)
            Padding(
              padding: EdgeInsets.fromLTRB(padding, 0, padding, 12),
              child: _tarjeta(job),
            ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── Compu: Vacantes del candidato (muestra aprobada 26/11/2026) ──────────

  static const _vInk = Color(0xFF0B1220);
  static const _vColores = [
    Color(0xFFFFC93C),
    Color(0xFF7FE0B6),
    Color(0xFF3E8EE8),
    Color(0xFFF26B3A),
    Color(0xFFB9A7FF),
  ];
  static const _vSuaves = [
    Color(0xFFE8F0FF),
    Color(0xFFEDE7FF),
    Color(0xFFDDF6EA),
    Color(0xFFFFF4D6),
  ];

  static String _vInicial(String s) {
    final p = s.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p[0][0] + p[1][0]).toUpperCase();
  }

  Widget _candidatoDesktopNuevo() {
    final visible = _visibleJobs;
    final seleccionada = visible.firstWhere(
      (j) => j['id']?.toString() == _selectedJobId,
      orElse: () => visible.isEmpty ? <String, dynamic>{} : visible.first,
    );
    final hayDetalle = seleccionada.isNotEmpty;
    final grupos = _gruposFiltro();
    final colorSel = hayDetalle
        ? _vColores[visible.indexOf(seleccionada) % _vColores.length]
        : _vColores.first;

    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1304),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 26, 32, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _vHero(visible.length, grupos),
                const SizedBox(height: 26),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 250, child: _vFiltros(grupos)),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            tr(visible.length == 1 ? '1 vacante' : '{1} vacantes',
                                {'1': visible.length}),
                            style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 30,
                              letterSpacing: -0.5,
                              color: _vInk,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (visible.isEmpty)
                            _vacioCandidato()
                          else
                            for (var i = 0; i < visible.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: _vTarjeta(
                                  visible[i],
                                  _vColores[i % _vColores.length],
                                  seleccionada: identical(visible[i], seleccionada),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    SizedBox(
                      width: 400,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hayDetalle) _vDetalle(seleccionada, colorSel),
                          const SizedBox(height: 16),
                          _vCerca(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _vHero(int cantidad, List<CandGrupoFiltro> grupos) {
    Widget atajo(String label, VoidCallback? onTap, {bool blanco = false}) =>
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: blanco ? const Color(0xFFFFFFFF) : null,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: blanco
                      ? const Color(0xFFFFFFFF)
                      : const Color(0x73FFFFFF),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: blanco ? _vInk : const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        );

    final modalidades =
        grupos.isNotEmpty ? grupos.first.opciones : const <CandOpcionFiltro>[];

    Widget hoja(String chip, String titulo, Color c, double ang) =>
        Transform.rotate(
          angle: ang,
          child: Container(
            width: 170,
            height: 200,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(color: Color(0xFF0A3A9A), offset: Offset(0, 7)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chip,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _vInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  titulo,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 26,
                    height: 1.05,
                    color: _vInk,
                  ),
                ),
              ],
            ),
          ),
        );

    final primeras = _jobs.take(2).toList();

    return Container(
      padding: const EdgeInsets.fromLTRB(40, 34, 40, 34),
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (primeras.isNotEmpty)
            Positioned(
              right: 150,
              top: -6,
              child: hoja(
                tr('Nueva'),
                primeras.first['title']?.toString() ?? '',
                const Color(0xFFFFC93C),
                -0.16,
              ),
            ),
          if (primeras.length > 1)
            Positioned(
              right: 0,
              top: 12,
              child: hoja(
                _jobModality(primeras[1]),
                primeras[1]['title']?.toString() ?? '',
                const Color(0xFF7FE0B6),
                0.14,
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Encontrá tu próximo trabajo'),
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 46,
                  height: 1,
                  letterSpacing: -1,
                  color: Color(0xFFFFFFFF),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${_subtitulo(cantidad)}. ${tr('Postulate con tu video en un toque.')}',
                style: const TextStyle(
                  fontSize: 16.5,
                  color: Color(0xE0FFFFFF),
                ),
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: Container(
                  height: 60,
                  padding: const EdgeInsets.fromLTRB(22, 0, 8, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _vInk, width: 1.5),
                    boxShadow: const [
                      BoxShadow(color: Color(0xFF0A3A9A), offset: Offset(0, 5)),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.search,
                          size: 19, color: MpTokens.lightTextTertiary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _searchController,
                          placeholder: tr('Puesto, empresa o habilidad'),
                          placeholderStyle: const TextStyle(
                            fontSize: 16,
                            color: MpTokens.lightTextTertiary,
                          ),
                          style: const TextStyle(fontSize: 16, color: _vInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (v) => setState(() => _titleSearch = v),
                        ),
                      ),
                      Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _vInk,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr('Buscar'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in modalidades)
                    atajo('${m.etiqueta} · ${m.cantidad}', m.onTap,
                        blanco: m.activo),
                  atajo('🏢 ${tr('Empresas cerca tuyo')}', _abrirCerca),
                  atajo('🔖 ${tr('Guardados')}', _abrirGuardados),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vFiltros(List<CandGrupoFiltro> grupos) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Afiná la búsqueda'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 24,
                    letterSpacing: -0.4,
                    color: _vInk,
                  ),
                ),
              ),
              if (_hayFiltrosActivos)
                GestureDetector(
                  onTap: _limpiarFiltros,
                  child: Text(
                    tr('Limpiar'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: MpTokens.primary,
                    ),
                  ),
                ),
            ],
          ),
          for (final g in grupos)
            if (g.opciones.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                g.titulo,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: MpTokens.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in g.opciones)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: o.onTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: o.activo ? _vInk : null,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: o.activo ? _vInk : MpTokens.lightBorderStrong,
                            ),
                          ),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: o.etiqueta),
                                TextSpan(
                                  text: '  ${o.cantidad}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    color: o.activo
                                        ? const Color(0xB3FFFFFF)
                                        : MpTokens.lightTextTertiary,
                                  ),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: o.activo ? const Color(0xFFFFFFFF) : _vInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
        ],
      ),
    );
  }

  Widget _vLogo(CandVacanteVista v, double size) {
    final logo = v.logoEmpresa;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(size * 0.29),
        border: Border.all(color: _vInk, width: 2),
        image: logo != null
            ? DecorationImage(image: NetworkImage(logo), fit: BoxFit.cover)
            : null,
      ),
      child: logo != null
          ? null
          : Text(
              _vInicial(v.empresa),
              style: TextStyle(
                fontSize: size * 0.35,
                fontWeight: FontWeight.w800,
                color: _vInk,
              ),
            ),
    );
  }

  Widget _vTarjeta(Map<String, dynamic> job, Color color,
      {required bool seleccionada}) {
    final v = _vista(job);
    final guardada = _savedJobIds.contains(v.id);
    final postulada = _appliedJobIds.contains(v.id);
    final sal = v.salario;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedJobId = v.id),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: seleccionada ? _vInk : MpTokens.lightBorder,
              width: seleccionada ? 1.5 : 1,
            ),
            boxShadow: seleccionada
                ? const [BoxShadow(color: _vInk, offset: Offset(0, 5))]
                : const [],
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 150,
                  color: color,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _vLogo(v, 52),
                      const SizedBox(height: 18),
                      Text(
                        sal.isEmpty ? tr('A convenir') : sal,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: sal.length > 10 ? 20 : 30,
                          height: 1,
                          color: _vInk,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.puesto,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 28,
                                      height: 1.02,
                                      letterSpacing: -0.5,
                                      color: _vInk,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    [v.empresa, if (v.ubicacion.isNotEmpty) v.ubicacion]
                                        .join(' · '),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: MpTokens.lightTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _vRedondo(
                              guardada
                                  ? CupertinoIcons.bookmark_fill
                                  : CupertinoIcons.bookmark,
                              () => _toggleSaved(v.id),
                              activo: guardada,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (v.modalidad.isNotEmpty) _vEtiqueta(v.modalidad, 0),
                            for (var i = 0; i < v.etiquetas.take(4).length; i++)
                              _vEtiqueta(v.etiquetas[i], i + 1),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Text(
                              v.publicada,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF6B7585),
                              ),
                            ),
                            if (v.match != null) ...[
                              const SizedBox(width: 10),
                              Text(
                                tr('{1}% match', {'1': v.match}),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0E7A4F),
                                ),
                              ),
                            ],
                            const Spacer(),
                            _vPildora(
                              postulada ? tr('Ya te postulaste') : '${tr('Postularme')} →',
                              postulada
                                  ? null
                                  : () => _applyToJob(v.id, v.puesto),
                              lleno: seleccionada && !postulada,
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
      ),
    );
  }

  Widget _vEtiqueta(String t, int i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: _vSuaves[i % _vSuaves.length],
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _vInk,
          ),
        ),
      );

  Widget _vRedondo(IconData icon, VoidCallback onTap, {bool activo = false}) =>
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: activo ? const Color(0xFFFFF4D6) : null,
              shape: BoxShape.circle,
              border: Border.all(color: _vInk, width: 1.5),
            ),
            child: Icon(icon, size: 16, color: _vInk),
          ),
        ),
      );

  Widget _vPildora(String label, VoidCallback? onTap,
      {bool lleno = false, double alto = 42, bool expandir = false}) {
    return MouseRegion(
      cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: alto,
          width: expandir ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onTap == null
                ? const Color(0xFFF4F5F7)
                : (lleno ? _vInk : const Color(0xFFFFFFFF)),
            borderRadius: BorderRadius.circular(999),
            border: lleno || onTap == null
                ? null
                : Border.all(color: _vInk, width: 1.5),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: onTap == null
                  ? MpTokens.lightTextSecondary
                  : (lleno ? const Color(0xFFFFFFFF) : _vInk),
            ),
          ),
        ),
      ),
    );
  }

  Widget _vDetalle(Map<String, dynamic> job, Color color) {
    final v = _vista(job);
    final guardada = _savedJobIds.contains(v.id);
    final postulada = _appliedJobIds.contains(v.id);
    Widget dato(String k, String val) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F5F7),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7585))),
              const SizedBox(height: 2),
              Text(
                val.isEmpty ? '—' : val,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _vInk,
                ),
              ),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _vInk, width: 1.5),
        boxShadow: const [BoxShadow(color: _vInk, offset: Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: color,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _vLogo(v, 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.empresa,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _vInk,
                            ),
                          ),
                          if (v.ubicacion.isNotEmpty)
                            Text(
                              v.ubicacion,
                              style: const TextStyle(fontSize: 13, color: _vInk),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  v.puesto,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 40,
                    height: 1,
                    letterSpacing: -0.8,
                    color: _vInk,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.6,
                  children: [
                    dato(tr('Sueldo'), v.salario),
                    dato(tr('Modalidad'), v.modalidad),
                    dato(tr('Lugar'), v.ubicacion),
                    dato(tr('Publicada'), v.publicada),
                  ],
                ),
                if (v.descripcion.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    v.descripcion,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, height: 1.55, color: _vInk),
                  ),
                ],
                if (v.etiquetas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < v.etiquetas.take(6).length; i++)
                        _vEtiqueta(v.etiquetas[i], i + 1),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                _vPildora(
                  postulada
                      ? tr('Ya te postulaste')
                      : '🎥 ${tr('Postularme con mi video')} →',
                  postulada ? null : () => _applyToJob(v.id, v.puesto),
                  lleno: true,
                  alto: 48,
                  expandir: true,
                ),
                const SizedBox(height: 10),
                _vPildora(
                  guardada ? tr('Vacante guardada') : tr('Guardar vacante'),
                  () => _toggleSaved(v.id),
                  alto: 48,
                  expandir: true,
                ),
                const SizedBox(height: 10),
                _vPildora(
                  tr('Ver ficha completa'),
                  () => _abrirDetalle(job),
                  alto: 48,
                  expandir: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _vCerca() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _abrirCerca,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            color: const Color(0xFFDDF6EA),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Text('🏢', style: TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Empresas cerca tuyo'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _vInk,
                      ),
                    ),
                    Text(
                      _detalleCerca(),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF1E3A2E),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${tr('Ver')} →',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _vInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _candidatoDesktop() {
    final visible = _visibleJobs;
    final seleccionada = visible.firstWhere(
      (j) => j['id']?.toString() == _selectedJobId,
      orElse: () => visible.isEmpty ? <String, dynamic>{} : visible.first,
    );
    final hayDetalle = seleccionada.isNotEmpty;

    return Row(
      children: [
        CandPanelFiltros(
          grupos: _gruposFiltro(),
          onLimpiar: _hayFiltrosActivos ? _limpiarFiltros : null,
        ),
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 26, 12, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: CandTituloDesktop(
                      'Vacantes',
                      subtitulo: _subtitulo(visible.length),
                    ),
                  ),
                  CandBoton(
                    'Empresas cerca tuyo',
                    icono: CupertinoIcons.map_pin_ellipse,
                    secundario: true,
                    onTap: _abrirCerca,
                  ),
                  const SizedBox(width: 10),
                  CandBoton(
                    tr('Guardados'),
                    icono: CupertinoIcons.bookmark_fill,
                    secundario: true,
                    onTap: _abrirGuardados,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              CandBuscador(
                controller: _searchController,
                placeholder: tr('Buscar puesto, empresa o habilidad'),
                onChanged: (v) => setState(() => _titleSearch = v),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                _vacioCandidato()
              else
                for (final job in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _tarjeta(job, ancha: true),
                  ),
            ],
          ),
        ),
        CandDetalleVacante(
          vacante: hayDetalle ? _vista(seleccionada) : null,
          guardada:
              hayDetalle &&
              _savedJobIds.contains(seleccionada['id']?.toString()),
          postulada:
              hayDetalle &&
              _appliedJobIds.contains(seleccionada['id']?.toString()),
          onPostularme: hayDetalle
              ? () => _applyToJob(
                  seleccionada['id']?.toString() ?? '',
                  seleccionada['title']?.toString() ?? tr('Vacante'),
                )
              : null,
          onGuardar: hayDetalle
              ? () => _toggleSaved(seleccionada['id']?.toString() ?? '')
              : null,
          onAbrir: hayDetalle ? () => _abrirDetalle(seleccionada) : null,
        ),
      ],
    );
  }

  String _subtitulo(int cantidad) {
    if (cantidad == 0) return tr('Sin resultados con estos filtros');
    return tr(
      cantidad == 1 ? '{1} oportunidad para vos' : '{1} oportunidades para vos',
      {'1': cantidad},
    );
  }

  Widget _vacioCandidato() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: CandVacio(
        icono: CupertinoIcons.briefcase,
        titulo: _hayFiltrosActivos
            ? tr('Ninguna vacante coincide')
            : tr('Todavía no hay vacantes'),
        detalle: _hayFiltrosActivos
            ? tr('Probá quitando algún filtro para ver más oportunidades.')
            : tr('Cuando las empresas publiquen, las vas a ver acá.'),
        accion: _hayFiltrosActivos ? tr('Limpiar filtros') : tr('Actualizar'),
        onAccion: _hayFiltrosActivos ? _limpiarFiltros : _fetchJobs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_esCandidato) return _buildCandidato(context);
    if (_esHeadhunter) return _buildHeadhunter(context);

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        backgroundColor: context.bgColor.withValues(alpha: 0.8),
        middle: Text(tr('Vacantes')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // "Empresas cerca tuyo". Explorar deja de ser pestaña principal y
            // pasa a ser este acceso secundario, arrancando ya filtrado a
            // empresas: para un candidato, ver a otros candidatos en el mapa
            // no aporta nada.
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => const ExploreScreen(filtroInicial: 'empresa'),
                ),
              ),
              child: Icon(
                CupertinoIcons.map_pin_ellipse,
                size: 21,
                color: context.brandAccent,
              ),
            ),
            const SizedBox(width: 12),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: () => Navigator.of(context).push(
                CupertinoPageRoute(builder: (_) => const SavedJobsScreen()),
              ),
              child: Icon(
                CupertinoIcons.bookmark_fill,
                size: 20,
                color: context.brandAccent,
              ),
            ),
            const SizedBox(width: 12),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: _fetchJobs,
              child: Icon(
                CupertinoIcons.refresh,
                size: 22,
                color: context.brandAccent,
              ),
            ),
          ],
        ),
      ),
      child: SafeArea(
        child: _isLoading ? _buildLoadingSkeleton() : _buildBody(context),
      ),
    );
  }

  Widget _buildHeadhunter(BuildContext context) {
    final visible = _visibleJobs;
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Vacantes'),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF172033),
                            letterSpacing: -0.7,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          tr('Posiciones publicadas en Mploya'),
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Color(0xFF6B778C),
                          ),
                        ),
                      ],
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(42, 42),
                    onPressed: widget.previewData == null ? _fetchJobs : null,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFFE4E9F0)),
                      ),
                      child: const Icon(
                        CupertinoIcons.refresh,
                        size: 19,
                        color: Color(0xFF185FA5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: CandBuscador(
                controller: _searchController,
                placeholder: tr('Buscar por puesto'),
                onChanged: (value) => setState(() => _titleSearch = value),
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator())
                  : visible.isEmpty
                  ? _headhunterJobsEmpty()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 110),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, index) =>
                          _headhunterJobCard(visible[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headhunterJobsEmpty() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.briefcase, size: 48, color: Color(0xFF9AA7B8)),
            SizedBox(height: 14),
            Text(
              tr('No hay vacantes disponibles'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF263247),
              ),
            ),
            SizedBox(height: 7),
            Text(
              tr('Cuando haya puestos publicados, van a aparecer acá.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: Color(0xFF738095)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headhunterJobCard(Map<String, dynamic> job) {
    final company =
        (job['users'] as Map?)?['name']?.toString().trim() ??
        job['company']?.toString().trim() ??
        '';
    final title = job['title']?.toString().trim() ?? '';
    final location = job['location']?.toString().trim() ?? '';
    final modality = _jobModality(job);
    final salary =
        (job['salary_range'] ?? job['salary'])?.toString().trim() ?? '';
    final tags = ((job['tags'] as List?) ?? const [])
        .map((tag) => tag.toString().trim())
        .where((tag) => tag.isNotEmpty)
        .take(4)
        .toList();
    final details = [
      location,
      modality,
    ].where((value) => value.isNotEmpty).join(' · ');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _abrirDetalle(job),
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE5EAF1)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A0F172A),
              blurRadius: 18,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    CupertinoIcons.briefcase_fill,
                    color: Color(0xFF185FA5),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? tr('Vacante sin título') : title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF202B3D),
                        ),
                      ),
                      if (company.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          company,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6D798D),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(
                  CupertinoIcons.chevron_forward,
                  size: 17,
                  color: Color(0xFF9AA7B8),
                ),
              ],
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 13),
              Text(
                details,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF657287),
                ),
              ),
            ],
            if (salary.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                salary,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFD4740A),
                ),
              ),
            ],
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: tags
                    .map(
                      (tag) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F4F8),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tag,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF5C687B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final visible = _visibleJobs;
    final list = visible.isEmpty ? _buildEmptyState() : _buildJobsList(visible);
    if (!isWebWide(context)) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: list),
        SizedBox(
          width: 280,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
            child: _buildFiltersSidebar(context),
          ),
        ),
      ],
    );
  }

  Widget _buildJobsList(List<Map<String, dynamic>> visible) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // ── Pull-to-Refresh nativo iOS ──
        CupertinoSliverRefreshControl(
          onRefresh: () async {
            HapticFeedback.mediumImpact();
            await _fetchJobs();
          },
        ),
        // ── Barra de filtros web (Ubicación / Tipo / Seniority / Buscar) ──
        if (isWebWide(context))
          SliverToBoxAdapter(child: _buildWebFilterBar(context))
        else
          // ── Filtros (pills, mobile) ──
          SliverToBoxAdapter(
            child: SizedBox(
              height: 50,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                children:
                    ['Para Ti', 'Todos', 'Remoto', 'Presencial', 'C-Level']
                        .map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _selectedFilter = f);
                                _fetchJobs();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: _selectedFilter == f
                                      ? context.brandAccent
                                      : context.cardColor,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _selectedFilter == f
                                        ? Colors.transparent
                                        : context.dividerColor.withValues(
                                            alpha: 0.5,
                                          ),
                                    width: 0.5,
                                  ),
                                ),
                                child: Text(
                                  f == 'Para Ti' ? tr('Para vos') : tr(f),
                                  style: TextStyle(
                                    color: _selectedFilter == f
                                        ? Colors.white
                                        : context.textSecondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
          ),

        // ── Coach Banner (first visit) ──
        SliverToBoxAdapter(
          child: CoachBanner(
            id: 'jobs_intro',
            icon: CupertinoIcons.bookmark_fill,
            title: tr('Guardá vacantes'),
            message:
                tr('Tocá el ícono 🔖 en cada tarjeta para guardar las vacantes que te interesan.'),
          ),
        ),

        // ── Job Cards (grilla responsive: 2 columnas en web) ──
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: WebGrid(
              children: [
                for (int index = 0; index < visible.length; index++)
                  Builder(
                    builder: (context) {
                      final job = visible[index];
                      final jobId = job['id']?.toString() ?? '';
                      final matchScore = _matchScores[jobId];
                      final effectiveScore =
                          matchScore != null && matchScore > 0
                          ? matchScore
                          : null;
                      Future<bool> apply() => _applyToJob(
                        jobId,
                        job['title']?.toString() ?? tr('Vacante'),
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => JobDetailScreen(
                              job: job,
                              matchScore: effectiveScore,
                              isApplied: _appliedJobIds.contains(jobId),
                              isSaved: _savedJobIds.contains(jobId),
                              onApply: apply,
                              onToggleSaved: () => _toggleSaved(jobId),
                            ),
                          ),
                        ),
                        child: _JobListCard(
                          esPreview: widget.previewData != null,
                          job: job,
                          isApplied: _appliedJobIds.contains(jobId),
                          matchScore: effectiveScore,
                          onApply: apply,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 100)),
      ],
    );
  }

  Widget _buildWebFilterBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _dropdownChip(
            context,
            label: tr('Ubicación'),
            value: _locationFilter,
            options: _availableLocations,
            onSelect: (v) => setState(() => _locationFilter = v),
          ),
          _dropdownChip(
            context,
            label: tr('Tipo'),
            value: _modalityFilter != null
                ? _modalityLabels[_modalityFilter]
                : null,
            options: _modalityLabels.values.toList(),
            onSelect: (v) => setState(
              () => _modalityFilter = v == null
                  ? null
                  : _modalityLabels.entries.firstWhere((e) => e.value == v).key,
            ),
          ),
          _dropdownChip(
            context,
            label: tr('Seniority'),
            value: _seniorityFilter != null
                ? _seniorityLabels[_seniorityFilter]
                : null,
            options: _seniorityLabels.values.toList(),
            onSelect: (v) => setState(
              () => _seniorityFilter = v == null
                  ? null
                  : _seniorityLabels.entries
                        .firstWhere((e) => e.value == v)
                        .key,
            ),
          ),
          SizedBox(
            width: 220,
            child: CupertinoTextField(
              placeholder: tr('Buscar vacante…'),
              prefix: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Icon(
                  CupertinoIcons.search,
                  size: 16,
                  color: context.textTertiary,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: context.cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: context.dividerColor.withValues(alpha: 0.4),
                ),
              ),
              style: TextStyle(fontSize: 13, color: context.textPrimary),
              onChanged: (v) => setState(() => _titleSearch = v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdownChip(
    BuildContext context, {
    required String label,
    required String? value,
    required List<String> options,
    required void Function(String?) onSelect,
  }) {
    return GestureDetector(
      onTap: () async {
        final choice = await showCupertinoModalPopup<String>(
          context: context,
          builder: (ctx) => CupertinoActionSheet(
            title: Text(label),
            actions: [
              CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(ctx, ''),
                child: Text(tr('Todos')),
              ),
              ...options.map(
                (o) => CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(ctx, o),
                  child: Text(o),
                ),
              ),
            ],
            cancelButton: CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(ctx),
              isDefaultAction: true,
              child: Text(tr('Cancelar')),
            ),
          ),
        );
        if (choice == null) return;
        onSelect(choice.isEmpty ? null : choice);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: context.cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.dividerColor.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value ?? label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: value != null
                    ? context.textPrimary
                    : context.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_down,
              size: 12,
              color: context.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFiltersSidebar(BuildContext context) {
    final skills = _availableSkills;
    return SingleChildScrollView(
      child: WebCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WebSectionLabel(tr('Refiná tu búsqueda')),
            Text(
              tr('Por empresa'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              placeholder: tr('Ej: Globant, Mercado Libre…'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: context.isDark
                    ? NexTheme.darkSurface
                    : const Color(0xFFF7F8FA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: context.dividerColor.withValues(alpha: 0.4),
                ),
              ),
              style: TextStyle(fontSize: 13, color: context.textPrimary),
              onChanged: (v) => setState(() => _companyFilter = v),
            ),
            if (_availableCompanies.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _availableCompanies.take(8).map((c) {
                  final active =
                      _companyFilter.trim().toLowerCase() == c.toLowerCase();
                  return GestureDetector(
                    onTap: () =>
                        setState(() => _companyFilter = active ? '' : c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? context.brandAccent
                            : (context.isDark
                                  ? NexTheme.darkSurface
                                  : const Color(0xFFF2F2F7)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        c,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: active
                              ? CupertinoColors.white
                              : context.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              tr('Habilidades'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            if (skills.isEmpty)
              Text(
                tr('Sin datos todavía'),
                style: TextStyle(fontSize: 12.5, color: context.textTertiary),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: skills.map((s) {
                  final active = _skillsFilter.contains(s);
                  return GestureDetector(
                    onTap: () => setState(
                      () => active
                          ? _skillsFilter.remove(s)
                          : _skillsFilter.add(s),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? context.brandAccent
                            : (context.isDark
                                  ? NexTheme.darkSurface
                                  : const Color(0xFFF2F2F7)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '#$s',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: active
                              ? CupertinoColors.white
                              : context.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 18),
            Text(
              tr('Rango salarial'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Con salario informado'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.textSecondary,
                    ),
                  ),
                ),
                CupertinoSwitch(
                  value: _onlySalary,
                  activeTrackColor: context.brandAccent,
                  onChanged: (v) => setState(() => _onlySalary = v),
                ),
              ],
            ),
            if (_skillsFilter.isNotEmpty ||
                _companyFilter.isNotEmpty ||
                _onlySalary ||
                _locationFilter != null ||
                _modalityFilter != null ||
                _seniorityFilter != null ||
                _titleSearch.isNotEmpty) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => setState(() {
                  _skillsFilter.clear();
                  _companyFilter = '';
                  _onlySalary = false;
                  _locationFilter = null;
                  _modalityFilter = null;
                  _seniorityFilter = null;
                  _titleSearch = '';
                }),
                child: Text(
                  tr('Limpiar filtros'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: context.brandAccent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final userAsync = ref.watch(currentUserProvider);
    final isCompany =
        userAsync.value?.accountType == 'empresa' ||
        userAsync.value?.accountType == 'headhunter';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              CupertinoIcons.briefcase,
              size: 56,
              color: context.textTertiary.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 20),
            Text(
              isCompany
                  ? tr('No tenés vacantes activas')
                  : tr('No hay vacantes disponibles'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isCompany
                  ? tr('Publicá tu primera vacante para recibir videos de los mejores perfiles.')
                  : tr('Las empresas publicarán oportunidades pronto. ¡Mantené tu perfil actualizado!'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: context.textTertiary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                if (isCompany) {
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => const CreateJobScreen(),
                    ),
                  );
                } else {
                  _fetchJobs();
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 13,
                ),
                decoration: NexTheme.gradientButtonDecoration(borderRadius: 24),
                child: Text(
                  isCompany ? tr('Publicar vacante') : tr('Actualizar'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      itemBuilder: (context, index) {
        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: context.cardColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.dividerColor.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 160,
                          height: 16,
                          decoration: BoxDecoration(
                            color: context.dividerColor.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 100,
                          height: 12,
                          decoration: BoxDecoration(
                            color: context.dividerColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: 120,
                height: 28,
                decoration: BoxDecoration(
                  color: context.dividerColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                height: 44,
                decoration: BoxDecoration(
                  color: context.dividerColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Job Card Widget ──
class _JobListCard extends StatefulWidget {
  final Map<String, dynamic> job;
  final bool isApplied;
  final VoidCallback onApply;
  final int? matchScore;

  /// En preview no hay sesión: la tarjeta no consulta su estado de guardado.
  /// Se recibe por parámetro y no se deduce del id, para que esta pantalla
  /// productiva no tenga que importar nada de `lib/preview/`.
  final bool esPreview;

  const _JobListCard({
    required this.job,
    required this.isApplied,
    required this.onApply,
    this.matchScore,
    this.esPreview = false,
  });

  @override
  State<_JobListCard> createState() => _JobListCardState();
}

class _JobListCardState extends State<_JobListCard> {
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _checkSaved();
  }

  Future<void> _checkSaved() async {
    final id = widget.job['id']?.toString();
    if (id == null) return;
    // En preview no hay sesión ni Supabase: la tarjeta se dibuja sin estado de
    // guardado en vez de intentar una consulta que fallaría.
    if (widget.esPreview) return;
    final s = await SavedJobsService.instance.isJobSaved(id);
    if (mounted) setState(() => _saved = s);
  }

  Map<String, dynamic> get job => widget.job;
  bool get isApplied => widget.isApplied;
  VoidCallback get onApply => widget.onApply;

  @override
  Widget build(BuildContext context) {
    final title = job['title']?.toString() ?? tr('Sin título');
    final salary = job['salary_range']?.toString() ?? job['salary']?.toString();
    final isStealth = job['type'] == 'Stealth' || job['is_stealth'] == true;
    final companyData = job['users'] as Map<String, dynamic>?;
    final companyName = companyData?['name']?.toString() ?? tr('Empresa');
    final companyAvatar = companyData?['avatar_url']?.toString();
    final tagsRaw = job['tags'];
    final tags = tagsRaw is List
        ? tagsRaw.map((t) => t.toString()).toList()
        : <String>[];
    final createdAt = job['created_at']?.toString() ?? '';

    final matchScore = widget.matchScore ?? 0;
    final location = job['location']?.toString();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: isStealth
            ? Border.all(
                color: const Color(0xFFDAA520).withValues(alpha: 0.35),
                width: 1.5,
              )
            : Border.all(
                color: context.dividerColor.withValues(alpha: 0.18),
                width: 0.5,
              ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Company + Stealth badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Company avatar
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    colors: [
                      context.brandAccent.withValues(alpha: 0.16),
                      context.brandAccent.withValues(alpha: 0.08),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  image: (companyAvatar != null && companyAvatar.isNotEmpty)
                      ? DecorationImage(
                          image: CachedNetworkImageProvider(companyAvatar),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: (companyAvatar == null || companyAvatar.isEmpty)
                    ? Center(
                        child: Text(
                          companyName[0].toUpperCase(),
                          style: TextStyle(
                            color: context.brandAccent,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                        letterSpacing: -0.3,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      companyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.textTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              // ── Match % circle ──
              if (matchScore > 0)
                SizedBox(
                  width: 52,
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: CircularProgressIndicator(
                          value: matchScore / 100,
                          strokeWidth: 4,
                          backgroundColor: context.dividerColor.withValues(
                            alpha: 0.2,
                          ),
                          valueColor: AlwaysStoppedAnimation(
                            matchScore >= 80
                                ? const Color(0xFF34C759)
                                : matchScore >= 50
                                ? MployaTheme.brandAccent
                                : context.textTertiary,
                          ),
                        ),
                      ),
                      Text(
                        '$matchScore%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: context.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              // ── Bookmark ──
              GestureDetector(
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final id = job['id']?.toString();
                  if (id == null) return;
                  await SavedJobsService.instance.toggleSave(id);
                  if (mounted) {
                    setState(() => _saved = !_saved);
                    if (_saved) {
                      MployaToast.saved(context, tr('Vacante guardada'));
                    } else {
                      MployaToast.removed(
                        context,
                        tr('Vacante eliminada de guardados'),
                      );
                    }
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    _saved
                        ? CupertinoIcons.bookmark_fill
                        : CupertinoIcons.bookmark,
                    size: 20,
                    color: _saved
                        ? MployaTheme.brandAccent
                        : context.textTertiary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Nivel y salario en una sola linea de texto plano. Antes eran tres
          // pills de colores distintos (violeta, dorado, accent); el match %
          // ya se ve en el anillo del header, asi que no se repite aca.
          if (isStealth || (salary != null && salary.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                [
                  if (isStealth) 'C-Level',
                  if (salary != null && salary.isNotEmpty) salary,
                ].join('  \u00b7  '),
                style: TextStyle(
                  color: context.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

          // Tags
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: tags
                  .take(5)
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? CupertinoColors.systemGrey6.darkColor
                            : const Color(0xFFF3F3F5),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        tag.startsWith('#') ? tag : '#$tag',
                        style: TextStyle(
                          color: context.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],

          const SizedBox(height: 18),

          // ── Location row ──
          if (location != null && location.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  CupertinoIcons.location_solid,
                  size: 13,
                  color: context.textTertiary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Apply button (premium gradient)
          SizedBox(
            width: double.infinity,
            child: GestureDetector(
              onTap: isApplied ? null : onApply,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: isApplied
                      ? CupertinoColors.systemGrey4
                      : context.brandAccent,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isApplied
                          ? CupertinoIcons.checkmark_alt
                          : CupertinoIcons.videocam_fill,
                      size: 17,
                      color: isApplied
                          ? CupertinoColors.systemGrey
                          : Colors.white,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isApplied ? tr('Postulación enviada') : tr('Postularme con video'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: isApplied
                            ? CupertinoColors.systemGrey
                            : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
