import 'package:flutter/cupertino.dart';

import '../../theme/mploya_tokens.dart';
import 'mp_banda.dart';
import 'mp_surface.dart';
import '../../l10n/tr.dart';

/// Un destino de la barra inferior.
class MpNavItem {
  /// Ícono de la pestaña sin elegir (de línea).
  final IconData icon;

  /// Ícono de la pestaña elegida (relleno). Si falta, se usa [icon].
  final IconData? activeIcon;
  final String label;

  /// Contador rojo sobre el ícono (mensajes sin leer).
  final int badge;

  const MpNavItem({
    required this.icon,
    required this.label,
    this.activeIcon,
    this.badge = 0,
  });
}

/// Barra inferior de 5 posiciones con acción central elevada.
///
/// Es la misma estructura en los tres roles, solo cambian las etiquetas —
/// medido en los mockups:
///   Candidato   Inicio · Explorar · (+) · Mensajes · Perfil
///   Empresa     Inicio · Candidatos · (+) · Mensajes · Empresa
///   Headhunter  Dashboard · Clientes · (+) · Búsquedas · Talent Pool
///
/// Por eso [items] debe traer exactamente 4 elementos: la acción central no es
/// una pestaña, es un botón de creación.
class MpBottomNav extends StatelessWidget {
  final List<MpNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Acción central (publicar / crear).
  final VoidCallback? onCenterTap;

  /// Etiqueta bajo el botón central. En algunos mockups aparece ("Publicar") y
  /// en otros el botón va sin texto.
  final String? centerLabel;

  final IconData centerIcon;

  /// Ancla para el coach mark que explica qué hay detrás del botón central
  /// (CoachMarkService.showPlusButtonTour). Opcional: si no se pasa, no se
  /// puede anclar ningún tour a este botón.
  final GlobalKey? centerButtonKey;

  const MpBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.onCenterTap,
    this.centerLabel,
    this.centerIcon = CupertinoIcons.add,
    this.centerButtonKey,
  }) : assert(items.length == 4, 'La barra lleva 4 pestañas + acción central');

  /// Alto de la barra (sin la zona de gestos del sistema).
  static const double _barHeight = 66;

  /// Alto total que ocupa la barra (para dejar espacio al contenido).
  /// 8/12/2026 (Pedro): la barra va de borde a borde, pegada abajo, como
  /// Instagram o TikTok; antes flotaba con margen y esquinas redondeadas.
  static double totalHeight(BuildContext context) =>
      _barHeight + MediaQuery.paddingOf(context).bottom;

  static const Color _ink = MpTokens.ink;
  static const Color _muted = MpTokens.navMuted;

  @override
  Widget build(BuildContext context) {
    final s = context.mp;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      width: double.infinity,
      // El fondo llega hasta abajo de todo (detrás de la zona de gestos).
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: s.isDark ? s.card : const Color(0xFFFFFFFF),
        border: Border(
          top: BorderSide(
            color: s.isDark ? s.border : const Color(0xFFE4E7EE),
          ),
        ),
      ),
      child: Container(
        height: _barHeight,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            Expanded(child: _tab(context, 0)),
            Expanded(child: _tab(context, 1)),
            Expanded(child: _centerButton(context)),
            Expanded(child: _tab(context, 2)),
            Expanded(child: _tab(context, 3)),
          ],
        ),
      ),
    );
  }

  /// Alto de la zona del ícono, igual en las pestañas y en el botón central,
  /// para que todas las etiquetas queden en la misma línea (2/12/2026: la del
  /// botón central quedaba más abajo).
  static const double _iconZone = 32;

  Widget _label(String text, Color color, bool active) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 10.5,
          height: 1.1,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      );

  Widget _tab(BuildContext context, int index) {
    final s = context.mp;
    final item = items[index];
    final active = index == currentIndex;
    final color = active ? (s.isDark ? s.text : _ink) : _muted;
    final icono = active ? (item.activeIcon ?? item.icon) : item.icon;

    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        button: true,
        selected: active,
        label: tr(item.label),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: _iconZone,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Estilo de la portada (15/12/2026): la pestaña elegida
                  // lleva una rayita amarilla arriba, pegada al borde de la
                  // barra, en vez de una pastilla detrás del ícono.
                  Positioned(
                    top: -((_barHeight - _iconZone - 3 - 12) / 2) + 1,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      width: active ? 28 : 0,
                      height: 3,
                      decoration: BoxDecoration(
                        color: MpTokens.gold,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Icon(icono, size: 22, color: color),
                  if (item.badge > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      left: 22,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          constraints:
                              const BoxConstraints(minWidth: 16, minHeight: 16),
                          decoration: BoxDecoration(
                            color: MpTokens.gold,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                                color: const Color(0xFFFFFFFF), width: 1.5),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            item.badge > 99 ? '99+' : '${item.badge}',
                            style: const TextStyle(
                              color: MpTokens.ink,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'Plus Jakarta Sans',
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            _label(tr(item.label), color, active),
          ],
        ),
      ),
    );
  }

  Widget _centerButton(BuildContext context) {
    final s = context.mp;
    final texto = centerLabel ?? tr('Crear');
    return GestureDetector(
      key: centerButtonKey,
      onTap: onCenterTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        button: true,
        label: texto,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: _iconZone,
              child: Center(
                child: Container(
                  width: 50,
                  height: 32,
                  // Acción principal en amarillo, como los botones de la
                  // portada (15/12/2026).
                  decoration: BoxDecoration(
                    color: MpTokens.gold,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: MpTokens.goldDeep.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(centerIcon, size: 22, color: _ink),
                ),
              ),
            ),
            const SizedBox(height: 3),
            _label(texto, s.isDark ? s.text : _ink, true),
          ],
        ),
      ),
    );
  }
}

