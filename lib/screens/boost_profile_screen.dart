import 'package:flutter/cupertino.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../services/profile_view_service.dart';
import '../services/my_profile_service.dart';
import '../l10n/tr.dart';
import '../config/features.dart';
import '../services/pagos_service.dart';
import '../theme/mploya_tokens.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/candidato/cand_ui.dart' show candFormatoDe, CandFormato;

class BoostProfileScreen extends ConsumerStatefulWidget {
  /// Las empresas pagan un poco más (mayor valor: un buen candidato vale miles).
  final bool isCompany;

  const BoostProfileScreen({super.key, this.isCompany = false});

  @override
  ConsumerState<BoostProfileScreen> createState() => _BoostProfileScreenState();
}

class _BoostProfileScreenState extends ConsumerState<BoostProfileScreen> {
  int _selectedOption = 0;

  // ── Resultados del boost activo (prueba de impacto) ──
  int? _daysLeft;     // días que faltan; null = sin boost activo
  int? _boostViews;   // vistas desde que arrancó el boost; null = sin dato

  @override
  void initState() {
    super.initState();
    _loadBoostResults();
  }

  /// Carga el estado del boost activo y cuántas vistas generó. Tolera que la
  /// columna boost_started_at no exista todavía (degrada sin romper).
  Future<void> _loadBoostResults() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final row = await loadMyProfileEntitlements();
      final endsRaw = row?['boost_ends_at'];
      final ends = endsRaw != null ? DateTime.tryParse(endsRaw.toString()) : null;
      if (ends == null || !ends.isAfter(DateTime.now())) return;

      final daysLeft = ends.difference(DateTime.now()).inDays;

      // boost_started_at puede no existir aún (falta correr boost_setup.sql).
      int? views;
      try {
        final startRaw = row?['boost_started_at'];
        final start = startRaw != null ? DateTime.tryParse(startRaw.toString()) : null;
        if (start != null) {
          views = await ProfileViewService.instance.getViewCountSince(start);
        }
      } catch (_) {/* columna ausente: seguimos sin el desglose de vistas */}

