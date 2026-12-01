// Funciones compartidas por videos_bajar.dart y videos_subir.dart.
// Sólo dart:io: se corre con `dart run tool/<archivo>.dart` desde la carpeta
// del proyecto, sin instalar nada.
import 'dart:convert';
import 'dart:io';

const proyecto = 'https://qclipzefqndcefwwixdy.supabase.co';
const bucket = 'videos';
const carpetaTmp = 'videos_tmp';

/// Lee la clave de administrador (service_role) de `.env.recompress`.
/// Ese archivo está en .gitignore: nunca se sube a GitHub.
String leerClave() {
  final f = File('.env.recompress');
  if (!f.existsSync()) {
    stderr.writeln(
        'Falta el archivo .env.recompress con la línea SERVICE_KEY=... (ver instrucciones).');
    exit(1);
  }
  for (final l in f.readAsLinesSync()) {
    final t = l.trim();
    if (t.startsWith('SERVICE_KEY=')) return t.substring(12).trim();
  }
  stderr.writeln('En .env.recompress no está la línea SERVICE_KEY=...');
  exit(1);
}

final _http = HttpClient();

Future<(int, List<int>)> pedir(String metodo, String url,
    {required String clave,
    Map<String, String> headers = const {},
    List<int>? cuerpo}) async {
  final req = await _http.openUrl(metodo, Uri.parse(url));
  // Las claves nuevas (sb_secret_…) van sólo en `apikey`; la vieja
  // service_role (JWT) va en los dos encabezados.
  req.headers.set('apikey', clave);
  if (!clave.startsWith('sb_')) req.headers.set('Authorization', 'Bearer $clave');
  headers.forEach(req.headers.set);
  if (cuerpo != null) {
    req.contentLength = cuerpo.length;
    req.add(cuerpo);
  }
  final res = await req.close();
  final bytes = <int>[];
  await for (final c in res) {
    bytes.addAll(c);
  }
  return (res.statusCode, bytes);
}

Future<dynamic> pedirJson(String metodo, String url,
    {required String clave, Object? json}) async {
  final (st, b) = await pedir(metodo, url,
      clave: clave,
      headers: {'Content-Type': 'application/json'},
      cuerpo: json == null ? null : utf8.encode(jsonEncode(json)));
  final txt = utf8.decode(b);
  if (st >= 300) throw Exception('$metodo $url → $st $txt');
  return txt.isEmpty ? null : jsonDecode(txt);
}

/// Todos los archivos del bucket (recorre subcarpetas), con su tamaño.
Future<List<(String, int)>> listarTodo(String clave, [String prefijo = '']) async {
  final out = <(String, int)>[];
  var offset = 0;
  while (true) {
    final lista = await pedirJson('POST', '$proyecto/storage/v1/object/list/$bucket',
        clave: clave,
        json: {'prefix': prefijo, 'limit': 1000, 'offset': offset}) as List;
    for (final o in lista) {
      final nombre = o['name'] as String;
      final ruta = prefijo.isEmpty ? nombre : '$prefijo/$nombre';
      if (o['id'] == null) {
        out.addAll(await listarTodo(clave, ruta)); // es una carpeta
      } else {
        final size = (o['metadata']?['size'] as num?)?.toInt() ?? 0;
        out.add((ruta, size));
      }
    }
    if (lista.length < 1000) break;
    offset += 1000;
  }
  return out;
}

String mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
