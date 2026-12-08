import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../widgets/web_ui.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _sb = Supabase.instance.client;

  bool _checkingAccess = true;
  bool _isAdmin = false;
  String? _accessError;

  int _tab = 0;
  static const _tabs = ['Resumen', 'Usuarios', 'Empresas', 'Ofertas', 'Boosts', 'Reportes'];

  @override
  void initState() {
    super.initState();
    _verifyAdmin();
  }

  Future<void> _verifyAdmin() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      setState(() {
        _checkingAccess = false;
        _isAdmin = false;
        _accessError = 'Necesitás iniciar sesión.';
      });
      return;
    }
    try {
      // 033 replaces users.is_admin with an active admin_memberships lookup.
      final isAdmin = await _sb.rpc('is_admin') == true;
      setState(() {
        _checkingAccess = false;
        _isAdmin = isAdmin;
        if (!isAdmin) _accessError = 'No tenés permisos de administrador.';
      });
    } catch (e) {
      setState(() {
        _checkingAccess = false;
        _isAdmin = false;
        _accessError = 'No se pudo verificar el acceso.\n\n$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF7F8FA),
      body: SafeArea(
        child: _checkingAccess
            ? const Center(child: CircularProgressIndicator())
            : !_isAdmin
                ? _AccessDenied(message: _accessError ?? 'Acceso denegado')
                : _buildAdmin(context),
      ),
    );
  }

  Widget _buildAdmin(BuildContext context) {
    return Column(
      children: [
        _AdminTopBar(
          tabs: _tabs,
          current: _tab,
          onTab: (i) => setState(() => _tab = i),
          onClose: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: IndexedStack(
                  index: _tab,
                  children: [
                    _OverviewTab(onNavigateTab: (i) => setState(() => _tab = i)),
                    const _UsersTab(accountFilter: null, title: 'Usuarios'),
                    const _UsersTab(accountFilter: 'empresa', title: 'Empresas'),
                    const _JobsTab(),
                    const _BoostsTab(),
                    const _ReportsTab(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Top bar
// ─────────────────────────────────────────────────────────────────────────────
class _AdminTopBar extends StatelessWidget {
  final List<String> tabs;
  final int current;
  final ValueChanged<int> onTab;
  final VoidCallback onClose;

  const _AdminTopBar({
    required this.tabs,
    required this.current,
    required this.onTab,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111111) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF1F1F1F) : const Color(0xFFE5E7EB),
          ),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, color: MployaTheme.brandAccent),
          const SizedBox(width: 10),
          Text(
            'Admin',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(width: 32),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _TabChip(
                        label: tabs[i],
                        active: i == current,
                        onTap: () => onTab(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: Icon(Icons.close, color: context.textSecondary),
            tooltip: 'Salir',
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TabChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(100),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? MployaTheme.brandAccent.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? MployaTheme.brandAccent : context.textSecondary,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resumen con gráficos
// ─────────────────────────────────────────────────────────────────────────────
class _OverviewTab extends StatefulWidget {
  final ValueChanged<int>? onNavigateTab;
  const _OverviewTab({this.onNavigateTab});
  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  final Map<String, int> _kpis = {};
  List<FlSpot> _growthSpots = [];
  List<MapEntry<String, int>> _topSkills = [];
  List<MapEntry<String, int>> _topCities = [];
  List<Map<String, dynamic>> _pendingReportsPreview = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<int> _count(String table, {String? col, Object? val}) async {
    var q = _sb.from(table).select('id');
    if (col != null) q = q.eq(col, val!);
    final res = await q.count(CountOption.exact);
    return res.count;
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final since24h = DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String();
      final since30d = DateTime.now().toUtc().subtract(const Duration(days: 30)).toIso8601String();

      final results = await Future.wait([
        _count('jobs'),
        _count('job_applications'),
      ]);
      final metrics = Map<String, dynamic>.from(
        await _sb.rpc(
          'admin_profile_metrics',
          params: {'p_since': since30d},
        ) as Map,
      );

      _kpis['Usuarios'] = (metrics['users'] as num?)?.toInt() ?? 0;
      _kpis['Candidatos'] = (metrics['candidates'] as num?)?.toInt() ?? 0;
      _kpis['Empresas'] = (metrics['companies'] as num?)?.toInt() ?? 0;
      _kpis['Headhunters'] = (metrics['headhunters'] as num?)?.toInt() ?? 0;
      _kpis['Confidenciales'] = (metrics['confidential'] as num?)?.toInt() ?? 0;
      _kpis['Ofertas'] = results[0];
      _kpis['Postulaciones'] = results[1];
      _kpis['Boosts activos'] =
          (metrics['active_boosts'] as num?)?.toInt() ?? 0;
      _kpis['Vistas de perfil'] =
          (metrics['profile_views'] as num?)?.toInt() ?? 0;

      try {
        final v = await _sb.from('profile_views').select('id').gte('created_at', since24h).count(CountOption.exact);
        _kpis['Vistas (24h)'] = v.count;
      } catch (_) { _kpis['Vistas (24h)'] = 0; }

      try {
        final r = await _sb.from('user_reports').select('id').eq('status', 'pending').count(CountOption.exact);
        _kpis['Reportes pendientes'] = r.count;
      } catch (_) { _kpis['Reportes pendientes'] = 0; }

      try {
        final rows = await _sb
            .from('user_reports')
            .select('id, reason, created_at')
            .eq('status', 'pending')
            .order('created_at', ascending: false)
            .limit(4);
        _pendingReportsPreview = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) { _pendingReportsPreview = []; }

      // Crecimiento últimos 30 días
      try {
        final Map<int, int> byDay = {};
        final now = DateTime.now();
        for (final raw in (metrics['growth'] as List? ?? const [])) {
          final dt = DateTime.parse(raw.toString());
          final daysAgo = now.difference(dt).inDays.clamp(0, 30);
          final idx = 30 - daysAgo;
          byDay[idx] = (byDay[idx] ?? 0) + 1;
        }
        _growthSpots = List.generate(31, (i) => FlSpot(i.toDouble(), (byDay[i] ?? 0).toDouble()));
      } catch (_) { _growthSpots = []; }

      // Top skills
      try {
        final Map<String, int> counts = {};
        for (final tags in (metrics['tags'] as List? ?? const [])) {
          if (tags is List) {
            for (final t in tags) {
              final tag = t.toString().toLowerCase().trim();
              if (tag.isNotEmpty) counts[tag] = (counts[tag] ?? 0) + 1;
            }
          }
        }
        final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        _topSkills = sorted.take(8).toList();
      } catch (_) { _topSkills = []; }

      // Top ciudades
      try {
        final Map<String, int> counts = {};
        for (final raw in (metrics['cities'] as List? ?? const [])) {
          final city = raw.toString().trim();
          if (city.isEmpty) continue;
          final key = city.split(',').first.trim();
          if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
        }
        final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        _topCities = sorted.take(6).toList();
      } catch (_) { _topCities = []; }

      setState(() => _loading = false);
    } catch (e) {
      setState(() { _loading = false; _error = '$e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: [
          // Header
          Row(children: [
            Text('Resumen', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
            const Spacer(),
            IconButton(onPressed: _load, icon: Icon(Icons.refresh, color: context.textSecondary)),
          ]),
          const SizedBox(height: 20),

          // KPI cards
          WebGrid(
            children: [
              _KpiCard(label: 'Usuarios totales', value: _kpis['Usuarios'] ?? 0, icon: Icons.people_alt_outlined, color: const Color(0xFF3B82F6)),
              _KpiCard(label: 'Candidatos', value: _kpis['Candidatos'] ?? 0, icon: Icons.person_outline, color: const Color(0xFF22C55E)),
              _KpiCard(label: 'Empresas', value: _kpis['Empresas'] ?? 0, icon: Icons.business_outlined, color: const Color(0xFF6366F1)),
              _KpiCard(label: 'Headhunters', value: _kpis['Headhunters'] ?? 0, icon: Icons.manage_search, color: const Color(0xFFF59E0B)),
              _KpiCard(label: 'Confidenciales', value: _kpis['Confidenciales'] ?? 0, icon: Icons.visibility_off_outlined, color: const Color(0xFF64748B)),
              _KpiCard(label: 'Ofertas', value: _kpis['Ofertas'] ?? 0, icon: Icons.work_outline, color: const Color(0xFF06B6D4)),
              _KpiCard(label: 'Postulaciones', value: _kpis['Postulaciones'] ?? 0, icon: Icons.send_outlined, color: const Color(0xFF14B8A6)),
              _KpiCard(label: 'Boosts activos', value: _kpis['Boosts activos'] ?? 0, icon: Icons.rocket_launch_outlined, color: MployaTheme.brandAccent),
              _KpiCard(label: 'Vistas de perfil', value: _kpis['Vistas de perfil'] ?? 0, icon: Icons.visibility_outlined, color: const Color(0xFFEC4899)),
              _KpiCard(label: 'Vistas (24h)', value: _kpis['Vistas (24h)'] ?? 0, icon: Icons.trending_up, color: const Color(0xFFF43F5E)),
              _KpiCard(label: 'Reportes pend.', value: _kpis['Reportes pendientes'] ?? 0, icon: Icons.flag_outlined, color: MployaTheme.danger),
            ],
          ),
          const SizedBox(height: 20),

          // Accesos rápidos + moderación pendiente
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 620;
            final quick = _buildQuickAccessCard(context);
            final mod = _buildModerationPreviewCard(context);
            if (wide) {
              return IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: mod),
                  const SizedBox(width: 16),
                  Expanded(flex: 1, child: quick),
                ]),
              );
            }
            return Column(children: [mod, const SizedBox(height: 16), quick]);
          }),
          const SizedBox(height: 16),

          // Distribución + Actividad
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 620;
            final pie = _buildPieCard(context);
            final act = _buildActivityCard(context);
            if (wide) {
              return IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: pie),
                  const SizedBox(width: 16),
                  Expanded(child: act),
                ]),
              );
            }
            return Column(children: [pie, const SizedBox(height: 16), act]);
          }),
          const SizedBox(height: 16),

          // Gráfico de crecimiento
          _ChartCard(
            title: 'Nuevos usuarios — últimos 30 días',
            child: SizedBox(
              height: 200,
              child: _growthSpots.isEmpty
                  ? Center(child: Text('Sin datos', style: TextStyle(color: context.textTertiary)))
                  : _GrowthLineChart(spots: _growthSpots),
            ),
          ),
          const SizedBox(height: 16),

          // Top Skills e infografía de ciudades lado a lado
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 620;
            final skills = _ChartCard(
              title: 'Top habilidades',
              child: _topSkills.isEmpty
                  ? Text('Sin datos', style: TextStyle(color: context.textTertiary, fontSize: 13))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: _topSkills.map((e) {
                        final maxVal = _topSkills.first.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(children: [
                            SizedBox(width: 90, child: Text('#${e.key}', style: TextStyle(fontSize: 12, color: context.textSecondary), overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LayoutBuilder(builder: (ctx, bc) => Stack(children: [
                                Container(height: 6, decoration: BoxDecoration(color: const Color(0xFF1F5ED9).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3))),
                                Container(height: 6, width: bc.maxWidth * (e.value / maxVal), decoration: BoxDecoration(color: const Color(0xFF1F5ED9), borderRadius: BorderRadius.circular(3))),
                              ])),
                            ),
                            const SizedBox(width: 8),
                            Text('${e.value}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.textPrimary)),
                          ]),
                        );
                      }).toList(),
                    ),
            );
            final cities = _ChartCard(
              title: 'Usuarios por ciudad',
              child: _topCities.isEmpty
                  ? Text('Sin datos', style: TextStyle(color: context.textTertiary, fontSize: 13))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: _topCities.asMap().entries.map((entry) {
                        final i = entry.key;
                        final e = entry.value;
                        final colors = [const Color(0xFF3B82F6), const Color(0xFF22C55E), const Color(0xFF6366F1), const Color(0xFFF59E0B), const Color(0xFFEC4899), const Color(0xFF14B8A6)];
                        final color = colors[i % colors.length];
                        final maxVal = _topCities.first.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(children: [
                            Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            SizedBox(width: 80, child: Text(e.key, style: TextStyle(fontSize: 12, color: context.textSecondary), overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LayoutBuilder(builder: (ctx, bc) => Stack(children: [
                                Container(height: 6, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3))),
                                Container(height: 6, width: bc.maxWidth * (e.value / maxVal), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                              ])),
                            ),
                            const SizedBox(width: 8),
                            Text('${e.value}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.textPrimary)),
                          ]),
                        );
                      }).toList(),
                    ),
            );
            if (wide) {
              return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: skills), const SizedBox(width: 16), Expanded(child: cities),
              ]));
            }
            return Column(children: [skills, const SizedBox(height: 16), cities]);
          }),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildQuickAccessCard(BuildContext context) {
    final shortcuts = [
      (icon: Icons.people_alt_outlined, color: const Color(0xFF3B82F6), label: 'Usuarios', tab: 1),
      (icon: Icons.business_outlined, color: const Color(0xFF6366F1), label: 'Empresas', tab: 2),
      (icon: Icons.work_outline, color: const Color(0xFF06B6D4), label: 'Ofertas', tab: 3),
      (icon: Icons.rocket_launch_outlined, color: MployaTheme.brandAccent, label: 'Boosts', tab: 4),
      (icon: Icons.flag_outlined, color: MployaTheme.danger, label: 'Reportes', tab: 5),
    ];
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Accesos rápidos', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.textPrimary)),
          const SizedBox(height: 14),
          for (final s in shortcuts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => widget.onNavigateTab?.call(s.tab),
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    WebIconBadge(icon: s.icon, color: s.color, size: 30),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s.label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.textPrimary))),
                    Icon(Icons.chevron_right, size: 16, color: context.textTertiary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildModerationPreviewCard(BuildContext context) {
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Moderación pendiente', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.textPrimary)),
            const Spacer(),
            GestureDetector(
              onTap: () => widget.onNavigateTab?.call(5),
              child: const Text('Ver todo', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: MployaTheme.brandAccent)),
            ),
          ]),
          const SizedBox(height: 12),
          if (_pendingReportsPreview.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Sin reportes pendientes', style: TextStyle(fontSize: 13, color: context.textTertiary)),
            )
          else
            for (final r in _pendingReportsPreview)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const WebIconBadge(icon: Icons.flag_outlined, color: MployaTheme.danger, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        r['reason']?.toString() ?? 'Reporte sin motivo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.textPrimary),
                      ),
                    ),
                    const WebBadge(label: 'Pendiente', color: MployaTheme.danger),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildPieCard(BuildContext context) {
    final total = _kpis['Usuarios'] ?? 0;
    final candidatos = _kpis['Candidatos'] ?? 0;
    final empresas = _kpis['Empresas'] ?? 0;
    final headhunters = _kpis['Headhunters'] ?? 0;
    final confidenciales = _kpis['Confidenciales'] ?? 0;

    final hasSections = candidatos + empresas + headhunters + confidenciales > 0;
    final sections = hasSections
        ? [
            if (candidatos > 0) PieChartSectionData(value: candidatos.toDouble(), color: const Color(0xFF22C55E), title: '', radius: 60),
            if (empresas > 0) PieChartSectionData(value: empresas.toDouble(), color: const Color(0xFF6366F1), title: '', radius: 60),
            if (headhunters > 0) PieChartSectionData(value: headhunters.toDouble(), color: const Color(0xFFF59E0B), title: '', radius: 60),
            if (confidenciales > 0) PieChartSectionData(value: confidenciales.toDouble(), color: const Color(0xFF64748B), title: '', radius: 60),
          ]
        : [PieChartSectionData(value: 1, color: const Color(0xFFE5E7EB), title: '', radius: 60)];

    return _ChartCard(
      title: 'Distribución de cuentas',
      child: Row(children: [
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(PieChartData(
                  sections: sections,
                  centerSpaceRadius: 52,
                  sectionsSpace: 2,
                  pieTouchData: PieTouchData(enabled: false),
                )),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$total',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: context.textPrimary, height: 1)),
                  Text('usuarios', style: TextStyle(fontSize: 11, color: context.textSecondary)),
                ]),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LegendRow('Candidatos', const Color(0xFF22C55E), candidatos, total),
              const SizedBox(height: 10),
              _LegendRow('Empresas', const Color(0xFF6366F1), empresas, total),
              const SizedBox(height: 10),
              _LegendRow('Headhunters', const Color(0xFFF59E0B), headhunters, total),
              const SizedBox(height: 10),
              _LegendRow('Confidenciales', const Color(0xFF64748B), confidenciales, total),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildActivityCard(BuildContext context) {
    final ofertas = _kpis['Ofertas'] ?? 0;
    final postulaciones = _kpis['Postulaciones'] ?? 0;
    final boosts = _kpis['Boosts activos'] ?? 0;
    final vistas24h = _kpis['Vistas (24h)'] ?? 0;
    final reportes = _kpis['Reportes pendientes'] ?? 0;
    final usuarios = (_kpis['Usuarios'] ?? 1).clamp(1, 999999);

    return _ChartCard(
      title: 'Actividad',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _ActivityRow('Ofertas publicadas', Icons.work_outline, const Color(0xFF06B6D4), ofertas, usuarios),
          const SizedBox(height: 14),
          _ActivityRow('Postulaciones', Icons.send_outlined, const Color(0xFF14B8A6), postulaciones, usuarios),
          const SizedBox(height: 14),
          _ActivityRow('Boosts activos', Icons.rocket_launch_outlined, MployaTheme.brandAccent, boosts, usuarios),
          const SizedBox(height: 14),
          _ActivityRow('Vistas (24h)', Icons.visibility_outlined, const Color(0xFFEC4899), vistas24h, (vistas24h + 1)),
          const SizedBox(height: 14),
          _ActivityRow('Reportes pendientes', Icons.flag_outlined, MployaTheme.danger, reportes, 10.clamp(reportes, 999)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KPI Card mejorada
// ─────────────────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  const _KpiCard({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final display = value >= 1000 ? '${(value / 1000).toStringAsFixed(1)}k' : '$value';
    return WebCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        WebIconBadge(icon: icon, color: color, size: 36),
        const SizedBox(height: 14),
        Text(display,
            style: TextStyle(
      fontFamily: 'Titulos',
              fontSize: 26,
              fontWeight: FontWeight.w400,
              color: context.textPrimary,
              letterSpacing: -1,
              height: 1,
            )),
        const SizedBox(height: 5),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: context.textSecondary)),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Chart card wrapper
// ─────────────────────────────────────────────────────────────────────────────
class _ChartCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _ChartCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.textPrimary)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Leyenda del pie
// ─────────────────────────────────────────────────────────────────────────────
class _LegendRow extends StatelessWidget {
  final String label;
  final Color color;
  final int value;
  final int total;
  const _LegendRow(this.label, this.color, this.value, this.total);

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? (value * 100 / total).round() : 0;
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: context.textSecondary))),
      Text('$value', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.textPrimary)),
      const SizedBox(width: 4),
      Text('$pct%', style: TextStyle(fontSize: 11, color: context.textTertiary)),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Barra de actividad
