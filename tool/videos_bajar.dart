// PASO 1 de la recompresión de videos (1/12/2026).
//
//  1. Lista los videos del bucket "videos".
//  2. Muestra los videos de presentación (pitches/) que ya nadie usa y, si
//     confirmás con "si", los borra.
//  3. Baja a videos_tmp/original/ los videos de más de 2 MB para comprimirlos.
//
// Uso:  dart run tool/videos_bajar.dart
import 'dart:convert';
import 'dart:io';

import 'videos_comun.dart';

Future<void> main() async {
  final clave = leerClave();
  stdout.writeln('Listando archivos…');
  final todos = await listarTodo(clave);
  final videos = todos
      .where((f) => RegExp(r'\.(mp4|webm|mov)$', caseSensitive: false).hasMatch(f.$1))
      .toList();
  stdout.writeln('${videos.length} videos, ${mb(videos.fold(0, (a, f) => a + f.$2))} en total.');

  // ── Videos de presentación que nadie usa ──
  final usuarios = await pedirJson('GET',
      '$proyecto/rest/v1/users?select=video_url&video_url=not.is.null&limit=10000',
      clave: clave) as List;
  final enUso = usuarios.map((u) => '${u['video_url']}').toList();
  // Videos ocultados por moderación: se guardan en la denuncia por si hay
  // que restaurarlos, así que tampoco se borran.
  try {
    final ocultos = await pedirJson('GET',
        '$proyecto/rest/v1/user_reports?select=hidden_video_url&hidden_video_url=not.is.null&limit=10000',
        clave: clave) as List;
    enUso.addAll(ocultos.map((r) => '${r['hidden_video_url']}'));
  } catch (e) {
    stderr.writeln('No pude leer las denuncias ($e). Por seguridad no se borra nada.');
    enUso.add('pitches/'); // hace que ningún pitch cuente como sin usar
  }
  bool usado(String ruta) => enUso.any((u) => u.contains(ruta));
  final huerfanos = videos.where((f) => f.$1.startsWith('pitches/') && !usado(f.$1)).toList();

  if (huerfanos.isNotEmpty) {
    final peso = huerfanos.fold(0, (a, f) => a + f.$2);
    stdout.writeln('\n${huerfanos.length} videos de presentación viejos que ningún perfil usa (${mb(peso)}):');
    for (final h in huerfanos) {
      stdout.writeln('  ${h.$1}  ${mb(h.$2)}');
    }
    stdout.write('\n¿Borrarlos? No se pueden recuperar. Escribí si o no: ');
    final r = (stdin.readLineSync() ?? '').trim().toLowerCase();
    if (r == 'si' || r == 'sí') {
      for (var i = 0; i < huerfanos.length; i += 50) {
        final lote = huerfanos.skip(i).take(50).map((f) => f.$1).toList();
        await pedirJson('DELETE', '$proyecto/storage/v1/object/$bucket',
            clave: clave, json: {'prefixes': lote});
      }
      stdout.writeln('Borrados ${huerfanos.length} videos (${mb(peso)} liberados).');
    } else {
      stdout.writeln('No se borró nada.');
    }
  }
  final borrados = huerfanos.map((f) => f.$1).toSet();

  // ── Bajar los pesados para comprimir ──
  final aBajar = videos
      .where((f) => f.$2 > 2 * 1024 * 1024 && !borrados.contains(f.$1))
      .toList();
  stdout.writeln('\nBajando ${aBajar.length} videos de más de 2 MB…');
  final manifiesto = <Map<String, Object>>[];
  for (final f in aBajar) {
    final (st, bytes) = await pedir('GET',
        '$proyecto/storage/v1/object/$bucket/${Uri.encodeFull(f.$1)}', clave: clave);
    if (st != 200) {
      stdout.writeln('  ✗ ${f.$1} ($st)');
      continue;
    }
    final destino = File('$carpetaTmp/original/${f.$1}');
    destino.parent.createSync(recursive: true);
    destino.writeAsBytesSync(bytes);
    manifiesto.add({'ruta': f.$1, 'bytes': bytes.length});
    stdout.writeln('  ✓ ${f.$1}  ${mb(bytes.length)}');
  }
  File('$carpetaTmp/manifiesto.json')
      .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(manifiesto));
  stdout.writeln('\nListo. Avisale a Claude para que los comprima.');
  exit(0);
}
