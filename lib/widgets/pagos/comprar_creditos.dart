import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../services/pagos_service.dart';
import '../ds/adaptive_sheet.dart';

/// Elegir un paquete de créditos y abrir el pago de dLocal Go.
/// Devuelve el motivo si no se pudo abrir (o null).
Future<void> mostrarComprarCreditos(BuildContext context) async {
  final pagos = PagosService.instance;
  if (!pagos.puedeComprarAca) {
    await showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Comprar créditos')),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(tr('Para pagar, entrá a mploya.ai desde el navegador.')),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
    return;
  }

  final key = await showMpMenu<String>(
    context,
    title: tr('Comprar créditos'),
    message: tr('Cada desbloqueo usa {n} créditos. Pagás con tarjeta, transferencia o efectivo, según tu país.',
        {'n': '$kCreditosPorDesbloqueo'}),
    cancelLabel: tr('Cancelar'),
    items: [
      for (final p in kPaquetesCreditos)
        MpMenuItem(
          label: '${tr(p.nombre)} · ${p.precio}',
          detail: tr(p.detalle),
          value: p.key,
          icon: CupertinoIcons.creditcard,
        ),
    ],
  );
  if (key == null || !context.mounted) return;

  final error = await pagos.comprar(key);
  if (error != null && context.mounted) {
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
}
