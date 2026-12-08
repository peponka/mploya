import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../widgets/candidato/cand_pagina.dart';

/// Ubicación del feed, como Tinder (2/12/2026, Pedro).
///
/// • Por defecto el feed muestra primero lo que tenés cerca, según tu GPS.
///   Sin permiso de ubicación se usa la de la conexión (IP).
/// • Podés "mudarte" a otra ciudad para mirar ahí (Passport). Se guarda en
///   este dispositivo hasta que vuelvas a "Mi ubicación".
/// • Al entrar se guarda tu ubicación real (redondeada, unos 1 km) para que
///   los demás te encuentren cerca. Nunca se muestra a nadie.
/// • El Boost no depende de esto: vale en todos lados.
///
/// Servicios gratuitos sin clave:
///   - BigDataCloud reverse-geocode-client: del punto (o la IP) a ciudad/país.
///   - Photon (komoot, datos de OpenStreetMap): buscar ciudades por nombre.
class LugarFeed {
  final String nombre;
  final double lat;
  final double lon;
  final String? pais;
  final bool esMiUbicacion;
  const LugarFeed(this.nombre, this.lat, this.lon,
      {this.pais, this.esMiUbicacion = false});

  Map<String, dynamic> toJson() =>
      {'n': nombre, 'la': lat, 'lo': lon, 'p': pais};

  static LugarFeed? fromJson(String? s) {
    if (s == null) return null;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return LugarFeed(m['n'] as String, (m['la'] as num).toDouble(),
          (m['lo'] as num).toDouble(),
          pais: m['p'] as String?);
    } catch (_) {
      return null;
    }
  }
}

const kPaises = <(String, String)>[
  ('PY', 'Paraguay'),
  ('AR', 'Argentina'),
  ('UY', 'Uruguay'),
  ('BO', 'Bolivia'),
  ('CL', 'Chile'),
  ('PE', 'Perú'),
  ('CO', 'Colombia'),
  ('EC', 'Ecuador'),
  ('MX', 'México'),
  ('CR', 'Costa Rica'),
  ('PA', 'Panamá'),
  ('GT', 'Guatemala'),
  ('BR', 'Brasil'),
  ('US', 'Estados Unidos'),
];

