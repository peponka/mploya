import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/camera_screen.dart';
import 'ghost_apply_service.dart';
import 'my_profile_service.dart';
import '../l10n/tr.dart';
import '../widgets/candidato/cand_postular_dialog.dart';
import '../widgets/candidato/cand_ui.dart' show candFormatoDe, CandFormato;

/// Flujo único de postulación para cualquier entrada a una vacante.
///
/// Una vacante puede abrirse desde el feed, los guardados o el perfil de una
/// empresa. Centralizar la acción evita que unas rutas permitan postularse y
/// otras dejen un botón sin respuesta.
class JobApplicationFlow {
  JobApplicationFlow._();

  static final _client = Supabase.instance.client;

  static Future<bool> apply({
    required BuildContext context,
    required String jobId,
    required String jobTitle,
  }) async {
    if (jobId.trim().isEmpty) {
      await _notice(
        context,
        title: tr('Vacante no disponible'),
        message:
            tr('No pudimos identificar esta vacante. Volvé a intentar desde Vacantes.'),
      );
      return false;
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      await _notice(
        context,
        title: tr('Iniciá sesión'),
        message: tr('Necesitás iniciar sesión para postularte a esta vacante.'),
      );
      return false;
    }

    Map<String, dynamic>? profile;
    try {
      profile = await loadMyProfile(client: _client);
    } catch (_) {
      if (context.mounted) {
        await _notice(
          context,
          title: tr('No pudimos continuar'),
          message: tr('Revisá tu conexión y probá de nuevo.'),
        );
      }
      return false;
    }
    if (!context.mounted) return false;

    final accountType = profile?['account_type']?.toString().toLowerCase();
    if (accountType == 'empresa' || accountType == 'headhunter') {
      await _notice(
        context,
        title: tr('Esta vacante es para candidatos'),
        message: tr('Cambiá a una cuenta de candidato para poder postularte.'),
      );
      return false;
    }

    final hasPitch =
        (profile?['video_url']?.toString().trim().isNotEmpty ?? false);
    var recordNewPitch = !hasPitch;
    final esConfidencial =
        accountType == 'confidencial' || accountType == 'stealth';
    // Compu: un solo diálogo para el video y el modo anónimo.
    String? modoCompu;
    if (candFormatoDe(context) == CandFormato.desktop) {
      final eleccion = await mostrarEleccionPostulacion(
        context,
        puesto: jobTitle,
        tieneVideo: hasPitch,
        esConfidencial: esConfidencial,
      );
      if (eleccion == null || !context.mounted) return false;
      recordNewPitch = eleccion.videoNuevo;
      modoCompu = eleccion.anonimo ? 'ghost' : 'normal';
    } else if (hasPitch) {
      final choice = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(tr('¿Cómo querés postularte?')),
          content: Text(
            tr('Podés usar tu video actual o grabar uno nuevo para esta vacante.'),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialogContext, 'new'),
              child: Text(tr('Grabar uno nuevo')),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialogContext, 'saved'),
              child: Text(tr('Usar mi video')),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('Cancelar')),
            ),
          ],
        ),
      );
      if (choice == null || !context.mounted) return false;
      recordNewPitch = choice == 'new';
    }

    // Ghost requiere un pitch ya guardado: si eligió grabar uno nuevo, primero
    // se completa esa grabación y la postulación continúa con identidad.
    if (!recordNewPitch &&
        (accountType == 'confidencial' || accountType == 'stealth')) {
      final mode = modoCompu ?? await showCupertinoModalPopup<String>(
        context: context,
        builder: (sheetContext) => CupertinoActionSheet(
          title: Text(tr('Modo de postulación')),
          message: Text(tr('Podés postularte de forma confidencial.')),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, 'ghost'),
              child: Text(tr('Postularme en anónimo')),
            ),
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, 'normal'),
              child: Text(tr('Postularme con identidad')),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheetContext),
            child: Text(tr('Cancelar')),
          ),
        ),
      );
      if (mode == null || !context.mounted) return false;
      if (mode == 'ghost') {
        final error = await GhostApplyService.instance.ghostApply(
          jobId: jobId,
          jobTitle: jobTitle,
        );
        if (!context.mounted) return error == null;
        await _notice(
          context,
          title: error == null ? tr('Postulación confidencial enviada') : tr('Aviso'),
          message: error ?? tr('Tu perfil se envió de forma confidencial.'),
        );
        return error == null;
      }
    }

    if (recordNewPitch) {
      final recorded = await Navigator.of(
        context,
      ).push<bool>(CupertinoPageRoute(builder: (_) => const CameraScreen()));
      if (recorded != true) return false;
    }

    try {
      await _client.from('job_applications').insert({
        'job_id': jobId,
        'candidate_id': userId,
      });
      if (context.mounted) {
        await _notice(
          context,
          title: tr('Postulación enviada'),
          message: tr('Tu perfil fue enviado para “{1}”.', {'1': jobTitle}),
        );
      }
      return true;
    } on PostgrestException catch (error) {
      if (context.mounted) {
        await _notice(
          context,
          title: error.code == '23505'
              ? tr('Ya te postulaste')
              : tr('No pudimos enviarla'),
          message: error.code == '23505'
              ? tr('Ya existe una postulación para esta vacante.')
              : tr('Probá de nuevo en un momento.'),
        );
      }
      return error.code == '23505';
    } catch (_) {
      if (context.mounted) {
        await _notice(
          context,
          title: tr('No pudimos enviarla'),
          message: tr('Probá de nuevo en un momento.'),
        );
      }
      return false;
    }
  }

  static Future<void> _notice(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    return showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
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
}
