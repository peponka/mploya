import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr.dart';
import '../services/auth_service.dart';
import '../services/cerrar_sesion.dart';
import '../services/rol_al_entrar.dart';

/// Qué tocó en el aviso de "este mail ya es de otra cuenta".
enum RespuestaAvisoRol { otraCuenta, seguir }

/// Aviso cuando alguien toca un rol al entrar ("Soy freelancer") pero su mail
/// ya es de una cuenta con otro rol, por ejemplo de empresa (15/12/2026,
/// Pedro eligió "otro mail"): la cuenta queda como está, y con un botón entra
/// con otra cuenta para el rol que eligió.
Future<RespuestaAvisoRol> mostrarAvisoRolDeLaCuenta(
  BuildContext context, {
  required String rolCuenta,
  required String elegido,
  required bool conGoogle,
}) async {
  final cuenta = tr(nombreDeRol(rolCuenta));
  final quiere = tr(nombreDeRol(elegido));
  final r = await showCupertinoDialog<RespuestaAvisoRol>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(tr('Este mail ya es de una cuenta de {1}', {'1': cuenta})),
      content: Text(
        conGoogle
            ? tr('Entraste a tu cuenta de {1}, que queda como está. Para usar Mploya como {2}, entrá con otra cuenta de Google.',
                {'1': cuenta, '2': quiere})
            : tr('Entraste a tu cuenta de {1}, que queda como está. Para usar Mploya como {2}, creá una cuenta con otro mail.',
                {'1': cuenta, '2': quiere}),
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, RespuestaAvisoRol.otraCuenta),
          child: Text(conGoogle
              ? tr('Entrar con otra cuenta de Google')
              : tr('Usar otro mail')),
        ),
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, RespuestaAvisoRol.seguir),
          child: Text(tr('Seguir como {1}', {'1': cuenta})),
        ),
      ],
    ),
  );
  return r ?? RespuestaAvisoRol.seguir;
}

/// Sale de la cuenta actual y entra con otra para [rol]. Con Google abre la
/// lista de cuentas; con mail vuelve a la pantalla de entrada.
Future<void> entrarConOtraCuenta(
  BuildContext context, {
  required String rol,
  required bool conGoogle,
}) async {
  await cerrarSesion(context);
  if (!conGoogle) return;
  // Después de salir (que borra el rol guardado), como si hubiera tocado
  // "Soy freelancer" y Google en la pantalla de entrada.
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('pending_oauth_account_type', rol);
  await prefs.setString('mploya_account_type', rol);
  await prefs.setString(kRolElegidoAlEntrar, rol);
  final error = await AuthService.instance.signInWithGoogle(elegirCuenta: true);
  if (error != null) debugPrint('entrar con otra cuenta de Google: $error');
}