/// Ciudades incluidas en la app (3/12/2026): aparecen al abrir el buscador y
/// se filtran mientras escribís, sin depender de internet. Lo que no está
/// acá se busca en línea (Photon).
const kCiudades = <LugarFeed>[
  LugarFeed('Asunción, Paraguay', -25.2637, -57.5759, pais: 'PY'),
  LugarFeed('Ciudad del Este, Paraguay', -25.5097, -54.6111, pais: 'PY'),
  LugarFeed('Encarnación, Paraguay', -27.3306, -55.8667, pais: 'PY'),
  LugarFeed('San Lorenzo, Paraguay', -25.3400, -57.5089, pais: 'PY'),
  LugarFeed('Luque, Paraguay', -25.2700, -57.4872, pais: 'PY'),
  LugarFeed('Buenos Aires, Argentina', -34.6037, -58.3816, pais: 'AR'),
  LugarFeed('Córdoba, Argentina', -31.4201, -64.1888, pais: 'AR'),
  LugarFeed('Rosario, Argentina', -32.9442, -60.6505, pais: 'AR'),
  LugarFeed('Mendoza, Argentina', -32.8895, -68.8458, pais: 'AR'),
  LugarFeed('San Juan, Argentina', -31.5375, -68.5364, pais: 'AR'),
  LugarFeed('Posadas, Argentina', -27.3671, -55.8961, pais: 'AR'),
  LugarFeed('Corrientes, Argentina', -27.4692, -58.8306, pais: 'AR'),
  LugarFeed('Montevideo, Uruguay', -34.9011, -56.1645, pais: 'UY'),
  LugarFeed('Santiago, Chile', -33.4489, -70.6693, pais: 'CL'),
  LugarFeed('Lima, Perú', -12.0464, -77.0428, pais: 'PE'),
  LugarFeed('Bogotá, Colombia', 4.7110, -74.0721, pais: 'CO'),
  LugarFeed('Medellín, Colombia', 6.2442, -75.5812, pais: 'CO'),
  LugarFeed('Quito, Ecuador', -0.1807, -78.4678, pais: 'EC'),
  LugarFeed('Guayaquil, Ecuador', -2.1710, -79.9224, pais: 'EC'),
  LugarFeed('La Paz, Bolivia', -16.4897, -68.1193, pais: 'BO'),
  LugarFeed('Santa Cruz de la Sierra, Bolivia', -17.7833, -63.1821, pais: 'BO'),
  LugarFeed('São Paulo, Brasil', -23.5505, -46.6333, pais: 'BR'),
  LugarFeed('Río de Janeiro, Brasil', -22.9068, -43.1729, pais: 'BR'),
  LugarFeed('Brasilia, Brasil', -15.7939, -47.8828, pais: 'BR'),
  LugarFeed('Foz do Iguaçu, Brasil', -25.5163, -54.5854, pais: 'BR'),
  LugarFeed('Ciudad de México, México', 19.4326, -99.1332, pais: 'MX'),
  LugarFeed('Guadalajara, México', 20.6597, -103.3496, pais: 'MX'),
  LugarFeed('Monterrey, México', 25.6866, -100.3161, pais: 'MX'),
  LugarFeed('San José, Costa Rica', 9.9281, -84.0907, pais: 'CR'),
  LugarFeed('Ciudad de Panamá, Panamá', 8.9824, -79.5199, pais: 'PA'),
  LugarFeed('Ciudad de Guatemala, Guatemala', 14.6349, -90.5069, pais: 'GT'),
  LugarFeed('Miami, Estados Unidos', 25.7617, -80.1918, pais: 'US'),
  LugarFeed('Nueva York, Estados Unidos', 40.7128, -74.0060, pais: 'US'),
  LugarFeed('Los Ángeles, Estados Unidos', 34.0522, -118.2437, pais: 'US'),
  LugarFeed('Houston, Estados Unidos', 29.7604, -95.3698, pais: 'US'),
  LugarFeed('Madrid, España', 40.4168, -3.7038, pais: 'ES'),
  LugarFeed('Barcelona, España', 41.3874, 2.1686, pais: 'ES'),
];

String _sinTildes(String t) {
  const de = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const a = 'aaaaaeeeeiiiiooooouuuunc';
  final b = StringBuffer();
  for (final ch in t.toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? a[i] : ch);
  }
  return b.toString();
}

/// Avisa cuando cambia el lugar del feed (el feed se recarga).
final paisCambiado = ValueNotifier<int>(0);

String nombrePais(String? code) {
  if (code == null || code.isEmpty) return tr('Sin detectar');
  for (final p in kPaises) {
    if (p.$1 == code) return tr(p.$2);
  }
  return code;
}

class PaisService {
  PaisService._();
  static final PaisService instance = PaisService._();

  static const _prefsPassport = 'mploya_feed_lugar';

  SupabaseClient get _db => Supabase.instance.client;
  bool _iniciado = false;

  /// Dónde estás de verdad (GPS o IP).
  LugarFeed? miUbicacion;

  /// Ciudad elegida a mano (Passport); null = mi ubicación.
  LugarFeed? passport;

  /// Lugar desde donde se arma el feed ahora.
  final lugar = ValueNotifier<LugarFeed?>(null);

  void _publicar() {
    final nuevo = passport ?? miUbicacion;
    final viejo = lugar.value;
    lugar.value = nuevo;
    final cambio = nuevo == null
        ? viejo != null
        : viejo == null ||
            viejo.nombre != nuevo.nombre ||
            (viejo.lat - nuevo.lat).abs() > 0.05 ||
            (viejo.lon - nuevo.lon).abs() > 0.05;
    if (cambio) paisCambiado.value++;
  }

