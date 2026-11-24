import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../theme/mploya_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Escritorio · paleta y alcance del shell (rediseño 24/11/2026)
//
// La versión de escritorio usa un lenguaje propio, más sobrio que el del
// celular: fondo gris muy claro, superficies blancas con borde fino, un solo
// azul de acento y nada de brillos ni degradados en los controles.
//
// `MpShellScope` lo pone main_navigation alrededor del contenido de
// escritorio. Las pantallas lo consultan con `MpShellScope.isDesktop(context)`
// para no dibujar su propio encabezado de celular (logo, flecha, campanita):
// en escritorio el título y los contadores ya están en la barra de arriba.
// ─────────────────────────────────────────────────────────────────────────────

class MpShellScope extends InheritedWidget {
  const MpShellScope({super.key, required super.child});

  static bool isDesktop(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MpShellScope>() != null;

  @override
  bool updateShouldNotify(MpShellScope oldWidget) => false;
}

/// Colores de escritorio, claros u oscuros según el tema.
class MpDesk {
  const MpDesk._({
    required this.page,
    required this.surface,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.text2,
    required this.text3,
    required this.accentSoft,
    required this.hover,
  });

  final Color page;
  final Color surface;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color text2;
  final Color text3;
  final Color accentSoft;
  final Color hover;

  Color get accent => MpTokens.primary;

  static const double radius = 12;
  static const double radiusSmall = 9;

  static const MpDesk light = MpDesk._(
    page: Color(0xFFF5F7FA),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE4E8EE),
    borderStrong: Color(0xFFD3DAE3),
    text: Color(0xFF0F172A),
    text2: Color(0xFF4A5568),
    text3: Color(0xFF8792A2),
    accentSoft: Color(0xFFEDF3FE),
    hover: Color(0xFFF1F4F8),
  );

  static const MpDesk dark = MpDesk._(
    page: Color(0xFF070F1D),
    surface: Color(0xFF0D1828),
    border: Color(0xFF1E2A3B),
    borderStrong: Color(0xFF2A3749),
    text: Color(0xFFF2F5FA),
    text2: Color(0xFFA9B6C6),
    text3: Color(0xFF6B788A),
    accentSoft: Color(0xFF13264A),
    hover: Color(0xFF132033),
  );

  static MpDesk of(BuildContext context) =>
      CupertinoTheme.brightnessOf(context) == Brightness.dark ? dark : light;
}

/// Colores de acento para tarjetas, íconos y etiquetas. Un azul de marca y
/// tres compañeros (violeta, verde agua, ámbar) para distinguir categorías sin
/// caer en el arcoíris.
class MpAccent {
  const MpAccent(this.color, this.soft);

  final Color color;
  final Color soft;

  static const blue = MpAccent(Color(0xFF1F5ED9), Color(0xFFEAF1FD));
  static const violet = MpAccent(Color(0xFF7C3AED), Color(0xFFF1EBFE));
  static const teal = MpAccent(Color(0xFF0E9F87), Color(0xFFE3F6F1));
  static const amber = MpAccent(Color(0xFFD97706), Color(0xFFFDF1DF));
  static const rose = MpAccent(Color(0xFFE11D48), Color(0xFFFDE8EC));
  static const sky = MpAccent(Color(0xFF0284C7), Color(0xFFE2F2FB));
  static const slate = MpAccent(Color(0xFF64748B), Color(0xFFF1F4F8));

  static const List<MpAccent> cycle = [blue, violet, teal, amber];

  static MpAccent at(int i) => cycle[i % cycle.length];

  /// Mismo color siempre para el mismo texto (avatares, vacantes).
  static MpAccent forText(String text) {
    var h = 0;
    for (final c in text.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return at(h);
  }
}

/// Degradado de marca para portadas y tarjetas destacadas.
const LinearGradient kMpHeroGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF0A3FA8), Color(0xFF1F5ED9), Color(0xFF3B9AE8)],
  stops: [0, 0.55, 1],
);

/// Tarjeta de métrica: ícono de color en un cuadrado suave, número grande,
/// etiqueta y una nota o enlace. Un círculo tenue del mismo color en la
/// esquina le da presencia sin recargarla.
class MpStatCard extends StatefulWidget {
  const MpStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = MpAccent.blue,
    this.note,
    this.link,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final MpAccent accent;
  final String? note;
  final String? link;
  final VoidCallback? onTap;

  @override
  State<MpStatCard> createState() => _MpStatCardState();
}

