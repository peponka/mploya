import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'social_service.dart';

/// "Me interesa" de la empresa sobre un candidato (29/11/2026).
///
/// Antes el botón solo abría la pantalla de Pipeline y no registraba nada.
/// Ahora usa el like al video-pitch: queda guardado y el candidato recibe el
/// aviso "X le dio like a tu video-pitch" (trigger notify_pitch_like, 059).
class InteresService {
  InteresService._();

  /// ¿Esta cuenta ya marcó interés en [candidatoId]? null si no se pudo leer.
  static Future<bool?> yaMarcado(String candidatoId) async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final fila = await client
          .from('pitch_likes')
          .select('liker_id')
          .eq('liker_id', uid)
          .eq('pitch_owner_id', candidatoId)
          .maybeSingle();
      return fila != null;
    } catch (e) {
      debugPrint('InteresService.yaMarcado: $e');
      return null;
    }
  }

  /// Marca o desmarca el interés. Devuelve el estado nuevo, o null si falló.
  static Future<bool?> alternar(String candidatoId) async {
    final r = await SocialService.instance.togglePitchLike(candidatoId);
    return r?.liked;
  }
}

/// Habilidades sin repetir (Flutter y flutter cuentan como una sola).
/// Solo para mostrar: no toca lo que el candidato cargó.
List<String> habilidadesSinRepetir(Iterable<String> skills) {
  final vistas = <String>{};
  final out = <String>[];
  for (final s in skills) {
    final t = s.replaceAll('#', '').trim();
    if (t.isEmpty) continue;
    if (vistas.add(t.toLowerCase())) out.add(t);
  }
  return out;
}
