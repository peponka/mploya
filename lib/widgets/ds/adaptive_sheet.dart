import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' as c;
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'package:flutter/services.dart';

import '../../theme/mploya_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Menús adaptativos: hoja de iOS en el celular, menú flotante en la compu.
//
// En pantallas anchas la CupertinoActionSheet se estiraba a todo el ancho, gris
// y translúcida sobre el contenido: se veía como una app de celular agrandada.
// Este archivo reemplaza a `showCupertinoModalPopup` en toda la app (cada
// archivo lo importa con `hide showCupertinoModalPopup`):
//
//   • Celular / ventana angosta → exactamente lo de antes.
//   • Pantalla ancha y el contenido es una CupertinoActionSheet → se dibuja
//     como menú flotante: tarjeta blanca de 340 px, al lado de donde se hizo
//     clic, con sombra suave, filas con hover y Esc para cerrar.
//   • Cualquier otro contenido (selectores de fecha, formularios) → lo de antes.
//
// Las acciones siguen llamando a Navigator.pop como siempre: el menú es una
// ruta del mismo navegador.
// ─────────────────────────────────────────────────────────────────────────────

/// Ancho desde el que se usa el menú flotante.
const double kMpMenuBreakpoint = 700;

/// Último lugar donde se tocó la pantalla (lo registra un Listener en main.dart)
/// para abrir el menú al lado del botón que lo abrió.
Offset? mpLastPointerPosition;

bool _isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kMpMenuBreakpoint;

/// Reemplazo de `showCupertinoModalPopup` con la misma firma.
Future<T?> showCupertinoModalPopup<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  ImageFilter? filter,
  Color barrierColor = c.kCupertinoModalBarrierColor,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  bool semanticsDismissible = false,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
}) {
  if (_isWide(context)) {
    final probe = builder(context);
    if (probe is CupertinoActionSheet) {
      return _showDesktopMenu<T>(
        context: context,
        useRootNavigator: useRootNavigator,
        barrierDismissible: barrierDismissible,
        builder: (ctx) {
          final sheet = builder(ctx);
          return sheet is CupertinoActionSheet
              ? _MenuCard.fromSheet(sheet)
              : sheet;
        },
      );
    }
  }
  return c.showCupertinoModalPopup<T>(
    context: context,
    builder: builder,
    filter: filter,
    barrierColor: barrierColor,
    barrierDismissible: barrierDismissible,
    useRootNavigator: useRootNavigator,
    semanticsDismissible: semanticsDismissible,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
  );
}

/// Una opción de [showMpMenu].
class MpMenuItem<T> {
  const MpMenuItem({
    required this.label,
    this.value,
    this.detail,
    this.icon,
    this.selected = false,
    this.destructive = false,
  });

  final String label;
  final T? value;
  final String? detail;
  final IconData? icon;
  final bool selected;
  final bool destructive;
}

