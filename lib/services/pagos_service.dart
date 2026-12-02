import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/features.dart';
import '../l10n/tr.dart';
import '../utils/headhunter_paywall.dart' show olvidarPlanHeadhunter;
import 'revenuecat_service.dart';

/// Pagos con dLocal Go (2/12/2026, Pedro).
///
/// • Créditos (empresa/headhunter), Plan Headhunter y Boost. El confidencial
///   es gratis: pagan la empresa o el headhunter que lo desbloquean.
/// • Planes por 30 días, sin renovación automática: se paga el mes con
///   cualquier medio local y la app avisa antes de que venza.
/// • 15 días de prueba gratis sin tarjeta, una vez por cuenta.
///
/// Solo se compra en la versión web: en la app de Android, Google Play exige
/// su propio sistema de cobro para productos digitales.
///
/// El precio nunca sale de acá: la edge function `crear-pago` lo toma del
/// catálogo (`payment_products`). Estos textos son solo para mostrar.
class ProductoPago {
  final String key;
  final String nombre;
  final String precio;
  final String detalle;
  const ProductoPago(this.key, this.nombre, this.precio, this.detalle);
}

const kPaquetesCreditos = [
  ProductoPago('creditos_10', '10 créditos', 'US\$9', '2 desbloqueos'),
  ProductoPago('creditos_30', '30 créditos', 'US\$25', '6 desbloqueos'),
  ProductoPago('creditos_100', '100 créditos', 'US\$75', '20 desbloqueos'),
];

/// Créditos que cuesta desbloquear un confidencial (candidate_unlock_pricing).
const kCreditosPorDesbloqueo = 5;


class EstadoPlan {
  final String? rol;
  final String? planKey;
  final bool activo;
  final String? origen; // 'trial' | 'paid'
  final DateTime? hasta;
  final int diasPrueba;
  final bool pruebaDisponible;

  const EstadoPlan({
    this.rol,
    this.planKey,
    this.activo = false,
    this.origen,
    this.hasta,
    this.diasPrueba = 0,
    this.pruebaDisponible = false,
  });

  bool get enPrueba => activo && origen == 'trial';

  /// Días que le quedan, redondeando para arriba (0 si ya venció).
  int get diasRestantes {
    final h = hasta;
    if (h == null || !activo) return 0;
    final horas = h.difference(DateTime.now()).inHours;
    return horas <= 0 ? 0 : (horas / 24).ceil();
  }

  factory EstadoPlan.desde(Map<String, dynamic> m) => EstadoPlan(
        rol: m['role'] as String?,
        planKey: m['plan_key'] as String?,
        activo: m['active'] == true,
        origen: m['source'] as String?,
        hasta: DateTime.tryParse(m['plan_until']?.toString() ?? '')?.toLocal(),
        diasPrueba: (m['trial_days'] as num?)?.toInt() ?? 0,
        pruebaDisponible: m['trial_available'] == true,
      );
}

class PagosService {
  PagosService._();
  static final PagosService instance = PagosService._();

  SupabaseClient get _db => Supabase.instance.client;

  /// Se puede comprar desde esta versión de la app.
  bool get puedeComprarAca => kPagosActivos && kIsWeb;

  final estado = ValueNotifier<EstadoPlan?>(null);

  Future<EstadoPlan?> miPlan() async {
    if (_db.auth.currentUser == null) return null;
    try {
      final r = await _db.rpc('my_plan');
      if (r is Map && r['error'] == null) {
        final e = EstadoPlan.desde(Map<String, dynamic>.from(r));
        estado.value = e;
        return e;
      }
    } catch (e) {
      debugPrint('pagos · my_plan: $e');
    }
    return null;
  }

  /// Activa los días gratis. Devuelve null si salió bien, o el motivo.
  Future<String?> empezarPrueba() async {
    try {
      final r = await _db.rpc('start_plan_trial');
      final error = r is Map ? r['error'] as String? : 'error';
      if (error == null) {
        await _refrescar();
        return null;
      }
      return switch (error) {
        'trial_used' => tr('Ya usaste tu prueba gratis.'),
        'already_active' => tr('Tu plan ya está activo.'),
        'not_allowed' => tr('Tu cuenta no tiene un plan para probar.'),
        _ => tr('No pudimos activar la prueba. Probá de nuevo.'),
      };
    } catch (e) {
      debugPrint('pagos · start_plan_trial: $e');
      return tr('No pudimos activar la prueba. Probá de nuevo.');
    }
  }

