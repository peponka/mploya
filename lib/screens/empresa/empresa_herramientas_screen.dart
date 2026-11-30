import 'package:flutter/services.dart' show SystemMouseCursors;
import 'package:flutter/cupertino.dart';
import '../../services/cerrar_sesion.dart';
import '../../widgets/ds/mp_nav.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../premium_paywall_screen.dart';
import '../settings_screen.dart';
import 'empresa_actividad_screen.dart';
import 'empresa_busqueda_screen.dart';
import 'empresa_configuracion_screen.dart';
import 'empresa_confidenciales_screen.dart';
import 'empresa_contrataciones_screen.dart';
import 'empresa_creditos_screen.dart';
import 'empresa_entrevistas_screen.dart';
import 'empresa_ofertas_screen.dart';
import 'empresa_rendimiento_screen.dart';
import 'empresa_video_pitch_screen.dart';
import 'empresa_guardados_screen.dart';
import 'empresa_perfil_screen.dart';
import 'empresa_pipeline_screen.dart';
import 'empresa_verificacion_screen.dart';
import 'empresa_filtros_screen.dart';
import 'empresa_publicar_vacante_screen.dart';
import 'empresa_talent_feed_screen.dart';
import 'empresa_vacantes_screen.dart';
import '../../l10n/tr.dart';
import '../../config/features.dart';

/// Herramientas de Empresa.
///
/// RECONSTRUCCIÓN DIRECTA desde `mis herramientas.png` (08. Mis Herramientas),
/// que es literalmente esta pantalla: su barra inferior es la de Empresa
/// —Inicio · Mapa · (+) · Mensajes · Herramientas— con Herramientas activa.
///
/// Orden del PNG: título + campana · banner premium violeta · "Accesos rápidos"
/// (4 tarjetas con contador) · "Herramientas de IA" (filas con ícono en círculo
/// de color) · "Más herramientas" (filas).
///
/// REGLA APLICADA: sólo se listan módulos que EXISTEN hoy en el proyecto. Las
/// herramientas del mockup que todavía no tienen pantalla no se dibujan como
/// filas muertas — se omiten. Y los contadores del mockup (12 en proceso, 24
/// candidatos, 156 vistas) NO se copian: van los datos reales que se le pasen,
/// y si no hay, no se muestra subtítulo.
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// ADENDA 29/8/2026: el botón "Upgrade" del banner premium llevaba a
/// `SettingsScreen` (configuración general: tema, notificaciones, cerrar
/// sesión) en vez de a la pantalla de suscripción. Bug funcional concreto
/// — Pedro lo detectó probando la app ("te lleva a una pantalla del
/// teléfono"). Se corrigió para ir directo a `PremiumPaywallScreen`, que es
/// el mismo destino que usan los demás CTA de "Premium"/"Upgrade" del
/// proyecto (`ats_dashboard_screen.dart`, `b2b_paywall_screen.dart`,
/// `settings_screen.dart`).
///
class EmpresaHerramientasScreen extends StatelessWidget {
  /// Contadores reales. Null = no se muestra el subtítulo de esa tarjeta.
  final int? enProceso;
  final int? entrevistasAgendadas;
  final int? candidatosGuardados;
  final int unreadNotifications;

