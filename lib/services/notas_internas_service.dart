import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Nota interna de una empresa sobre un candidato (`candidate_notes`, 062).
/// La policy de la base hace que solo la vea la empresa que la escribió.
@immutable
class NotaInterna {
  final String id;
  final String texto;
  final DateTime? creada;

  const NotaInterna({required this.id, required this.texto, this.creada});
}

class NotasInternasService {
  NotasInternasService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<List<NotaInterna>> de(String candidatoId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null || candidatoId.isEmpty) return const [];
    final filas = await _db
        .from('candidate_notes')
        .select('id, body, created_at')
        .eq('company_id', uid)
        .eq('candidate_id', candidatoId)
        .order('created_at', ascending: false)
        .limit(50);
    return [
      for (final f in filas as List)
        NotaInterna(
          id: f['id'].toString(),
          texto: (f['body'] ?? '').toString(),
          creada: DateTime.tryParse((f['created_at'] ?? '').toString()),
        ),
    ];
  }

  static Future<void> agregar(String candidatoId, String texto) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    await _db.from('candidate_notes').insert({
      'company_id': uid,
      'author_id': uid,
      'candidate_id': candidatoId,
      'body': texto.trim(),
    });
  }

  static Future<void> borrar(String notaId) =>
      _db.from('candidate_notes').delete().eq('id', notaId);
}
