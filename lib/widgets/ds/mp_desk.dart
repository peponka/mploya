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

/// Tarjeta de métrica de escritorio: etiqueta arriba a la izquierda, ícono
/// chico a la derecha, número grande debajo y, opcional, un enlace o una
/// nota. Reemplaza a las tarjetas centradas con ícono flotante, que se veían
/// como una plantilla.
class MpStatCard extends StatefulWidget {
  const MpStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.note,
    this.link,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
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
    final clickable = widget.onTap != null;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(MpDesk.radius),
        border: Border.all(
          color: _hover && clickable ? d.borderStrong : d.border,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: d.text2,
                  ),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: d.accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, size: 16, color: d.accent),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              height: 1.1,
              color: d.text,
            ),
          ),
          if (widget.note != null || widget.link != null) ...[
            const SizedBox(height: 6),
            Text(
              widget.link ?? widget.note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: widget.link != null ? FontWeight.w600 : FontWeight.w400,
                color: widget.link != null ? d.accent : d.text3,
              ),
            ),
          ],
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
            if (i > 0) const SizedBox(width: 14),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }
}
