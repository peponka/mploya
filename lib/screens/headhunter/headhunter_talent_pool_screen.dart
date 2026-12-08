import 'package:flutter/cupertino.dart';
import '../../widgets/ds/mp_nav.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../utils/headhunter_candidate_privacy.dart';
import '../../utils/user_columns.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../profile_screen.dart';
import '../empresa/empresa_confidenciales_screen.dart';
import 'headhunter_trabajo_screen.dart' show hhTalentoPestanaNotifier;
import '../../l10n/tr.dart';
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Talent Pool de Headhunter.
///
/// Migrada al sistema de diseño (18/8/2026), 3ª pantalla — mismo patrón de
/// `headhunter_dashboard_screen.dart` / `headhunter_pipeline_screen.dart`.
///
/// SIN mockup 1:1, mismo motivo que Pipeline: `Headhunter_Talent_Pool.png`
/// describe una base de talento propia con categorías por skill, 5 stat
/// tiles agregados, match IA y video-thumbnails por candidato — nada de
/// eso existe. El dato real sale de `get_explore_pins` (candidatos
/// públicos cerca de una ubicación fija): nombre, headline, avatar,
/// distancia. Se migró el patrón de tarjeta, no la composición del
/// mockup:
///
///   · Buscador          → `CupertinoSearchTextField` sin cambios (widget
///     nativo, sin color hardcodeado que migrar).
///   · Tarjeta de talento → [MpListRow], leading [MpAvatar], `trailingText`
///     con la distancia (reemplaza el chevron+distancia manual: mostrar
///     ambos requeriría `trailing` custom, y la distancia sola ya
///     transmite lo mismo con menos ruido).
///   · Estado vacío       → mismo patrón compacto de Dashboard/Pipeline
///     ([MpCard] + [MpIconTile] circular + texto).
class HeadhunterTalentPoolScreen extends StatefulWidget {
  const HeadhunterTalentPoolScreen({super.key, this.previewRows});

  final List<Map<String, dynamic>>? previewRows;

  @override
  State<HeadhunterTalentPoolScreen> createState() =>
      _HeadhunterTalentPoolScreenState();
}

