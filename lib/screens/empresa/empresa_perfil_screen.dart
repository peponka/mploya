import 'package:flutter/cupertino.dart';
import '../../services/video_cache.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:video_player/video_player.dart';

import '../../services/share_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import 'company_cultura_screen.dart';
import 'empresa_cultura_editor_screen.dart';
import 'empresa_editar_perfil_screen.dart';
import 'empresa_perfil_data.dart';
import 'empresa_publicar_vacante_screen.dart';
import 'empresa_vacante_detalle_screen.dart';
import 'empresa_vacantes_data.dart';
import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../services/cerrar_sesion.dart' show BotonCerrarSesion;
import '../settings_screen.dart' show SettingsScreen;

/// Perfil público de la propia Empresa.
///
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 11/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ║ Su golden es protección de regresión: si falla, averiguar por qué     ║
/// ║ antes de regenerarlo.                                                 ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// DERIVACIÓN CONTROLADA de `perfil empresa premium.png` (Pantalla 39). Ojo con
/// el PNG: está escrito desde el lado del CANDIDATO —dice "Conoce a la empresa
/// antes de postularte" y su acción principal es "Guardar"—, así que la
/// estructura se conserva y el eje se invierte: acá la empresa se ve a sí misma
/// tal como la ven los candidatos, y sus acciones son editar y compartir.
///
/// Del PNG se conservan: el héroe a sangre con la marca, la fila de identidad
/// con logo y verificado, la banda de cuatro métricas, "Sobre la empresa", los
/// sectores y el carrusel de vacantes activas.
///
/// OMITIDO, y por qué. `users` no guarda: cantidad de empleados, año de
/// fundación, porcentaje de crecimiento anual, galería de cultura, lista de
/// beneficios ni oficinas con dirección. Todo eso son bloques enteros del
/// mockup que quedarían con texto de muestra. Las métricas se reemplazan por
/// las que sí existen y le importan a la empresa: vacantes, activas,
/// postulaciones y valoración como empleador (`employer_rating_*`), esta última
/// sólo si alguien la calificó.
///
/// Cantidad de empleados, año de fundación, crecimiento, galería de cultura
/// y valores DEJARON de estar omitidos el 29/8/2026: ver ADENDA más abajo y
/// `046_company_culture.sql`. Beneficios y oficinas con dirección siguen sin
/// tener dónde guardarse.
///
/// POLISH VISUAL 15/8/2026 — héroe con VIDEO cuando `empresa.videoUrl` existe
/// (la empresa grabó su pitch en la pantalla congelada
/// `EmpresaVideoPitchScreen`, pero hasta ahora ningún otro lugar de la app lo
/// mostraba). Sin video, se conserva el héroe de banner/degradado de
/// siempre — no se inventa un video.
///
/// Se evaluó pasar TODA la superficie a oscuro para acercarse más al PNG (que
/// es de fondo negro), pero se descartó: `MpSurface` documenta "perfil" como
/// superficie CLARA a propósito (junto con empresa/headhunter/formularios), y
/// forzar oscuro rompía el contraste de los títulos de sección (pensados
/// contra fondo claro). El héroe, en cambio, siempre fue un bloque oscuro
/// sobre cuerpo claro — el video sigue esa misma convención ya aprobada.
///
/// ADENDA 29/8/2026 — se agregó la tarjeta "Cultura de la empresa" (antes
/// OMITIDA, ver más arriba) porque Pedro pidió construirla en serio y ya
/// existe dónde guardarla (`046_company_culture.sql` + `CompanyCultureService`).
/// Es aditiva: no toca el héroe ni las métricas, sólo agrega una tarjeta más
/// en `_cuerpo()`, mismo patrón que `_ubicacion()`.
class EmpresaPerfilScreen extends StatefulWidget {
  /// Datos ya resueltos, para los golden tests.
  final PerfilEmpresa? previewData;

  const EmpresaPerfilScreen({super.key, this.previewData});

  @override
  State<EmpresaPerfilScreen> createState() => _EmpresaPerfilScreenState();
}

