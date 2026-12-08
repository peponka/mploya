import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/features.dart';
import '../l10n/tr.dart';
import '../screens/headhunter/headhunter_plan_screen.dart'
    show HeadhunterPlanScreen, kPrecioPlanHeadhunter;
import '../services/my_profile_service.dart';
import '../widgets/candidato/cand_pagina.dart';

/// Cobro al headhunter (28/11/2026, Pedro): ve candidatos, confidenciales y
/// empresas gratis, pero para escribir o marcar "Me interesa" necesita el
/// Plan Headhunter.
///
/// Mientras el cobro no esté conectado ([kPagosActivos] = false) el aviso
/// aparece una vez por sesión y lo deja seguir gratis. Con el cobro activo,
/// sin plan no puede contactar.

String? _uidCargado;
bool _esHeadhunter = false;
bool _tienePlan = false;
bool _yaAvisado = false;

/// Después de activar la prueba o pagar, vuelve a leer el plan.
void olvidarPlanHeadhunter() {
  _uidCargado = null;
}

Future<void> _cargar() async {
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) {
    _esHeadhunter = false;
    return;
  }
  if (_uidCargado == uid) return;
  try {
    final p = await loadMyProfile();
    _esHeadhunter =
        (p?['account_type']?.toString().toLowerCase() ?? '') == 'headhunter';
    _tienePlan = p?['is_premium'] == true;
    _uidCargado = uid;
    _yaAvisado = false;
  } catch (e) {
    debugPrint('headhunter_paywall: $e');
    _esHeadhunter = false;
  }
}

/// Devuelve si puede seguir con la acción de contacto. A quien no es
/// headhunter, o ya tiene el plan, nunca lo frena.
Future<bool> puedeContactarComoHeadhunter(BuildContext context) async {
  await _cargar();
  if (!_esHeadhunter || _tienePlan) return true;
  if (!kPagosActivos && _yaAvisado) return true;
  if (!context.mounted) return false;

  final sigue = await showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => const _AvisoPlan(),
  );
  if (sigue == true && !kPagosActivos) _yaAvisado = true;
  return sigue == true;
}

class _AvisoPlan extends StatelessWidget {
  const _AvisoPlan();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            decoration: cpTarjeta(poster: true, radio: 26),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: cpInk,
                fontSize: 15,
                height: 1.45,
                decoration: TextDecoration.none,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      cpIcono('💬', fondo: cpAmarillo),
                      const Spacer(),
                      cpCirculo(CupertinoIcons.xmark,
                          () => Navigator.pop(context, false),
                          etiqueta: tr('Cerrar'), tam: 36),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr('Para contactar necesitás el Plan Headhunter'),
                    style: const TextStyle(
                      fontFamily: 'Titulos',
                      fontSize: 22.5,
                      height: 1.15,
                      color: cpInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr('Ver perfiles es gratis. Escribir y marcar «Me interesa» a candidatos, confidenciales y empresas es parte del plan.'),
                    style: const TextStyle(color: cpTexto2),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: cpFondo,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Text(
                          kPrecioPlanHeadhunter,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: cpInk,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(tr('por mes'),
                            style: const TextStyle(color: cpTexto2)),
                      ],
                    ),
                  ),
                  if (!kPagosActivos) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr('El cobro todavía no está activo: por ahora podés seguir sin pagar. Te avisamos antes de empezar a cobrar.'),
                      style: const TextStyle(fontSize: 13, color: cpTexto2),
                    ),
                  ],
                  const SizedBox(height: 20),
                  cpPildora(tr('Ver el plan'), () {
                    final nav = Navigator.of(context);
                    nav.pop(false);
                    nav.push(CupertinoPageRoute(
                      builder: (_) => const HeadhunterPlanScreen(),
                    ));
                  }, lleno: true),
                  const SizedBox(height: 10),
                  cpPildora(
                    kPagosActivos
                        ? tr('Ahora no')
                        : tr('Seguir gratis por ahora'),
                    () => Navigator.pop(context, !kPagosActivos),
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