  Future<String?> miPais() async {
    if (_db.auth.currentUser == null) return null;
    try {
      final r = await _db.rpc('my_country');
      return r is String && r.isNotEmpty ? r : null;
    } catch (e) {
      debugPrint('ubicacion · my_country: $e');
      return null;
    }
  }

  Future<Position?> _gps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        // En el navegador esto espera a que la persona conteste el aviso:
        // si no contesta, seguimos con la ubicación aproximada.
        permiso = await Geolocator.requestPermission()
            .timeout(const Duration(seconds: 25),
                onTimeout: () => LocationPermission.denied);
      }
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 12),
        ),
      );
    } catch (e) {
      debugPrint('ubicacion · gps: $e');
      return null;
    }
  }

  /// Del GPS (o de la IP si no hay GPS) a ciudad, país y punto.
  /// [conGps] = false: solo la ubicación aproximada (rápida, sin permisos).
  Future<LugarFeed?> _detectar({bool conGps = true}) async {
    final pos = conGps ? await _gps() : null;
    if (conGps && pos == null) return null;
    final uri =
        Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
      if (pos != null) 'latitude': '${pos.latitude}',
      if (pos != null) 'longitude': '${pos.longitude}',
      'localityLanguage': 'es',
    });
    try {
      final r = await http.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final m = jsonDecode(r.body) as Map<String, dynamic>;
      final lat = pos?.latitude ?? (m['latitude'] as num?)?.toDouble();
      final lon = pos?.longitude ?? (m['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      final ciudad = [m['city'], m['locality'], m['principalSubdivision']]
          .map((e) => (e ?? '').toString().trim())
          .firstWhere((e) => e.isNotEmpty, orElse: () => '');
      final pais = (m['countryCode'] ?? '').toString().toUpperCase();
      return LugarFeed(
        ciudad.isEmpty ? nombrePais(pais) : ciudad,
        lat,
        lon,
        pais: RegExp(r'^[A-Z]{2}$').hasMatch(pais) ? pais : null,
        esMiUbicacion: true,
      );
    } catch (e) {
      debugPrint('ubicacion · geocode: $e');
      return null;
    }
  }

  /// Guarda mi ubicación real (redondeada) y mi país, para que me encuentren.
  Future<void> _guardar(LugarFeed l) async {
    double r2(double v) => (v * 100).roundToDouble() / 100;
    try {
      await _db.rpc('set_my_location',
          params: {'p_latitude': r2(l.lat), 'p_longitude': r2(l.lon)});
    } catch (e) {
      debugPrint('ubicacion · set_my_location: $e');
    }
    if (l.pais != null) {
      try {
        await _db.rpc('set_my_country', params: {'p_code': l.pais});
      } catch (e) {
        debugPrint('ubicacion · set_my_country: $e');
      }
    }
  }

  /// Vuelve a detectar dónde estoy: primero la ubicación aproximada (al
  /// instante) y después, si hay permiso, el GPS para afinarla.
  Future<LugarFeed?> actualizarMiUbicacion() async {
    final aprox = await _detectar(conGps: false);
    if (aprox != null) {
      miUbicacion = aprox;
      _publicar();
    }
    final gps = await _detectar();
    final mejor = gps ?? aprox;
    if (mejor == null) {
      _publicar();
      return miUbicacion;
    }
    miUbicacion = mejor;
    await _guardar(mejor);
    _publicar();
    return mejor;
  }

  /// Al abrir la app, una vez por sesión: pide la ubicación (como Tinder),
  /// la guarda y arma el feed desde ahí, o desde la ciudad del Passport.
  Future<void> alAbrir(BuildContext context) async {
    if (_iniciado || _db.auth.currentUser == null) return;
    _iniciado = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      passport = LugarFeed.fromJson(prefs.getString(_prefsPassport));
    } catch (_) {}
    if (passport != null) _publicar();
    // Sin esperar al GPS: el permiso puede tardar en contestarse.
    unawaited(actualizarMiUbicacion());
  }

  Future<void> _ponerPassport(LugarFeed? l) async {
    passport = l;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (l == null) {
        await prefs.remove(_prefsPassport);
      } else {
        await prefs.setString(_prefsPassport, jsonEncode(l.toJson()));
      }
    } catch (_) {}
    _publicar();
    if (l == null && miUbicacion == null) await actualizarMiUbicacion();
  }

  /// El mapa eligió una ciudad: el feed también se ordena por ella
  /// (una sola ubicación para toda la app, 4/12/2026).
  Future<void> usarCiudad(LugarFeed l) => _ponerPassport(l);

  /// "Mi ubicación" desde el mapa: vuelve al GPS en toda la app.
  Future<void> usarMiUbicacion() => _ponerPassport(null);

  /// El mapa ya tomó el GPS del teléfono (más preciso que la detección
  /// aproximada): pasa a ser "mi ubicación" en toda la app.
  Future<void> fijarMiUbicacion(double lat, double lon) async {
    miUbicacion = LugarFeed(miUbicacion?.nombre ?? tr('Mi ubicación'), lat, lon,
        pais: miUbicacion?.pais, esMiUbicacion: true);
    await _ponerPassport(null);
  }

  /// Ciudades de la lista incluida que coinciden con lo escrito.
  List<LugarFeed> ciudadesLocales(String texto) {
    final q = _sinTildes(texto.trim());
    if (q.isEmpty) return kCiudades.take(12).toList();
    return kCiudades
        .where((c) => _sinTildes(c.nombre).contains(q))
        .toList();
  }

  /// Buscar ciudades por nombre (Photon, OpenStreetMap).
  Future<List<LugarFeed>> buscarCiudades(String texto) async {
    final q = texto.trim();
    if (q.length < 2) return const [];
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': q,
      'limit': '8',
      'osm_tag': 'place',
    });
    try {
      // Fuera del navegador la app se identifica (Photon rechaza pedidos
      // sin nombre de aplicación).
      final r = await http.get(uri, headers: {
        if (!kIsWeb) 'User-Agent': 'Mploya/1.0 (+https://mploya.ai)',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) {
        debugPrint('ubicacion · buscar ${r.statusCode}');
        return const [];
      }
      final feats = (jsonDecode(utf8.decode(r.bodyBytes))['features'] as List?) ??
          const [];
      final out = <LugarFeed>[];
      final vistos = <String>{};
      for (final f in feats) {
        final p = (f['properties'] ?? {}) as Map;
        final c = ((f['geometry'] ?? {})['coordinates'] as List?) ?? const [];
        if (c.length < 2) continue;
        final nombre = (p['name'] ?? '').toString();
        if (nombre.isEmpty) continue;
        final extra = [p['state'], p['country']]
            .map((e) => (e ?? '').toString())
            .where((e) => e.isNotEmpty && e != nombre)
            .join(', ');
        final etiqueta = extra.isEmpty ? nombre : '$nombre, $extra';
        if (!vistos.add(etiqueta)) continue;
        out.add(LugarFeed(
          etiqueta,
          (c[1] as num).toDouble(),
          (c[0] as num).toDouble(),
          pais: (p['countrycode'] ?? '').toString().toUpperCase(),
        ));
      }
      return out;
    } catch (e) {
      debugPrint('ubicacion · buscar: $e');
      return const [];
    }
  }

  /// Hoja para elegir desde dónde ver el feed.
  /// [alVerMapa] (8/12/2026): en el celular el mapa ya no tiene botón propio
  /// arriba del video; se abre desde acá, con una fila "Ver en el mapa".
  Future<void> elegirLugar(BuildContext context, {VoidCallback? alVerMapa}) async {
    final elegido = await showCupertinoDialog<_Eleccion>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _BuscarCiudad(servicio: this, conMapa: alVerMapa != null),
    );
    if (elegido == null) return;
    if (elegido.mapa) {
      alVerMapa?.call();
      return;
    }
    await _ponerPassport(elegido.lugar);
  }
}

