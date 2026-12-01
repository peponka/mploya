import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';

/// Celular: recomprime a 960x540 (MP4/H.264). Devuelve null si falla o si no
/// achica: en ese caso se sube el original, nunca se pierde el video.
Future<Uint8List?> achicarVideo(String path) async {
  if (path.isEmpty) return null;
  try {
    final original = await File(path).length();
    final info = await VideoCompress.compressVideo(
      path,
      quality: VideoQuality.Res960x540Quality,
      deleteOrigin: false,
      includeAudio: true,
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
  }
}