/// Botón cuadrado suave. Es el "atrás" y el de acciones del encabezado móvil:
/// 40×40, radio 14, relleno tenue — no un chevron desnudo.
class MpIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;

  /// Relleno sólido en el acento, con el ícono en blanco (el "+" del header de
  /// `headhunter clientes.png`).
  final bool solid;

  final Color? color;
  final double size;

  const MpIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.solid = false,
    this.color,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.mp;

    // Sobre el encabezado azul: cuadrado translúcido (15/12/2026).
    if (MpSobreAzul.de(context)) {
      return GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 38,
          height: 38,
          decoration: mpBotonAzulDeco(principal: solid),
          child: Icon(icon,
              size: 18,
              color: solid ? MpTokens.ink : const Color(0xFFFFFFFF)),
        ),
      );
    }

    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      // Estilo mploya.ai (bocetos de celular): círculo con borde tinta.
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: solid
              ? (color ?? MpTokens.ink)
              : (s.isDark ? const Color(0x00000000) : const Color(0xFFFFFFFF)),
          shape: BoxShape.circle,
          border: solid
              ? null
              : Border.all(
                  color: s.isDark ? s.text : MpTokens.ink, width: 1.5),
        ),
        child: Icon(
          icon,
          size: size * 0.42,
          color: solid
              ? const Color(0xFFFFFFFF)
              : (s.isDark ? s.text : MpTokens.ink),
        ),
      ),
    );
  }
}

/// Encabezado de pantalla móvil: atrás, título grande con subtítulo y acciones.
class MpHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Centra el título entre el atrás y las acciones, en vez de alinearlo a la
  /// izquierda en tamaño grande.
  final bool centerTitle;

  const MpHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.actions = const [],
    this.centerTitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.mp;

    final titleBlock = Column(
      crossAxisAlignment:
          centerTitle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: centerTitle
              ? MpTokens.title.copyWith(color: s.text)
              : MpTokens.h1.copyWith(color: s.text),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: MpTokens.space4),
          Text(
            subtitle!,
            textAlign: centerTitle ? TextAlign.center : TextAlign.start,
            style: MpTokens.caption.copyWith(color: s.textSecondary),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MpTokens.space16,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onBack != null) ...[
            MpIconButton(
              icon: CupertinoIcons.chevron_left,
              onPressed: onBack,
            ),
            const SizedBox(width: MpTokens.space12),
          ],
          Expanded(child: titleBlock),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: MpTokens.space12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: MpTokens.space8),
                  actions[i],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ESCRITORIO
//
// 12 de los 87 mockups no son móviles: son pantallas anchas con barra lateral
// oscura fija a la izquierda y contenido claro a la derecha
// (`creditos y planes.png`, `analytics de vacantes.png`, `candidatos
// conidenciales.png`, `busqueda global de talento.png`, …).
// Esa barra es SIEMPRE oscura, incluso cuando el contenido es claro.
// ─────────────────────────────────────────────────────────────────────────────

/// Punto de corte a partir del cual se usa el shell de escritorio.
const double kMpWideBreakpoint = 900;

bool mpIsWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kMpWideBreakpoint;

class MpSidebarItem {
  final IconData icon;
  final String label;
  final int badge;

  const MpSidebarItem({
    required this.icon,
    required this.label,
    this.badge = 0,
  });
}

/// Barra lateral oscura del shell de escritorio.
class MpSidebar extends StatelessWidget {
  final List<MpSidebarItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Marca superior (normalmente [MpWordmark] en su variante para oscuro).
  final Widget? header;

  /// Tarjeta promocional / de usuario al pie.
  final Widget? footer;

  final double width;

  const MpSidebar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.header,
    this.footer,
    this.width = 236,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      color: MpTokens.darkBg,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                child: header!,
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: items.length,
                itemBuilder: (context, i) => _row(items[i], i == currentIndex,
                    () => onTap(i)),
              ),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: footer!,
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(MpSidebarItem item, bool active, VoidCallback onTap) {
    final color = active ? const Color(0xFFFFFFFF) : MpTokens.darkTextSecondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? MpTokens.primary : const Color(0x00000000),
          borderRadius: BorderRadius.circular(MpTokens.radiusMD),
        ),
        child: Row(
          children: [
            Icon(item.icon, size: 20, color: color),
            const SizedBox(width: MpTokens.space12),
            Expanded(
              child: Text(
                tr(item.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MpTokens.bodyStrong.copyWith(color: color, fontSize: 14),
              ),
            ),
            if (item.badge > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: active ? const Color(0x33FFFFFF) : MpTokens.primary,
                  borderRadius: BorderRadius.circular(MpTokens.radiusPill),
                ),
                child: Text(
                  '${item.badge}',
                  style: MpTokens.micro.copyWith(
                    color: const Color(0xFFFFFFFF),
                    fontSize: 10.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shell de escritorio: barra lateral oscura + área de contenido clara.
///
/// Debajo de [kMpWideBreakpoint] devuelve solo el contenido, para que la misma
/// pantalla sirva en móvil con su [MpBottomNav].
class MpWebShell extends StatelessWidget {
  final Widget sidebar;
  final Widget child;

  const MpWebShell({super.key, required this.sidebar, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!mpIsWide(context)) return child;

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: Row(
          children: [
            sidebar,
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
