import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';

/// Videos que ya pesan poco se suben tal cual: recomprimirlos tarda y casi no
/// ahorra (2/12/2026).
const int _yaLiviano = 8 * 1024 * 1024;

/// Celular: recomprime a 960x540 (MP4/H.264) a 24 cuadros por segundo.
/// Devuelve null si falla, si no achica o si ya era liviano: en ese caso se
/// sube el original, nunca se pierde el video. [onProgreso] va de 0 a 1.
Future<Uint8List?> achicarVideo(String path,
    {void Function(double progreso)? onProgreso}) async {
  if (path.isEmpty) return null;
  Subscription? sub;
  try {
    final original = await File(path).length();
    if (original <= _yaLiviano) return null;
    if (onProgreso != null) {
      sub = VideoCompress.compressProgress$
          .subscribe((p) => onProgreso((p / 100).clamp(0, 1).toDouble()));
    }
    final info = await VideoCompress.compressVideo(
      path,
      quality: VideoQuality.Res960x540Quality,
      deleteOrigin: false,
      includeAudio: true,
      frameRate: 24,
    );
    final out = info?.file;
    if (out == null) return null;
    final bytes = await out.readAsBytes();
    debugPrint('🎞️ Video achicado: $original → ${bytes.length} bytes');
    if (bytes.isEmpty || bytes.length >= original) return null;
    return bytes;
  } catch (e) {
    debugPrint('⚠️ achicarVideo: $e');
    return null;
  } finally {
    sub?.unsubscribe();
  }
}
