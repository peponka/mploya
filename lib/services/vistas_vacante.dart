import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Vistas de cada vacante (migración 063). Una por persona y por día: la base
/// ignora las repetidas. Acá además se evita llamar dos veces en la misma
/// sesión. La empresa mirando su propia vacante no cuenta.
final Set<String> _yaRegistradas = {};

Future<void> registrarVistaVacante(String jobId) async {
  if (jobId.isEmpty || jobId.startsWith('demo') || !_yaRegistradas.add(jobId)) {
    return;
  }
  try {
    await Supabase.instance.client
        .rpc('registrar_vista_vacante', params: {'p_job_id': jobId});
  } catch (e) {
    debugPrint('vista vacante: $e');
  }
}
