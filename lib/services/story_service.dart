import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat_service.dart';
import 'my_profile_service.dart';
import 'safe_profile_query_service.dart';
import '../models/models.dart';
import '../l10n/tr.dart';

// ─────────────────────────────────────────────────────────────────────────────
// StoryService — historias de 24 h de Mploya (revisado 7/12/2026).
//
// Reglas (también en la base: migración 076, función puede_ver_historia):
//  • Candidato (y confidencial) ve historias de EMPRESAS.
//  • Empresa y headhunter ven historias de CANDIDATOS (no confidenciales).
//  • Cada uno ve y administra las suyas aparte ("Tu historia").
//  • Vencen a las 24 h.
//
// Reacciones y respuestas: viajan como mensaje privado por Mensajes (mismo
// camino y mismas reglas que un mensaje normal), con referencia a la historia.
// ─────────────────────────────────────────────────────────────────────────────

class StoryService {
  StoryService._();
  static final StoryService instance = StoryService._();

  SupabaseClient get _db => Supabase.instance.client;

  /// Tipo de cuenta de quien mira (se guarda al cargar las historias).
  String miTipo = 'candidato';

  /// Quien mira, tal como se leyó al cargar (para "Tu historia").
  NexUser? yo;

  /// Emojis de reacción rápida (Pedro, 7/12/2026).
  static const reacciones = ['❤️', '👏', '🔥', '🙌', '💼', '🚀'];

  /// Lado de la cuenta: true si es empresa o headhunter.
  static bool esLadoEmpresa(String? tipo) {
    final t = (tipo ?? '').toLowerCase();
    return t == 'empresa' || t == 'headhunter';
  }

  /// ¿[miTipo] puede ver historias de [tipoAutor]? Igual que en la base.
  static bool puedeVer(String? miTipo, String? tipoAutor) {
    final autor = (tipoAutor ?? '').toLowerCase();
    return esLadoEmpresa(miTipo) ? autor == 'candidato' : autor == 'empresa';
  }

  /// Personas con historias activas: primero las mías (si tengo), después las
  /// del otro lado. Cada grupo trae sus historias de la más vieja a la más
  /// nueva (como Instagram) y si ya las vi todas.
  Future<List<StoryUser>> getStoryUsers() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return [];

      final me = await loadMyProfile(client: _db);
      final myType = me?['account_type']?.toString() ?? 'candidato';
      miTipo = myType.toLowerCase();
      yo = me == null ? null : NexUser.fromJson(Map<String, dynamic>.from(me));
      final ahora = DateTime.now().toUtc().toIso8601String();

      // La base ya filtra por rol; acá se vuelve a filtrar por las dudas.
      final rows = await _db
          .from('stories')
          .select()
          .eq('is_active', true)
          .gt('expires_at', ahora)
          .order('created_at', ascending: true);

      final idsOtros = <String>{
        for (final r in rows)
          if (r['user_id']?.toString() != uid) r['user_id'].toString(),
      };
      final profiles = await loadAccessibleProfilesById(idsOtros, client: _db);

      // Historias que ya vi (para el anillo gris).
      final vistas = <String>{};
      try {
        final v = await _db
            .from('story_views')
            .select('story_id')
            .eq('viewer_id', uid);
        for (final r in v) {
          vistas.add(r['story_id'].toString());
        }
      } catch (_) {}

      final Map<String, StoryUser> grouped = {};
      for (final row in rows) {
        final autorId = row['user_id']?.toString() ?? '';
        final esMia = autorId == uid;
        Map<String, dynamic>? datos;
        if (esMia) {
          datos = me == null ? null : Map<String, dynamic>.from(me);
        } else {
          datos = profiles[autorId];
          if (datos == null ||
              !puedeVer(myType, datos['account_type']?.toString())) {
            continue;
          }
        }
        if (datos == null) continue;
        final grupo = grouped.putIfAbsent(
          autorId,
          () => StoryUser(user: NexUser.fromJson(datos!), stories: [], isMe: esMia),
        );
        final story = Story(
          id: row['id'].toString(),
          userId: autorId,
          videoUrl: row['video_url'].toString(),
          caption: row['caption']?.toString(),
          createdAt: DateTime.tryParse(row['created_at'].toString())?.toLocal() ??
              DateTime.now(),
          expiresAt: DateTime.tryParse(row['expires_at'].toString())?.toLocal() ??
              DateTime.now(),
          vista: esMia || vistas.contains(row['id'].toString()),
        );
        grupo.stories.add(story);
      }

