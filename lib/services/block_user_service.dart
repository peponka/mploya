import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'safe_profile_query_service.dart';
import '../l10n/tr.dart';

// ─────────────────────────────────────────────────────────────────────────────
// BlockUserService — Gestión de bloqueos entre usuarios
//
// Provee:
//  • blockUser()       — Bloquea usuario (elimina conexión + mensajes)
//  • unblockUser()     — Desbloquea usuario
//  • isBlocked()       — Verifica si un usuario está bloqueado
//  • getBlockedUsers() — Lista de usuarios bloqueados
//
// El bloqueo se ejecuta server-side vía RPC SECURITY DEFINER para
// garantizar la integridad de la operación (atomicidad).
// ─────────────────────────────────────────────────────────────────────────────

class BlockUserService {
  BlockUserService._();
  static final BlockUserService instance = BlockUserService._();

  SupabaseClient get _db => Supabase.instance.client;

  /// Cache local de IDs bloqueados para filtrado rápido en el feed.
  final Set<String> _blockedIds = {};
  bool _loaded = false;

  /// IDs de usuarios que bloqueé (para filtrar del feed sin query).
  Set<String> get blockedIds => Set.unmodifiable(_blockedIds);

  /// Carga la lista de bloqueados desde Supabase (llamar una vez al login).
  Future<void> loadBlockedUsers() async {
    if (_loaded) return;
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return;

      final rows = await _db
          .from('blocked_users')
          .select('blocked_id')
          .eq('blocker_id', uid);

      _blockedIds.clear();
      for (final row in rows) {
        _blockedIds.add(row['blocked_id'].toString());
      }
      _loaded = true;
    } catch (e) {
      debugPrint('⚠️ BlockUserService.loadBlockedUsers: $e');
    }
  }

  /// Bloquea un usuario.
  ///
  /// Usa la RPC `block_user` si existe (además corta la conexión y los
  /// mensajes server-side); si no está en la base, guarda el bloqueo directo
  /// en `blocked_users` (migración 057).
  ///
  /// Retorna null en éxito, o un String de error.
  Future<String?> blockUser(String blockedId, {String? reason}) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return tr('Iniciá sesión para continuar.');
    try {
      final result = await _db.rpc('block_user', params: {
        'p_blocked_id': blockedId,
        if (reason != null) 'p_reason': reason,
      });
      if (result is Map && result.containsKey('error')) {
        throw Exception(result['error']);
      }
    } catch (e) {
      debugPrint('ℹ️ block_user RPC no disponible, uso la tabla: $e');
      try {
        await _db.from('blocked_users').upsert(
          {'blocker_id': uid, 'blocked_id': blockedId},
          onConflict: 'blocker_id,blocked_id',
          ignoreDuplicates: true,
        );
      } catch (e2) {
        debugPrint('❌ BlockUserService.blockUser: $e2');
        return tr('Error al bloquear al usuario: {1}', {'1': e2});
      }
    }
    _blockedIds.add(blockedId);
    return null;
  }

  /// Desbloquea un usuario.
  Future<String?> unblockUser(String blockedId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return tr('Iniciá sesión para continuar.');
    try {
      await _db
          .from('blocked_users')
          .delete()
          .eq('blocker_id', uid)
          .eq('blocked_id', blockedId);
      _blockedIds.remove(blockedId);
      return null;
    } catch (e) {
      return tr('Error al desbloquear: {1}', {'1': e});
    }
  }

  /// Verifica si un usuario está bloqueado (local, sin query).
  bool isBlocked(String userId) => _blockedIds.contains(userId);

  /// Obtiene la lista completa de usuarios bloqueados con datos.
  Future<List<Map<String, dynamic>>> getBlockedUsersWithDetails() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return [];

      final rows = await _db
          .from('blocked_users')
          .select()
          .eq('blocker_id', uid)
          .order('created_at', ascending: false);
      final result = List<Map<String, dynamic>>.from(rows);
      final profiles = await loadAccessibleProfilesById(
        result.map((row) => row['blocked_id']?.toString() ?? ''),
        client: _db,
      );
      for (final row in result) {
        row['users'] = profiles[row['blocked_id']?.toString()];
      }
      return result;
    } catch (e) {
      debugPrint('❌ BlockUserService.getBlockedUsersWithDetails: $e');
      return [];
    }
  }

  /// Reset al hacer logout
  void clear() {
    _blockedIds.clear();
    _loaded = false;
  }
}