  const EmpresaHerramientasScreen({
    super.key,
    this.enProceso,
    this.entrevistasAgendadas,
    this.candidatosGuardados,
    this.unreadNotifications = 0,
  });

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    // Compu: columnas. Celular: una columna con los mismos grupos (boceto 61).
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: _HerramientasEscritorio(movil: !MpShellScope.isDesktop(context)),
    );
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                MpTokens.screenPadding,
                MpTokens.space12,
                MpTokens.screenPadding,
                MpTokens.space32,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (!MpShellScope.isDesktop(context)) ...[
                    _encabezado(context),
                    const SizedBox(height: MpTokens.space20),
                  ],
                  if (kPagosActivos) ...[
                    _bannerPremium(context),
                    const SizedBox(height: MpTokens.space24),
                  ],
                  _seccion(context, tr('Accesos rápidos')),
                  const SizedBox(height: MpTokens.space12),
                  _accesosRapidos(context),
                  const SizedBox(height: MpTokens.space24),
                  _seccion(context, tr('Herramientas de IA')),
                  const SizedBox(height: MpTokens.space12),
                  _herramientasIA(context),
                  const SizedBox(height: MpTokens.space24),
                  _seccion(context, tr('Más herramientas')),
                  const SizedBox(height: MpTokens.space12),
                  _masHerramientas(context),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Encabezado ────────────────────────────────────────────────────────────

  Widget _encabezado(BuildContext context) {
    final s = context.mp;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Mis herramientas'),
                style: MpTokens.h1.copyWith(color: s.text),
              ),
              const SizedBox(height: MpTokens.space4),
              Text(
                tr('Gestioná todo tu proceso de reclutamiento'),
                style: MpTokens.body.copyWith(
                  color: s.textSecondary,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: MpTokens.space12),
        GestureDetector(
          onTap: () => _push(context, const EmpresaActividadScreen()),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, right: 2),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(CupertinoIcons.bell, size: 27, color: s.text),
                if (unreadNotifications > 0)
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
                        borderRadius:
                            BorderRadius.circular(MpTokens.radiusPill),
                        border: Border.all(color: s.bg, width: 2),
                      ),
                      child: Text(
                        '$unreadNotifications',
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

  Widget _seccion(BuildContext context, String titulo) {
    return Text(
      titulo,
      style: MpTokens.h2.copyWith(color: context.mp.text, fontSize: 18),
    );
  }

  // ── Banner premium ────────────────────────────────────────────────────────

  Widget _bannerPremium(BuildContext context) {
    const white = Color(0xFFFFFFFF);

    return GestureDetector(
      onTap: () => _push(context, const PremiumPaywallScreen()),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(MpTokens.space16),
        decoration: BoxDecoration(
          gradient: MpTokens.heroGradient,
          borderRadius: BorderRadius.circular(MpTokens.radiusXL),
          boxShadow: MpTokens.glow(MpTokens.primary),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0x33FFFFFF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                CupertinoIcons.bolt_fill,
                size: 22,
                color: white,
              ),
            ),
            const SizedBox(width: MpTokens.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr('Potenciá tu contratación'),
                    style: MpTokens.title.copyWith(color: white, fontSize: 15.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('Activá Mploya Premium y accedé a herramientas avanzadas con IA.'),
                    style: MpTokens.caption.copyWith(
                      color: const Color(0xE6FFFFFF),
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MpTokens.space8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: white,
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: Text(
                tr('Mejorar plan'),
                style: MpTokens.label.copyWith(
                  color: MpTokens.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Accesos rápidos ───────────────────────────────────────────────────────

  Widget _accesosRapidos(BuildContext context) {
    final items = <_Acceso>[
      _Acceso(
        icon: CupertinoIcons.person_2,
        color: MpTokens.primary,
        titulo: tr('Mis candidatos'),
        // Sin dato real no se inventa "12 en proceso".
        pie: enProceso == null ? null : tr('{1} en proceso', {'1': enProceso}),
        destino: const EmpresaPipelineScreen(),
      ),
      _Acceso(
        icon: CupertinoIcons.calendar,
        color: MpTokens.catOrange,
        titulo: tr('Entrevistas'),
        pie: entrevistasAgendadas == null
            ? null
            : tr('{1} agendadas', {'1': entrevistasAgendadas}),
        destino: const EmpresaEntrevistasScreen(),
      ),
      _Acceso(
        icon: CupertinoIcons.bookmark,
        color: MpTokens.catGreen,
        titulo: tr('Guardados'),
        pie: candidatosGuardados == null
            ? null
            : '$candidatosGuardados ${tr(candidatosGuardados == 1 ? 'candidato' : 'candidatos')}',
        destino: const EmpresaGuardadosScreen(),
      ),
      _Acceso(
        icon: CupertinoIcons.chart_bar_alt_fill,
        color: MpTokens.catBlue,
        titulo: tr('Métricas'),
        pie: null,
        destino: const EmpresaRendimientoScreen(),
      ),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              SizedBox(
                width: MpShellScope.isDesktop(context) ? 14 : MpTokens.space8,
              ),
            Expanded(child: _accesoCard(context, items[i])),
          ],
        ],
      ),
    );
  }

  Widget _accesoCard(BuildContext context, _Acceso acceso) {
    // Escritorio: tarjeta con ícono a la izquierda y texto alineado, en vez
    // del ícono flotando al centro de una caja alta.
    if (MpShellScope.isDesktop(context)) {
      final d = MpDesk.of(context);
      return MpDeskCard(
        accentOnHover: acceso.color,
        padding: const EdgeInsets.all(16),
        onTap: () => _push(context, acceso.destino),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: acceso.color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(acceso.icon, size: 18, color: acceso.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    acceso.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.label.copyWith(
                      color: d.text,
                      fontSize: 14,
                    ),
                  ),
                  if (acceso.pie != null)
                    Text(
                      acceso.pie!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.caption.copyWith(color: d.text2),
                    ),
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right, size: 14, color: d.text3),
          ],
        ),
      );
    }
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.symmetric(
        horizontal: MpTokens.space4,
        vertical: MpTokens.space16,
      ),
      onTap: () => _push(context, acceso.destino),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(acceso.icon, size: 25, color: acceso.color),
          const SizedBox(height: MpTokens.space8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              acceso.titulo,
              style: MpTokens.label.copyWith(color: s.text, fontSize: 13),
            ),
          ),
          if (acceso.pie != null) ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                acceso.pie!,
                style: MpTokens.micro.copyWith(
                  color: s.textTertiary,
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Listas de herramientas ────────────────────────────────────────────────

  Widget _herramientasIA(BuildContext context) {
    if (MpShellScope.isDesktop(context)) {
      return _grillaEscritorio(context, destacarPrimera: true, items: [
        (CupertinoIcons.sparkles, MpAccent.blue, tr('Match IA'),
            tr('Encontrá candidatos ideales mucho más rápido.'),
            const EmpresaTalentFeedScreen()),
        (CupertinoIcons.doc_text, MpAccent.violet, tr('Redacción con IA'),
            tr('Creá descripciones de puesto en segundos.'),
            const EmpresaPublicarVacanteScreen()),
        (CupertinoIcons.search, MpAccent.teal, tr('Buscar talento'),
            tr('Buscá por habilidad o dejá que la IA recomiende.'),
            const EmpresaBusquedaScreen()),
        (CupertinoIcons.chart_bar_alt_fill, MpAccent.amber,
            tr('Seguimiento de candidatos'),
            tr('En qué etapa está cada proceso abierto.'),
            const EmpresaPipelineScreen()),
      ]);
    }
    return MpRowGroup(
      dividerIndent: 62,
      rows: [
        _fila(
          context,
          icon: CupertinoIcons.sparkles,
          color: MpTokens.primary,
          titulo: tr('Match IA'),
          subtitulo: tr('Encontrá candidatos ideales mucho más rápido.'),
          destino: const EmpresaTalentFeedScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.doc_text,
          color: MpTokens.catBlue,
          titulo: tr('Redacción con IA'),
          subtitulo: tr('Creá descripciones de puesto en segundos.'),
          destino: const EmpresaPublicarVacanteScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.search,
          color: MpTokens.catPurple,
          titulo: tr('Buscar talento'),
          subtitulo: tr('Buscá por habilidad o dejá que la IA recomiende.'),
          destino: const EmpresaBusquedaScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.chart_bar_alt_fill,
          color: MpTokens.catOrange,
          // Antes decía "Análisis de candidatos · Evaluá habilidades y ajuste
          // con IA". Prometía un análisis que el destino no hace: abre el
          // Pipeline, que hoy sólo informa el estado del proceso. El destino no
          // cambia; el texto ahora lo describe.
          titulo: tr('Seguimiento de candidatos'),
          subtitulo: tr('En qué etapa está cada proceso abierto.'),
          destino: const EmpresaPipelineScreen(),
        ),
      ],
    );
  }

  /// Grilla de herramientas de escritorio. La primera puede ir destacada con
  /// el degradado de marca.
  Widget _grillaEscritorio(
    BuildContext context, {
    required List<(IconData, MpAccent, String, String, Widget)> items,
    bool destacarPrimera = false,
    int columnas = 4,
    bool compacto = false,
  }) {
    final d = MpDesk.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 16.0;
        final cols = constraints.maxWidth < 900 ? 2 : columnas;
        final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: w,
                child: Builder(builder: (context) {
                  final (icon, accent, titulo, sub, destino) = items[i];
                  final destacada = destacarPrimera && i == 0;
                  if (compacto) {
                    return MpDeskCard(
                      onTap: () => _push(context, destino),
                      accentOnHover: accent.color,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: accent.soft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(icon, size: 18, color: accent.color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titulo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: d.text,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: d.text2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            CupertinoIcons.chevron_right,
                            size: 13,
                            color: d.text3,
                          ),
                        ],
                      ),
                    );
                  }
                  final contenido = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: destacada
                              ? const Color(0x26FFFFFF)
                              : accent.soft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          icon,
                          size: 20,
                          color: destacada
                              ? const Color(0xFFFFFFFF)
                              : accent.color,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        titulo,
                        style: TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 23,
                          height: 1.1,
                          letterSpacing: -0.3,
                          color: destacada ? const Color(0xFFFFFFFF) : d.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: destacada
                              ? const Color(0xD9FFFFFF)
                              : d.text2,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            tr('Abrir'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: destacada
                                  ? const Color(0xFFFFFFFF)
                                  : accent.color,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            CupertinoIcons.arrow_right,
                            size: 13,
                            color: destacada
                                ? const Color(0xFFFFFFFF)
                                : accent.color,
                          ),
                        ],
                      ),
                    ],
                  );
                  if (destacada) {
                    return GestureDetector(
                      onTap: () => _push(context, destino),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Container(
                          height: 196,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: kMpHeroGradient,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x331F5ED9),
                                blurRadius: 18,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: contenido,
                        ),
                      ),
                    );
                  }
                  return MpDeskCard(
                    onTap: () => _push(context, destino),
                    accentOnHover: accent.color,
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(height: 156, child: contenido),
                  );
                }),
              ),
          ],
        );
      },
    );
  }

  Widget _masHerramientas(BuildContext context) {
    if (MpShellScope.isDesktop(context)) {
      return _grillaEscritorio(context, columnas: 3, compacto: true, items: [
        (CupertinoIcons.speaker_2_fill, MpAccent.blue, tr('Publicar vacante'),
            tr('Creá y publicá una nueva búsqueda.'),
            const EmpresaPublicarVacanteScreen()),
        (CupertinoIcons.briefcase, MpAccent.sky, tr('Mis vacantes'),
            tr('Gestioná tus vacantes publicadas.'),
            const EmpresaVacantesScreen()),
        (CupertinoIcons.folder, MpAccent.teal, tr('Base de talento'),
            tr('Administrá tus candidatos guardados.'),
            const EmpresaGuardadosScreen()),
        (CupertinoIcons.slider_horizontal_3, MpAccent.violet,
            tr('Filtros avanzados'),
            tr('Buscá talento por habilidad, ciudad y distancia.'),
            const EmpresaFiltrosScreen()),
        (CupertinoIcons.checkmark_seal, MpAccent.amber,
            tr('Verificación de empresa'),
            tr('Tu nivel de verificación y su historial.'),
            const EmpresaVerificacionScreen()),
        (CupertinoIcons.lock_fill, MpAccent.rose, tr('Talento confidencial'),
            tr('Perfiles reservados y tus créditos de desbloqueo.'),
            const EmpresaConfidencialesScreen()),
        (CupertinoIcons.building_2_fill, MpAccent.blue, tr('Perfil de empresa'),
            tr('Así te ven los candidatos.'), const EmpresaPerfilScreen()),
        (CupertinoIcons.creditcard, MpAccent.violet, tr('Créditos'),
            tr('Tu saldo y los perfiles que desbloqueaste.'),
            const EmpresaCreditosScreen()),
        (CupertinoIcons.paperplane, MpAccent.sky, tr('Ofertas'),
            tr('Candidatos con oferta, por vacante.'),
            const EmpresaOfertasScreen()),
        (CupertinoIcons.check_mark_circled_solid, MpAccent.teal,
            tr('Contrataciones'),
            tr('Personas registradas como contratadas en tu proceso.'),
            const EmpresaContratacionesScreen()),
        (CupertinoIcons.chart_bar_square, MpAccent.amber,
            tr('Rendimiento de vacantes'),
            tr('Cuáles atraen candidatos y cuáles no.'),
            const EmpresaRendimientoScreen()),
        (CupertinoIcons.videocam_fill, MpAccent.rose, tr('Video de tu empresa'),
            tr('Contales quiénes son en 60 segundos.'),
            const EmpresaVideoPitchScreen()),
        (CupertinoIcons.slider_horizontal_3, MpAccent.slate,
            tr('Configuración de empresa'),
            tr('Notificaciones y preferencias de reclutamiento.'),
            const EmpresaConfiguracionScreen()),
        (CupertinoIcons.person_crop_circle, MpAccent.slate,
            tr('Cuenta y seguridad'),
            tr('Contraseña, privacidad, tema y cerrar sesión.'),
            const SettingsScreen()),
      ]);
    }
    return MpRowGroup(
      dividerIndent: 62,
      rows: [
        _fila(
          context,
          icon: CupertinoIcons.speaker_2_fill,
          color: MpTokens.primary,
          titulo: tr('Publicar vacante'),
          subtitulo: tr('Creá y publicá una nueva búsqueda.'),
          destino: const EmpresaPublicarVacanteScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.briefcase,
          color: MpTokens.catGreen,
          titulo: tr('Mis vacantes'),
          subtitulo: tr('Gestioná tus vacantes publicadas.'),
          destino: const EmpresaVacantesScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.folder,
          color: MpTokens.catIndigo,
          titulo: tr('Base de talento'),
          subtitulo: tr('Administrá tus candidatos guardados.'),
          destino: const EmpresaGuardadosScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.slider_horizontal_3,
          color: MpTokens.catBlue,
          titulo: tr('Filtros avanzados'),
          subtitulo: tr('Buscá talento por habilidad, ciudad y distancia.'),
          destino: const EmpresaFiltrosScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.checkmark_seal,
          color: MpTokens.success,
          titulo: tr('Verificación de empresa'),
          subtitulo: tr('Tu nivel de verificación y su historial.'),
          destino: const EmpresaVerificacionScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.lock_fill,
          color: MpTokens.catPurple,
          titulo: tr('Talento confidencial'),
          subtitulo: tr('Perfiles reservados y tus créditos de desbloqueo.'),
          destino: const EmpresaConfidencialesScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.building_2_fill,
          color: MpTokens.catBlue,
          titulo: tr('Perfil de empresa'),
          subtitulo: tr('Así te ven los candidatos.'),
          destino: const EmpresaPerfilScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.creditcard,
          color: MpTokens.premium,
          titulo: tr('Créditos'),
          subtitulo: tr('Tu saldo y los perfiles que desbloqueaste.'),
          destino: const EmpresaCreditosScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.paperplane,
          color: MpTokens.catBlue,
          titulo: tr('Ofertas'),
          subtitulo: tr('Candidatos con oferta, por vacante.'),
          destino: const EmpresaOfertasScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.check_mark_circled_solid,
          color: MpTokens.catGreen,
          titulo: tr('Contrataciones'),
          subtitulo: tr('Personas registradas como contratadas en tu proceso.'),
          destino: const EmpresaContratacionesScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.chart_bar_square,
          color: MpTokens.primary,
          titulo: tr('Rendimiento de vacantes'),
          subtitulo: tr('Cuáles atraen candidatos y cuáles no.'),
          destino: const EmpresaRendimientoScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.videocam_fill,
          color: MpTokens.catOrange,
          titulo: tr('Video de tu empresa'),
          subtitulo: tr('Contales quiénes son en 60 segundos.'),
          destino: const EmpresaVideoPitchScreen(),
        ),
        _fila(
          context,
          icon: CupertinoIcons.slider_horizontal_3,
          color: MpTokens.catIndigo,
          titulo: tr('Configuración de empresa'),
          subtitulo: tr('Notificaciones y preferencias de reclutamiento.'),
          destino: const EmpresaConfiguracionScreen(),
        ),
        // No duplica "Configuración de empresa": aquélla son las preferencias
        // de reclutamiento; ésta es la cuenta en sí —contraseña, usuarios
        // bloqueados, tema y cerrar sesión—, que la pantalla nueva no cubre.
        // Se renombra para que no parezcan la misma opción.
        _fila(
          context,
          icon: CupertinoIcons.person_crop_circle,
          color: MpTokens.catPurple,
          titulo: tr('Cuenta y seguridad'),
          subtitulo: tr('Contraseña, privacidad, tema y cerrar sesión.'),
          destino: const SettingsScreen(),
        ),
      ],
    );
  }

  MpListRow _fila(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String titulo,
    required String subtitulo,
    required Widget destino,
  }) {
    return MpListRow(
      leading: MpIconTile(icon: icon, color: color, size: 38, circular: true),
      title: titulo,
      subtitle: subtitulo,
      onTap: () => _push(context, destino),
    );
  }
}

