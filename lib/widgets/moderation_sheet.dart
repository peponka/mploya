import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'ds/adaptive_sheet.dart';

import '../l10n/tr.dart';
import '../services/block_user_service.dart';
import '../services/report_user_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Denunciar y bloquear — hojas compartidas por todas las pantallas.
//
// Google Play y App Store exigen que en una app con videos de usuarios se pueda
// denunciar contenido y bloquear personas. Las denuncias llegan al Panel de
// Administración (pestaña Reportes), donde se ocultan videos o se suspenden
// cuentas. Tablas: user_reports y blocked_users (migración 057).
// ─────────────────────────────────────────────────────────────────────────────

/// Abre el menú "Denunciar / Bloquear" para [userId].
///
/// [onBlocked] se llama cuando el bloqueo se guardó, para que la pantalla saque
/// a esa persona de la lista sin recargar.
Future<void> showModerationSheet(
  BuildContext context, {
  required String userId,
  required String displayName,
  String contentType = 'video',
  VoidCallback? onBlocked,
}) {
  return showCupertinoModalPopup<void>(
    context: context,
    builder: (sheetContext) => CupertinoActionSheet(
      title: Text(displayName),
      actions: [
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () {
            Navigator.pop(sheetContext);
            showReportSheet(context, userId: userId, contentType: contentType);
          },
          child: Text(contentType == 'video'
              ? tr('Denunciar este video')
              : tr('Denunciar esta cuenta')),
        ),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () async {
            Navigator.pop(sheetContext);
            final ok = await confirmAndBlock(
              context,
              userId: userId,
              displayName: displayName,
            );
            if (ok) onBlocked?.call();
          },
          child: Text(tr('Bloquear')),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(sheetContext),
        child: Text(tr('Cancelar')),
      ),
    ),
  );
}

/// Elegir el motivo y enviar la denuncia.
Future<void> showReportSheet(
  BuildContext context, {
  required String userId,
  String contentType = 'video',
}) async {
  final reason = await showCupertinoModalPopup<ReportReason>(
    context: context,
    builder: (sheetContext) => CupertinoActionSheet(
      title: Text(tr('¿Por qué lo denunciás?')),
      message: Text(tr(
          'La denuncia es anónima. La revisamos en menos de 24 horas.')),
      actions: [
        for (final r in ReportReason.values)
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheetContext, r),
            child: Text(tr(r.label)),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(sheetContext),
        child: Text(tr('Cancelar')),
      ),
    ),
  );
  if (reason == null || !context.mounted) return;

  final error = await ReportUserService.instance.reportUser(
    reportedId: userId,
    reason: reason,
    contentType: contentType,
  );
  if (!context.mounted) return;

  await _notice(
    context,
    title: error == null ? tr('Denuncia enviada') : tr('No se pudo enviar'),
    message: error == null
        ? tr('Gracias por avisarnos. Si no querés ver más a esta persona, también podés bloquearla.')
        : (error.contains('demasiadas')
            ? tr('Enviaste muchas denuncias hoy. Probá de nuevo mañana.')
            : tr('Revisá tu conexión y probá de nuevo.')),
  );
}

/// Pide confirmación y bloquea. Devuelve true si quedó bloqueado.
Future<bool> confirmAndBlock(
  BuildContext context, {
  required String userId,
  required String displayName,
}) async {
  final confirm = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(tr('¿Bloquear a {1}?', {'1': displayName})),
      content: Text(tr(
          'No vas a ver más su perfil ni sus videos, y no va a poder escribirte. No le avisamos.')),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(tr('Cancelar')),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(tr('Bloquear')),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return false;

  final error = await BlockUserService.instance.blockUser(userId);
  if (!context.mounted) return error == null;
  if (error != null) {
    await _notice(context,
        title: tr('No se pudo bloquear'),
        message: tr('Revisá tu conexión y probá de nuevo.'));
    return false;
  }
  return true;
}

Future<void> _notice(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showCupertinoDialog<void>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(title),
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(message),
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(tr('Entendido')),
        ),
      ],
    ),
  );
}