      if (mounted) {
        setState(() {
          _daysLeft = daysLeft;
          _boostViews = views;
        });
      }
    } catch (e) {
      debugPrint('Boost results load: $e');
    }
  }

  /// Producto del catálogo según el plan elegido (0 Local, 1 Remoto, 2 Passport).
  String _productoBoost(int i) {
    const base = ['boost_local', 'boost_remoto', 'boost_passport'];
    final k = base[i.clamp(0, 2)];
    return widget.isCompany ? '${k}_empresa' : k;
  }

  /// Precio para mostrar (el que se cobra sale del catálogo en el servidor).
  String _precioBoost(int i) {
    const cand = ['US\$2,99', 'US\$4,99', 'US\$8,99'];
    const emp = ['US\$3,99', 'US\$6,99', 'US\$11,99'];
    return (widget.isCompany ? emp : cand)[i.clamp(0, 2)];
  }

  bool _pagando = false;

  Future<void> _comprar(int i) async {
    if (!kPagosActivos) return _processPayment();
    if (_pagando) return;
    setState(() => _pagando = true);
    final error = await PagosService.instance.comprar(_productoBoost(i));
    if (!mounted) return;
    setState(() => _pagando = false);
    if (error == null) return;
    await showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('No se abrió el pago')),
        content: Text(error),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  void _processPayment() {
    showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(tr('Próximamente')),
        content: Text(
          tr('Los Boosts estarán disponibles cuando podamos validar la compra y la activación de forma segura.'),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  /// Tarjeta que muestra el impacto del boost activo: vistas generadas + días
  /// restantes. Es la "prueba de que funcionó" que impulsa la recompra.
  Widget _buildBoostResultsCard(BuildContext context) {
    final daysLeft = _daysLeft ?? 0;
    final views = _boostViews;
    final daysText = daysLeft <= 0
        ? tr('Termina hoy')
        : (daysLeft == 1 ? tr('Termina mañana') : tr('Termina en {1} días', {'1': daysLeft}));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF9500), Color(0xFF1F5ED9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(color: Color(0x33FF9500), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.flame_fill, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(
                tr('Boost activo'),
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                daysText,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (views != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$views',
                  style: const TextStyle(
      fontFamily: 'Tinos',color: Colors.white, fontSize: 36, fontWeight: FontWeight.w400, height: 1),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    views == 1 ? tr('vista desde que lo activaste') : tr('vistas desde que lo activaste'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.95), fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              views == 0
                  ? tr('Tu perfil ya está destacado — las vistas empiezan a llegar.')
                  : tr('Tu perfil destacado ya está generando visitas. ¡Seguí así!'),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, height: 1.3),
            ),
          ] else
            Text(
              tr('Tu perfil está destacado en el feed. Renová antes de que termine para no perder visibilidad.'),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 14, height: 1.35),
            ),
        ],
      ),
    );
  }

  // ── Compu del candidato (muestra aprobada 26/11/2026) ───────────────────

  late final Future<Map<String, dynamic>?> _yo = loadMyProfile();

  List<(String, Color, Color, String, String, String, List<String>, String, bool)> get _planesBoost {
    final planes = <(String, Color, Color, String, String, String, List<String>, String, bool)>[
      (
        '📍', const Color(0xFF3E8EE8), const Color(0x4DFFFFFF), tr('Boost Local'), tr('1 semana'),
        tr('Destacate en tu ciudad. Ideal para trabajos presenciales.'),
        [tr('Arriba en el feed de tu ciudad'), tr('Insignia de destacado')],
        tr('Elegir Local'), false,
      ),
      (
        '🏠', const Color(0xFF7FE0B6), const Color(0x59FFFFFF), tr('Boost Remoto'), tr('2 semanas'),
        tr('Alcance nacional para trabajos remotos u oficinas de IT.'),
        [tr('Arriba en el feed de todo el país'), tr('Insignia de destacado'), tr('Te mostramos cuántas vistas sumaste')],
        tr('Elegir Remoto'), true,
      ),
      (
        '🌎', const Color(0xFFB9A7FF), const Color(0x59FFFFFF), tr('Boost Passport'), tr('1 mes'),
        tr('Alcance global. Te ven empresas de cualquier país.'),
        [tr('Arriba en el feed de todos los países'), tr('Insignia de destacado'), tr('Te mostramos cuántas vistas sumaste')],
        tr('Elegir Passport'), false,
      ),
    ];
    return planes;
  }

  // ── Celular (boceto 46, aprobado 26/11/2026) ────────────────────────────
  Widget _deskMovil(BuildContext context) {
    final planes = _planesBoost;
    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: tr('Volver'),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: cpInk, width: 1.5),
                        ),
                        child: const Icon(CupertinoIcons.chevron_back,
                            size: 17, color: cpInk),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    tr('Boost'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cpInk,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: cpTarjeta(poster: true, color: cpAmarillo),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🚀', style: TextStyle(fontSize: 30)),
                        const SizedBox(height: 6),
                        Text(
                          tr('Aparecé primero ante las empresas'),
                          style: const TextStyle(
                            fontFamily: MpTokens.serif,
                            fontSize: 30,
                            height: 1.04,
                            letterSpacing: -0.5,
                            color: cpInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('Con Boost aparecés primero cuando las empresas buscan talento.'),
                          style: const TextStyle(
                              fontSize: 14, height: 1.4, color: Color(0xFF3A2A00)),
                        ),
                      ],
                    ),
                  ),
                  if (_daysLeft != null) ...[
                    const SizedBox(height: 16),
                    _buildBoostResultsCard(context),
                  ],
                  const SizedBox(height: 22),
                  Text(
                    tr('Elegí tu Boost'),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 24,
                      letterSpacing: -0.4,
                      color: cpInk,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final pl in planes) ...[
                    IntrinsicHeight(child: _deskPlan(pl)),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    tr('Los Boosts se activan cuando habilitemos los pagos en Mploya. Te avisamos apenas estén.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: cpTexto2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _desk(BuildContext context) {
    final planes = _planesBoost;

    return CandPaginaCompu(
      titulo: tr('Boost'),
      anchoMax: 1304,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _deskHero(),
          if (_daysLeft != null) ...[
            const SizedBox(height: 24),
            _buildBoostResultsCard(context),
          ],
          const SizedBox(height: 36),
          Text(
            tr('Elegí tu Boost'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 34,
              letterSpacing: -0.6,
              color: cpInk,
            ),
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < planes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 20),
                  Expanded(child: _deskPlan(planes[i])),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            tr('Los Boosts se activan cuando habilitemos los pagos en Mploya. Te avisamos apenas estén.'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: cpTexto2),
          ),
        ],
      ),
    );
  }

  Widget _deskHero() {
    Widget paso(String n, String t) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cpInk, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: cpInk,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  n,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 16,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                t,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: cpInk,
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 36),
      decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 30),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cpInk,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '🚀 ${tr('Boost tu perfil')}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  tr('Que las empresas te vean primero'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 52,
                    height: 1.02,
                    letterSpacing: -1.2,
                    color: cpInk,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Text(
                    tr('Durante unos días tu perfil aparece arriba de todo cuando las empresas buscan talento.'),
                    style: const TextStyle(
                        fontSize: 17, height: 1.5, color: Color(0xFF3A2A00)),
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    paso('1', tr('Elegí hasta dónde')),
                    paso('2', tr('Aparecés primero')),
                    paso('3', tr('Mirá las vistas que sumaste')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 32),
          SizedBox(
            width: 390,
            child: Transform.rotate(
              angle: 0.035,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: cpTarjeta(poster: true, radio: 22),
                child: FutureBuilder<Map<String, dynamic>?>(
                  future: _yo,
                  builder: (context, snap) {
                    final nombre = snap.data?['name']?.toString() ?? '';
                    final headline = snap.data?['headline']?.toString() ?? '';
                    final ini = nombre
                        .trim()
                        .split(RegExp(r'\s+'))
                        .where((s) => s.isNotEmpty)
                        .take(2)
                        .map((s) => s[0].toUpperCase())
                        .join();
                    Widget fantasma() => Padding(
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFEDEEF1),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                      width: 110,
                                      height: 10,
                                      decoration: BoxDecoration(
                                          color: const Color(0xFFE3E5E9),
                                          borderRadius:
                                              BorderRadius.circular(5))),
                                  const SizedBox(height: 7),
                                  Container(
                                      width: 70,
                                      height: 8,
                                      decoration: BoxDecoration(
                                          color: const Color(0xFFEDEEF1),
                                          borderRadius:
                                              BorderRadius.circular(4))),
                                ],
                              ),
                            ],
                          ),
                        );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
                          child: Text(
                            tr('Así te ven las empresas'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cpTexto2,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4D6),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cpInk, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F0FF),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: cpInk, width: 1.5),
                                ),
                                child: Text(
                                  ini.isEmpty ? '·' : ini,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: cpInk,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      nombre.isEmpty ? tr('Vos') : nombre,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: cpInk,
                                      ),
                                    ),
                                    if (headline.trim().isNotEmpty)
                                      Text(
                                        headline,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12.5, color: cpTexto2),
                                      ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: cpInk,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '★ ${tr('Destacado')}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: cpAmarillo,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        fantasma(),
                        fantasma(),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deskPlan(
    (String, Color, Color, String, String, String, List<String>, String, bool) p,
  ) {
    final destacado = p.$9;
    return Container(
      decoration: cpTarjeta(poster: destacado, radio: 24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 170,
            color: p.$2,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  right: 10,
                  bottom: -40,
                  child: Transform.rotate(
                    angle: 0.25,
                    child: Container(
                      width: 70,
                      height: 120,
                      decoration: BoxDecoration(
                        color: p.$3,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                Positioned(left: 20, top: 20, child: cpIcono(p.$1, tam: 54)),
                Positioned(
                  right: 18,
                  top: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFFFF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          p.$5,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                      ),
                      if (destacado) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: cpInk,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tr('Recomendado'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 22,
                  child: Text(
                    p.$4,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 34,
                      letterSpacing: -0.6,
                      color: cpInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    p.$6,
                    style: const TextStyle(
                        fontSize: 15, height: 1.45, color: cpTexto2),
                  ),
                  const SizedBox(height: 18),
                  for (final b in p.$7)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: const BoxDecoration(
                        border: Border(
                            top: BorderSide(color: Color(0xFFEDEEF1))),
                      ),
                      child: Text(
                        '✓ $b',
                        style: const TextStyle(fontSize: 14.5, color: cpInk),
                      ),
                    ),
                  const Spacer(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        tr('Precio'),
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 26,
                          color: cpInk,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE7FF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          kPagosActivos
                              ? _precioBoost(_planesBoost.indexWhere((x) => x.$4 == p.$4))
                              : tr('Próximamente'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF6D28D9),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  cpPildora(
                      '${p.$8} →',
                      () => _comprar(
                          _planesBoost.indexWhere((x) => x.$4 == p.$4)),
                      lleno: destacado,
                      alto: 50,
                      cargando: _pagando),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isCompany) {
      return candFormatoDe(context) == CandFormato.desktop
          ? _desk(context)
          : _deskMovil(context);
    }
    // userAsync available via ref.watch(currentUserProvider) for future use
    
    // Tiers Fase 10: Local / Remote / Passport.
    // Las empresas pagan un poco más (~+33%) por mayor valor de contratación.
    final bool isCompany = widget.isCompany;
    final List<Map<String, dynamic>> options = [
      {
        'title': tr('Boost Local'),
        'price': isCompany ? r'$3.99' : r'$2.99',
        'duration': tr('1 semana'),
        'desc': isCompany
            ? tr('Destacá tu empresa ante candidatos de tu ciudad. Ideal para búsquedas presenciales.')
            : tr('Destacate en tu ciudad. Ideal para trabajos presenciales.'),
        'gradient': const [Color(0xFF007AFF), Color(0xFF0055B3)],
        'icon': CupertinoIcons.location_solid,
      },
      {
        'title': tr('Boost Remoto'),
        'price': isCompany ? r'$6.99' : r'$4.99',
        'duration': tr('2 semanas'),
        'desc': isCompany
            ? tr('Alcance nacional para atraer talento remoto o de IT.')
            : tr('Alcance nacional para oportunidades de trabajo remoto u oficinas de IT.'),
        'gradient': const [Color(0xFFFF9500), Color(0xFFCC7700)],
        'icon': CupertinoIcons.house_fill,
      },
      {
        'title': 'Passport',
        'price': isCompany ? r'$11.99' : r'$8.99',
        'duration': tr('1 mes'),
        'desc': isCompany
            ? tr('Visibilidad global VIP. Atraé candidatos de primer nivel de todo el mundo.')
            : tr('Alcance global VIP. 10 veces más visibilidad ante candidatos de primer nivel.'),
        'gradient': const [Color(0xFFDAA520), Color(0xFFB8860B)],
        'icon': CupertinoIcons.globe,
      }
    ];

    return CupertinoPageScaffold(
      backgroundColor: context.isDark ? NexTheme.darkBg : Colors.white,
      navigationBar: CupertinoNavigationBar(
        middle: Text(
          tr('Destacar perfil'),
          style: TextStyle(fontWeight: FontWeight.bold, color: context.textPrimary),
        ),
        backgroundColor: context.isDark ? NexTheme.darkBg : Colors.white,
        border: null,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFF5E5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(CupertinoIcons.flame_fill, color: Color(0xFFFF9500), size: 40),
              ),
              const SizedBox(height: 24),
              Text(
                isCompany ? tr('Multiplicá tus postulantes') : tr('Multiplicá tus entrevistas'),
                textAlign: TextAlign.center,
                style: TextStyle(
      fontFamily: 'Tinos',
                  fontSize: 28,
                  fontWeight: FontWeight.w400,
                  color: context.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isCompany
                    ? tr('Destacá tu empresa en el feed de los candidatos por tiempo limitado y recibí más postulaciones.')
                    : tr('Destacá tu perfil en el feed de las empresas por tiempo limitado y recibí ofertas urgentes.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: context.textSecondary,
                  height: 1.4,
                ),
              ),
              // ── Tarjeta de resultados: prueba de impacto del boost activo ──
              if (_daysLeft != null) ...[
                const SizedBox(height: 28),
                _buildBoostResultsCard(context),
              ],

              const SizedBox(height: 40),

              // Opciones
              ...List.generate(options.length, (index) {
                final opt = options[index];
                final isSelected = _selectedOption == index;
                
                return GestureDetector(
                  onTap: () => setState(() => _selectedOption = index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (context.isDark ? NexTheme.darkSurface : const Color(0xFFF2F2F7))
                          : context.cardColor,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isSelected ? MployaTheme.brandAccent : context.dividerColor,
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: isSelected
                          ? [const BoxShadow(color: Color(0x1A34C759), blurRadius: 16, offset: Offset(0, 4))]
                          : [],
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: opt['gradient'] as List<Color>,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(opt['icon'] as IconData, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                opt['title'] as String,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                opt['desc'] as String,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: context.textSecondary,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              opt['price'] as String,
                              style: TextStyle(
      fontFamily: 'Tinos',
                                fontSize: 24,
                                fontWeight: FontWeight.w400,
                                color: context.textPrimary,
                              ),
                            ),
                            Text(
                              opt['duration'] as String,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: MployaTheme.brandAccent,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),

              const SizedBox(height: 40),
              
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => _comprar(_selectedOption),
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: MployaTheme.brandAccent,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(color: Color(0x4034C759), blurRadius: 16, offset: Offset(0, 8))
                    ],
                  ),
                  child: Center(
                    child: Text(
                      kPagosActivos
                          ? '${tr('Activar')} · ${_precioBoost(_selectedOption)}'
                          : tr('Próximamente'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                kPagosActivos
                    ? tr('Pago único, sin renovación automática. Tarjeta, transferencia o efectivo, según tu país.')
                    : tr('El cargo se hace a tu cuenta de Apple ID / Google Play. Podés cancelar cuando quieras desde los ajustes de tu teléfono.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
