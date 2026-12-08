import 'package:flutter/cupertino.dart';
import '../../services/cerrar_sesion.dart';
import '../../widgets/ds/mp_nav.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../jobs_screen.dart';
import '../messaging_screen.dart';
import '../saved_profiles_screen.dart';
import 'headhunter_interviews_screen.dart';
import 'headhunter_publish_job_screen.dart';
import 'headhunter_talent_pool_screen.dart';
import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/headhunter/hh_desk_ui.dart';
import 'headhunter_analytics_data.dart';
import 'headhunter_analytics_screen.dart';
import 'headhunter_edit_profile_screen.dart';
import 'headhunter_plan_screen.dart';
import 'headhunter_settings_screen.dart';
import 'headhunter_video_pitch_screen.dart';
import '../empresa/empresa_confidenciales_screen.dart';
import '../empresa/empresa_creditos_screen.dart';

/// Herramientas de Headhunter.
///
/// Migrada al sistema de diseño (18/8/2026), 10ª y última pantalla de
/// este rediseño — mismo patrón de `headhunter_dashboard_screen.dart`.
///
/// SIN mockup dedicado (accesos directos genéricos, sin composición
/// propia en FINAL_SCREENS). Patrón:
///
///   · Accesos rápidos (2 arriba) → [MpCard] + [MpIconTile] + label,
///     reemplazando el `Container` a mano.
///   · Grupos de herramientas → [MpRowGroup] de [MpListRow] (`leading`:
///     [MpIconTile], `subtitle`, chevron por defecto).
///   · Aviso de alcance ("IA, clientes, evaluaciones y plantillas...")
///     sin cambios de fondo, solo tokenizado.
class HeadhunterToolsScreen extends StatelessWidget {
  const HeadhunterToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Compu: columnas. Celular: una columna (boceto 50).
    return _HhHerramientasDesk(movil: !MpShellScope.isDesktop(context));
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: Builder(
        builder: (context) {
          final s = context.mp;
          return CupertinoPageScaffold(
            backgroundColor: s.bg,
            navigationBar: CupertinoNavigationBar(
              middle: Text(tr('Mis herramientas')),
              backgroundColor: s.card,
              border: null,
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space20,
                  MpTokens.screenPadding,
                  MpTokens.space40,
                ),
                children: [
                  Text(tr('Gestioná tu reclutamiento'), style: MpTokens.h1.copyWith(color: s.text)),
                  const SizedBox(height: MpTokens.space4),
                  Text(
                    tr('Accesos directos a las funciones de tu cuenta'),
                    style: MpTokens.body.copyWith(color: s.textSecondary),
                  ),
                  const SizedBox(height: MpTokens.space24),
                  Row(
                    children: [
                      Expanded(
                        child: _quick(
                          context,
                          CupertinoIcons.calendar,
                          tr('Entrevistas'),
                          MpTokens.catOrange,
                          const HeadhunterInterviewsScreen(),
                        ),
                      ),
                      const SizedBox(width: MpTokens.space12),
                      Expanded(
                        child: _quick(
                          context,
                          CupertinoIcons.bookmark_fill,
                          tr('Guardados'),
                          MpTokens.success,
                          const SavedProfilesScreen(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space24),
                  MpSectionHeader(title: tr('Talento y búsquedas')),
                  const SizedBox(height: MpTokens.space12),
                  MpRowGroup(
                    rows: [
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.person_2_fill, color: MpTokens.primary),
                        title: tr('Talento'),
                        subtitle: tr('Talento público disponible'),
                        onTap: () => _push(context, const HeadhunterTalentPoolScreen()),
                      ),
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.briefcase_fill, color: MpTokens.catBlue),
                        title: tr('Mis vacantes'),
                        subtitle: tr('Posiciones publicadas desde tu cuenta'),
                        onTap: () => _push(context, const JobsScreen()),
                      ),
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.add_circled_solid, color: MpTokens.catPurple),
                        title: tr('Publicar vacante'),
                        subtitle: tr('Creá un puesto nuevo'),
                        onTap: () => _push(context, const HeadhunterPublishJobScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space24),
                  MpSectionHeader(title: tr('Comunicación')),
                  const SizedBox(height: MpTokens.space12),
                  MpRowGroup(
                    rows: [
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.chat_bubble_2_fill, color: MpTokens.catGreen),
                        title: tr('Mensajes'),
                        subtitle: tr('Conversaciones activas'),
                        onTap: () => _push(context, const MessagingScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space20),
                  Text(
                    tr('Más herramientas van a estar disponibles pronto.'),
                    textAlign: TextAlign.center,
                    style: MpTokens.caption.copyWith(color: s.textTertiary, height: 1.4),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _quick(BuildContext context, IconData icon, String label, Color color, Widget target) => MpCard(
    onTap: () => _push(context, target),
    padding: const EdgeInsets.all(MpTokens.space12),
    child: SizedBox(
      height: 88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MpIconTile(icon: icon, color: color, size: 36),
          const Spacer(),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MpTokens.bodyStrong.copyWith(color: context.mp.text),
          ),
        ],
      ),
    ),
  );

  void _push(BuildContext context, Widget target) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => target));
  }
}

// ── Compu (muestra aprobada 26/11/2026) ──────────────────────────────────────

class _HhHerramientasDesk extends StatefulWidget {
  const _HhHerramientasDesk({this.movil = false});
  final bool movil;