class _Eleccion {
  final LugarFeed? lugar; // null = mi ubicación
  final bool mapa; // tocó "Ver en el mapa"
  const _Eleccion(this.lugar, {this.mapa = false});
}

class _BuscarCiudad extends StatefulWidget {
  const _BuscarCiudad({required this.servicio, this.conMapa = false});
  final PaisService servicio;
  final bool conMapa;

  @override
  State<_BuscarCiudad> createState() => _BuscarCiudadState();
}

class _BuscarCiudadState extends State<_BuscarCiudad> {
  Timer? _espera;
  late List<LugarFeed> _locales = widget.servicio.ciudadesLocales('');
  List<LugarFeed> _res = const [];
  bool _buscando = false;
  String _ultimo = '';

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  void _escribio(String t) {
    _espera?.cancel();
    setState(() {
      _locales = widget.servicio.ciudadesLocales(t);
      _res = const [];
    });
    if (t.trim().length < 2) return;
    _espera = Timer(const Duration(milliseconds: 400), () async {
      _ultimo = t;
      setState(() => _buscando = true);
      final r = await widget.servicio.buscarCiudades(t);
      if (!mounted || _ultimo != t) return;
      // Sin repetir las que ya están en la lista incluida.
      final ya = _locales.map((c) => _sinTildes(c.nombre.split(',').first)).toSet();
      setState(() {
        _res = r
            .where((c) => !ya.contains(_sinTildes(c.nombre.split(',').first)))
            .toList();
        _buscando = false;
      });
    });
  }

