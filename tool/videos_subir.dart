// PASO 3 de la recompresión de videos (1/12/2026).
//
// Sube cada video de videos_tmp/chico/ en el MISMO lugar que el original
// (mismo nombre): los enlaces guardados en la base siguen funcionando y no
// hay que tocar ninguna tabla. Sólo sube los que quedaron más livianos.
//
// Requiere ffprobe (FFmpeg) en el PATH.
// Comprobación local: dart run tool/videos_subir.dart --verificar
// Subida: dart run tool/videos_subir.dart
import 'dart:convert';
import 'dart:io';

import 'videos_comun.dart';

/// Calcula la tasa efectiva con los tiempos de presentación. Algunos WebM
/// informan 0/0 como tasa promedio aunque sus cuadros tengan tiempos válidos.
Future<double?> cuadrosPorSegundo(File video) async {
  final resultado = await Process.run('ffprobe', [
    '-v',
    'error',
    '-select_streams',
    'v:0',
    '-show_entries',
    'packet=pts_time',
    '-of',
    'json',
    video.absolute.path,
  ]);
  if (resultado.exitCode != 0) return null;
  final datos = jsonDecode(resultado.stdout as String) as Map;
  final paquetes = datos['packets'] as List?;
  if (paquetes == null || paquetes.length < 2) return null;
  var primero = double.infinity;
  var ultimo = double.negativeInfinity;
  for (final paquete in paquetes) {
    final tiempo = double.tryParse(paquete['pts_time']?.toString() ?? '');
    if (tiempo == null || !tiempo.isFinite) return null;
    if (tiempo < primero) primero = tiempo;
    if (tiempo > ultimo) ultimo = tiempo;
  }
  if (ultimo <= primero) return null;
  return (paquetes.length - 1) / (ultimo - primero);
}

Future<void> main(List<String> args) async {
  final verificar = args.length == 1 && args.single == '--verificar';
  if (args.isNotEmpty && !verificar) {
    stderr.writeln('Uso: dart run tool/videos_subir.dart [--verificar]');
    exitCode = 64;
    return;
  }
  final man =
      jsonDecode(File('$carpetaTmp/manifiesto.json').readAsStringSync())
          as List;
  final aptos = <({String ruta, int original, File archivo})>[];
  var rechazados = 0;
  for (final m in man) {
    final ruta = m['ruta'] as String;
    final original = m['bytes'] as int;
    final chico = File('$carpetaTmp/chico/$ruta');
    if (!chico.existsSync()) continue;
    final tamano = chico.lengthSync();
    if (tamano == 0 || tamano >= original * 0.8) {
      stdout.writeln('  = $ruta (no achicó lo suficiente, queda igual)');
      continue;
    }
    final double? fps;
    double? fpsOriginal;
    try {
      fps = await cuadrosPorSegundo(chico);
      if (fps != null && fps > 60.1) {
        fpsOriginal = await cuadrosPorSegundo(File('$carpetaTmp/original/$ruta'));
      }
    } on ProcessException catch (e) {
      stderr.writeln('No se pudo ejecutar ffprobe: ${e.message}');
      exitCode = 1;
      return;
    }
    // Una grabación a 120 fps puede ser legítima. Lo que falló en el lote
    // fue convertir grabaciones de ~30 fps en miles de cuadros duplicados.
    if (fps == null ||
        (fps > 60.1 && (fpsOriginal == null || fps > fpsOriginal * 1.1))) {
      rechazados++;
      final detalle = fps == null
          ? 'tasa de cuadros ilegible'
          : '${fps.toStringAsFixed(1)} fps';
      stderr.writeln(
        '  ✗ $ruta ($detalle). Regenerá la copia desde el original.',
      );
      continue;
    }
    aptos.add((ruta: ruta, original: original, archivo: chico));
  }
  stdout.writeln('${aptos.length} videos aptos, $rechazados rechazados.');
  if (rechazados > 0) {
    stderr.writeln('Lote detenido antes de la subida.');
    exitCode = 1;
    return;
  }
  if (verificar || aptos.isEmpty) return;
  final clave = leerClave();
  var antes = 0, despues = 0, subidos = 0;
  for (final video in aptos) {
    final ruta = video.ruta;
    final bytes = video.archivo.readAsBytesSync();
    final tipo = ruta.toLowerCase().endsWith('.webm')
        ? 'video/webm'
        : 'video/mp4';
    final (st, resp) = await pedir(
      'POST',
      '$proyecto/storage/v1/object/$bucket/${Uri.encodeFull(ruta)}',
      clave: clave,
      headers: {
        'Content-Type': tipo,
        'x-upsert': 'true',
        'cache-control': 'max-age=31536000',
      },
      cuerpo: bytes,
    );
    if (st >= 300) {
      stdout.writeln('  ✗ $ruta → $st ${utf8.decode(resp)}');
      continue;
    }
    antes += video.original;
    despues += bytes.length;
    subidos++;
    stdout.writeln('  ✓ $ruta  ${mb(video.original)} → ${mb(bytes.length)}');
  }
  stdout.writeln(
    '\n$subidos videos reemplazados: ${mb(antes)} → ${mb(despues)}.',
  );
  if (subidos != aptos.length) exitCode = 1;
}
