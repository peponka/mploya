// PASO 3 de la recompresión de videos (1/12/2026).
//
// Sube cada video de videos_tmp/chico/ en el MISMO lugar que el original
// (mismo nombre): los enlaces guardados en la base siguen funcionando y no
// hay que tocar ninguna tabla. Sólo sube los que quedaron más livianos.
//
// Uso:  dart run tool/videos_subir.dart
import 'dart:convert';
import 'dart:io';

import 'videos_comun.dart';

Future<void> main() async {
  final clave = leerClave();
  final man = jsonDecode(File('$carpetaTmp/manifiesto.json').readAsStringSync()) as List;
  var antes = 0, despues = 0, subidos = 0;
  for (final m in man) {
    final ruta = m['ruta'] as String;
    final original = m['bytes'] as int;
    final chico = File('$carpetaTmp/chico/$ruta');
    if (!chico.existsSync()) continue;
    final bytes = chico.readAsBytesSync();
    if (bytes.isEmpty || bytes.length >= original * 0.8) {
      stdout.writeln('  = $ruta (no achicó lo suficiente, queda igual)');
      continue;
    }
    final tipo = ruta.toLowerCase().endsWith('.webm') ? 'video/webm' : 'video/mp4';
    final (st, resp) = await pedir('POST',
        '$proyecto/storage/v1/object/$bucket/${Uri.encodeFull(ruta)}',
        clave: clave,
        headers: {
          'Content-Type': tipo,
          'x-upsert': 'true',
          'cache-control': 'max-age=31536000',
        },
        cuerpo: bytes);
    if (st >= 300) {
      stdout.writeln('  ✗ $ruta → $st ${utf8.decode(resp)}');
      continue;
    }
    antes += original;
    despues += bytes.length;
    subidos++;
    stdout.writeln('  ✓ $ruta  ${mb(original)} → ${mb(bytes.length)}');
  }
  stdout.writeln('\n$subidos videos reemplazados: ${mb(antes)} → ${mb(despues)}.');
  stdout.writeln('Ya podés borrar la carpeta videos_tmp.');
  exit(0);
}