class _MpStatCardState extends State<MpStatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final a = widget.accent;
    final clickable = widget.onTap != null;
    final lifted = _hover && clickable;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: lifted ? a.color.withValues(alpha: 0.35) : d.border),
        boxShadow: [
          BoxShadow(
            color: lifted ? a.color.withValues(alpha: 0.14) : const Color(0x0A0F172A),
            blurRadius: lifted ? 18 : 3,
            offset: Offset(0, lifted ? 8 : 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: a.color.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: a.soft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(widget.icon, size: 19, color: a.color),
                ),
                const SizedBox(height: 14),
                Text(
                  widget.value,
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.9,
                    height: 1.05,
                    color: d.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: d.text2,
                  ),
                ),
                if (widget.note != null || widget.link != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.link ?? widget.note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: widget.link != null
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: widget.link != null ? a.color : d.text3,
                          ),
                        ),
                      ),
                      if (widget.link != null) ...[
                        const SizedBox(width: 4),
                        Icon(CupertinoIcons.arrow_right, size: 12, color: a.color),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (!clickable) return card;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(onTap: widget.onTap, child: card),
    );
  }
}

/// Fila de tarjetas de métrica con el mismo alto y separación.
class MpStatRow extends StatelessWidget {
  const MpStatRow({super.key, required this.cards});
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }
}

/// Portada de página con el degradado de marca: título, texto y acciones en
/// blanco, con dos círculos de luz detrás. Es el elemento que da carácter a
/// las pantallas principales.
class MpHeroBanner extends StatelessWidget {
  const MpHeroBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.primaryLabel,
    this.primaryIcon,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: kMpHeroGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x331F5ED9),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -60,
            top: -90,
            child: _glow(260, 0.10),
          ),
          Positioned(
            right: 140,
            bottom: -120,
            child: _glow(220, 0.07),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 28, 30, 28),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xD9FFFFFF),
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                      if (primaryLabel != null || secondaryLabel != null) ...[
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (primaryLabel != null)
                              _HeroButton(
                                label: primaryLabel!,
                                icon: primaryIcon,
                                filled: true,
                                onTap: onPrimary,
                              ),
                            if (secondaryLabel != null)
                              _HeroButton(
                                label: secondaryLabel!,
                                filled: false,
                                onTap: onSecondary,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 24),
                  trailing!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _glow(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFFFFFF).withValues(alpha: alpha),
        ),
      );
}

class _HeroButton extends StatefulWidget {
  const _HeroButton({
    required this.label,
    required this.filled,
    this.icon,
    this.onTap,
  });

  final String label;
  final bool filled;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  State<_HeroButton> createState() => _HeroButtonState();
}

class _HeroButtonState extends State<_HeroButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.filled ? MpTokens.primaryDeep : const Color(0xFFFFFFFF);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: widget.filled
                ? (_hover ? const Color(0xFFF1F5FF) : const Color(0xFFFFFFFF))
                : (_hover ? const Color(0x26FFFFFF) : const Color(0x14FFFFFF)),
            borderRadius: BorderRadius.circular(10),
            border: widget.filled
                ? null
                : Border.all(color: const Color(0x59FFFFFF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 16, color: fg),
                const SizedBox(width: 7),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 13.5,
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

/// Etiqueta de color (estado, modalidad, etapa).
class MpTag extends StatelessWidget {
  const MpTag({
    super.key,
    required this.label,
    this.accent = MpAccent.slate,
    this.icon,
    this.dot = false,
  });

  final String label;
  final MpAccent accent;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.soft,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: accent.color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 12.5, color: accent.color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accent.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta blanca de escritorio con resaltado al pasar el mouse.
class MpDeskCard extends StatefulWidget {
  const MpDeskCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.accentOnHover,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? accentOnHover;

  @override
  State<MpDeskCard> createState() => _MpDeskCardState();
}

class _MpDeskCardState extends State<MpDeskCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    final clickable = widget.onTap != null;
    final lifted = _hover && clickable;
    final accent = widget.accentOnHover ?? d.accent;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      padding: widget.padding,
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: lifted ? accent.withValues(alpha: 0.35) : d.border,
        ),
        boxShadow: [
          BoxShadow(
            color: lifted ? accent.withValues(alpha: 0.12) : const Color(0x0A0F172A),
            blurRadius: lifted ? 18 : 3,
            offset: Offset(0, lifted ? 8 : 1),
          ),
        ],
      ),
      child: widget.child,
    );

    if (!clickable) return card;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: card,
      ),
    );
  }
}

/// Avatar con iniciales sobre el color de acento de la persona.
class MpInitialsAvatar extends StatelessWidget {
  const MpInitialsAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.imageUrl,
  });

  final String name;
  final double size;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final a = MpAccent.forText(name);
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.take(2).map((p) => p[0].toUpperCase()).join();
    final hasImage = (imageUrl ?? '').isNotEmpty;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: a.soft,
        shape: BoxShape.circle,
        image: hasImage
            ? DecorationImage(image: NetworkImage(imageUrl!), fit: BoxFit.cover)
            : null,
      ),
      child: hasImage
          ? null
          : Text(
              initials.isEmpty ? '?' : initials,
              style: TextStyle(
                color: a.color,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.36,
              ),
            ),
    );
  }
}

/// Título de sección con acción opcional a la derecha.
class MpDeskSection extends StatelessWidget {
  const MpDeskSection({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: d.text,
            ),
          ),
        ),
        if (trailing != null) trailing!,
        if (actionLabel != null)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: d.accent,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