  @override
  State<_HhHerramientasDesk> createState() => _HhHerramientasDeskState();
}

class _HhHerramientasDeskState extends State<_HhHerramientasDesk> {
  final _buscador = TextEditingController();
  String _q = '';
  double? _cobrado;
  double? _pendiente;

  @override
  void initState() {
    super.initState();
    loadHeadhunterAnalytics().then((a) {
      if (!mounted) return;
      setState(() {
        _cobrado = a.comisionesCobradas;
        _pendiente = a.pendienteDeCobro;
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  void _ir(Widget w) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => w));

  void _tab(int i) => requestEmpresaTabNotifier.value = i;

  String _usd(double v) {
    final e = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < e.length; i++) {
      if (i > 0 && (e.length - i) % 3 == 0) b.write('.');
      b.write(e[i]);
    }
    return 'US\$$b';
  }

  static String _plano(String s) {
    const de = 'áéíóúüñ';
    const a = 'aeiouun';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = de.indexOf(ch);
      b.write(i >= 0 ? a[i] : ch);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final grupos = <(String, String, Color, Color, List<(String, String, String, VoidCallback)>)>[
      (tr('Talento y búsquedas'), tr('Encontrá a la persona indicada'),
          const Color(0xFFFFF4D6), const Color(0xFF7A4B00), [
        ('➕', tr('Publicar búsqueda'), tr('Creá un puesto nuevo'),
            () => _ir(const HeadhunterPublishJobScreen())),
        ('💼', tr('Mis búsquedas'), tr('Lo que publicaste desde tu cuenta'), () => _tab(6)),
        ('👥', tr('Talento'), tr('Talento público disponible'), () => _tab(2)),
        ('🔖', tr('Guardados'), tr('Perfiles que marcaste'),
            () => _ir(const SavedProfilesScreen())),
        // Mismo catálogo y mismo cobro que la empresa: la base ya permite al
        // headhunter desbloquear confidenciales con sus propios créditos.
        ('🔒', tr('Talento confidencial'), tr('Desbloqueá perfiles con créditos'),
            () => _ir(const EmpresaConfidencialesScreen())),
        ('🪙', tr('Créditos'), tr('Tu saldo y a quién desbloqueaste'),
            () => _ir(const EmpresaCreditosScreen())),
      ]),
      (tr('Comunicación'), tr('Hablá con candidatos y clientes'),
          const Color(0xFFE8F0FF), MpTokens.primary, [
        ('💬', tr('Mensajes'), tr('Conversaciones activas'), () => _tab(5)),
        ('🏢', tr('Clientes'), tr('Las empresas para las que buscás'), () => _tab(1)),
        ('📅', tr('Entrevistas'), tr('Tu agenda de entrevistas'),
            () => _ir(const HeadhunterInterviewsScreen())),
      ]),
      (tr('Resultados'), tr('Medí tu trabajo'), const Color(0xFFDDF6EA),
          const Color(0xFF0F7A4F), [
        ('📊', tr('Colocaciones y métricas'), tr('Fees, cobrado y pendiente'),
            () => _ir(const HeadhunterAnalyticsScreen())),
        ('🏢', tr('Rendimiento por cliente'), tr('Colocaciones de cada empresa'),
            () => _ir(const HeadhunterAnalyticsScreen())),
      ]),
      (tr('Tu cuenta'), tr('Plan y perfil'), const Color(0xFFEDE7FF),
          const Color(0xFF5B21B6), [
        ('⭐', tr('Mi plan'), '${tr('Plan Headhunter')} · $kPrecioPlanHeadhunter/${tr('mes')}',
            () => _ir(const HeadhunterPlanScreen())),
        ('🎥', tr('Video de presentación'), tr('Tu carta de presentación'),
            () => _ir(const HeadhunterVideoPitchScreen())),
        ('✎', tr('Editar perfil'), tr('Consultora, especialidad y más'),
            () => _ir(const HeadhunterEditProfileScreen())),
      ]),
    ];
    final q = _plano(_q.trim());
    final visibles = [
      for (final g in grupos)
        (
          g.$1,
          g.$2,
          g.$3,
          g.$4,
          q.isEmpty
              ? g.$5
              : g.$5.where((h) => _plano('${h.$2} ${h.$3} ${g.$1}').contains(q)).toList(),
        ),
    ].where((g) => g.$5.isNotEmpty).toList();

    if (widget.movil) return _movil(visibles);

    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: MpTokens.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                    right: 170,
                    top: 22,
                    child: hhCarta(cpAmarillo, -0.13, w: 150, h: 200,
                        child: const Text('📊', style: TextStyle(fontSize: 46)))),
                Positioned(
                    right: 30,
                    top: 40,
                    child: hhCarta(cpVerde, 0.11, w: 150, h: 200,
                        child: const Text('🤝', style: TextStyle(fontSize: 46)))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(40, 26, 40, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Herramientas'),
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 34.5,
                              height: 1,
                              letterSpacing: -1,
                              color: Color(0xFFFFFFFF))),
                      const SizedBox(height: 10),
                      Text(tr('Todo lo que usás para reclutar y crecer, en un solo lugar.'),
                          style: const TextStyle(fontSize: 17, color: Color(0xE6FFFFFF))),
                      const Spacer(),
                      SizedBox(
                        width: 700,
                        child: hhBuscador(
                          controller: _buscador,
                          placeholder: tr('¿Qué querés hacer? Ej.: "agendar una entrevista"'),
                          onChanged: (v) => setState(() => _q = v),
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
          const SizedBox(height: 28),
          Text(q.isEmpty ? tr('Por lo que necesitás') : tr('Lo que encontramos'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 27.5, color: cpInk)),
          const SizedBox(height: 16),
          if (visibles.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: cpTarjeta(),
              child: Text(
                tr('No encontramos herramientas con "{1}". Probá con otra palabra.',
                    {'1': _q.trim()}),
                style: const TextStyle(fontSize: 15, color: cpTexto2),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: 18),
                  Expanded(
                    child: i < visibles.length
                        ? _grupo(visibles[i])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          // Comisiones y plan, después de las herramientas de trabajo
          // (1/12/2026): son secundarios frente a buscar, escribir y agendar.
          const SizedBox(height: 28),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: cpTarjeta(radio: 22),
                    child: Row(
                      children: [
                        cpIcono('💰', fondo: const Color(0xFFE8F0FF), tam: 56),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(tr('Tus comisiones'),
                                  style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 22.5,
                                      color: cpInk)),
                              Text(tr('Cargá el fee de cada colocación y marcá lo que ya cobraste.'),
                                  style: const TextStyle(
                                      fontSize: 13.5, height: 1.4, color: cpTexto2)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (_cobrado != null) ...[
                          hhNumero(_usd(_cobrado!), tr('Cobrado'),
                              fondo: const Color(0xFFDDF6EA)),
                          const SizedBox(width: 10),
                          hhNumero(_usd(_pendiente ?? 0), tr('Pendiente'),
                              fondo: const Color(0xFFFFF4D6)),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                SizedBox(
                  width: 460,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: cpTarjeta(radio: 22),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('⭐ ${tr('Plan Headhunter')}',
                                  style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 22.5,
                                      color: cpInk)),
                              Text(
                                  '$kPrecioPlanHeadhunter ${tr('por mes')} · ${tr('cobro próximamente')}',
                                  style: const TextStyle(
                                      fontSize: 13.5, color: Color(0xFF3A2A00))),
                            ],
                          ),
                        ),
                        cpPildora('${tr('Ver mi plan')} →',
                            () => _ir(const HeadhunterPlanScreen()),
                            lleno: true, alto: 44),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.fromLTRB(22, 16, 16, 16),
            decoration: cpTarjeta(),
            child: Row(
              children: [
                Text('⚙️ ${tr('Cuenta')}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: cpInk)),
                const SizedBox(width: 20),
                Expanded(
                  child: Text(tr('Privacidad, notificaciones, idioma y cerrar sesión'),
                      style: const TextStyle(fontSize: 14, color: cpTexto2)),
                ),
                cpPildora('${tr('Configuración')} →',
                    () => _ir(const HeadhunterSettingsScreen()),
                    alto: 44),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Celular (boceto 50, aprobado 26/11/2026) ────────────────────────────
  Widget _movil(
      List<(String, String, Color, Color, List<(String, String, String, VoidCallback)>)>
          visibles) {
    return ColoredBox(
      color: cpFondo,
      child: ListView(
        padding: EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 8,
            18, MpBottomNav.totalHeight(context) + 16),
        children: [
          Text(tr('Herramientas'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 29,
                  height: 1.05,
                  letterSpacing: -0.6,
                  color: cpInk)),
          const SizedBox(height: 12),
          hhBuscador(
            controller: _buscador,
            placeholder: tr('¿Qué querés hacer?'),
            onChanged: (v) => setState(() => _q = v),
          ),
          if (_q.trim().isEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: cpTarjeta(poster: true, radio: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      cpIcono('💰', fondo: const Color(0xFFE8F0FF), tam: 40),
                      const SizedBox(width: 10),
                      Text(tr('Tus comisiones'),
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 18,
                              color: cpInk)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_cobrado != null)
                    Row(
                      children: [
                        Expanded(
                            child: cpNumeroChico(_usd(_cobrado!), tr('Cobrado'),
                                const Color(0xFFDDF6EA))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: cpNumeroChico(_usd(_pendiente ?? 0),
                                tr('Pendiente'), const Color(0xFFFFF4D6))),
                      ],
                    )
                  else
                    Text(
                        tr('Cargá el fee de cada colocación y marcá lo que ya cobraste.'),
                        style: const TextStyle(
                            fontSize: 12.5, height: 1.4, color: cpTexto2)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _ir(const HeadhunterPlanScreen()),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: cpTarjeta(radio: 22),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('⭐ ${tr('Plan Headhunter')}',
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 17,
                                  color: cpInk)),
                          Text(
                              '$kPrecioPlanHeadhunter ${tr('por mes')} · ${tr('cobro próximamente')}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFF3A2A00))),
                        ],
                      ),
                    ),
                    cpPildora('${tr('Ver')} →',
                        () => _ir(const HeadhunterPlanScreen()),
                        lleno: true, alto: 38),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (visibles.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: cpTarjeta(),
              child: Text(
                tr('No encontramos herramientas con "{1}". Probá con otra palabra.',
                    {'1': _q.trim()}),
                style: const TextStyle(fontSize: 14, color: cpTexto2),
              ),
            )
          else
            for (final g in visibles) ...[
              _grupo(g),
              const SizedBox(height: 12),
            ],
          GestureDetector(
            onTap: () => _ir(const HeadhunterSettingsScreen()),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: cpTarjeta(),
              child: Row(
                children: [
                  const Text('⚙️', style: TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Configuración'),
                            style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: cpInk)),
                        Text(tr('Privacidad, notificaciones, idioma y cerrar sesión'),
                            style: const TextStyle(
                                fontSize: 12.5, color: cpTexto2)),
                      ],
                    ),
                  ),
                  const Icon(CupertinoIcons.chevron_right,
                      size: 15, color: Color(0xFF9AA1AD)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const BotonCerrarSesion(),
        ],
      ),
    );
  }

  Widget _grupo((String, String, Color, Color, List<(String, String, String, VoidCallback)>) g) =>
      Container(
        decoration: cpTarjeta(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: g.$3,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.$1,
                      style: const TextStyle(
                          fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
                  Text(g.$2,
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700, color: g.$4)),
                ],
              ),
            ),
            for (var i = 0; i < g.$5.length; i++)
              cpClic(
                onTap: g.$5[i].$4,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : const Border(top: BorderSide(color: Color(0xFFEDEEF1))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: g.$3,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(g.$5[i].$1, style: const TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.$5[i].$2,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: cpInk)),
                            Text(g.$5[i].$3,
                                style: const TextStyle(fontSize: 13, color: cpTexto2)),
                          ],
                        ),
                      ),
                      const Icon(CupertinoIcons.chevron_right,
                          size: 15, color: Color(0xFF9AA1AD)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}