class _HeadhunterTalentPoolScreenState
    extends State<HeadhunterTalentPoolScreen> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _error = false;
  String _query = '';
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    final preview = widget.previewRows;
    if (preview != null) {
      _rows = _safeRows(preview);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _safeRows(List<Map<String, dynamic>> rows) {
    return rows
        .where((row) {
          final type = (row['pin_type'] ?? row['account_type'] ?? 'candidato')
              .toString();
          return type != 'empresa' &&
              type != 'headhunter' &&
              !isConfidentialAccountType(type);
        })
        .toList(growable: false);
  }

  Future<void> _load() async {
    try {
      final result = await Supabase.instance.client.rpc(
        'get_explore_pins',
        params: {'p_lat': -25.2867, 'p_lng': -57.3333, 'p_radius_km': 500.0},
      );
      if (!mounted) return;
      setState(() {
        _rows = _safeRows(List<Map<String, dynamic>>.from(result ?? const []));
        _loading = false;
      });
    } catch (error) {
      debugPrint('Headhunter talent pool: $error');
      if (!mounted) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _visibleRows {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _rows;
    return _rows.where((row) {
      final name = (row['pin_name'] ?? row['name'] ?? '')
          .toString()
          .toLowerCase();
      final headline = (row['pin_headline'] ?? row['headline'] ?? '')
          .toString()
          .toLowerCase();
      return name.contains(query) || headline.contains(query);
    }).toList();
  }

  Future<void> _openProfile(Map<String, dynamic> row) async {
    final id = (row['pin_id'] ?? row['id'])?.toString() ?? '';
    if (id.isEmpty) return;
    NexUser? candidate;
    if (widget.previewRows != null) {
      candidate = NexUser.fromJson({
        'id': id,
        'name': row['pin_name'] ?? row['name'] ?? tr('Talento'),
        'headline': row['pin_headline'] ?? row['headline'] ?? '',
        'avatar_url': row['avatar_url'],
        'account_type': row['pin_type'] ?? row['account_type'] ?? 'candidato',
      });
    } else {
      final data = await Supabase.instance.client
          .from('accessible_user_profiles')
          .select(kUserColumns)
          .eq('id', id)
          .maybeSingle();
      if (data != null) candidate = NexUser.fromJson(data);
    }
    if (candidate == null || !mounted) return;
    final visible = protectCandidateForHeadhunter(candidate, 'headhunter');
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) =>
            ProfileScreen(user: visible, viewerAccountType: 'headhunter'),
      ),
    );
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  Widget _desk() {
    final filas = _visibleRows;
    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: MpTokens.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(right: -20, top: -40, child: hhCarta(cpVerde, 0.24, w: 200, h: 240)),
                Positioned(right: 150, top: 60, child: hhCarta(cpAmarillo, -0.16, w: 150, h: 190)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(40, 34, 40, 34),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Talento'),
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 41.5,
                          height: 1,
                          letterSpacing: -1,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('Talento público de Mploya. Mirá su perfil y su video antes de contactarlo.'),
                        style: const TextStyle(fontSize: 16.5, color: Color(0xE6FFFFFF)),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: 660,
                        child: hhBuscador(
                          controller: _searchController,
                          placeholder: tr('Buscar por nombre o especialidad'),
                          onChanged: (v) => setState(() => _query = v),
                          alto: 56,
                          sombraAzul: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              hhChip('🔒 ${tr('Privacidad')}', const Color(0xFFEDE7FF),
                  const Color(0xFF5B21B6)),
              const SizedBox(width: 10),
              Text(
                tr('Los confidenciales están en su propia lista.'),
                style: const TextStyle(fontSize: 14, color: cpTexto2),
              ),
              const SizedBox(width: 10),
              _linkConfidenciales(14),
              const Spacer(),
              if (!_loading && !_error)
                Text(
                  tr(filas.length == 1 ? '1 persona' : '{1} personas',
                      {'1': filas.length}),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: cpInk),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error || filas.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              decoration: cpTarjeta(),
              child: Column(
                children: [
                  cpIcono(_error ? '⚠️' : '👥', tam: 60, fondo: const Color(0xFFE8F0FF)),
                  const SizedBox(height: 14),
                  Text(
                    _error
                        ? tr('No pudimos cargar el talento')
                        : (_query.isEmpty
                            ? tr('No hay talento público en esta zona')
                            : tr('No encontramos coincidencias')),
                    style: const TextStyle(
                        fontFamily: MpTokens.serif, fontSize: 24, color: cpInk),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _error
                        ? tr('Revisá tu conexión y probá de nuevo.')
                        : tr('Probá con otra búsqueda.'),
                    style: const TextStyle(fontSize: 15, color: cpTexto2),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(builder: (context, c) {
              const gap = 18.0;
              final w = (c.maxWidth - gap * 3) / 4;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < filas.length; i++)
                    SizedBox(width: w, child: _deskPersona(filas[i], i)),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _deskPersona(Map<String, dynamic> row, int i, {bool compacto = false}) {
    final name = (row['pin_name'] ?? row['name'] ?? tr('Talento')).toString();
    final headline = (row['pin_headline'] ?? row['headline'] ?? '').toString();
    final avatar = row['avatar_url']?.toString() ?? '';
    final distance = row['distance_km'] as num?;
    final ciudad = (row['city'] ?? '').toString().trim();
    return Container(
      decoration: cpTarjeta(radio: 22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: compacto ? 92 : 124,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: compacto ? 64 : 92,
                  child: Container(
                    color: hhPoster[i % hhPoster.length],
                    alignment: Alignment.topRight,
                    padding: EdgeInsets.all(compacto ? 8 : 12),
                    child: distance == null
                        ? null
                        : hhChip(
                            compacto
                                ? '📍 ${distance.round()} km'
                                : '📍 ${tr('a {1} km de Asunción', {'1': distance.round()})}',
                            const Color(0xEBFFFFFF),
                            cpInk),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: hhAvatar(name,
                      foto: avatar,
                      tam: compacto ? 52 : 68,
                      fondo: hhSuaves[i % hhSuaves.length]),
                ),
              ],
            ),
          ),
          Padding(
            padding: compacto
                ? const EdgeInsets.fromLTRB(12, 8, 12, 12)
                : const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: compacto ? 18 : 25,
                        height: 1.05,
                        color: cpInk)),
                Text(
                  [if (headline.isNotEmpty) headline, if (ciudad.isNotEmpty) ciudad]
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: compacto ? 12 : 13.5,
                      color: const Color(0xFF6B7585)),
                ),
                SizedBox(height: compacto ? 10 : 14),
                cpPildora(
                    compacto ? tr('Ver perfil') : '${tr('Ver perfil y video')} →',
                    () => _openProfile(row),
                    alto: compacto ? 36 : 42),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Lleva a la lista de confidenciales (identidad oculta hasta desbloquear).
  /// Antes el aviso decía que no aparecían acá pero no decía dónde estaban.
  Widget _linkConfidenciales(double tam) => GestureDetector(
        // Dentro de "Talento" cambia a la pestaña Confidenciales; si esta
        // pantalla se abrió suelta, abre la lista aparte.
        onTap: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).push(CupertinoPageRoute<void>(
                builder: (_) => const EmpresaConfidencialesScreen()));
          } else {
            hhTalentoPestanaNotifier.value = 1;
          }
        },
        child: Text(
          '${tr('Ver confidenciales')} →',
          style: TextStyle(
              fontSize: tam,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF5B21B6)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (MpShellScope.isDesktop(context)) return _desk();
    return _movil();
  }

  // ── Celular (boceto 49, aprobado 26/11/2026) ────────────────────────────
  Widget _movil() {
    final filas = _visibleRows;
    final abajo = MpBottomNav.totalHeight(context) + 16;
    return ColoredBox(
      color: cpFondo,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            18, MediaQuery.paddingOf(context).top + 8, 18, abajo),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MpTokens.primary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Talento'),
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 27.5,
                        height: 1,
                        color: Color(0xFFFFFFFF))),
                const SizedBox(height: 4),
                Text(tr('Talento público de Mploya.'),
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xE6FFFFFF))),
                const SizedBox(height: 12),
                hhBuscador(
                  controller: _searchController,
                  placeholder: tr('Nombre o especialidad'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              hhChip('🔒 ${tr('Privacidad')}', const Color(0xFFEDE7FF),
                  const Color(0xFF5B21B6)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('Los confidenciales están en su propia lista.'),
                    style: const TextStyle(fontSize: 11.5, color: cpTexto2)),
              ),
              _linkConfidenciales(12),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error || filas.isEmpty)
            Container(
              padding: const EdgeInsets.all(22),
              decoration: cpTarjeta(),
              child: Column(
                children: [
                  cpIcono(_error ? '⚠️' : '👥',
                      tam: 50, fondo: const Color(0xFFE8F0FF)),
                  const SizedBox(height: 10),
                  Text(
                    _error
                        ? tr('No pudimos cargar el talento')
                        : (_query.isEmpty
                            ? tr('No hay talento público en esta zona')
                            : tr('No encontramos coincidencias')),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontFamily: MpTokens.serif, fontSize: 19, color: cpInk),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(builder: (context, c) {
              const gap = 10.0;
              final w = (c.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < filas.length; i++)
                    SizedBox(
                        width: w,
                        child: _deskPersona(filas[i], i, compacto: true)),
                ],
              );
            }),
        ],
      ),
    );
  }

  // Versión anterior de celular (se deja por si hay que volver atrás).
  // ignore: unused_element
  Widget _movilAnterior(BuildContext context) {
    final rows = _visibleRows;
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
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
                MpTokens.space12,
              ),
              child: CupertinoSearchTextField(
                controller: _searchController,
                placeholder: tr('Buscar por nombre o especialidad'),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CupertinoActivityIndicator())
                  : _error
                  ? _empty(
                      CupertinoIcons.exclamationmark_triangle,
                      tr('No pudimos cargar el talento'),
                      tr('Revisá tu conexión y probá de nuevo.'),
                    )
                  : rows.isEmpty
                  ? _empty(
                      CupertinoIcons.person_3,
                      _query.isEmpty
                          ? tr('No hay talento público en esta zona')
                          : tr('No encontramos coincidencias'),
                      _query.isEmpty
                          ? tr('Los perfiles confidenciales no aparecen en este listado.')
                          : tr('Probá con otra búsqueda.'),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        MpTokens.screenPadding,
                        0,
                        MpTokens.screenPadding,
                        MpTokens.space32,
                      ),
                      children: [
                        MpRowGroup(
                          rows: [for (final row in rows) _talentRow(row)],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final s = context.mp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Talento'), style: MpTokens.h2.copyWith(color: s.text, fontSize: 24)),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('Talento público disponible en Mploya'),
          style: MpTokens.body.copyWith(color: s.textSecondary),
        ),
      ],
    );
  }

  Widget _talentRow(Map<String, dynamic> row) {
    final name = (row['pin_name'] ?? row['name'] ?? tr('Talento')).toString();
    final headline = (row['pin_headline'] ?? row['headline'] ?? '').toString();
    final avatar = row['avatar_url']?.toString() ?? '';
    final distance = row['distance_km'] as num?;

    return MpListRow(
      leading: MpAvatar(
        image: avatar.isEmpty ? null : NetworkImage(avatar),
        name: name,
        size: 50,
      ),
      title: name,
      subtitle: headline.trim().isEmpty ? null : headline,
      trailingText: distance == null
          ? null
          : '${distance.toDouble().toStringAsFixed(1)} km',
      onTap: () => _openProfile(row),
    );
  }

  Widget _empty(IconData icon, String title, String body) {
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
              MpIconTile(icon: icon, color: s.textTertiary, size: 44, circular: true),
              const SizedBox(height: MpTokens.space12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: MpTokens.title.copyWith(color: s.text),
              ),
              const SizedBox(height: MpTokens.space4),
              Text(
                body,
                textAlign: TextAlign.center,
                style: MpTokens.caption.copyWith(color: s.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