/// Menú de opciones con diseño propio en la compu y hoja de iOS en el
/// celular. Devuelve el `value` de la opción elegida, o null si se cerró.
Future<T?> showMpMenu<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<MpMenuItem<T>> items,
  String cancelLabel = 'Cancelar',
}) {
  if (_isWide(context)) {
    return _showDesktopMenu<T>(
      context: context,
      builder: (ctx) => _MenuCard(
        title: title,
        message: message,
        rows: [
          for (final item in items)
            _MenuRowData(
              onTap: () => Navigator.of(ctx).pop(item.value),
              destructive: item.destructive,
              child: _ItemContent(item: item),
            ),
        ],
      ),
    );
  }

  return c.showCupertinoModalPopup<T>(
    context: context,
    builder: (ctx) => CupertinoActionSheet(
      title: title == null ? null : Text(title),
      message: message == null ? null : Text(message),
      actions: [
        for (final item in items)
          CupertinoActionSheetAction(
            isDestructiveAction: item.destructive,
            onPressed: () => Navigator.of(ctx).pop(item.value),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    item.detail == null
                        ? item.label
                        : '${item.label} · ${item.detail}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (item.selected) ...[
                  const SizedBox(width: 8),
                  const Icon(CupertinoIcons.checkmark_alt, size: 18),
                ],
              ],
            ),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.of(ctx).pop(),
        child: Text(cancelLabel),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Implementación del menú flotante
// ─────────────────────────────────────────────────────────────────────────────

Future<T?> _showDesktopMenu<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = true,
  bool barrierDismissible = true,
}) {
  final anchor = mpLastPointerPosition;
  return c.showGeneralDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Cerrar',
    barrierColor: const Color(0x2E040D1C),
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (ctx, _, __) => _MenuPositioner(
      anchor: anchor,
      child: builder(ctx),
    ),
    transitionBuilder: (ctx, animation, _, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Ubica la tarjeta junto al punto donde se hizo clic (abajo, o arriba si no
/// entra), sin salirse de la ventana. Sin punto conocido, al centro.
class _MenuPositioner extends StatelessWidget {
  const _MenuPositioner({required this.anchor, required this.child});

  final Offset? anchor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: CustomSingleChildLayout(
        delegate: _MenuLayoutDelegate(anchor),
        child: child,
      ),
    );
  }
}

class _MenuLayoutDelegate extends SingleChildLayoutDelegate {
  _MenuLayoutDelegate(this.anchor);

  final Offset? anchor;
  static const double _margin = 16;
  static const double _gap = 10;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: 340,
      maxHeight: constraints.maxHeight - _margin * 2,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final p = anchor;
    if (p == null) {
      return Offset((size.width - child.width) / 2,
          (size.height - child.height) / 2);
    }
    // Horizontal: el menú arranca un poco a la izquierda del clic.
    var x = p.dx - 28;
    x = x.clamp(_margin, size.width - child.width - _margin).toDouble();
    // Vertical: abajo del clic si entra; si no, arriba; si tampoco, pegado
    // al borde que más espacio deja.
    double y;
    if (p.dy + _gap + child.height <= size.height - _margin) {
      y = p.dy + _gap;
    } else if (p.dy - _gap - child.height >= _margin) {
      y = p.dy - _gap - child.height;
    } else {
      y = (size.height - child.height - _margin)
          .clamp(_margin, double.infinity)
          .toDouble();
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayoutDelegate old) => old.anchor != anchor;
}

class _MenuRowData {
  const _MenuRowData({
    required this.child,
    required this.onTap,
    this.destructive = false,
    this.bold = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool destructive;
  final bool bold;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    this.title,
    this.message,
    this.titleWidget,
    this.messageWidget,
    required this.rows,
  });

  /// Traduce una CupertinoActionSheet existente: mismo título, mensaje y
  /// acciones. El botón Cancelar se omite: se cierra con clic afuera o Esc.
  factory _MenuCard.fromSheet(CupertinoActionSheet sheet) {
    final rows = <_MenuRowData>[];
    for (final a in sheet.actions ?? const <Widget>[]) {
      if (a is CupertinoActionSheetAction) {
        rows.add(_MenuRowData(
          child: a.child,
          onTap: a.onPressed,
          destructive: a.isDestructiveAction,
          bold: a.isDefaultAction,
        ));
      } else {
        rows.add(_MenuRowData(child: a, onTap: null));
      }
    }
    return _MenuCard(
      titleWidget: sheet.title,
      messageWidget: sheet.message,
      rows: rows,
    );
  }

  final String? title;
  final String? message;
  final Widget? titleWidget;
  final Widget? messageWidget;
  final List<_MenuRowData> rows;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final bg = dark ? MpTokens.darkElevated : MpTokens.lightCard;
    final border = dark ? MpTokens.darkBorder : MpTokens.lightBorder;
    final text = dark ? MpTokens.darkText : MpTokens.lightText;
    final secondary =
        dark ? MpTokens.darkTextSecondary : MpTokens.lightTextSecondary;

    final hasTitle = title != null || titleWidget != null;
    final hasMessage = message != null || messageWidget != null;

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x240D1A32),
              blurRadius: 40,
              offset: Offset(0, 16),
            ),
            BoxShadow(
              color: Color(0x0F0D1A32),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle(
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: text,
            decoration: TextDecoration.none,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasTitle || hasMessage)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (hasTitle)
                          DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: text,
                            ),
                            textAlign: TextAlign.left,
                            child: titleWidget ?? Text(title!),
                          ),
                        if (hasMessage) ...[
                          if (hasTitle) const SizedBox(height: 3),
                          DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              fontWeight: FontWeight.w400,
                              color: secondary,
                            ),
                            textAlign: TextAlign.left,
                            child: messageWidget ?? Text(message!),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (hasTitle || hasMessage)
                  Container(
                    height: 1,
                    margin: const EdgeInsets.fromLTRB(6, 2, 6, 4),
                    color: border,
                  ),
                for (final r in rows) _MenuRow(data: r, dark: dark),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.data, required this.dark});
  final _MenuRowData data;
  final bool dark;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final enabled = d.onTap != null;
    final color = d.destructive
        ? MpTokens.danger
        : (widget.dark ? MpTokens.darkText : MpTokens.lightText);
    final hoverBg = d.destructive
        ? const Color(0x14DF202E)
        : (widget.dark ? const Color(0x14FFFFFF) : MpTokens.lightFill);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: d.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: _hover && enabled ? hoverBg : const Color(0x00000000),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.centerLeft,
          child: IconTheme.merge(
            data: IconThemeData(color: color, size: 17),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: color,
                fontWeight: d.bold ? FontWeight.w700 : FontWeight.w500,
              ),
              textAlign: TextAlign.left,
              child: _LeftAligned(child: d.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Las acciones de las hojas de iOS suelen ser `Row(mainAxisAlignment:
/// center)`; en el menú van alineadas a la izquierda.
class _LeftAligned extends StatelessWidget {
  const _LeftAligned({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final w = child;
    if (w is Row && w.mainAxisAlignment == MainAxisAlignment.center) {
      return Row(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: w.crossAxisAlignment,
        children: w.children,
      );
    }
    return Align(alignment: Alignment.centerLeft, child: w);
  }
}

class _ItemContent extends StatelessWidget {
  const _ItemContent({required this.item});
  final MpMenuItem<dynamic> item;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final secondary =
        dark ? MpTokens.darkTextSecondary : MpTokens.lightTextSecondary;
    return Row(
      children: [
        if (item.icon != null) ...[
          Icon(item.icon),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(item.label,
                  style: TextStyle(
                      fontWeight:
                          item.selected ? FontWeight.w700 : FontWeight.w500)),
              if (item.detail != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    item.detail!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: secondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (item.selected)
          const Icon(CupertinoIcons.checkmark_alt,
              size: 17, color: MpTokens.primary),
      ],
    );
  }
}