  Widget _fila(String emoji, String titulo, String? sub, VoidCallback onTap,
          {bool activa = false}) =>
      cpClic(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEEF0F3))),
          ),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: cpInk)),
                    if (sub != null)
                      Text(sub,
                          style:
                              const TextStyle(fontSize: 12.5, color: cpTexto2)),
                  ],
                ),
              ),
              if (activa)
                const Icon(CupertinoIcons.checkmark_alt,
                    size: 18, color: cpInk),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.servicio;
    final mia = s.miUbicacion;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            decoration: cpTarjeta(poster: true, radio: 24),
            child: DefaultTextStyle(
              style: const TextStyle(
                  color: cpInk, fontSize: 15, decoration: TextDecoration.none),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('¿Desde dónde querés mirar?'),
                            style: const TextStyle(
                                fontFamily: 'Titulos',
                                fontSize: 19,
                                color: cpInk)),
                      ),
                      cpCirculo(CupertinoIcons.xmark,
                          () => Navigator.pop(context),
                          etiqueta: tr('Cerrar'), tam: 34),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('Te mostramos primero lo que hay cerca de ese lugar. Igual podés ver el resto.'),
                    style: const TextStyle(fontSize: 13, color: cpTexto2),
                  ),
                  const SizedBox(height: 14),
                  CupertinoSearchTextField(
                    autofocus: true,
                    placeholder: tr('Buscar una ciudad'),
                    onChanged: _escribio,
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (widget.conMapa)
                          _fila(
                            '🗺️',
                            tr('Ver en el mapa'),
                            tr('Vacantes y personas cerca, en el mapa'),
                            () => Navigator.pop(
                                context, const _Eleccion(null, mapa: true)),
                          ),
                        _fila(
                          '📍',
                          tr('Mi ubicación'),
                          mia?.nombre ?? tr('Según tu GPS'),
                          () => Navigator.pop(context, const _Eleccion(null)),
                          activa: s.passport == null,
                        ),
                        for (final l in _locales)
                          _fila('🏙️', l.nombre, null,
                              () => Navigator.pop(context, _Eleccion(l))),
                        if (_buscando)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: CupertinoActivityIndicator(),
                          ),
                        for (final l in _res)
                          _fila('🌎', l.nombre, null,
                              () => Navigator.pop(context, _Eleccion(l))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