  /// Abre el pago de dLocal Go. Devuelve null si se abrió, o el motivo.
  Future<String?> comprar(String productKey) async {
    if (!puedeComprarAca) {
      return tr('Por ahora los pagos se hacen desde mploya.ai en la compu o el navegador del celular.');
    }
    try {
      final r = await _db.functions.invoke(
        'crear-pago',
        body: {'product_key': productKey},
      );
      final data = r.data;
      final url = data is Map ? data['redirect_url'] as String? : null;
      if (url == null || url.isEmpty) {
        return tr('No pudimos abrir el pago. Probá de nuevo.');
      }
      final ok = await launchUrl(
        Uri.parse(url),
        webOnlyWindowName: '_self',
      );
      return ok ? null : tr('No pudimos abrir el pago. Probá de nuevo.');
    } on FunctionException catch (e) {
      debugPrint('pagos · crear-pago ${e.status}: ${e.details}');
      if (e.status == 503) return tr('Los pagos todavía no están activos.');
      if (e.status == 403) return tr('Este producto no corresponde a tu tipo de cuenta.');
      return tr('No pudimos abrir el pago. Probá de nuevo.');
    } catch (e) {
      debugPrint('pagos · crear-pago: $e');
      return tr('No pudimos abrir el pago. Probá de nuevo.');
    }
  }

  Future<void> _refrescar() async {
    olvidarPlanHeadhunter();
    await RevenueCatService.instance.forceRefreshFromSupabase();
    await miPlan();
  }

  bool _vueltaRevisada = false;
  bool _avisoMostrado = false;

  /// Al abrir la app: si vuelve del checkout (?pago=ok) lo confirma, y si el
  /// plan o la prueba vencen en 3 días o menos, avisa una vez por sesión.
  Future<void> alAbrir(BuildContext context) async {
    if (!kPagosActivos || _db.auth.currentUser == null) return;

    if (!_vueltaRevisada && kIsWeb) {
      _vueltaRevisada = true;
      final pago = Uri.base.queryParameters['pago'];
      if (pago == 'ok') {
        // El aviso de dLocal puede tardar unos segundos en llegar.
        await Future<void>.delayed(const Duration(seconds: 3));
        await _refrescar();
        if (!context.mounted) return;
        await _dialogo(
          context,
          titulo: tr('¡Gracias! Recibimos tu pago'),
          texto: tr('Se acredita en unos segundos. Si pagaste en efectivo o por transferencia, se activa cuando se confirme.'),
        );
        return;
      }
    }

    final e = await miPlan();
    if (e == null || _avisoMostrado || !context.mounted) return;
    // Solo el headhunter tiene plan mensual (el confidencial es gratis).
    if (e.rol != 'headhunter') return;
    if (e.activo && e.diasRestantes <= 3) {
      _avisoMostrado = true;
      final dias = e.diasRestantes;
      final cuando = dias <= 1 ? tr('mañana') : tr('en {n} días', {'n': '$dias'});
      await _dialogo(
        context,
        titulo: e.enPrueba
            ? tr('Tu prueba gratis termina {cuando}', {'cuando': cuando})
            : tr('Tu plan vence {cuando}', {'cuando': cuando}),
        texto: tr('Pagá el mes para seguir usando todo sin cortes. Lo que te quede se suma.'),
        accion: e.planKey == null ? null : (tr('Pagar el mes'), e.planKey!),
      );
    }
  }

  Future<void> _dialogo(
    BuildContext context, {
    required String titulo,
    required String texto,
    (String, String)? accion,
  }) async {
    await showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(titulo),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(texto),
        ),
        actions: [
          if (accion != null && puedeComprarAca)
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () {
                Navigator.pop(ctx);
                comprar(accion.$2);
              },
              child: Text(accion.$1),
            ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(accion != null ? tr('Ahora no') : tr('Listo')),
          ),
        ],
      ),
    );
  }
}
