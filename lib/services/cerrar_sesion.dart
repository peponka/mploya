import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../l10n/tr.dart';
import '../screens/splash_screen.dart';
import 'auth_service.dart';
import 'block_user_service.dart';
import 'push_notification_service.dart';
import 'revenuecat_service.dart';

/// Cerrar sesión desde cualquier lugar de la app (30/11/2026).
///
/// Antes solo existía dentro de Configuración, escondido; ahora hay accesos
/// visibles en los 4 roles y todos usan esta misma función. Pide confirmar
/// para que un toque sin querer no saque a nadie.
Future<void> confirmarCerrarSesion(BuildContext context) async {
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(tr('¿Cerrar sesión?')),
      content: Text(tr('Vas a tener que volver a entrar con tu mail y contraseña.')),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr('Cancelar')),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('Cerrar sesión')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await cerrarSesion(context);
}

/// Cierra la sesión sin preguntar. Ningún paso de limpieza puede impedir que
/// la persona salga.
Future<void> cerrarSesion(BuildContext context) async {
  try {
    await PushNotificationService.instance
        .clearToken()
        .timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('MPLOYA signOut · clearToken: $e');
  }
  try {
    await RevenueCatService.instance.logout();
    BlockUserService.instance.clear();
  } catch (e) {
    debugPrint('MPLOYA signOut · limpieza: $e');
  }
  final error = await AuthService.instance.signOut();
  if (!context.mounted) return;
  if (error != null) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Error al cerrar sesión')),
        content: Text(error),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
    return;
  }
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    CupertinoPageRoute<void>(builder: (_) => const SplashScreen()),
    (_) => false,
  );
}

/// Botón ancho "Cerrar sesión" para el final de las pantallas Más/Perfil en el
/// celular.
class BotonCerrarSesion extends StatelessWidget {
  const BotonCerrarSesion({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Cerrar sesión'),
      child: GestureDetector(
        onTap: () => confirmarCerrarSesion(context),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFE5484D), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(CupertinoIcons.square_arrow_right,
                  size: 18, color: Color(0xFFC62828)),
              const SizedBox(width: 8),
              Text(
                tr('Cerrar sesión'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFC62828),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