// ─────────────────────────────────────────────────────────────────────────────
class _ActivityRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final int value;
  final int max;
  const _ActivityRow(this.label, this.icon, this.color, this.value, this.max);

  @override
  Widget build(BuildContext context) {
    final ratio = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    return Row(children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: context.textSecondary))),
            Text('$value', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.textPrimary)),
          ]),
          const SizedBox(height: 5),
          LayoutBuilder(builder: (ctx, c) => Stack(children: [
            Container(height: 5, width: double.infinity,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3))),
            Container(height: 5, width: c.maxWidth * ratio,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          ])),
        ]),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Line chart de crecimiento
// ─────────────────────────────────────────────────────────────────────────────
class _GrowthLineChart extends StatelessWidget {
  final List<FlSpot> spots;
  const _GrowthLineChart({required this.spots});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final gridColor = isDark ? const Color(0xFF1F1F1F) : const Color(0xFFEDEFF2);
    final labelColor = context.textTertiary;
    final maxY = spots.map((s) => s.y).fold(0.0, (a, b) => a > b ? a : b);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: 30,
        minY: 0,
        maxY: (maxY + 1).ceilToDouble(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: gridColor, strokeWidth: 0.8),
        ),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 5,
              getTitlesWidget: (value, meta) {
                final date = DateTime.now().subtract(Duration(days: 30 - value.toInt()));
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text('${date.day}/${date.month}',
                      style: TextStyle(fontSize: 10, color: labelColor)),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                if (value != value.roundToDouble()) return const SizedBox();
                return Text('${value.toInt()}',
                    style: TextStyle(fontSize: 10, color: labelColor));
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: MployaTheme.brandAccent,
            barWidth: 2.5,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  MployaTheme.brandAccent.withValues(alpha: 0.18),
                  MployaTheme.brandAccent.withValues(alpha: 0.0),
                ],
              ),
            ),
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Usuarios / Empresas
// ─────────────────────────────────────────────────────────────────────────────
class _UsersTab extends StatefulWidget {
  final String? accountFilter;
  final String title;
  const _UsersTab({required this.accountFilter, required this.title});

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Vía RPC: `email` ya no es legible por `authenticated` (migración 022);
      // admin_list_users valida is_admin() y es la única puerta al email.
      final data = await _sb.rpc('admin_list_users', params: {
        'p_account_type': widget.accountFilter,
        'p_limit': 200,
      });
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() { _loading = false; _error = '$e'; });
    }
  }

  void _toggleVerified(Map<String, dynamic> u) {
    _snack('La verificación administrativa estará disponible próximamente.');
  }

  void _deleteUser(Map<String, dynamic> u) {
    _snack('La eliminación administrativa estará disponible próximamente.');
  }

  void _confirmDelete(Map<String, dynamic> u) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar usuario'),
        content: Text('¿Eliminar a ${u['name'] ?? u['email'] ?? 'este usuario'}? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () { Navigator.pop(context); _deleteUser(u); },
            style: FilledButton.styleFrom(backgroundColor: MployaTheme.danger),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    final filtered = _rows.where((u) {
      if (_search.isEmpty) return true;
      final s = _search.toLowerCase();
      return (u['name'] ?? '').toString().toLowerCase().contains(s) ||
          (u['email'] ?? '').toString().toLowerCase().contains(s);
    }).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(widget.title,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
        const SizedBox(width: 12),
        Text('(${filtered.length})', style: TextStyle(color: context.textTertiary)),
        const Spacer(),
        SizedBox(
          width: 280,
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Buscar…',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 16),
      if (filtered.isEmpty)
        const Expanded(child: _EmptyState(message: 'Sin resultados'))
      else
        Expanded(
          child: SingleChildScrollView(
            child: SizedBox(
              width: double.infinity,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Nombre')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Tipo')),
                  DataColumn(label: Text('Video')),
                  DataColumn(label: Text('Premium')),
                  DataColumn(label: Text('Verificado')),
                  DataColumn(label: Text('Acciones')),
                ],
                rows: [
                  for (final u in filtered)
                    DataRow(cells: [
                      DataCell(Text(u['name']?.toString() ?? '—')),
                      DataCell(Text(u['email']?.toString() ?? '—')),
                      DataCell(Text(u['account_type']?.toString() ?? '—')),
                      DataCell(Icon(
                        (u['video_url'] != null && u['video_url'].toString().isNotEmpty)
                            ? Icons.check_circle
                            : Icons.remove_circle_outline,
                        color: (u['video_url'] != null && u['video_url'].toString().isNotEmpty)
                            ? Colors.green
                            : context.textTertiary,
                        size: 18,
                      )),
                      DataCell(Icon(
                        u['is_premium'] == true ? Icons.star : Icons.star_border,
                        color: u['is_premium'] == true ? const Color(0xFFF59E0B) : context.textTertiary,
                        size: 18,
                      )),
                      DataCell(Switch(
                        value: u['is_verified'] == true,
                        activeColor: MployaTheme.brandAccent,
                        onChanged: (_) => _toggleVerified(u),
                      )),
                      DataCell(Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => _toggleVerified(u),
                            child: Text(u['is_verified'] == true ? 'Quitar verif.' : 'Verificar'),
                          ),
                          IconButton(
                            tooltip: 'Eliminar usuario',
                            onPressed: () => _confirmDelete(u),
                            icon: const Icon(Icons.delete_outline, color: MployaTheme.danger, size: 20),
                          ),
                        ],
                      )),
                    ]),
                ],
              ),
            ),
          ),
        ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Ofertas
