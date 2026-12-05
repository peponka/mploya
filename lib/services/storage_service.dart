import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint, ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'video_shrink/video_shrink.dart';

// ─────────────────────────────────────────────────────────────────────────────
// StorageService — Singleton para subida de archivos a Supabase Storage.
//
// Responsabilidades:
//  • Sube el Video-Pitch del usuario al bucket "videos" (ruta: pitches/<uid>.mp4)
//  • Funciona en Web (XFile → readAsBytes) y en Móvil (mismo mecanismo)
//  • Detecta y clasifica errores de red, permisos y almacenamiento
//  • Expone lastError para que la UI muestre un mensaje legible tras un fallo
//
// Requisitos en Supabase Dashboard:
//  • Storage → Buckets → Crear bucket llamado "videos" → activar "Public bucket"
//  • Storage → Policies → añadir política: INSERT para authenticated users
//    con  (bucket_id = 'videos') AND (name LIKE 'pitches/' || auth.uid() || '%')
// ─────────────────────────────────────────────────────────────────────────────

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  // Getter diferido para que Supabase.initialize() ya haya corrido
  SupabaseClient get _client => Supabase.instance.client;

  /// Último error registrado. Se limpia al inicio de cada llamada.
  String? _lastError;
  String? get lastError => _lastError;

  /// Progreso de la preparación (compresión) del video en curso, de 0 a 1,
  /// para mostrar "Preparando tu video… 40%" (2/12/2026). null = ya se está
  /// subiendo (o no hay nada en curso).
  final progresoPreparacion = ValueNotifier<double?>(null);

  /// Tope propio, por debajo de los 50 MB por archivo de Supabase: así el
  /// usuario recibe un mensaje claro en vez del error del servidor.
  static const int _maxVideoBytes = 45 * 1024 * 1024;

  /// Bytes del video listos para subir (1/12/2026): en el celular se achican
  /// primero; si aun así pasan el tope, devuelve null y deja el motivo en
  /// [lastError].
  Future<(Uint8List, ({String ext, String contentType}))?> _prepararVideo(
      XFile file) async {
    Uint8List? chico;
    if (!kIsWeb) {
      progresoPreparacion.value = 0;
      chico = await achicarVideo(file.path,
          onProgreso: (p) => progresoPreparacion.value = p);
    }
    progresoPreparacion.value = null;
    final bytes = chico ?? await file.readAsBytes();
    final fmt = chico != null
        ? (ext: 'mp4', contentType: 'video/mp4')
        : _videoFormat(file, bytes);
    if (bytes.length > _maxVideoBytes) {
      final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(0);
      _lastError =
          'El video pesa $mb MB y el máximo es 45 MB. Grabalo un poco más corto y probá de nuevo.';
      return null;
    }
    return (bytes, fmt);
  }

  // ── Cloudflare R2 (5/12/2026) ─────────────────────────────────────────────

  /// Sube los bytes a Cloudflare R2 con un permiso firmado que da la Edge
  /// Function `r2-subir`. Desde R2 la salida de datos es gratis (en Supabase
  /// el tráfico de videos pasaba el límite del plan). Devuelve la URL pública,
  /// o null si algo falla: en ese caso cada método sube a Supabase como antes,
  /// así nunca se pierde una subida.
  Future<String?> _subirR2(String carpeta, Uint8List bytes, String ext, {String? extra}) async {
    try {
      final r = await _client.functions.invoke('r2-subir', body: {
        'carpeta': carpeta,
        'ext': ext,
        if (extra != null) 'extra': extra,
      });
      final d = r.data;
      if (d is! Map || d['url'] is! String || d['publicUrl'] is! String) return null;
      final headers = (d['headers'] as Map? ?? const {})
          .map((k, v) => MapEntry(k.toString(), v.toString()));
      final put = await http
          .put(Uri.parse(d['url'] as String), headers: headers, body: bytes)
          .timeout(const Duration(minutes: 5));
      if (put.statusCode >= 200 && put.statusCode < 300) return d['publicUrl'] as String;
      debugPrint('R2: la subida respondió ${put.statusCode}: ${put.body}');
    } catch (e) {
      debugPrint('R2 no disponible, se sube a Supabase: $e');
    }
    return null;
  }

  // ── Upload principal ───────────────────────────────────────────────────────

  /// Sube el Video-Pitch al bucket "videos" en la ruta `pitches/<userId>.mp4`.
  ///
  /// Retorna:
  ///  • `String` — URL pública del vídeo si la subida fue exitosa.
  ///  • `null`   — la subida falló; consulta [lastError] para el mensaje.
  Future<String?> uploadPitchVideo(String userId, XFile file) async {
    _lastError = null;

    try {
      // ── 1. Leer como bytes (compatible Web + móvil) ──
      final listo = await _prepararVideo(file);
      if (listo == null) return null;
      final (bytes, fmt) = listo;

      final enR2 = await _subirR2('pitches', bytes, fmt.ext);
      if (enR2 != null) return enR2;

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath = 'pitches/${userId}_$timestamp.${fmt.ext}';

      // ── 2. Subir con upsert para sobrescribir si ya existe ──
      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              // Nombre único por subida: el archivo nunca cambia, así el navegador
              // lo guarda un año y no lo vuelve a bajar (menos tráfico de Supabase).
              cacheControl: '31536000',
              contentType: fmt.contentType,
              upsert: true,
            ),
          );

      // ── 3. Obtener URL pública (el bucket debe ser público) ──
      final publicUrl =
          _client.storage.from('videos').getPublicUrl(storagePath);

      return publicUrl;
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }

  // ── Upload de Micro-Pitch (Nexus) ──────────────────────────────────────────

  /// Sube un micro-pitch al bucket "videos" en ruta `nexus/<senderId>_<receiverId>_<ts>.mp4`.
  /// NO toca la ruta `pitches/` del video-pitch principal.
  Future<String?> uploadMicroPitch(String senderId, String receiverId, XFile file) async {
    _lastError = null;
    try {
      final listo = await _prepararVideo(file);
      if (listo == null) return null;
      final (bytes, fmt) = listo;
      final enR2 = await _subirR2('nexus', bytes, fmt.ext, extra: receiverId);
      if (enR2 != null) return enR2;

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath = 'nexus/${senderId}_${receiverId}_$timestamp.${fmt.ext}';

      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              // Nombre único por subida: el archivo nunca cambia, así el navegador
              // lo guarda un año y no lo vuelve a bajar (menos tráfico de Supabase).
              cacheControl: '31536000',
              contentType: fmt.contentType,
              upsert: true,
            ),
          );

      return _client.storage.from('videos').getPublicUrl(storagePath);
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }

  // ── Upload de Avatar (Foto de Perfil) ────────────────────────────────────

  /// Sube la foto de perfil al bucket "videos" en ruta `avatars/<userId>.jpg`.
  /// Retorna la URL pública o null si falla.
  Future<String?> uploadAvatar(String userId, XFile file) async {
    _lastError = null;
    try {
      final bytes = await file.readAsBytes();
      // En R2 cada foto tiene nombre nuevo, así nunca queda la vieja en caché.
      final enR2 = await _subirR2('avatars', bytes, 'jpg');
      if (enR2 != null) return enR2;

      final storagePath = 'avatars/$userId.jpg';

      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      return _client.storage.from('videos').getPublicUrl(storagePath);
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }
  // ── Upload de Story Video ──────────────────────────────────────────────────

  /// Sube un video de historia al bucket "videos" en ruta `stories/<userId>_<ts>.<ext>`.
  /// Detecta formato automáticamente (WebM en Chrome, MP4 en móvil).
  Future<String?> uploadStoryVideo(String userId, XFile file) async {
    _lastError = null;
    try {
      // WebM en Chrome web, MP4 en el celular (achicado antes de subir).
      final listo = await _prepararVideo(file);
      if (listo == null) return null;
      final (bytes, fmt) = listo;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = fmt.ext;
      final contentType = fmt.contentType;
      final enR2 = await _subirR2('stories', bytes, ext);
      if (enR2 != null) return enR2;

      final storagePath = 'stories/${userId}_$timestamp.$ext';

      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              // Nombre único por subida: el archivo nunca cambia, así el navegador
              // lo guarda un año y no lo vuelve a bajar (menos tráfico de Supabase).
              cacheControl: '31536000',
              contentType: contentType,
              upsert: true,
            ),
          );

      return _client.storage.from('videos').getPublicUrl(storagePath);
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }

  // ── Upload de Video de Cultura de la Empresa ─────────────────────────────

  /// Sube un video de "Cultura de la Empresa" al bucket "videos" en ruta
  /// `culture/<userId>_<slot>_<ts>.<ext>`. `slot` es `'intro'` para el video
  /// institucional o `'story'` para una historia de un integrante del equipo
  /// — separa ambos usos dentro del mismo prefijo sin mezclarlos con
  /// `stories/` (que es para las Historias tipo feed, no relacionadas).
  /// Detecta formato automáticamente (WebM en Chrome, MP4 en móvil).
  Future<String?> uploadCultureVideo(String userId, XFile file, {required String slot}) async {
    _lastError = null;
    try {
      final listo = await _prepararVideo(file);
      if (listo == null) return null;
      final (bytes, fmt) = listo;
      final enR2 = await _subirR2('culture', bytes, fmt.ext, extra: slot);
      if (enR2 != null) return enR2;

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath = 'culture/${userId}_${slot}_$timestamp.${fmt.ext}';

      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              // Nombre único por subida: el archivo nunca cambia, así el navegador
              // lo guarda un año y no lo vuelve a bajar (menos tráfico de Supabase).
              cacheControl: '31536000',
              contentType: fmt.contentType,
              upsert: true,
            ),
          );

      return _client.storage.from('videos').getPublicUrl(storagePath);
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }

  // ── Upload de Video de Entrevista IA ───────────────────────────────────────

  /// Sube un video de respuesta de entrevista al bucket "videos" en la ruta `interviews/<interviewId>_<questionId>.<ext>`.
  /// Detecta formato automáticamente (WebM en Chrome, MP4 en móvil).
  Future<String?> uploadInterviewVideo(String interviewId, String questionId, XFile file) async {
    _lastError = null;
    try {
      final listo = await _prepararVideo(file);
      if (listo == null) return null;
      final (bytes, fmt) = listo;
      final enR2 = await _subirR2('interviews', bytes, fmt.ext,
          extra: '${interviewId}_$questionId');
      if (enR2 != null) return enR2;

      final storagePath = 'interviews/${interviewId}_$questionId.${fmt.ext}';

      await _client.storage.from('videos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              contentType: fmt.contentType,
              upsert: true,
            ),
          );

      return _client.storage.from('videos').getPublicUrl(storagePath);
    } on StorageException catch (e) {
      _lastError = _translateStorageError(e.message, e.statusCode);
      return null;
    } catch (e) {
      _lastError = _classifyNetworkError(e);
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers privados
  // ─────────────────────────────────────────────────────────────────────────

  /// Detecta el formato real de un video. En Chrome web el package `camera`
  /// graba con MediaRecorder => bytes WebM (VP8/VP9), NO MP4. Devuelve la
  /// extensión y el Content-Type correctos para no subir WebM disfrazado de MP4
  /// (eso hacía que el <video> se quedara congelado en el primer frame).
  ({String ext, String contentType}) _videoFormat(XFile file, List<int> bytes) {
    final mime = (file.mimeType ?? '').toLowerCase();
    final isWebm = mime.contains('webm') ||
        file.path.toLowerCase().contains('.webm') ||
        file.name.toLowerCase().endsWith('.webm') ||
        // Magic header EBML (1A 45 DF A3) => Matroska / WebM
        (bytes.length >= 4 &&
            bytes[0] == 0x1A &&
            bytes[1] == 0x45 &&
            bytes[2] == 0xDF &&
            bytes[3] == 0xA3);
    return isWebm
        ? (ext: 'webm', contentType: 'video/webm')
        : (ext: 'mp4', contentType: 'video/mp4');
  }

  String _translateStorageError(String message, String? statusCode) {
    final m = message.toLowerCase();

    if (m.contains('row-level security') || m.contains('rls') ||
        m.contains('not authorized') || statusCode == '403') {
      return 'Sin permisos para subir archivos. Verifica las políticas RLS del bucket "videos" en Supabase.';
    }
    if (m.contains('bucket not found') || m.contains('does not exist') ||
        statusCode == '404') {
      return 'El bucket "videos" no existe. Créalo en Supabase → Storage y actívalo como público.';
    }
    if (m.contains('payload too large') || m.contains('too large') ||
        statusCode == '413') {
      return 'El archivo es demasiado grande. El límite por defecto en Supabase es 50 MB.';
    }
    if (m.contains('duplicate') || m.contains('already exists')) {
      return 'Ya existe un archivo con ese nombre. Activa "upsert" o elimina el anterior.';
    }
    if (m.contains('invalid') && m.contains('mime')) {
      return 'Formato de archivo no válido. Solo se aceptan vídeos MP4.';
    }
    return 'Error de almacenamiento: $message';
  }

  String _classifyNetworkError(Object e) {
    final raw = e.toString().toLowerCase();

    if (raw.contains('failed to fetch') ||
        raw.contains('xmlhttprequest') ||
        raw.contains('cors')) {
      return 'Error de conexión. Verifica tu internet o los permisos de API en tu panel de Supabase.';
    }
    if (raw.contains('clientexception')) {
      return 'Error de conexión. Verifica tu internet o los permisos de API en tu panel de Supabase.';
    }
    if (raw.contains('socketexception') ||
        raw.contains('connection refused') ||
        raw.contains('network is unreachable')) {
      return 'Sin conexión a internet. Activa los datos móviles o el Wi-Fi e inténtalo de nuevo.';
    }
    if (raw.contains('timeout') || raw.contains('timed out')) {
      return 'La subida tardó demasiado. Comprueba tu conexión o intenta con un vídeo más corto.';
    }
    if (raw.contains('out of memory') || raw.contains('memory')) {
      return 'El vídeo es demasiado pesado para cargarlo en memoria. Elige un archivo más corto.';
    }
    return 'Error inesperado al subir el vídeo. Inténtalo de nuevo.';
  }
}