      final mias = grouped.values.where((s) => s.isMe).toList();
      final otros = grouped.values.where((s) => !s.isMe).toList()
        // Primero las que tienen algo sin ver, después las ya vistas.
        ..sort((a, b) {
          if (a.todasVistas == b.todasVistas) {
            return b.stories.last.createdAt.compareTo(a.stories.last.createdAt);
          }
          return a.todasVistas ? 1 : -1;
        });
      return [...mias, ...otros];
    } catch (e) {
      debugPrint('❌ StoryService.getStoryUsers: $e');
      return [];
    }
  }

  /// Publica una nueva historia (video).
  Future<bool> publishStory(String videoUrl, {String? caption}) async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return false;

      await _db.from('stories').insert({
        'user_id': uid,
        'video_url': videoUrl,
        'caption': caption,
      });
      return true;
    } catch (e) {
      debugPrint('❌ StoryService.publishStory: $e');
      return false;
    }
  }

  /// Marca una historia como vista (una sola vez por persona).
  Future<void> marcarVista(String storyId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await _db.from('story_views').upsert(
        {'story_id': storyId, 'viewer_id': uid},
        onConflict: 'story_id,viewer_id',
        ignoreDuplicates: true,
      );
    } catch (e) {
      debugPrint('StoryService.marcarVista: $e');
    }
  }

  /// Quiénes vieron una historia mía (más reciente primero).
  Future<List<VistaHistoria>> vistasDe(String storyId) async {
    try {
      final rows = await _db
          .from('story_views')
          .select('viewer_id, seen_at')
          .eq('story_id', storyId)
          .order('seen_at', ascending: false);
      final perfiles = await loadAccessibleProfilesById(
        rows.map<String>((r) => r['viewer_id'].toString()),
        client: _db,
      );
      return [
        for (final r in rows)
          if (perfiles[r['viewer_id'].toString()] != null)
            VistaHistoria(
              user: NexUser.fromJson(perfiles[r['viewer_id'].toString()]!),
              vistaEl: DateTime.tryParse(r['seen_at'].toString())?.toLocal() ??
                  DateTime.now(),
            ),
      ];
    } catch (e) {
      debugPrint('StoryService.vistasDe: $e');
      return [];
    }
  }

  // Reacciones ya mandadas en esta sesión (evita duplicados por doble toque).
  final Set<String> _enviadas = {};

  /// Manda una reacción con emoji al autor, por Mensajes. Devuelve false si
  /// falla o si ya se mandó la misma reacción a esa historia.
  Future<bool> reaccionar(Story story, String emoji) async {
    final clave = '${story.id}|$emoji';
    if (_enviadas.contains(clave)) return false;
    final ok = await _mensajeAlAutor(
      story,
      tr('{1} Reaccionó a tu historia', {'1': emoji}),
    );
    if (ok) _enviadas.add(clave);
    return ok;
  }

  /// Manda una respuesta de texto al autor, por Mensajes.
  Future<bool> responder(Story story, String texto) async {
    final limpio = texto.trim();
    if (limpio.isEmpty) return false;
    return _mensajeAlAutor(
      story,
      tr('Respondió a tu historia: «{1}»', {'1': limpio}),
    );
  }

  Future<bool> _mensajeAlAutor(Story story, String texto) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null || story.userId == uid) return false;
    try {
      // Mismo camino que un mensaje normal: quedan en Mensajes, privados, y
      // la base aplica bloqueos (messages_insert usa is_blocked_with).
      await ChatService.instance.sendTextMessage(
        receiverId: story.userId,
        text: texto,
      );
      return true;
    } catch (e) {
      debugPrint('StoryService._mensajeAlAutor: $e');
      return false;
    }
  }

  /// Toggle like en una historia (señal de interés). Se mantiene por
  /// compatibilidad; las reacciones nuevas van por [reaccionar].
  Future<bool> toggleStoryLike(String storyId) async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return false;

      final existing = await _db
          .from('story_likes')
          .select('id')
          .eq('story_id', storyId)
          .eq('user_id', uid)
          .maybeSingle();

      if (existing != null) {
        await _db.from('story_likes').delete().eq('story_id', storyId).eq('user_id', uid);
        return false;
      }
      await _db.from('story_likes').insert({'story_id': storyId, 'user_id': uid});
      return true;
    } catch (e) {
      debugPrint('❌ StoryService.toggleStoryLike: $e');
      return false;
    }
  }

  /// Verifica si ya le di like a una historia.
  Future<bool> hasLiked(String storyId) async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return false;
      final row = await _db
          .from('story_likes')
          .select('id')
          .eq('story_id', storyId)
          .eq('user_id', uid)
          .maybeSingle();
      return row != null;
    } catch (e) {
      return false;
    }
  }

  /// Elimina una historia propia (la base sólo deja borrar las propias).
  Future<bool> deleteStory(String storyId) async {
    try {
      await _db.from('stories').delete().eq('id', storyId);
      return true;
    } catch (e) {
      debugPrint('StoryService.deleteStory: $e');
      return false;
    }
  }
}

// ── Modelos ──

class Story {
  final String id;
  final String userId;
  final String videoUrl;
  final String? caption;
  final DateTime createdAt;
  final DateTime expiresAt;
  bool vista;

  Story({
    required this.id,
    required this.userId,
    required this.videoUrl,
    this.caption,
    required this.createdAt,
    required this.expiresAt,
    this.vista = false,
  });
}

class StoryUser {
  final NexUser user;
  final List<Story> stories;
  final bool isMe;

  StoryUser({required this.user, required this.stories, this.isMe = false});

  bool get todasVistas => stories.every((s) => s.vista);

  /// Por dónde arrancar: la primera sin ver (o la primera, si vio todas).
  int get primeraSinVer {
    final i = stories.indexWhere((s) => !s.vista);
    return i < 0 ? 0 : i;
  }
}

class VistaHistoria {
  final NexUser user;
  final DateTime vistaEl;
  const VistaHistoria({required this.user, required this.vistaEl});
}