class _EmpresaPerfilScreenState extends State<EmpresaPerfilScreen> {
  PerfilEmpresa? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData;
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    // Si la carga falla o se cuelga, mostramos el estado de error con
    // "Reintentar" en vez de dejar la ruedita girando para siempre.
    PerfilEmpresa? data;
    try {
      data = await loadPerfilEmpresa().timeout(const Duration(seconds: 20));
    } catch (e, st) {
      debugPrint('MPLOYA perfil empresa: $e\n$st');
      data = null;
    }
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  /// Sólo cambia el DESTINO, no el diseño de esta pantalla (congelada): el
  /// formulario legacy concatenaba seis campos dentro de `about` y al reabrirlo
  /// no se podían separar. La edición nueva escribe columna por columna.
  Future<void> _editar() async {
    final empresa = _data?.empresa;
    if (empresa == null) return;
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaEditarPerfilScreen(empresa: empresa),
      ),
    );
    await _load();
  }

  Future<void> _compartir() async {
    final data = _data;
    if (data == null) return;
    await ShareService.instance.shareProfile(
      name: data.empresa.name,
      headline: data.empresa.headline,
      userId: data.empresa.id,
      accountType: 'empresa',
      avatarUrl: data.empresa.avatarUrl,
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : _data == null
            ? SafeArea(
                child: MpEmptyState(
                  icon: CupertinoIcons.building_2_fill,
                  title: tr('No pudimos cargar tu perfil'),
                  message: tr('Revisá tu conexión y volvé a intentar.'),
                  actionLabel: tr('Reintentar'),
                  onAction: _load,
                ),
              )
            : MpShellScope.isDesktop(context)
            ? _escritorio()
            : Column(
                children: [
                  if (MpShellScope.isDesktop(context)) _barraAcciones(),
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        CupertinoSliverRefreshControl(onRefresh: _load),
                        SliverToBoxAdapter(
                          // En escritorio el héroe es una tarjeta con bordes
                          // redondeados, no una franja de borde a borde.
                          child: MpShellScope.isDesktop(context)
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: MpTokens.screenPadding,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      MpDesk.radius,
                                    ),
                                    child: _hero(),
                                  ),
                                )
                              : _hero(),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            MpTokens.screenPadding,
                            MpTokens.space16,
                            MpTokens.screenPadding,
                            MpTokens.space24,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              ..._cuerpo(),
                              // 2/12/2026: Perfil está en la barra de abajo de
                              // la empresa; acá va lo de la cuenta y Cerrar
                              // sesión, a la vista.
                              if (!Navigator.of(context).canPop())
                                _cuentaMovil(),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!MpShellScope.isDesktop(context)) _barraAcciones(),
                ],
              ),
      ),
    );
  }

  Widget _cuentaMovil() {
    final s = context.mp;
    final items = <(IconData, String, String, VoidCallback)>[
      (CupertinoIcons.bell, tr('Alertas'), tr('Lo que pasó con tus vacantes'),
          () => requestEmpresaTabNotifier.value = 3),
      (CupertinoIcons.square_grid_2x2, tr('Herramientas'),
          tr('Informes, mapa y más'),
          () => requestEmpresaTabNotifier.value = 8),
      (CupertinoIcons.gear, tr('Cuenta y seguridad'),
          tr('Contraseña, avisos e idioma'),
          () => Navigator.of(context).push(
              CupertinoPageRoute<void>(builder: (_) => const SettingsScreen()))),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: MpTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Tu cuenta'),
              style: MpTokens.h2.copyWith(color: s.text, fontSize: 20)),
          const SizedBox(height: MpTokens.space8),
          Container(
            decoration: BoxDecoration(
              color: s.card,
              borderRadius: BorderRadius.circular(MpTokens.radiusLG),
              border: Border.all(color: s.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: items[i].$4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        border: i == 0
                            ? null
                            : Border(top: BorderSide(color: s.border)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: s.fill,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(items[i].$1, size: 18, color: s.text),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(items[i].$2,
                                    style: MpTokens.body.copyWith(
                                        color: s.text,
                                        fontWeight: FontWeight.w700)),
                                Text(items[i].$3,
                                    style: MpTokens.caption
                                        .copyWith(color: s.textSecondary)),
                              ],
                            ),
                          ),
                          Icon(CupertinoIcons.chevron_right,
                              size: 16, color: s.textSecondary),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MpTokens.space16),
          const BotonCerrarSesion(),
        ],
      ),
    );
  }

  // ── Héroe ──────────────────────────────────────────────────────────────────

  Widget _hero() {
    final e = _data!.empresa;
    final imagen = (e.bannerUrl?.isNotEmpty ?? false) ? e.bannerUrl : null;
    final video = (e.videoUrl?.isNotEmpty ?? false) ? e.videoUrl : null;

    return Stack(
      children: [
        if (video != null)
          _CompanyVideoPoster(videoUrl: video)
        else
          Container(
            height: 208,
            width: double.infinity,
            decoration: BoxDecoration(
              // Boceto 61: sin portada, franja amarilla de mploya.ai.
              // Sin portada (15/12/2026): azul noche de la portada de
              // mploya.ai, con el brillo arriba a la derecha.
              gradient: imagen == null
                  ? const RadialGradient(
                      center: Alignment(0.9, -1.2),
                      radius: 1.4,
                      colors: [MpTokens.navyGlow, MpTokens.navy],
                    )
                  : null,
              image: imagen == null
                  ? null
                  : DecorationImage(
                      image: NetworkImage(imagen),
                      fit: BoxFit.cover,
                    ),
            ),
          ),
        if (imagen != null && video == null)
          Container(
            height: 208,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000810), Color(0xCC000810)],
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MpTokens.screenPadding,
                vertical: MpTokens.space8,
              ),
              child: Row(
                children: [
                  if (Navigator.of(context).canPop() &&
                      !MpShellScope.isDesktop(context))
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          color: Color(0x66000810),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          CupertinoIcons.chevron_left,
                          size: 19,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _load,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: Color(0x66000810),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        CupertinoIcons.refresh,
                        size: 18,
                        color: Color(0xFFFFFFFF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: MpTokens.screenPadding,
          right: MpTokens.screenPadding,
          bottom: MpTokens.space16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // El logo va sobre una placa blanca, como en el PNG 39. Antes se
              // le pasaba blanco como color de relleno y el monograma —que el
              // componente dibuja siempre en blanco— quedaba invisible.
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: MpTokens.lightCard,
                  borderRadius: BorderRadius.circular(MpTokens.radiusLG),
                ),
                child: MpCompanyLogo(
                  name: _data!.empresa.name,
                  color: MpTokens.primary,
                  size: 48,
                  image: (_data!.empresa.avatarUrl?.isNotEmpty ?? false)
                      ? NetworkImage(_data!.empresa.avatarUrl!)
                      : null,
                ),
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _data!.empresa.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MpTokens.h1.copyWith(
                              color: const Color(0xFFFFFFFF),
                              fontSize: 23,
                            ),
                          ),
                        ),
                        if (_data!.empresa.isVerified) ...[
                          const SizedBox(width: 6),
                          const MpVerifiedBadge(size: 16),
                        ],
                      ],
                    ),
                    if (_data!.empresa.headline.isNotEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _data!.empresa.headline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: MpTokens.caption.copyWith(
                              color: const Color(0xE6FFFFFF),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x33FFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0x33FFFFFF),
                              ),
                            ),
                            child: Text(
                              tr('Empresa · Perfil público'),
                              style: MpTokens.micro.copyWith(
                                color: const Color(0xFFFFFFFF),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        tr('Empresa · Perfil público'),
                        style: MpTokens.caption.copyWith(
                          color: const Color(0xE6FFFFFF),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Cuerpo ─────────────────────────────────────────────────────────────────

  List<Widget> _cuerpo() {
    final data = _data!;

    return [
      Text(
        tr('Así te ven los candidatos'),
        style: MpTokens.micro.copyWith(color: context.mp.textTertiary),
      ),
      const SizedBox(height: MpTokens.space12),
      // El aviso de perfil incompleto va ARRIBA de las métricas: es lo que hay
      // que resolver, y debajo de ellas se perdía.
      if (data.perfilIncompleto) ...[
        _bannerIncompleto(),
        const SizedBox(height: MpTokens.space16),
      ],
      _metricas(),
      if (data.empresa.about?.isNotEmpty ?? false) ...[
        const SizedBox(height: MpTokens.space24),
        _sobreLaEmpresa(),
      ],
      if (data.empresa.location?.isNotEmpty ?? false) ...[
        const SizedBox(height: MpTokens.space24),
        _ubicacion(),
      ],
      if (data.sectores.isNotEmpty) ...[
        const SizedBox(height: MpTokens.space24),
        _sectores(),
      ],
      const SizedBox(height: MpTokens.space24),
      _culturaCard(),
      const SizedBox(height: MpTokens.space24),
      ..._vacantes(),
    ];
  }

  Widget _culturaCard() {
    final s = context.mp;
    final empresa = _data!.empresa;

    return MpCard(
      child: Row(
        children: [
          const MpIconTile(
            icon: CupertinoIcons.building_2_fill,
            color: MpTokens.catPurple,
            size: 42,
          ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Cultura de la empresa'),
                  style: MpTokens.title.copyWith(color: s.text, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('Video institucional, valores y el equipo.'),
                  style: MpTokens.caption.copyWith(color: s.textSecondary),
                ),
              ],
            ),
          ),
          MpButton(
            label: tr('Ver'),
            size: MpButtonSize.small,
            variant: MpButtonVariant.outline,
            onPressed: () => Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => CompanyCulturaScreen(
                  companyUserId: empresa.id,
                  companyName: empresa.name,
                ),
              ),
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          MpButton(
            label: tr('Subir'),
            size: MpButtonSize.small,
            onPressed: () async {
              await Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => EmpresaCulturaEditorScreen(empresa: empresa),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// Banda de métricas con divisores, la misma que usan la Shortlist y
  /// Guardados. Cuatro `MpStatTile` sueltos dejaban ~85pt por columna y
  /// "Postulaciones" se partía en "Postulacio/nes"; acá cada columna tiene el
  /// ancho completo entre divisores.
  Widget _metricas() {
    final s = context.mp;
    final data = _data!;

    final items = <({IconData icon, Color color, String valor, String etiqueta})>[
      (
        icon: CupertinoIcons.briefcase,
        color: MpTokens.primary,
        valor: '${data.vacantes.length}',
        etiqueta: tr('Vacantes'),
      ),
      (
        icon: CupertinoIcons.play_circle,
        color: MpTokens.catGreen,
        valor: '${data.vacantesActivas}',
        etiqueta: tr('Activas'),
      ),
      (
        icon: CupertinoIcons.person_2,
        color: MpTokens.catBlue,
        valor: data.postulacionesNoDisponibles ? '—' : '${data.postulaciones}',
        etiqueta: tr('Postulaciones'),
      ),
      // Sólo si alguien calificó de verdad: un 0.0 con estrella parecería una
      // mala reputación, y lo que pasa es que no hay reseñas.
      if (data.empresa.ratingCount > 0)
        (
          icon: CupertinoIcons.star_fill,
          color: MpTokens.premium,
          valor: data.empresa.ratingStars.toStringAsFixed(1),
          etiqueta: tr('Valoración'),
        ),
    ];

    if (MpShellScope.isDesktop(context)) {
      return MpStatRow(cards: [
        for (var i = 0; i < items.length; i++)
          MpStatCard(
            label: items[i].etiqueta,
            value: items[i].valor,
            icon: items[i].icon,
            accent: MpAccent.at(i),
          ),
      ]);
    }

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.symmetric(
        horizontal: MpTokens.space8,
        vertical: MpTokens.space16,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(width: 1, color: s.border),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(items[i].icon, size: 17, color: items[i].color),
                    const SizedBox(height: MpTokens.space8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        items[i].valor,
                        style: MpTokens.stat.copyWith(
                          color: s.text,
                          fontSize: 21,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        items[i].etiqueta,
                        style: MpTokens.micro.copyWith(
                          color: s.textSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bannerIncompleto() {
    return MpBanner(
      icon: CupertinoIcons.pencil_outline,
      title: tr('Tu perfil está incompleto'),
      message:
          tr('Los candidatos ven esta ficha antes de postularse. Sumá una descripción y un titular para que sepan quién sos.'),
      actionLabel: tr('Completar perfil'),
      onAction: _editar,
    );
  }

  Widget _sobreLaEmpresa() {
    final s = context.mp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Sobre {1}', {'1': _data!.empresa.name}),
          style: MpTokens.h2.copyWith(color: s.text),
        ),
        const SizedBox(height: MpTokens.space12),
        // En tarjeta, igual que el "Sobre el candidato" del perfil de candidato:
        // las dos fichas del producto tienen que leerse iguales.
        if (MpShellScope.isDesktop(context))
          _sobreEscritorio(_data!.empresa.about!)
        else
          SizedBox(
            width: double.infinity,
            child: MpCard(
              child: Text(
                _data!.empresa.about!,
                style: MpTokens.body.copyWith(color: s.textSecondary),
              ),
            ),
          ),
      ],
    );
  }

  /// "Sobre la empresa" en escritorio: el texto libre como párrafo y las
  /// líneas del tipo "Tamaño: 20 empleados" (que guarda el formulario viejo,
  /// con emoji adelante) como una grilla de datos con su ícono.
  Widget _sobreEscritorio(String about) {
    final d = MpDesk.of(context);
    final parrafos = <String>[];
    final datos = <(String, String)>[];
    final dato = RegExp(r'^[^\p{L}\p{N}]*([\p{L} ]{2,24}):\s*(.+)$', unicode: true);
    for (final linea in about.split('\n')) {
      final l = linea.trim();
      if (l.isEmpty || RegExp(r'^[-_—=─━\s]+$').hasMatch(l)) continue;
      final m = dato.firstMatch(l);
      if (m != null) {
        datos.add((m.group(1)!.trim(), m.group(2)!.trim()));
      } else {
        parrafos.add(l);
      }
    }
    IconData iconoDe(String k) {
      final x = k.toLowerCase();
      if (x.contains('tama') || x.contains('size') || x.contains('emple')) {
        return CupertinoIcons.person_3;
      }
      if (x.contains('fund') || x.contains('found')) return CupertinoIcons.calendar;
      if (x.contains('ubic') || x.contains('loca')) return CupertinoIcons.placemark;
      if (x.contains('modal')) return CupertinoIcons.house;
      if (x.contains('web') || x.contains('sitio')) return CupertinoIcons.globe;
      if (x.contains('tipo') || x.contains('type')) return CupertinoIcons.building_2_fill;
      return CupertinoIcons.info_circle;
    }

    return MpDeskCard(
      padding: const EdgeInsets.all(22),
      child: _contenidoSobre(parrafos, datos, iconoDe),
    );
  }

  Widget _contenidoSobre(
    List<String> parrafos,
    List<(String, String)> datos,
    IconData Function(String) iconoDe,
  ) {
    final d = MpDesk.of(context);
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (parrafos.isNotEmpty)
            Text(
              parrafos.join('\n'),
              style: TextStyle(fontSize: 14.5, height: 1.6, color: d.text),
            ),
          if (datos.isNotEmpty) ...[
            if (parrafos.isNotEmpty) const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 12.0;
                final cols = constraints.maxWidth > 800 ? 3 : 2;
                final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < datos.length; i++)
                      SizedBox(
                        width: w,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: d.page,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: MpAccent.at(i).soft,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  iconoDe(datos[i].$1),
                                  size: 16,
                                  color: MpAccent.at(i).color,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      datos[i].$1,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: d.text3,
                                      ),
                                    ),
                                    Text(
                                      datos[i].$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: d.text,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      );
  }

  /// Separa "Sobre la empresa" en párrafos libres y datos "Clave: valor".
  (List<String>, List<(String, String)>) _partirSobre(String about) {
    final parrafos = <String>[];
    final datos = <(String, String)>[];
    final dato = RegExp(r'^[^\p{L}\p{N}]*([\p{L} ]{2,24}):\s*(.+)$', unicode: true);
    for (final linea in about.split('\n')) {
      final l = linea.trim();
      if (l.isEmpty || RegExp(r'^[-_—=─━\s]+$').hasMatch(l)) continue;
      final m = dato.firstMatch(l);
      if (m != null) {
        datos.add((m.group(1)!.trim(), m.group(2)!.trim()));
      } else {
        parrafos.add(l);
      }
    }
    return (parrafos, datos);
  }

  static IconData _iconoDato(String k) {
    final x = k.toLowerCase();
    if (x.contains('tama') || x.contains('size') || x.contains('emple')) {
      return CupertinoIcons.person_3;
    }
    if (x.contains('fund') || x.contains('found')) return CupertinoIcons.calendar;
    if (x.contains('ubic') || x.contains('loca')) return CupertinoIcons.placemark;
    if (x.contains('modal')) return CupertinoIcons.house;
    if (x.contains('web') || x.contains('sitio')) return CupertinoIcons.globe;
    if (x.contains('tipo') || x.contains('type')) return CupertinoIcons.building_2_fill;
    if (x.contains('tech') || x.contains('stack')) {
      return CupertinoIcons.chevron_left_slash_chevron_right;
    }
    return CupertinoIcons.info_circle;
  }

  // ── Escritorio (muestra aprobada 26/11/2026) ─────────────────────────────────
  //
  // Portada azul con hojas de color, barra con logo, nombre y acciones; en el
  // centro el video de la empresa en un cuadrado grande; a la izquierda quiénes
  // son y sus datos; a la derecha números de color y lo que buscan; abajo las
  // vacantes abiertas.

  static const _posterColores = [
    Color(0xFFFFC531),
    Color(0xFF7FE0B6),
    Color(0xFF3E8EE8),
    Color(0xFFF26B3A),
    Color(0xFFB9A7FF),
  ];
  static const _suaves = [
    Color(0xFFE8F0FF),
    Color(0xFFEDE7FF),
    Color(0xFFDDF6EA),
    Color(0xFFFFF4D6),
  ];

  Widget _escritorio() {
    final data = _data!;
    final e = data.empresa;
    final (parrafos, datosSobre) = _partirSobre(e.about ?? '');
    final datos = [...datosSobre];
    final loc = e.location?.trim() ?? '';
    if (loc.isNotEmpty &&
        !datos.any((d) => d.$1.toLowerCase().startsWith('ubic'))) {
      datos.add((tr('Ubicación'), loc));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        48,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _portadaDesk(),
          if (data.perfilIncompleto) ...[
            const SizedBox(height: 20),
            _bannerIncompleto(),
          ],
          const SizedBox(height: 28),
          LayoutBuilder(
            builder: (context, c) {
              final lado = (c.maxWidth * 0.44).clamp(380.0, 560.0).toDouble();
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _caja(
                          titulo: tr('Sobre {1}', {'1': e.name}),
                          child: parrafos.isEmpty
                              ? _textoVacio(
                                  tr('Contales a los candidatos quiénes son, qué hacen y cómo es trabajar con ustedes.'),
                                  tr('Escribir descripción'),
                                  _editar,
                                )
                              : Text(
                                  parrafos.join('\n\n'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.55,
                                    color: MpTokens.ink,
                                  ),
                                ),
                        ),
                        if (datos.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _caja(child: _datos(datos)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  SizedBox(width: lado, height: lado, child: _videoCuadrado()),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _numero(
                          '${data.vacantes.length}',
                          tr('vacantes publicadas'),
                          const Color(0xFFFFC531),
                        ),
                        const SizedBox(height: 16),
                        _numero(
                          '${data.vacantesActivas}',
                          tr('vacantes activas'),
                          const Color(0xFF7FE0B6),
                        ),
                        const SizedBox(height: 16),
                        _numero(
                          data.postulacionesNoDisponibles
                              ? '—'
                              : '${data.postulaciones}',
                          tr('postulaciones'),
                          const Color(0xFFB9A7FF),
                        ),
                        if (data.sectores.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _caja(
                            titulo: tr('Lo que buscamos'),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (var i = 0; i < data.sectores.length; i++)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 13, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: _suaves[i % _suaves.length],
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      data.sectores[i],
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: MpTokens.ink,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        _tarjetaCultura(),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(top: 40, bottom: 14),
            child: Text(
              tr('Vacantes abiertas en {1}', {'1': e.name}),
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 26,
                letterSpacing: -0.5,
                color: MpTokens.ink,
              ),
            ),
          ),
          _filaVacantes(),
        ],
      ),
    );
  }

  Widget _portadaDesk() {
    final e = _data!.empresa;
    final banner = (e.bannerUrl?.isNotEmpty ?? false) ? e.bannerUrl : null;

    Widget hoja(double w, double h, Color c, double ang) => Transform.rotate(
          angle: ang,
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 150,
          decoration: BoxDecoration(
            color: MpTokens.primary,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
            image: banner == null
                ? null
                : DecorationImage(
                    image: NetworkImage(banner),
                    fit: BoxFit.cover,
                  ),
          ),
          clipBehavior: Clip.antiAlias,
          child: banner != null
              ? null
              : Stack(
                  children: [
                    Positioned(
                        right: 220,
                        top: 30,
                        child: hoja(160, 200, const Color(0xFFFFC531), -0.17)),
                    Positioned(
                        right: 90,
                        top: 40,
                        child: hoja(160, 200, const Color(0xFF7FE0B6), 0.14)),
                    Positioned(
                        right: -20,
                        top: 20,
                        child: hoja(140, 180, const Color(0xFFB9A7FF), 0.28)),
                  ],
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
          decoration: const BoxDecoration(
            color: MpTokens.lightCard,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            border: Border(
              left: BorderSide(color: MpTokens.lightBorder),
              right: BorderSide(color: MpTokens.lightBorder),
              bottom: BorderSide(color: MpTokens.lightBorder),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Transform.translate(
                offset: const Offset(0, -40),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: MpTokens.lightCard,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: MpTokens.ink, width: 2),
                    boxShadow: MpTokens.hardShadow(),
                  ),
                  child: MpCompanyLogo(
                    name: e.name,
                    color: MpTokens.primary,
                    size: 104,
                    image: (e.avatarUrl?.isNotEmpty ?? false)
                        ? NetworkImage(e.avatarUrl!)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 22),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              e.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 41.5,
                                height: 1,
                                letterSpacing: -1,
                                color: MpTokens.ink,
                              ),
                            ),
                          ),
                          if (e.isVerified) ...[
                            const SizedBox(width: 10),
                            const MpVerifiedBadge(size: 24),
                          ],
                        ],
                      ),
                      if (e.headline.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          e.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            color: MpTokens.lightTextSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chipPerfil('● ${tr('Perfil público')}',
                              const Color(0xFFDDF6EA), const Color(0xFF0E7A4F)),
                          _chipPerfil(
                            tr(_data!.vacantesActivas == 1
                                ? '{1} vacante activa'
                                : '{1} vacantes activas',
                                {'1': _data!.vacantesActivas}),
                            const Color(0xFFE8F0FF),
                            MpTokens.primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              MpButton(
                label: tr('Compartir'),
                icon: CupertinoIcons.share,
                variant: MpButtonVariant.outline,
                onPressed: _compartir,
              ),
              const SizedBox(width: 10),
              MpButton(
                label: tr('Editar perfil'),
                icon: CupertinoIcons.pencil,
                onPressed: _editar,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chipPerfil(String label, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );

  Widget _caja({String? titulo, required Widget child}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: MpTokens.lightCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: MpTokens.lightBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (titulo != null) ...[
              Text(
                titulo,
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 20.5,
                  letterSpacing: -0.4,
                  color: MpTokens.ink,
                ),
              ),
              const SizedBox(height: 10),
            ],
            child,
          ],
        ),
      );

  Widget _datos(List<(String, String)> datos) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 300 ? 2 : 1;
        final w = (c.maxWidth - 10 * (cols - 1)) / cols;
        return Wrap(
          spacing: 10,
          children: [
            for (var i = 0; i < datos.length; i++)
              SizedBox(
                width: w,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _suaves[i % _suaves.length],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(_iconoDato(datos[i].$1),
                            size: 17, color: MpTokens.ink),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              datos[i].$1,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF6B7585),
                              ),
                            ),
                            Text(
                              datos[i].$2,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: MpTokens.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _numero(String valor, String etiqueta, Color fondo) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              valor,
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 41.5,
                height: 1,
                color: MpTokens.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              etiqueta,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: MpTokens.ink,
              ),
            ),
          ],
        ),
      );

  Widget _videoCuadrado() {
    final e = _data!.empresa;
    final video = (e.videoUrl?.isNotEmpty ?? false) ? e.videoUrl : null;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: video != null
            ? () => Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (_) => _CompanyVideoPlayerPage(videoUrl: video),
                  ),
                )
            : () async {
                await Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (_) => EmpresaCulturaEditorScreen(empresa: e),
                  ),
                );
                await _load();
              },
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF13203A),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: MpTokens.ink, width: 2),
            boxShadow: MpTokens.hardShadow(y: 8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (video != null)
                  _PrimerCuadro(videoUrl: video)
                else
                  ColoredBox(
                    color: MpTokens.primary,
                    child: Center(
                      child: Icon(CupertinoIcons.videocam_fill,
                          size: 80, color: const Color(0x59FFFFFF)),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.55, 1],
                      colors: [Color(0x000E1A3D), Color(0xCC0E1A3D)],
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  top: 20,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC531),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: MpTokens.ink, width: 1.5),
                    ),
                    child: Text(
                      tr('Video de la empresa'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: MpTokens.ink,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFFFF),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                      ],
                    ),
                    child: Icon(
                      video != null
                          ? CupertinoIcons.play_fill
                          : CupertinoIcons.add,
                      size: 38,
                      color: MpTokens.ink,
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        video != null
                            ? tr('Conocé al equipo de {1}', {'1': e.name})
                            : tr('Sumá el video de tu empresa'),
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 27.5,
                          height: 1.05,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        video != null
                            ? tr('Lo que ven los candidatos antes de postularse')
                            : tr('60 segundos: es lo primero que miran los candidatos.'),
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xD9FFFFFF),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filaVacantes() {
    final vacantes = _data!.vacantes;
    if (vacantes.isEmpty) {
      return _caja(
        child: _textoVacio(
          tr('Todavía no publicaste vacantes.'),
          tr('Publicar vacante'),
          () async {
            await Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => const EmpresaPublicarVacanteScreen(),
              ),
            );
            await _load();
          },
        ),
      );
    }
    final muestra = vacantes.take(5).toList();
    return Row(
      children: [
        for (var i = 0; i < 5; i++) ...[
          if (i > 0) const SizedBox(width: 14),
          Expanded(
            child: i < muestra.length
                ? MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) =>
                              EmpresaVacanteDetalleScreen(vacante: muestra[i]),
                        ),
                      ),
                      child: Container(
                        height: 130,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: _posterColores[i % _posterColores.length],
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              muestra[i].titulo.isEmpty
                                  ? muestra[i].titulo
                                  : muestra[i].titulo[0].toUpperCase() +
                                      muestra[i].titulo.substring(1),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 20.5,
                                height: 1.05,
                                color: MpTokens.ink,
                              ),
                            ),
                            Text(
                              '${tr('Ver')} →',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: MpTokens.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }

  Widget _portadaEscritorio() {
    final d = MpDesk.of(context);
    final e = _data!.empresa;
    final banner = (e.bannerUrl?.isNotEmpty ?? false) ? e.bannerUrl : null;
    final video = (e.videoUrl?.isNotEmpty ?? false) ? e.videoUrl : null;
    const alturaPortada = 170.0;

    return Container(
      height: 296,
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: d.border),
        boxShadow: const [
          BoxShadow(color: Color(0x0A0F172A), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Portada: imagen de la empresa o el degradado de marca con luces.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: alturaPortada,
            child: Container(
              decoration: BoxDecoration(
                gradient: banner == null ? kMpHeroGradient : null,
                image: banner == null
                    ? null
                    : DecorationImage(
                        image: NetworkImage(banner),
                        fit: BoxFit.cover,
                      ),
              ),
              child: banner == null
                  ? Stack(
                      children: [
                        Positioned(
                          right: -40,
                          top: -110,
                          child: _luz(300, 0.10),
                        ),
                        Positioned(
                          left: 260,
                          bottom: -140,
                          child: _luz(240, 0.07),
                        ),
                      ],
                    )
                  : null,
            ),
          ),
          // Acciones sobre la portada.
          Positioned(
            right: 18,
            top: 18,
            child: Row(
              children: [
                if (video != null) ...[
                  _pildoraPortada(
                    CupertinoIcons.play_fill,
                    tr('Ver video'),
                    () => Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => _CompanyVideoPlayerPage(videoUrl: video),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _pildoraPortada(CupertinoIcons.refresh, null, _load),
              ],
            ),
          ),
          // Logo montado sobre el borde de la portada.
          Positioned(
            left: 28,
            top: alturaPortada - 48,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: d.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F0F172A),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: MpCompanyLogo(
                name: e.name,
                color: MpTokens.primary,
                size: 92,
                image: (e.avatarUrl?.isNotEmpty ?? false)
                    ? NetworkImage(e.avatarUrl!)
                    : null,
              ),
            ),
          ),
          // Identidad.
          Positioned(
            left: 28 + 102 + 20,
            right: 300,
            top: alturaPortada + 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
      fontFamily: 'Titulos',
                          fontSize: 20.5,
                          fontWeight: FontWeight.w400,
                          letterSpacing: -0.5,
                          color: d.text,
                        ),
                      ),
                    ),
                    if (e.isVerified) ...[
                      const SizedBox(width: 8),
                      const MpVerifiedBadge(size: 18),
                    ],
                  ],
                ),
                if (e.headline.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    e.headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, color: d.text2),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    MpTag(
                      label: tr('Perfil público'),
                      accent: MpAccent.teal,
                      dot: true,
                    ),
                    if (e.location?.isNotEmpty ?? false)
                      MpTag(
                        label: e.location!,
                        icon: CupertinoIcons.placemark,
                      ),
                    MpTag(
                      label: tr(_data!.vacantesActivas == 1 ? '{1} vacante activa' : '{1} vacantes activas', {'1': _data!.vacantesActivas}),
                      accent: MpAccent.blue,
                      icon: CupertinoIcons.briefcase,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 24,
            top: alturaPortada + 22,
            child: Row(
              children: [
                MpButton(
                  label: tr('Compartir'),
                  icon: CupertinoIcons.share,
                  variant: MpButtonVariant.neutral,
                  onPressed: _compartir,
                ),
                const SizedBox(width: 8),
                MpButton(
                  label: tr('Editar perfil'),
                  icon: CupertinoIcons.pencil,
                  onPressed: _editar,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _luz(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFFFFFF).withValues(alpha: alpha),
        ),
      );

  Widget _pildoraPortada(IconData icon, String? label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 10 : 14),
          decoration: BoxDecoration(
            color: const Color(0x33FFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x40FFFFFF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: const Color(0xFFFFFFFF)),
              if (label != null) ...[
                const SizedBox(width: 7),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Tarjeta de sección con ícono de color y título.
  Widget _tarjeta({
    required IconData icono,
    required MpAccent acento,
    required String titulo,
    String? subtitulo,
    Widget? accion,
    required Widget child,
  }) {
    final d = MpDesk.of(context);
    return MpDeskCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: acento.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icono, size: 17, color: acento.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: d.text,
                      ),
                    ),
                    if (subtitulo != null)
                      Text(
                        subtitulo,
                        style: TextStyle(fontSize: 12.5, color: d.text2),
                      ),
                  ],
                ),
              ),
              if (accion != null) accion,
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }

  Widget _textoVacio(String texto, String accion, VoidCallback onTap) {
    final d = MpDesk.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(texto, style: TextStyle(fontSize: 14, color: d.text2)),
        ),
        const SizedBox(width: 12),
        MpButton(
          label: accion,
          variant: MpButtonVariant.outline,
          size: MpButtonSize.small,
          onPressed: onTap,
        ),
      ],
    );
  }

  Widget _tarjetaMetricas() {
    final d = MpDesk.of(context);
    final data = _data!;
    final filas = <(IconData, MpAccent, String, String)>[
      (CupertinoIcons.briefcase, MpAccent.blue, tr('Vacantes publicadas'),
          '${data.vacantes.length}'),
      (CupertinoIcons.play_circle, MpAccent.teal, tr('Vacantes activas'),
          '${data.vacantesActivas}'),
      (CupertinoIcons.person_2, MpAccent.violet, tr('Postulaciones'),
          data.postulacionesNoDisponibles ? '—' : '${data.postulaciones}'),
      if (data.empresa.ratingCount > 0)
        (CupertinoIcons.star_fill, MpAccent.amber, tr('Valoración'),
            data.empresa.ratingStars.toStringAsFixed(1)),
    ];
    return MpDeskCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Así te ven los candidatos'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: d.text2,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < filas.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Container(height: 1, color: d.border),
              ),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: filas[i].$2.soft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(filas[i].$1, size: 17, color: filas[i].$2.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    filas[i].$3,
                    style: TextStyle(fontSize: 14, color: d.text),
                  ),
                ),
                Text(
                  filas[i].$4,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: d.text,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaVideo() {
    final d = MpDesk.of(context);
    final video = _data!.empresa.videoUrl;
    final tiene = video?.isNotEmpty ?? false;
    return MpDeskCard(
      padding: EdgeInsets.zero,
      onTap: tiene
          ? () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => _CompanyVideoPlayerPage(videoUrl: video!),
                ),
              )
          : () async {
              await Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) =>
                      EmpresaCulturaEditorScreen(empresa: _data!.empresa),
                ),
              );
              await _load();
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 150,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
              ),
            ),
            child: Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: Color(0x33FFFFFF),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  tiene ? CupertinoIcons.play_fill : CupertinoIcons.videocam_fill,
                  size: 22,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Video de la empresa'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: d.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tiene
                      ? tr('Lo que ven los candidatos antes de postularse.')
                      : tr('Sumá un video de 60 segundos: es lo primero que miran los candidatos.'),
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: d.text2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaCultura() {
    final e = _data!.empresa;
    return _tarjeta(
      icono: CupertinoIcons.heart_fill,
      acento: MpAccent.rose,
      titulo: tr('Cultura de la empresa'),
      subtitulo: tr('Video institucional, valores y el equipo.'),
      child: Row(
        children: [
          Expanded(
            child: MpButton(
              label: tr('Ver'),
              variant: MpButtonVariant.neutral,
              size: MpButtonSize.small,
              expand: true,
              onPressed: () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => CompanyCulturaScreen(
                    companyUserId: e.id,
                    companyName: e.name,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: MpButton(
              label: tr('Subir'),
              size: MpButtonSize.small,
              expand: true,
              onPressed: () async {
                await Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (_) => EmpresaCulturaEditorScreen(empresa: e),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaVacantes() {
    final d = MpDesk.of(context);
    final vacantes = _data!.vacantes;
    return _tarjeta(
      icono: CupertinoIcons.briefcase_fill,
      acento: MpAccent.teal,
      titulo: tr('Vacantes activas'),
      subtitulo: tr('Lo que encuentran los candidatos que entran a tu perfil.'),
      child: vacantes.isEmpty
          ? _textoVacio(
              tr('Todavía no publicaste vacantes.'),
              tr('Publicar vacante'),
              () async {
                await Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (_) => const EmpresaPublicarVacanteScreen(),
                  ),
                );
                await _load();
              },
            )
          : Column(
              children: [
                for (final v in vacantes.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: MpDeskCard(
                      accentOnHover: MpAccent.forText(v.titulo).color,
                      padding: const EdgeInsets.all(12),
                      onTap: () async {
                        await Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) =>
                                EmpresaVacanteDetalleScreen(vacante: v),
                          ),
                        );
                        await _load();
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: MpAccent.forText(v.titulo).soft,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              v.confidencial
                                  ? CupertinoIcons.lock_fill
                                  : CupertinoIcons.briefcase_fill,
                              size: 18,
                              color: MpAccent.forText(v.titulo).color,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  v.titulo.isEmpty
                                      ? v.titulo
                                      : v.titulo[0].toUpperCase() +
                                          v.titulo.substring(1),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: d.text,
                                  ),
                                ),
                                Text(
                                  [
                                    if (v.modalidad != null) v.modalidad!,
                                    if (v.ubicacion != null) v.ubicacion!,
                                    '${v.candidatos} ${tr(v.candidatos == 1 ? 'candidato' : 'candidatos')}',
                                  ].join('  ·  '),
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
                          MpTag(
                            label: v.estado == VacanteEstado.pausada
                                ? tr('Pausada')
                                : tr('Activa'),
                            accent: v.estado == VacanteEstado.pausada
                                ? MpAccent.amber
                                : MpAccent.teal,
                            dot: true,
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            CupertinoIcons.chevron_right,
                            size: 13,
                            color: d.text3,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _ubicacion() {
    final s = context.mp;

    return MpCard(
      child: Row(
        children: [
          const MpIconTile(
            icon: CupertinoIcons.placemark_fill,
            color: MpTokens.catOrange,
            size: 42,
          ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Ubicación'),
                  style: MpTokens.caption.copyWith(color: s.textSecondary),
                ),
                Text(
                  _data!.empresa.location!,
                  style: MpTokens.label.copyWith(color: s.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectores() {
    final s = context.mp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Qué buscamos'), style: MpTokens.h2.copyWith(color: s.text)),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('Las habilidades que más pedís en tus vacantes.'),
          style: MpTokens.micro.copyWith(color: s.textTertiary),
        ),
        const SizedBox(height: MpTokens.space12),
        Wrap(
          spacing: MpTokens.space8,
          runSpacing: MpTokens.space8,
          children: [for (final t in _data!.sectores) MpTagChip(label: t)],
        ),
      ],
    );
  }

  List<Widget> _vacantes() {
    final s = context.mp;
    final vacantes = _data!.vacantes;

    if (vacantes.isEmpty) {
      return [
        MpCard(
          padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
          child: MpEmptyState(
            icon: CupertinoIcons.briefcase,
            title: tr('Todavía no publicaste vacantes'),
            message:
                tr('Los candidatos que entren a tu perfil no van a encontrar a qué postularse.'),
            actionLabel: tr('Publicar vacante'),
            onAction: () async {
              await Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => const EmpresaPublicarVacanteScreen(),
                ),
              );
              await _load();
            },
          ),
        ),
      ];
    }

    return [
      Text(tr('Vacantes activas'), style: MpTokens.h2.copyWith(color: s.text)),
      const SizedBox(height: MpTokens.space12),
      for (final v in vacantes.take(6)) ...[
        _filaVacante(v),
        const SizedBox(height: MpTokens.space8),
      ],
    ];
  }

  Widget _filaVacante(Vacante v) {
    return MpListRow(
      leading: MpIconTile(
        icon: v.confidencial
            ? CupertinoIcons.lock_fill
            : CupertinoIcons.briefcase_fill,
        color: v.confidencial ? MpTokens.catIndigo : MpTokens.primary,
        size: 42,
      ),
      title: v.titulo,
      subtitle: [
        if (v.modalidad != null) v.modalidad!,
        if (v.ubicacion != null) v.ubicacion!,
        '${v.candidatos} ${tr(v.candidatos == 1 ? 'candidato' : 'candidatos')}',
      ].join('  ·  '),
      badge: v.estado == VacanteEstado.pausada
          ? MpStatusBadge(label: tr('Pausada'), status: MpStatus.paused)
          : null,
      onTap: () async {
        await Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => EmpresaVacanteDetalleScreen(vacante: v),
          ),
        );
        await _load();
      },
    );
  }

  // ── Barra de acciones ──────────────────────────────────────────────────────

  Widget _barraAcciones() {
    final s = context.mp;

    // Escritorio: dos botones de su tamaño, alineados a la derecha, sin la
    // barra fija de celular de borde a borde.
    if (MpShellScope.isDesktop(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          MpTokens.screenPadding,
          0,
          MpTokens.screenPadding,
          MpTokens.space12,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            MpButton(
              label: tr('Compartir'),
              icon: CupertinoIcons.share,
              variant: MpButtonVariant.neutral,
              onPressed: _compartir,
            ),
            const SizedBox(width: MpTokens.space8),
            MpButton(
              label: tr('Editar perfil'),
              icon: CupertinoIcons.pencil,
              onPressed: _editar,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MediaQuery.of(context).padding.bottom + MpTokens.space12,
      ),
      decoration: BoxDecoration(
        color: s.card,
        border: Border(top: BorderSide(color: s.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: MpButton(
              label: tr('Compartir'),
              icon: CupertinoIcons.share,
              variant: MpButtonVariant.neutral,
              expand: true,
              onPressed: _compartir,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          // Mitad y mitad: con 2/3 para "Editar perfil", "Compartir" quedaba
          // truncado en "Comp…" a 393pt.
          Expanded(
            child: MpButton(
              label: tr('Editar perfil'),
              icon: CupertinoIcons.pencil,
              expand: true,
              onPressed: _editar,
            ),
          ),
        ],
      ),
    );
  }
}

/// Póster tocable del video de la empresa: degradado + botón de play. No
/// decodifica el video acá (evita el costo de un `VideoPlayerController` sólo
/// para mostrar un cuadro); reproduce a pantalla completa al tocar.
class _CompanyVideoPoster extends StatelessWidget {
  final String videoUrl;

  const _CompanyVideoPoster({required this.videoUrl});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => _CompanyVideoPlayerPage(videoUrl: videoUrl),
        ),
      ),
      child: Container(
        height: 208,
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0D1A32), Color(0xFF1A2B4A), Color(0xFF0D1A32)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: const Color(0x33FFFFFF),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0x40FFFFFF)),
                ),
                child: const Icon(
                  CupertinoIcons.play_fill,
                  size: 26,
                  color: Color(0xFFFFFFFF),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr('Video de la empresa'),
                style: MpTokens.label.copyWith(
                  color: const Color(0xE6FFFFFF),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reproductor a pantalla completa del video de la empresa. Sin datos de
/// muestra: si falla la carga, muestra el error real, no un video de relleno.
class _CompanyVideoPlayerPage extends StatefulWidget {
  final String videoUrl;

  const _CompanyVideoPlayerPage({required this.videoUrl});

  @override
  State<_CompanyVideoPlayerPage> createState() =>
      _CompanyVideoPlayerPageState();
}

class _CompanyVideoPlayerPageState extends State<_CompanyVideoPlayerPage> {
  VideoPlayerController? _controller;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    // En el celular sale de la caché si ya se vio (3/12/2026).
    VideoCache.controlador(widget.videoUrl).then((controller) async {
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      await controller.initialize();
      if (!mounted) return;
      setState(() {});
      controller.play();
    }).catchError((Object _) {
      if (mounted) setState(() => _hasError = true);
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return CupertinoPageScaffold(
      backgroundColor: MpTokens.darkBg,
      child: Stack(
        children: [
          Center(
            child: _hasError
                ? Text(
                    tr('No pudimos cargar el video.'),
                    style: MpTokens.body.copyWith(
                      color: const Color(0xFFFFFFFF),
                    ),
                  )
                : !ready
                ? const CupertinoActivityIndicator(
                    radius: 15,
                    color: Color(0xFFFFFFFF),
                  )
                : GestureDetector(
                    onTap: () => setState(() {
                      controller.value.isPlaying
                          ? controller.pause()
                          : controller.play();
                    }),
                    child: AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    ),
                  ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + MpTokens.space8,
            left: MpTokens.screenPadding,
            child: GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: Color(0x66000810),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  CupertinoIcons.xmark,
                  size: 18,
                  color: Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Primer cuadro del video de la empresa, quieto y sin sonido, para el
/// cuadrado del perfil en la compu. Si no carga, queda el fondo azul.
class _PrimerCuadro extends StatefulWidget {
  final String videoUrl;
  const _PrimerCuadro({required this.videoUrl});

  @override
  State<_PrimerCuadro> createState() => _PrimerCuadroState();
}

class _PrimerCuadroState extends State<_PrimerCuadro> {
  VideoPlayerController? _c;
  bool _listo = false;

  @override
  void initState() {
    super.initState();
    VideoCache.controlador(widget.videoUrl).then((c) async {
      if (!mounted) {
        c.dispose();
        return;
      }
      _c = c;
      c.setVolume(0);
      await c.initialize();
      if (!mounted) return;
      try {
        await c.seekTo(const Duration(milliseconds: 300));
      } catch (_) {}
      if (mounted) setState(() => _listo = true);
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (!_listo || c == null) {
      return const ColoredBox(color: Color(0xFF1F5ED9));
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: c.value.size.width,
        height: c.value.size.height,
        child: VideoPlayer(c),
      ),
    );
  }
}