// ─────────────────────────────────────────────────────────────────────────────
class _JobsTab extends StatefulWidget {
  const _JobsTab();
  @override
  State<_JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends State<_JobsTab> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await _sb
          .from('jobs')
          .select('id, title, company_name, location, modality, created_at')
          .order('created_at', ascending: false)
          .limit(200);
      setState(() { _rows = List<Map<String, dynamic>>.from(data); _loading = false; });
    } catch (e) {
      setState(() { _loading = false; _error = '$e'; });
    }
  }

  Future<void> _delete(Map<String, dynamic> j) async {
    try {
      await _sb.from('jobs').delete().eq('id', j['id']);
      setState(() => _rows.remove(j));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    final filtered = _rows.where((j) {
      if (_search.isEmpty) return true;
      final s = _search.toLowerCase();
      return (j['title'] ?? '').toString().toLowerCase().contains(s) ||
          (j['company_name'] ?? '').toString().toLowerCase().contains(s);
    }).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Ofertas (${filtered.length})',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
        const SizedBox(width: 12),
        Text('(${_rows.length} total)', style: TextStyle(color: context.textTertiary)),
        const Spacer(),
        SizedBox(
          width: 280,
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Buscar…',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 16),
      if (filtered.isEmpty)
        const Expanded(child: _EmptyState(message: 'Sin resultados'))
      else
      Expanded(
        child: ListView.separated(
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final j = filtered[i];
            return _Card(child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(j['title']?.toString() ?? 'Sin título',
                    style: TextStyle(fontWeight: FontWeight.w700, color: context.textPrimary)),
                const SizedBox(height: 2),
                Text('${j['company_name'] ?? '—'} · ${j['location'] ?? '—'} · ${j['modality'] ?? '—'}',
                    style: TextStyle(fontSize: 13, color: context.textSecondary)),
              ])),
              IconButton(
                tooltip: 'Eliminar',
                onPressed: () => _delete(j),
                icon: const Icon(Icons.delete_outline, color: MployaTheme.danger),
              ),
            ]));
          },
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Boosts activos
// ─────────────────────────────────────────────────────────────────────────────
class _BoostsTab extends StatefulWidget {
  const _BoostsTab();
  @override
  State<_BoostsTab> createState() => _BoostsTabState();
}

