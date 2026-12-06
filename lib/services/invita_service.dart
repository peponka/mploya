import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import 'referral_service.dart';

/// Invitá y ganá + Fundador (3/12/2026, Pedro).
///
/// Premios (los da la base, migración 072, cuando la persona invitada da su
/// primer paso — video o primera vacante/búsqueda):
///   • empresa / headhunter     → 5 créditos (1 desbloqueo)
///   • candidato / confidencial → 7 días de Boost
/// Ganan los dos. Tope: 10 invitaciones premiadas por persona.
class ResumenInvita {
  final String codigo;
  final String rol;
  final int invitados;
  final int premiados;
  final int tope;
  final bool puedoCanjear;
  const ResumenInvita({
    required this.codigo,
    required this.rol,
    required this.invitados,
    required this.premiados,
    required this.tope,
    required this.puedoCanjear,
  });

  bool get esEmpresa => rol == 'empresa' || rol == 'headhunter';
}

class InvitaService {
  InvitaService._();
  static final instance = InvitaService._();

  static const base = 'https://app.mploya.ai';

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  ResumenInvita? _ultimo;
  ResumenInvita? get ultimo => _ultimo;

  Future<ResumenInvita?> cargar() async {
    if (_uid == null) return null;
    try {
      final r = await _db.rpc('mi_resumen_referidos');
      if (r is Map) {
        _ultimo = ResumenInvita(
          codigo: r['codigo']?.toString() ?? '',
          rol: r['rol']?.toString() ?? 'candidato',
          invitados: (r['invitados'] as num?)?.toInt() ?? 0,
          premiados: (r['premiados'] as num?)?.toInt() ?? 0,
          tope: (r['tope'] as num?)?.toInt() ?? 10,
          puedoCanjear: r['puedo_canjear'] == true,
        );
        return _ultimo;
      }
    } catch (e) {
      debugPrint('Invita: $e');
    }
    // Sin la migración 072 todavía: al menos el código y la cuenta.
    final code = await ReferralService.instance.getMyCode();
    if (code == null) return null;
    final n = await ReferralService.instance.myReferralCount();
    _ultimo = ResumenInvita(
        codigo: code,
        rol: 'candidato',
        invitados: n,
        premiados: 0,
        tope: 10,
        puedoCanjear: false);
    return _ultimo;
  }

  /// Código propio (lo usa el link de perfil para que compartir también
  /// cuente como invitación).
  Future<String?> miCodigo() async =>
      (_ultimo ?? await cargar())?.codigo;

  String linkInvitacion(String codigo) =>
      '$base/invite/${Uri.encodeComponent(codigo)}';

  String linkPerfil(String userId, {String? codigo}) =>
      '$base/p/$userId'
      '${codigo == null || codigo.isEmpty ? '' : '?ref=${Uri.encodeComponent(codigo)}'}';

  Future<bool> canjear(String codigo) async {
    final ok = await ReferralService.instance.applyCode(codigo);
    if (ok) await cargar();
    return ok;
  }

  static String premio(bool empresa) => empresa
      ? tr('5 créditos (1 desbloqueo)')
      : tr('7 días destacado: salís primero en el feed');

  // ── Fundador ──────────────────────────────────────────────────────────────

  final Map<String, int?> _fundador = {};

  /// Número de Fundador (las primeras 1000 cuentas) o null.
  Future<int?> numeroFundador(String userId) async {
    if (userId.isEmpty) return null;
    if (_fundador.containsKey(userId)) return _fundador[userId];
    try {
      final r = await _db.rpc('numero_fundador', params: {'p_user': userId});
      final n = r is num ? r.toInt() : int.tryParse('${r ?? ''}');
      _fundador[userId] = n;
      return n;
    } catch (e) {
      debugPrint('Fundador: $e');
      return null;
    }
  }

  // ── Banner "Invitá y ganá" en el Resumen ──────────────────────────────────

  String get _kBanner => 'mploya_invita_oculto_${_uid ?? ''}';

  Future<bool> bannerOculto() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kBanner) ?? false;
  }

  Future<void> ocultarBanner() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kBanner, true);
  }
}
