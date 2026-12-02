import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../widgets/ds/adaptive_sheet.dart';

/// País de cada usuario (069, 2/12/2026, Pedro): cada uno navega primero su
/// país y el Boost vale en todo su país. Brasil y USA se analizan después;
/// por ahora están en la lista igual.
///
/// 'ZZ' = otro país (no se ordena por país).
const kPaises = <(String, String)>[
  ('PY', 'Paraguay'),
  ('AR', 'Argentina'),
  ('UY', 'Uruguay'),
  ('BO', 'Bolivia'),
  ('CL', 'Chile'),
  ('PE', 'Perú'),
  ('CO', 'Colombia'),
  ('EC', 'Ecuador'),
  ('MX', 'México'),
  ('CR', 'Costa Rica'),
  ('PA', 'Panamá'),
  ('GT', 'Guatemala'),
  ('BR', 'Brasil'),
  ('US', 'Estados Unidos'),
  ('ZZ', 'Otro país'),
];

/// Avisa cuando el usuario elige o cambia su país (el feed se recarga).
final paisCambiado = ValueNotifier<int>(0);

String nombrePais(String? code) {
  for (final p in kPaises) {
    if (p.$1 == code) return tr(p.$2);
  }
  return tr('Sin elegir');
}

class PaisService {
  PaisService._();
  static final PaisService instance = PaisService._();

  SupabaseClient get _db => Supabase.instance.client;
  bool _preguntado = false;

  Future<String?> miPais() async {
    if (_db.auth.currentUser == null) return null;
    try {
      final r = await _db.rpc('my_country');
      return r is String && r.isNotEmpty ? r : null;
    } catch (e) {
      debugPrint('pais · my_country: $e');
      return null;
    }
  }

  Future<bool> guardar(String code) async {
    try {
      await _db.rpc('set_my_country', params: {'p_code': code});
      return true;
    } catch (e) {
      debugPrint('pais · set_my_country: $e');
      return false;
    }
  }

  /// Muestra la lista de países y guarda el elegido. Devuelve el código.
  Future<String?> elegir(BuildContext context, {String? actual}) async {
    // El país del teléfono o navegador va primero, si está en la lista.
    final delEquipo =
        WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    final lista = [...kPaises];
    final i = lista.indexWhere((p) => p.$1 == delEquipo);
    if (i > 0) lista.insert(0, lista.removeAt(i));

    final code = await showMpMenu<String>(
      context,
      title: tr('¿En qué país estás?'),
      message: tr('Te mostramos primero personas y empresas de tu país.'),
      cancelLabel: tr('Ahora no'),
      items: [
        for (final p in lista)
          MpMenuItem(
            label: tr(p.$2),
            value: p.$1,
            selected: p.$1 == actual,
          ),
      ],
    );
    if (code == null) return null;
    final ok = await guardar(code);
    if (ok) paisCambiado.value++;
    return ok ? code : null;
  }

  /// Al abrir la app: si todavía no eligió país, se lo pregunta una vez por
  /// sesión. Si la base todavía no tiene la función, no hace nada.
  Future<void> alAbrir(BuildContext context) async {
    if (_preguntado || _db.auth.currentUser == null) return;
    _preguntado = true;
    try {
      final r = await _db.rpc('my_country');
      if (r is String && r.isNotEmpty) return;
    } catch (_) {
      return; // 069 sin aplicar
    }
    if (!context.mounted) return;
    await elegir(context);
  }
}