class _BoostsTabState extends State<_BoostsTab> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Vía RPC por el mismo motivo que _load(): el email solo sale validando admin.
      final data = await _sb.rpc('admin_list_boosted');
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() { _loading = false; _error = '$e'; });
    }
  }

  void _revokeBoost(Map<String, dynamic> u) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('La revocación de Boost estará disponible próximamente.')),
    );
  }

  String _fmtDate(dynamic val) {
    if (val == null) return '—';
    try {
      final dt = DateTime.parse(val.toString()).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) { return '—'; }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Boosts activos (${_rows.length})',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
        const Spacer(),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 16),
      if (_rows.isEmpty)
        const Expanded(child: _EmptyState(message: 'No hay boosts activos'))
      else
        Expanded(
          child: SingleChildScrollView(
            child: SizedBox(
              width: double.infinity,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Nombre')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Tipo')),
                  DataColumn(label: Text('Vence')),
                  DataColumn(label: Text('Días restantes')),
                  DataColumn(label: Text('Acciones')),
                ],
                rows: [
                  for (final u in _rows)
                    DataRow(cells: [
                      DataCell(Text(u['name']?.toString() ?? '—')),
                      DataCell(Text(u['email']?.toString() ?? '—')),
                      DataCell(Text(u['account_type']?.toString() ?? '—')),
                      DataCell(Text(_fmtDate(u['boost_ends_at']))),
                      DataCell(_DaysChip(boostEndsAt: u['boost_ends_at']?.toString())),
                      DataCell(TextButton(
                        onPressed: () => _revokeBoost(u),
                        style: TextButton.styleFrom(foregroundColor: MployaTheme.danger),
                        child: const Text('Revocar'),
                      )),
                    ]),
                ],
              ),
            ),
          ),
        ),
    ]);
  }
}