class _Acceso {
  final IconData icon;
  final Color color;
  final String titulo;
  final String? pie;
  final Widget destino;

  const _Acceso({
    required this.icon,
    required this.color,
    required this.titulo,
    required this.pie,
    required this.destino,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Herramientas en compu (muestra aprobada 26/11/2026)
//
// Bloque azul con un buscador ("¿Qué querés hacer?") y atajos; cuatro afiches
// de IA; y tres grupos por lo que la empresa necesita: Contratar, Encontrar
// talento y Tu empresa. Todas las filas abren pantallas que existen.
// ─────────────────────────────────────────────────────────────────────────────

class _Herr {
  final IconData icon;
  final String titulo;
  final String detalle;
  final Widget destino;
  const _Herr(this.icon, this.titulo, this.detalle, this.destino);
}

class _HerramientasEscritorio extends StatefulWidget {
  const _HerramientasEscritorio({this.movil = false});
  final bool movil;

  @override
  State<_HerramientasEscritorio> createState() =>
      _HerramientasEscritorioState();
}

class _HerramientasEscritorioState extends State<_HerramientasEscritorio> {
  final _ctrl = TextEditingController();
  String _q = '';

  static const _ink = MpTokens.ink;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));

  List<_Herr> get _contratar => [
        _Herr(CupertinoIcons.speaker_2_fill, tr('Publicar vacante'),
            tr('Creá una nueva búsqueda'), const EmpresaPublicarVacanteScreen()),
        _Herr(CupertinoIcons.briefcase, tr('Mis vacantes'),
            tr('Las que tenés publicadas'), const EmpresaVacantesScreen()),
        _Herr(CupertinoIcons.calendar, tr('Entrevistas'), tr('Tu agenda'),
            const EmpresaEntrevistasScreen()),
        _Herr(CupertinoIcons.paperplane, tr('Ofertas'),
            tr('Candidatos con oferta'), const EmpresaOfertasScreen()),
        _Herr(CupertinoIcons.check_mark_circled, tr('Contrataciones'),
            tr('Personas que contrataste'), const EmpresaContratacionesScreen()),
      ];

  List<_Herr> get _talento => [
        _Herr(CupertinoIcons.person_2, tr('Mis candidatos'),
            tr('Tu proceso de selección'), const EmpresaPipelineScreen()),
        _Herr(CupertinoIcons.bookmark, tr('Base de talento'),
            tr('Candidatos guardados'), const EmpresaGuardadosScreen()),
        _Herr(CupertinoIcons.slider_horizontal_3, tr('Filtros avanzados'),
            tr('Habilidad, ciudad y distancia'), const EmpresaFiltrosScreen()),
        _Herr(CupertinoIcons.lock, tr('Talento confidencial'),
            tr('Perfiles reservados'), const EmpresaConfidencialesScreen()),
      ];

  List<_Herr> get _empresa => [
        _Herr(CupertinoIcons.building_2_fill, tr('Perfil de empresa'),
            tr('Así te ven los candidatos'), const EmpresaPerfilScreen()),
        _Herr(CupertinoIcons.videocam, tr('Video de tu empresa'),
            tr('Contales quiénes son en 60 segundos'),
            const EmpresaVideoPitchScreen()),
        _Herr(CupertinoIcons.checkmark_seal, tr('Verificación'),
            tr('Tu nivel y su historial'), const EmpresaVerificacionScreen()),
        _Herr(CupertinoIcons.creditcard, tr('Créditos'),
            tr('Saldo y desbloqueos'), const EmpresaCreditosScreen()),
        _Herr(CupertinoIcons.chart_bar, tr('Métricas'),
            tr('Rendimiento de tus vacantes'), const EmpresaRendimientoScreen()),
        _Herr(CupertinoIcons.gear, tr('Configuración de empresa'),
            tr('Notificaciones y preferencias'),
            const EmpresaConfiguracionScreen()),
        _Herr(CupertinoIcons.person_crop_circle, tr('Cuenta y seguridad'),
            tr('Contraseña, privacidad y sesión'), const SettingsScreen()),
      ];

  List<_Herr> get _ia => [
        _Herr(CupertinoIcons.sparkles, tr('Match IA'),
            tr('Encontrá candidatos ideales para cada vacante.'),
            const EmpresaTalentFeedScreen()),
        _Herr(CupertinoIcons.doc_text, tr('Redacción con IA'),
            tr('Descripciones de puesto en segundos.'),
            const EmpresaPublicarVacanteScreen()),
        _Herr(CupertinoIcons.search, tr('Buscar talento'),
            tr('Por habilidad, o dejá que la IA te recomiende.'),
            const EmpresaBusquedaScreen()),
        _Herr(CupertinoIcons.chart_bar_alt_fill, tr('Seguimiento'),
            tr('En qué etapa está cada proceso abierto.'),
            const EmpresaPipelineScreen()),
      ];

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  @override
  Widget build(BuildContext context) {
    final q = _norm(_q.trim());
    final todos = [..._ia, ..._contratar, ..._talento, ..._empresa];
    final vistos = <String>{};
    final resultados = q.isEmpty
        ? const <_Herr>[]
        : todos
            .where((h) =>
                (_norm(h.titulo).contains(q) || _norm(h.detalle).contains(q)) &&
                vistos.add(h.titulo))
            .toList();

    if (widget.movil) {
      return ColoredBox(
        color: const Color(0xFFF7F7F4),
        child: ListView(
          padding: EdgeInsets.fromLTRB(18,
              MediaQuery.paddingOf(context).top + 8, 18,
              MpBottomNav.totalHeight(context) + 16),
          children: [
            Row(
              children: [
                if (Navigator.of(context).canPop()) ...[
                  MpIconButton(
                    icon: CupertinoIcons.chevron_left,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(tr('Herramientas'),
                      style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 34,
                          height: 1.05,
                          letterSpacing: -0.6,
                          color: MpTokens.ink)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: MpTokens.ink, width: 1.5),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.search,
                      size: 16, color: MpTokens.lightTextTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CupertinoTextField(
                      controller: _ctrl,
                      placeholder: tr('¿Qué querés hacer?'),
                      placeholderStyle: const TextStyle(
                          fontSize: 14.5, color: MpTokens.lightTextTertiary),
                      style: const TextStyle(fontSize: 14.5, color: MpTokens.ink),
                      decoration: null,
                      padding: EdgeInsets.zero,
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (q.isNotEmpty)
              resultados.isEmpty
                  ? Text(tr('No encontramos una herramienta con esas palabras.'),
                      style: const TextStyle(
                          fontSize: 13.5, color: MpTokens.lightTextSecondary))
                  : _grupo(
                      tr('Para "{1}"', {'1': _q.trim()}),
                      tr('{1} herramientas', {'1': resultados.length}),
                      const Color(0xFFE8F0FF),
                      MpTokens.primary,
                      resultados,
                    )
            else ...[
              _grupo(tr('Con inteligencia artificial'),
                  tr('Te ahorran tiempo en cada paso.'),
                  const Color(0xFFEDE7FF), const Color(0xFF5B21B6), _ia),
              const SizedBox(height: 12),
              _grupo(tr('Contratar'), tr('Publicá, entrevistá y ofertá.'),
                  const Color(0xFFFFF4D6), const Color(0xFF7A5300), _contratar),
              const SizedBox(height: 12),
              _grupo(tr('Encontrar talento'), tr('Buscá y guardá candidatos.'),
                  const Color(0xFFE8F0FF), MpTokens.primary, _talento),
              const SizedBox(height: 12),
              _grupo(tr('Tu empresa'), tr('Cómo te ven y tu cuenta.'),
                  const Color(0xFFDDF6EA), const Color(0xFF0E7A4F), _empresa),
              const SizedBox(height: 20),
              const BotonCerrarSesion(),
            ],
          ],
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              MpTokens.screenPadding, 0, MpTokens.screenPadding, 48),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _hero(),
              if (kPagosActivos) ...[
                const SizedBox(height: 18),
                _premium(),
              ],
              if (q.isNotEmpty) ...[
                _titulo(
                  tr('Resultados'),
                  resultados.isEmpty
                      ? tr('No encontramos una herramienta con esas palabras.')
                      : tr('Tocá una para entrar.'),
                ),
                if (resultados.isNotEmpty)
                  _grupo(
                    tr('Para "{1}"', {'1': _q.trim()}),
                    tr('{1} herramientas', {'1': resultados.length}),
                    const Color(0xFFE8F0FF),
                    MpTokens.primary,
                    resultados,
                  ),
              ] else ...[
                _titulo(tr('Con inteligencia artificial'),
                    tr('Te ahorran tiempo en cada paso.')),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < _ia.length; i++) ...[
                      if (i > 0) const SizedBox(width: 18),
                      Expanded(child: _afiche(_ia[i], i)),
                    ],
                  ],
                ),
                _titulo(tr('Por lo que necesitás'),
                    tr('Elegí qué querés hacer y entrá directo.')),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _grupo(
                        tr('Contratar'),
                        tr('Publicá, entrevistá y ofertá.'),
                        const Color(0xFFFFF4D6),
                        const Color(0xFF7A5300),
                        _contratar,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: _grupo(
                        tr('Encontrar talento'),
                        tr('Buscá y guardá candidatos.'),
                        const Color(0xFFE8F0FF),
                        MpTokens.primary,
                        _talento,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: _grupo(
                        tr('Tu empresa'),
                        tr('Cómo te ven y tu cuenta.'),
                        const Color(0xFFDDF6EA),
                        const Color(0xFF0E7A4F),
                        _empresa,
                      ),
                    ),
                  ],
                ),
              ],
            ]),
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    Widget atajo(String label, Widget destino) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _push(destino),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0x73FFFFFF)),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 36),
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 150,
            top: -6,
            child: _hoja(const Color(0xFFFFC93C), -0.17,
                CupertinoIcons.briefcase_fill),
          ),
          Positioned(
            right: 20,
            top: 14,
            child: _hoja(
                const Color(0xFF7FE0B6), 0.16, CupertinoIcons.sparkles),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Herramientas'),
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 48,
                  height: 1,
                  letterSpacing: -1,
                  color: Color(0xFFFFFFFF),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr('Todo lo que podés hacer en Mploya, ordenado por lo que necesitás.'),
                style: const TextStyle(
                  fontSize: 16.5,
                  color: Color(0xE0FFFFFF),
                ),
              ),
              const SizedBox(height: 22),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Container(
                  height: 60,
                  padding: const EdgeInsets.fromLTRB(22, 0, 7, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _ink, width: 1.5),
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
                          controller: _ctrl,
                          placeholder:
                              tr('¿Qué querés hacer? Ej.: "publicar una vacante"'),
                          placeholderStyle: const TextStyle(
                            fontSize: 16,
                            color: MpTokens.lightTextTertiary,
                          ),
                          style: const TextStyle(fontSize: 16, color: _ink),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                      if (_q.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _ctrl.clear();
                            setState(() => _q = '');
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Icon(CupertinoIcons.xmark_circle_fill,
                                size: 20, color: MpTokens.lightTextTertiary),
                          ),
                        ),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: _ink,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(CupertinoIcons.arrow_right,
                            size: 18, color: Color(0xFFFFFFFF)),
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
                  atajo(tr('Publicar vacante'),
                      const EmpresaPublicarVacanteScreen()),
                  atajo(tr('Ver entrevistas'), const EmpresaEntrevistasScreen()),
                  atajo(tr('Créditos'), const EmpresaCreditosScreen()),
                  atajo(tr('Verificar empresa'),
                      const EmpresaVerificacionScreen()),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hoja(Color color, double angle, IconData icon) => Transform.rotate(
        angle: angle,
        child: Container(
          width: 150,
          height: 190,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(color: Color(0xFF0A3A9A), offset: Offset(0, 7)),
            ],
          ),
          child: Icon(icon, size: 46, color: _ink),
        ),
      );

  Widget _premium() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 18, 18),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE7FF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.star_fill, size: 22, color: Color(0xFF5B3FD6)),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              tr('Pasate a Premium y desbloqueá más candidatos.'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
          MpButton(
            label: tr('Ver planes'),
            size: MpButtonSize.small,
            trailingArrow: true,
            onPressed: () => _push(const PremiumPaywallScreen()),
          ),
        ],
      ),
    );
  }

  Widget _titulo(String titulo, String sub) => Padding(
        padding: const EdgeInsets.only(top: 34, bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 30,
                letterSpacing: -0.5,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              sub,
              style: const TextStyle(
                fontSize: 14.5,
                color: MpTokens.lightTextSecondary,
              ),
            ),
          ],
        ),
      );

  static const _posters = [
    Color(0xFFFFC93C),
    Color(0xFF7FE0B6),
    Color(0xFF3E8EE8),
    Color(0xFFB9A7FF),
  ];

  Widget _afiche(_Herr h, int i) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _push(h.destino),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _ink, width: 1.5),
            boxShadow: MpTokens.hardShadow(),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 130,
                child: ColoredBox(
                  color: _posters[i % _posters.length],
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        right: 30,
                        top: 20,
                        child: Transform.rotate(
                          angle: -0.21,
                          child: Container(
                            width: 80,
                            height: 100,
                            decoration: BoxDecoration(
                              color: const Color(0x4DFFFFFF),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: -14,
                        top: 6,
                        child: Transform.rotate(
                          angle: 0.24,
                          child: Container(
                            width: 60,
                            height: 80,
                            decoration: BoxDecoration(
                              color: const Color(0x33FFFFFF),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        top: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _ink,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'IA',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 18,
                        bottom: 16,
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _ink, width: 2),
                          ),
                          child: Icon(h.icon, size: 28, color: _ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.titulo,
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 26,
                        height: 1.05,
                        letterSpacing: -0.4,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 42,
                      child: Text(
                        h.detalle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: MpTokens.lightTextSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${tr('Abrir')} →',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grupo(String titulo, String sub, Color suave, Color fuerte,
      List<_Herr> filas) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: suave,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 26,
                    letterSpacing: -0.4,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: fuerte,
                  ),
                ),
              ],
            ),
          ),
          for (final h in filas) _fila(h, suave, fuerte),
        ],
      ),
    );
  }

  Widget _fila(_Herr h, Color suave, Color fuerte) {
    return _FilaHerr(
      onTap: () => _push(h.destino),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: suave,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(h.icon, size: 19, color: fuerte),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.titulo,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  h.detalle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7585),
                  ),
                ),
              ],
            ),
          ),
          const Icon(CupertinoIcons.chevron_right,
              size: 16, color: Color(0xFFA0A8B4)),
        ],
      ),
    );
  }
}

class _FilaHerr extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _FilaHerr({required this.child, required this.onTap});

  @override
  State<_FilaHerr> createState() => _FilaHerrState();
}

class _FilaHerrState extends State<_FilaHerr> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: _hover ? const Color(0xFFF7F7F4) : null,
            border: const Border(top: BorderSide(color: Color(0xFFEEF0F3))),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
