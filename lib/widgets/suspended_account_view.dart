import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../services/auth_service.dart';
import '../screens/splash_screen.dart';

/// ¿La cuenta actual está suspendida? (tabla suspended_users, migración 057).
///
/// Si la tabla todavía no existe o hay un error de red, devuelve false: nunca
/// se deja afuera a alguien por un fallo nuestro.
Future<bool> isCurrentAccountSuspended() async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return false;
  try {
    final row = await client
        .from('suspended_users')
        .select('user_id')
        .eq('user_id', uid)
        .maybeSingle()
        .timeout(const Duration(seconds: 8));
    return row != null;
  } catch (_) {
    return false;
  }
}

/// Pantalla que ve una cuenta suspendida desde el Panel de Administración.
class SuspendedAccountView extends StatelessWidget {
  const SuspendedAccountView({super.key});

  Future<void> _signOut(BuildContext context) async {
    await AuthService.instance.signOut();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      CupertinoPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = CupertinoColors.label.resolveFrom(context);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(CupertinoIcons.lock_shield,
                      size: 52, color: secondary),
                  const SizedBox(height: 20),
                  Text(
                    tr('Tu cuenta está suspendida'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr('Revisamos una denuncia sobre tu cuenta y encontramos contenido que no cumple los términos de Mploya. Si creés que es un error, escribinos desde el formulario de contacto de mploya.ai con el correo de tu cuenta.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.45, color: secondary),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoButton.filled(
                      onPressed: () => _signOut(context),
                      child: Text(tr('Cerrar sesión')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