class _DaysChip extends StatelessWidget {
  final String? boostEndsAt;
  const _DaysChip({this.boostEndsAt});

  @override
  Widget build(BuildContext context) {
    if (boostEndsAt == null) return const Text('—');
    final days = DateTime.parse(boostEndsAt!).difference(DateTime.now()).inDays;
    final color = days <= 2
        ? MployaTheme.danger
        : days <= 7
            ? const Color(0xFFF59E0B)
            : const Color(0xFF22C55E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text('$days días',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reportes
// ─────────────────────────────────────────────────────────────────────────────
class _ReportsTab extends StatefulWidget {
  const _ReportsTab();
  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

/// Denuncias de videos y cuentas (tabla user_reports, migración 057).
///
/// Acciones, todas por RPC SECURITY DEFINER que verifican is_admin():
///  • Ocultar video   → admin_moderate(…, 'hide_video')
///  • Suspender       → admin_moderate(…, 'suspend') (también oculta el video)
///  • Descartar       → admin_moderate(…, 'dismiss')
///  • Restaurar video → admin_restore_video
///  • Quitar suspensión → admin_unsuspend
class _ReportsTabState extends State<_ReportsTab> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  String _filter = 'pending';
  List<Map<String, dynamic>> _rows = [];
  final Map<String, String> _userNames = {};
  final Map<String, int> _reportsPerUser = {};
  final Set<String> _suspended = {};
  final Set<String> _busy = {};

  static const _reasonLabels = {
    'harassment': 'Acoso o comportamiento abusivo',
    'spam': 'Spam o contenido no deseado',
    'fake_profile': 'Perfil falso o suplantación',
    'inappropriate': 'Contenido inapropiado',
    'scam': 'Estafa o fraude',
    'other': 'Otro motivo',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await _sb
          .from('user_reports')
          .select('id, reported_id, reporter_id, reason, details, content_type, status, action_taken, hidden_video_url, created_at')
          .order('created_at', ascending: false)
          .limit(300);
      _rows = List<Map<String, dynamic>>.from(data);

      _reportsPerUser.clear();
      final ids = <String>{};
      for (final r in _rows) {
        final reported = r['reported_id']?.toString();
        if (reported != null) {
          ids.add(reported);
          if (r['status'] == 'pending') {
            _reportsPerUser[reported] = (_reportsPerUser[reported] ?? 0) + 1;
          }
        }
        if (r['reporter_id'] != null) ids.add(r['reporter_id'].toString());
      }
      if (ids.isNotEmpty) {
        final users = await _sb.from('accessible_user_profiles').select('id, name').inFilter('id', ids.toList());
        for (final u in (users as List)) {
          _userNames[u['id'] as String] = u['name']?.toString() ?? u['id'] as String;
        }
        final susp = await _sb.from('suspended_users').select('user_id').inFilter('user_id', ids.toList());
        _suspended
          ..clear()
          ..addAll((susp as List).map((e) => e['user_id'].toString()));
      }
      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'No se pudieron cargar las denuncias.\n\n'
            'Si es la primera vez, corré supabase/migrations/057_moderacion.sql en el SQL Editor.\n\n$e';
      });
    }
  }

  Future<void> _run(String key, Future<void> Function() action, String done) async {
    setState(() => _busy.add(key));
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<bool> _confirm(String title, String body, String cta) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MployaTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(cta),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _moderate(Map<String, dynamic> r, String action) async {
    final name = _userNames[r['reported_id']] ?? 'esta cuenta';
    if (action == 'suspend' &&
        !await _confirm('¿Suspender a $name?',
            'No va a poder usar Mploya y su video deja de verse. Lo podés revertir desde esta pestaña.',
            'Suspender')) {
      return;
    }
    if (action == 'hide_video' &&
        !await _confirm('¿Ocultar el video de $name?',
            'Deja de verse en el feed. Puede subir otro; si fue un error, lo podés restaurar.',
            'Ocultar')) {
      return;
    }
    final done = switch (action) {
      'hide_video' => 'Video ocultado',
      'suspend' => 'Cuenta suspendida',
      _ => 'Denuncia descartada',
    };
    await _run(r['id'].toString(), () async {
      await _sb.rpc('admin_moderate', params: {'p_report_id': r['id'], 'p_action': action});
    }, done);
  }

  void _restore(Map<String, dynamic> r) => _run(r['id'].toString(), () async {
        await _sb.rpc('admin_restore_video', params: {'p_report_id': r['id']});
      }, 'Video restaurado');

  void _unsuspend(Map<String, dynamic> r) => _run(r['id'].toString(), () async {
        await _sb.rpc('admin_unsuspend', params: {'p_user_id': r['reported_id']});
      }, 'Suspensión quitada');

  String _ago(String? iso) {
    final d = DateTime.tryParse(iso ?? '');
    if (d == null) return '';
    final diff = DateTime.now().difference(d.toLocal());
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    return 'hace ${diff.inDays} d';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    final pending = _rows.where((r) => r['status'] == 'pending').length;
    final visible = _filter == 'pending'
        ? _rows.where((r) => r['status'] == 'pending').toList()
        : _rows;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Denuncias',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
        const SizedBox(width: 16),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'pending', label: Text('Pendientes ($pending)')),
            ButtonSegment(value: 'all', label: Text('Todas (${_rows.length})')),
          ],
          selected: {_filter},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _filter = v.first),
        ),
        const Spacer(),
        IconButton(onPressed: _load, tooltip: 'Actualizar', icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 6),
      Text('Las tiendas piden revisar cada denuncia en menos de 24 horas.',
          style: TextStyle(fontSize: 13, color: context.textSecondary)),
      const SizedBox(height: 16),
      Expanded(
        child: visible.isEmpty
            ? _EmptyState(message: _filter == 'pending' ? 'No hay denuncias pendientes' : 'Todavía no hay denuncias')
            : ListView.separated(
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _reportCard(visible[i]),
              ),
      ),
    ]);
  }

  Widget _reportCard(Map<String, dynamic> r) {
    final id = r['id'].toString();
    final reportedId = r['reported_id']?.toString() ?? '';
    final status = r['status']?.toString() ?? 'pending';
    final action = r['action_taken']?.toString();
    final busy = _busy.contains(id);
    final isVideo = r['content_type'] == 'video';
    final count = _reportsPerUser[reportedId] ?? 0;
    final suspended = _suspended.contains(reportedId);
    final reason = _reasonLabels[r['reason']] ?? r['reason']?.toString() ?? '—';
    final details = r['details']?.toString().trim() ?? '';

    final statusText = switch (status) {
      'pending' => 'Pendiente',
      'dismissed' => 'Descartada',
      _ => switch (action) {
          'hide_video' => 'Video ocultado',
          'suspend' => 'Cuenta suspendida',
          'restored' => 'Video restaurado',
          _ => 'Resuelta',
        },
    };
    final statusColor = status == 'pending'
        ? MployaTheme.danger
        : (status == 'dismissed' ? context.textTertiary : Colors.green);

    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
              '${_userNames[reportedId] ?? reportedId}${suspended ? '  (suspendida)' : ''}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.textPrimary),
            ),
          ),
          Text(statusText, style: TextStyle(fontWeight: FontWeight.w700, color: statusColor)),
        ]),
        const SizedBox(height: 4),
        Text(
          '${isVideo ? 'Video' : 'Cuenta'}  ·  $reason  ·  ${_ago(r['created_at']?.toString())}'
          '${count > 1 ? '  ·  $count denuncias pendientes' : ''}',
          style: TextStyle(fontSize: 13, color: context.textSecondary),
        ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('“$details”', style: TextStyle(fontSize: 13, color: context.textPrimary)),
        ],
        const SizedBox(height: 4),
        Text('Denunció: ${_userNames[r['reporter_id']] ?? r['reporter_id'] ?? '—'}',
            style: TextStyle(fontSize: 12, color: context.textTertiary)),
        const SizedBox(height: 12),
        if (busy)
          const LinearProgressIndicator()
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (status == 'pending') ...[
              FilledButton.tonal(
                  onPressed: () => _moderate(r, 'hide_video'), child: const Text('Ocultar video')),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: MployaTheme.danger),
                  onPressed: () => _moderate(r, 'suspend'),
                  child: const Text('Suspender cuenta')),
              OutlinedButton(
                  onPressed: () => _moderate(r, 'dismiss'), child: const Text('Descartar')),
            ],
            if (status != 'pending' &&
                r['hidden_video_url'] != null &&
                action != 'restored')
              OutlinedButton(onPressed: () => _restore(r), child: const Text('Restaurar video')),
            if (suspended)
              OutlinedButton(onPressed: () => _unsuspend(r), child: const Text('Quitar suspensión')),
          ]),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────
class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? const Color(0xFF222222) : const Color(0xFFEDEFF2)),
      ),
      child: child,
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.inbox_outlined, size: 48, color: context.textTertiary),
        const SizedBox(height: 12),
        Text(message, style: TextStyle(color: context.textSecondary)),
      ]),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, size: 48, color: MployaTheme.danger),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: context.textSecondary)),
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Reintentar')),
        ]),
      ),
    );
  }
}

class _AccessDenied extends StatelessWidget {
  final String message;
  const _AccessDenied({required this.message});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline, size: 56, color: MployaTheme.brandAccent),
          const SizedBox(height: 16),
          Text('Panel de administración',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.textPrimary)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: context.textSecondary)),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Volver')),
        ]),
      ),
    );
  }
}
