import 'package:flutter/services.dart' show SystemMouseCursors;
import '../../services/pais_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../../services/my_profile_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../../widgets/mobile_map_stub.dart'
    if (dart.library.io) '../../widgets/mobile_map.dart';
import '../../widgets/web_map_stub.dart'
    if (dart.library.html) '../../widgets/web_map.dart';
import '../chat_inmail_screen.dart';
import 'empresa_candidato_perfil_screen.dart';
import '../../l10n/tr.dart';

/// Un candidato ubicado en el mapa. Todos los campos vienen de la RPC
/// `get_explore_pins`; no hay ninguno derivado ni inventado.
@immutable
class CandidatoCercano {
  final String id;
  final String nombre;
  final String headline;
  final double lat;
  final double lng;
  final String? avatar;
  final bool tieneVideo;

  /// Distancia real en km devuelta por la RPC. Null si no la informa.
  final double? distanciaKm;

  const CandidatoCercano({
    required this.id,
    required this.nombre,
    required this.headline,
    required this.lat,
    required this.lng,
    this.avatar,
    this.tieneVideo = false,
    this.distanciaKm,
  });

  /// Distancia legible.
  ///
  /// NO dice "de vos": el valor lo calcula la RPC contra el centro del mapa,
  /// que hoy es un punto fijo de Buenos Aires, no la ubicación real de la
  /// empresa. Decir "de vos" mostraba "0 m de vos" para un candidato que puede
  /// estar a kilómetros. Cuando se pida geolocalización real, este texto puede
  /// volver a ser relativo al usuario.
  String? get distancia {
    if (distanciaKm == null) return null;
    if (distanciaKm! < 1) {
      return tr('a {1} m del centro', {'1': (distanciaKm! * 1000).round()});
    }
    return tr('a {1} km del centro', {'1': distanciaKm!.toStringAsFixed(1)});
  }

  Map<String, dynamic> get comoPin => {
        'id': id,
        'name': nombre,
        'headline': headline,
        'lat': lat,
        'lng': lng,
        'type': 'candidato',
        'video': tieneVideo,
        'avatar': avatar ?? '',
        'distancia': distanciaKm,
      };
}

@immutable
class MapaData {
  final List<CandidatoCercano> candidatos;
  final double centroLat;
  final double centroLng;
  final bool error;

  const MapaData({
    required this.candidatos,
    this.centroLat = -34.6037,
    this.centroLng = -58.3816,
    this.error = false,
  });

  static const empty = MapaData(candidatos: []);
}

/// Convierte las filas crudas de `get_explore_pins` en candidatos visibles
/// en el mapa. Función pura y testeable sin red — es donde vive el filtro de
/// privacidad, así que tiene que poder probarse sin depender de Supabase.
///
/// Empresa busca TALENTO: se descartan pines de empresa y headhunter.
/// También los confidenciales/stealth: `get_explore_pins` (mig. 023) NO
/// enmascara nombre/foto/coordenadas para ellos y devuelve la fila cruda —
/// a diferencia de Pipeline, Shortlist, Mensajes, Match IA y el Perfil de
/// Candidato, que sí ocultan identidad. Se filtra acá, en el cliente, porque
/// el enmascarado real (o directamente no exponer sus coordenadas) tiene que
/// resolverse en la función — fuera de esta tanda. Ver informe: deuda de
/// privacidad de mayor prioridad.
List<CandidatoCercano> candidatosDesdeFilas(List<Map<String, dynamic>> filas) {
  final candidatos = <CandidatoCercano>[];

  for (final fila in filas) {
    final tipo = (fila['pin_type'] ?? 'candidato').toString().toLowerCase();
    if (tipo == 'empresa' ||
        tipo == 'headhunter' ||
        tipo.startsWith('confidenc') ||
        tipo == 'stealth') {
      continue;
    }

    final plat = (fila['latitude'] as num?)?.toDouble() ?? 0.0;
    final plng = (fila['longitude'] as num?)?.toDouble() ?? 0.0;
    if (plat == 0.0 && plng == 0.0) continue;

    candidatos.add(
      CandidatoCercano(
        id: fila['pin_id'].toString(),
        nombre: (fila['pin_name'] ?? tr('Candidato')).toString(),
        headline: (fila['pin_headline'] ?? '').toString(),
        lat: plat,
        lng: plng,
        avatar: (fila['avatar_url']?.toString().isNotEmpty ?? false)
            ? fila['avatar_url'].toString()
            : null,
        tieneVideo: fila['has_video'] == true,
        distanciaKm: (fila['distance_km'] as num?)?.toDouble(),
      ),
    );
  }

  candidatos.sort((a, b) {
    final da = a.distanciaKm;
    final db = b.distanciaKm;
    if (da == null || db == null) return 0;
    return da.compareTo(db);
  });

  return candidatos;
}

/// Carga los candidatos con ubicación real alrededor del centro dado.
///
/// A diferencia de `explore_screen.dart`, acá NO hay respaldo con pines demo:
/// esa pantalla, cuando la consulta vuelve vacía, dibuja gente inventada "para
/// que el mapa no quede vacío". Si no hay candidatos reales, esta pantalla
/// muestra su estado vacío.
Future<MapaData> loadCandidatosCercanos({
  double lat = -34.6037,
  double lng = -58.3816,
  double radioKm = 150,
}) async {
  try {
    final res = await Supabase.instance.client.rpc(
      'get_explore_pins',
      params: {'p_lat': lat, 'p_lng': lng, 'p_radius_km': radioKm},
    );

    final filas = List<Map<String, dynamic>>.from(res ?? []);
    final candidatos = candidatosDesdeFilas(filas);

    return MapaData(candidatos: candidatos, centroLat: lat, centroLng: lng);
  } catch (e) {
    debugPrint('mapa · get_explore_pins: $e');
    return const MapaData(candidatos: [], error: true);
  }
}

/// Mapa de talento de Empresa.
///
/// DERIVACIÓN CONTROLADA de `mapa de candidatos 2.png` (5. Mapa de Candidatos):
/// se conserva su estructura —encabezado con contexto, fila de filtros, mapa
/// protagonista con controles al costado y hoja inferior "Candidatos cerca de
/// vos"— y se lleva al sistema violeta con la barra de Empresa. El PNG trae FAB
/// naranja y navegación Feed/Perfil del sistema anterior: eso NO se copia.
///
/// El mapa reutiliza la infraestructura que ya funciona (Leaflet en iframe para
/// web, mapa nativo en móvil). No se reimplementa nada.
///
/// Match IA no aparece: es candidato ↔ vacante y acá no hay vacante
/// seleccionada, así que inventar un porcentaje rompería la regla del feed.
///
/// POLISH VISUAL 5 (15/8/2026) — FUGA DE PRIVACIDAD REAL ENCONTRADA Y
/// MITIGADA DEL LADO DEL CLIENTE: `get_explore_pins` (mig. 023) no filtra ni
/// enmascara candidatos confidenciales/stealth — devuelve su `name`,
/// `avatar_url` y coordenadas EXACTAS igual que a cualquier otro usuario, y
/// está otorgada a `anon` además de `authenticated`. `loadCandidatosCercanos`
/// ahora descarta esos pines igual que ya descartaba empresa/headhunter. Esto
/// evita que ESTA pantalla los muestre, pero NO corrige la función: cualquier
/// llamada directa a la RPC (o cualquier otro consumidor futuro) seguiría
/// recibiendo el dato crudo. Arreglar eso de raíz requiere tocar la función
/// SQL, fuera del alcance de esta tanda (prohibido backend/migraciones).
/// LAYOUT (10/9/2026) — Pedro pidió, tras ver capturas de JobToday, que el
/// mapa fuera protagonista a pantalla completa en vez de compartir la mitad
/// de arriba con encabezado/filtros y la mitad de abajo con la lista.
/// Encabezado y filtros ahora flotan sobre el mapa (`_controlesFlotantes`,
/// `_mapa(fullBleed: true)`); la lista de candidatos queda como una hoja fija
/// más chica abajo. Pendiente, pedido explícitamente por Pedro pero NO hecho
/// en esta tanda por requerir tocar el HTML/JS embebido de Leaflet en
/// `mobile_map.dart`/`web_map.dart` sin forma de probarlo visualmente en esta
/// sesión: (a) ícono por categoría en cada pin — hoy `CandidatoCercano` ni
/// siquiera trae un campo de categoría/rubro, así que primero habría que
/// sumar ese dato; (b) agrupar pines cercanos con un número (clustering) —
/// requiere sumar una librería (Leaflet.markercluster) al HTML embebido.
/// Mejor hacerlas junto con una prueba real en el teléfono.
///
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ║ Actualizada el 10/9/2026 por el cambio de layout de arriba, con OK    ║
/// ║ explícito de Pedro. El resto de la pantalla (datos, filtros, mapa     ║
/// ║ embebido) sigue congelado igual que antes.                            ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
class EmpresaMapaScreen extends StatefulWidget {
  final MapaData? previewData;

  const EmpresaMapaScreen({super.key, this.previewData});

  @override
  State<EmpresaMapaScreen> createState() => _EmpresaMapaScreenState();
}

class _EmpresaMapaScreenState extends State<EmpresaMapaScreen> {
  MapaData _data = MapaData.empty;
  bool _loading = true;
  String? _seleccionado;

  /// 0 = Todos · 1 = Con video · 2 = Cerca (≤ 25 km)
  int _filtro = 0;

  /// La empresa tiene ubicación guardada y el mapa se centra ahí (29/11/2026).
  /// Si no, se usa un centro por defecto y se le ofrece guardar la suya.
  bool _ubicacionPropia = false;
  bool _ubicando = false;
  String? _avisoUbicacion;

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData!;
      _loading = false;
      return;
    }
    PaisService.instance.lugar.addListener(_alCambiarLugar);
    _load();
  }

  /// Cambió la ciudad en el feed o en Configuración: el mapa la sigue.
  LugarFeed? _ultimoLugar;
  void _alCambiarLugar() {
    final l = PaisService.instance.lugar.value;
    if (l == null || !mounted) return;
    final antes = _ultimoLugar;
    if (antes != null &&
        (antes.lat - l.lat).abs() < 0.01 &&
        (antes.lon - l.lon).abs() < 0.01) {
      return;
    }
    _ultimoLugar = l;
    _load();
  }

  @override
  void dispose() {
    PaisService.instance.lugar.removeListener(_alCambiarLugar);
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    double? lat, lng;
    // Una sola ubicación para toda la app (4/12/2026): si eligió una ciudad
    // con ✈️ (o ya se detectó dónde está), el mapa arranca ahí.
    final lugar = PaisService.instance.lugar.value;
    _ultimoLugar = lugar;
    if (lugar != null) {
      lat = lugar.lat;
      lng = lugar.lon;
    } else {
      try {
        final p = await loadMyProfile();
        lat = (p?['latitude'] as num?)?.toDouble();
        lng = (p?['longitude'] as num?)?.toDouble();
      } catch (e) {
        debugPrint('mapa · perfil: $e');
      }
    }
    final propia = lat != null && lng != null && !(lat == 0 && lng == 0);
    final data = propia
        ? await loadCandidatosCercanos(lat: lat!, lng: lng!)
        : await loadCandidatosCercanos();
    if (!mounted) return;
    setState(() {
      _data = data;
      _ubicacionPropia = propia;
      _loading = false;
    });
  }

  /// Toma la ubicación del navegador o del celular y la guarda como la de la
  /// empresa (`set_my_location`, 063). Desde ahí el mapa se centra ahí.
  Future<void> _usarMiUbicacion() async {
    if (_ubicando || widget.previewData != null) return;
    setState(() {
      _ubicando = true;
      _avisoUbicacion = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw tr('La ubicación del dispositivo está apagada.');
      }
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever) {
        throw tr('No diste permiso para usar tu ubicación.');
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );
      await Supabase.instance.client.rpc('set_my_location', params: {
        'p_latitude': pos.latitude,
        'p_longitude': pos.longitude,
      });
      if (!mounted) return;
      setState(() => _ubicando = false);
      // Toda la app pasa a usar este GPS (también el feed); el aviso de
      // cambio de ubicación recarga el mapa.
      _ultimoLugar = null;
      await PaisService.instance.fijarMiUbicacion(pos.latitude, pos.longitude);
    } catch (e) {
      debugPrint('mapa · ubicación: $e');
      if (!mounted) return;
      setState(() {
        _ubicando = false;
        _avisoUbicacion = e is String
            ? e
            : tr('No pudimos tomar tu ubicación. Probá de nuevo.');
      });
    }
  }

  /// Aviso cuando la empresa todavía no tiene ubicación guardada.
  Widget _avisoSinUbicacion() {
    if (_ubicacionPropia || widget.previewData != null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: MpTokens.space12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF2D27A)),
        ),
        child: Row(
          children: [
            const Icon(CupertinoIcons.location, size: 16, color: Color(0xFF8A6A00)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _avisoUbicacion ??
                    tr('Tu empresa no tiene ubicación: el mapa usa Buenos Aires como centro.'),
                style: const TextStyle(fontSize: 12.5, color: MpTokens.ink, height: 1.3),
              ),
            ),
            const SizedBox(width: 8),
            MpButton(
              label: tr('Usar mi ubicación'),
              size: MpButtonSize.small,
              variant: MpButtonVariant.outline,
              loading: _ubicando,
              onPressed: _usarMiUbicacion,
            ),
          ],
        ),
      ),
    );
  }

  List<CandidatoCercano> get _visibles {
    switch (_filtro) {
      case 1:
        return _data.candidatos.where((c) => c.tieneVideo).toList();
      case 2:
        return _data.candidatos
            .where((c) => c.distanciaKm != null && c.distanciaKm! <= 25)
            .toList();
      default:
        return _data.candidatos;
    }
  }

  /// Perfil de Candidato de Empresa, no el `ProfileScreen` legacy: ese es la
  /// ficha del rol candidato y ofrece acciones que no son las de una empresa.
  /// La pantalla nueva recarga el perfil completo desde el id, así que acá no
  /// hace falta pasarle nada más de lo que el pin ya tiene.
  void _abrirCandidato(CandidatoCercano candidato) {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => EmpresaCandidatoPerfilScreen(
          candidatoId: candidato.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : MpShellScope.isDesktop(context)
            ? _escritorio()
            : LayoutBuilder(
                builder: (context, constraints) {
                  // Mapa a pantalla completa (pedido de Pedro tras ver
                  // JobToday, 10/9/2026): el mapa es lo primero que se ve, de
                  // punta a punta. Encabezado y filtros flotan arriba sobre
                  // él; la lista de candidatos es una hoja fija abajo, más
                  // chica que antes, no un panel que se come casi media
                  // pantalla.
                  final alto = constraints.maxHeight;
                  final alturaHoja = (alto * 0.30).clamp(200.0, 300.0);

                  // En la web el mapa es un iframe (Leaflet) y en el navegador
                  // un iframe se queda con los toques aunque Flutter dibuje
                  // algo encima: la flecha de volver y la lista no respondían
                  // (29/11/2026). Ahí el mapa va ENTRE el encabezado y la
                  // lista, sin nada flotando sobre él.
                  if (kIsWeb) {
                    return Column(
                      children: [
                        _controlesFlotantes(),
                        Expanded(child: _mapa(fullBleed: true)),
                        SizedBox(height: alturaHoja, child: _hoja()),
                      ],
                    );
                  }

                  return Stack(
                    children: [
                      Positioned.fill(child: _mapa(fullBleed: true)),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: _controlesFlotantes(),
                      ),
                      // 2/12/2026: la lista es una hoja que se arrastra
                      // (chica, media o casi pantalla completa) y se
                      // scrollea entera. Antes era un recuadro fijo chico
                      // con su propio scroll, incómodo de usar.
                      Positioned.fill(
                        child: DraggableScrollableSheet(
                          initialChildSize:
                              (alturaHoja / alto).clamp(0.2, 0.45).toDouble(),
                          minChildSize: 0.16,
                          maxChildSize: 0.88,
                          snap: true,
                          snapSizes: [
                            (alturaHoja / alto).clamp(0.2, 0.45).toDouble(),
                            0.55,
                          ],
                          builder: (context, controller) =>
                              _hojaArrastrable(controller),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  // ── Escritorio (muestra aprobada 26/11/2026) ────────────────────────────────
  //
  // OJO: el centro del mapa todavía es un punto fijo (no la dirección real de
  // la empresa), así que la leyenda dice "Centro de búsqueda", no "Tu empresa".
  //
  // El mapa limpio y con color arriba, sin paneles encima; la lista va abajo
  // en tarjetas. Tocar una tarjeta marca a la persona en el mapa.

  static const _posters = [
    Color(0xFF7FE0B6),
    Color(0xFF3E8EE8),
    Color(0xFFFFC93C),
    Color(0xFFB9A7FF),
    Color(0xFFF26B3A),
  ];
  static const _suaves = [
    Color(0xFFDDF6EA),
    Color(0xFFE8F0FF),
    Color(0xFFFFF4D6),
    Color(0xFFEDE7FF),
    Color(0xFFFFE3DA),
  ];

  static String _iniciales(String nombre) {
    final p =
        nombre.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p[0][0] + p[1][0]).toUpperCase();
  }

  Widget _escritorio() {
    final visibles = _visibles;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        48,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Spacer(),
              Flexible(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _filtros(flotante: true),
                ),
              ),
              // En la web, fuera del mapa (ver comentario en `_mapa`).
              if (kIsWeb) ...[
                const SizedBox(width: 10),
                MpButton(
                  label: tr('Buscar en esta zona'),
                  icon: CupertinoIcons.arrow_clockwise,
                  variant: MpButtonVariant.outline,
                  size: MpButtonSize.small,
                  onPressed: _load,
                ),
              ],
            ],
          ),
          _avisoSinUbicacion(),
          const SizedBox(height: 22),
          Container(
            height: 540,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: MpTokens.ink, width: 1.5),
              boxShadow: MpTokens.hardShadow(y: 6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26.5),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: const Color(0xFFEEF1F5),
                      child: visibles.isEmpty || widget.previewData != null
                          ? const Center(
                              child: Icon(CupertinoIcons.map,
                                  size: 40, color: MpTokens.lightTextTertiary),
                            )
                          : (kIsWeb ? buildWebMap : buildMobileMap)(
                              centerLat: _data.centroLat,
                              centerLng: _data.centroLng,
                              zoom: 13,
                              pins: [for (final c in visibles) c.comoPin],
                              selectedId: _seleccionado,
                              colorful: true,
                              onPinTap: (id) =>
                                  setState(() => _seleccionado = id),
                            ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    top: 20,
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 9),
                        decoration: BoxDecoration(
                          color: MpTokens.lightCard,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: MpTokens.lightBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: MpTokens.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                                _ubicacionPropia
                                    ? tr('Tu empresa')
                                    : tr('Centro de búsqueda'),
                                style: _leyenda),
                            const SizedBox(width: 16),
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: MpTokens.primary, width: 2),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(tr('5 km a la redonda'), style: _leyenda),
                          ],
                        ),
                      ),
                  ),
                  if (!kIsWeb)
                  Positioned(
                    right: 20,
                    bottom: 20,
                    child: PointerInterceptor(
                      child: MpButton(
                        label: tr('Buscar en esta zona'),
                        icon: CupertinoIcons.arrow_clockwise,
                        variant: MpButtonVariant.outline,
                        size: MpButtonSize.small,
                        onPressed: _load,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),
          Text(
            visibles.isEmpty
                ? tr('Sin candidatos con ubicación')
                : tr(visibles.length == 1
                    ? '1 candidato cerca'
                    : '{1} candidatos cerca', {'1': visibles.length}),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 26,
              letterSpacing: -0.5,
              color: MpTokens.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Tocá una tarjeta y te lo marcamos en el mapa.'),
            style: const TextStyle(
              fontSize: 14.5,
              color: MpTokens.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 16),
          if (visibles.isEmpty)
            _vacio()
          else
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 18.0;
                final cols = constraints.maxWidth >= 1000 ? 4 : 3;
                final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < visibles.length; i++)
                      SizedBox(width: w, child: _tarjetaDesk(visibles[i], i)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  static const TextStyle _leyenda = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    color: MpTokens.ink,
  );

  Widget _tarjetaDesk(CandidatoCercano c, int i) {
    final sel = c.id == _seleccionado;
    final foto = c.avatar?.isNotEmpty ?? false;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _seleccionado = sel ? null : c.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: MpTokens.lightCard,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: sel ? MpTokens.ink : MpTokens.lightBorder,
              width: sel ? 1.5 : 1,
            ),
            boxShadow: sel ? MpTokens.hardShadow() : const [],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 138,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: 110,
                      child: ColoredBox(color: _posters[i % _posters.length]),
                    ),
                    if (c.tieneVideo)
                      Positioned(
                        left: 14,
                        top: 14,
                        child: _chip('▶ ${tr('Con video')}', oscuro: true),
                      ),
                    if (c.distancia != null)
                      Positioned(
                        right: 14,
                        top: 14,
                        child: _chip(c.distancia!),
                      ),
                    Positioned(
                      left: 16,
                      bottom: 0,
                      child: Container(
                        width: 60,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _suaves[i % _suaves.length],
                          shape: BoxShape.circle,
                          border: Border.all(color: MpTokens.ink, width: 3),
                          image: foto
                              ? DecorationImage(
                                  image: NetworkImage(c.avatar!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: foto
                            ? null
                            : Text(
                                _iniciales(c.nombre),
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: MpTokens.ink,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      c.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 22.5,
                        height: 1.05,
                        letterSpacing: -0.4,
                        color: MpTokens.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.headline.isEmpty ? ' ' : c.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: MpTokens.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    MpButton(
                      label: tr('Ver perfil'),
                      variant:
                          sel ? MpButtonVariant.primary : MpButtonVariant.outline,
                      size: MpButtonSize.small,
                      trailingArrow: true,
                      expand: true,
                      onPressed: () => _abrirCandidato(c),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, {bool oscuro = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: oscuro ? MpTokens.ink : const Color(0xEBFFFFFF),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: oscuro ? const Color(0xFFFFFFFF) : MpTokens.ink,
          ),
        ),
      );

  // ── Encabezado + filtros flotando sobre el mapa ─────────────────────────────

  Widget _controlesFlotantes() {
    final s = context.mp;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MpTokens.space12,
      ),
      decoration: BoxDecoration(color: s.card, boxShadow: MpTokens.cardShadow),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _encabezado(flotante: true),
          const SizedBox(height: MpTokens.space12),
          _filtros(flotante: true),
          _avisoSinUbicacion(),
        ],
      ),
    );
  }

  // ── Encabezado ────────────────────────────────────────────────────────────

  /// [flotante]: cuando el encabezado vive dentro de `_controlesFlotantes()`
  /// (mapa a pantalla completa), el padding ya lo pone el contenedor de
  /// afuera y el título va más chico — es una barra compacta sobre el mapa,
  /// no el título grande de una pantalla con scroll normal.
  Widget _encabezado({bool flotante = false}) {
    final s = context.mp;
    final total = _visibles.length;

    return Padding(
      padding: flotante
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(
              MpTokens.screenPadding,
              MpTokens.space12,
              MpTokens.screenPadding,
              0,
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // El Mapa ahora se abre encima del feed o de "Tu empresa"
          // (navegación nueva, nov 2026): necesita su flecha de volver.
          if (Navigator.of(context).canPop()) ...[
            MpIconButton(
              icon: CupertinoIcons.chevron_left,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: MpTokens.space12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Mapa de candidatos'),
                  style: MpTokens.h1.copyWith(
                    color: s.text,
                    fontSize: flotante ? 19 : 25,
                  ),
                ),
                const SizedBox(height: MpTokens.space4),
                Text(
                  total == 0
                      ? tr('Sin candidatos con ubicación')
                      : tr(total == 1 ? '{1} candidato con ubicación' : '{1} candidatos con ubicación', {'1': total}),
                  style: MpTokens.body.copyWith(
                    color: s.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          MpIconButton(icon: CupertinoIcons.refresh, onPressed: _load),
        ],
      ),
    );
  }

  Widget _filtros({bool flotante = false}) {
    return Padding(
      padding: flotante
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
      child: MpSegmentedFilter(
        options: [
          MpFilterOption(tr('Todos'), count: _data.candidatos.length),
          MpFilterOption(
            // "Con video" no entraba en el celular ("Con vi…").
            tr('Video'),
            count: _data.candidatos.where((c) => c.tieneVideo).length,
          ),
          MpFilterOption(
            tr('Cerca'),
            count: _data.candidatos
                .where((c) => c.distanciaKm != null && c.distanciaKm! <= 25)
                .length,
          ),
        ],
        selectedIndex: _filtro,
        onChanged: (i) => setState(() => _filtro = i),
      ),
    );
  }

  // ── Mapa ──────────────────────────────────────────────────────────────────

  /// [fullBleed]: mapa a pantalla completa (sin margen ni bordes
  /// redondeados) para el layout nuevo, donde el mapa va de punta a punta y
  /// el encabezado/filtros flotan arriba (`_controlesFlotantes`). Los
  /// controles propios del mapa (ubicación / deseleccionar) bajan para no
  /// quedar tapados por esa barra flotante.
  Widget _mapa({bool fullBleed = false, bool desktop = false}) {
    final s = context.mp;
    final visibles = _visibles;

    final contenido = Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: s.fill,
                // En modo vista previa (golden tests) no se instancia el mapa
                // real: `webview_flutter` no tiene implementación de plataforma
                // fuera de la app y reventaría el test.
                child: visibles.isEmpty || widget.previewData != null
                    ? Center(
                        child: Icon(
                          CupertinoIcons.map,
                          size: 40,
                          color: s.textTertiary,
                        ),
                      )
                    // Infraestructura existente: Leaflet en iframe para web,
                    // mapa nativo en móvil. No se reimplementa.
                    : (kIsWeb ? buildWebMap : buildMobileMap)(
                        centerLat: _data.centroLat,
                        centerLng: _data.centroLng,
                        zoom: 11,
                        pins: [for (final c in visibles) c.comoPin],
                        selectedId: _seleccionado,
                        onPinTap: (id) =>
                            setState(() => _seleccionado = id),
                      ),
              ),
            ),
            // En la web el mapa es un iframe y se queda con los toques: ahí
            // estos botones no van encima (la ubicación se ofrece en el aviso
            // de arriba y "Buscar en esta zona" junto a los filtros).
            if (!kIsWeb)
            Positioned(
              right: desktop ? 16 : MpTokens.space12,
              // Full-bleed: la barra flotante de encabezado + filtros ocupa
              // la parte de arriba, así que estos botones bajan para no
              // quedar tapados por ella. En escritorio no hay barra arriba.
              top: desktop ? 16 : (fullBleed && !kIsWeb ? (_ubicacionPropia ? 148 : 210) : MpTokens.space12),
              child: PointerInterceptor(
                child: Column(
                children: [
                  _controlMapa(CupertinoIcons.location_fill, _usarMiUbicacion),
                  const SizedBox(height: MpTokens.space8),
                  _controlMapa(
                    CupertinoIcons.square_stack_3d_up,
                    () => setState(() => _seleccionado = null),
                  ),
                ],
                ),
              ),
            ),
          ],
        );

    if (fullBleed) return contenido;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(MpTokens.radiusXL),
        child: contenido,
      ),
    );
  }

  Widget _controlMapa(IconData icon, VoidCallback onTap) {
    final s = context.mp;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: s.card,
          borderRadius: BorderRadius.circular(MpTokens.radiusMD),
          boxShadow: MpTokens.cardShadow,
        ),
        child: Icon(icon, size: 18, color: s.text),
      ),
    );
  }

  // ── Hoja inferior ─────────────────────────────────────────────────────────

  /// Hoja de "Candidatos cerca" para el celular: se arrastra desde cualquier
  /// parte (manija, título o lista) y la lista usa el scroll de la hoja.
  Widget _hojaArrastrable(ScrollController controller) {
    final s = context.mp;
    final visibles = _visibles;
    return Container(
      decoration: BoxDecoration(
        color: s.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MpTokens.radiusXXL),
        ),
        boxShadow: MpTokens.raisedShadow,
      ),
      child: CustomScrollView(
        controller: controller,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(top: 10, bottom: 12),
                  decoration: BoxDecoration(
                    color: s.borderStrong,
                    borderRadius: BorderRadius.circular(MpTokens.radiusPill),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MpTokens.screenPadding,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr('Candidatos cerca'),
                          style:
                              MpTokens.h2.copyWith(color: s.text, fontSize: 17),
                        ),
                      ),
                      if (visibles.isNotEmpty)
                        Text(
                          tr('{1} en total', {'1': visibles.length}),
                          style: MpTokens.label
                              .copyWith(color: s.textSecondary),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: MpTokens.space12),
              ],
            ),
          ),
          if (visibles.isEmpty)
            SliverToBoxAdapter(child: _vacio())
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                MpTokens.screenPadding,
                0,
                MpTokens.screenPadding,
                MpTokens.space20 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.separated(
                itemCount: visibles.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: MpTokens.space8),
                itemBuilder: (context, i) => _fila(visibles[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hoja() {
    final s = context.mp;
    final visibles = _visibles;

    return Container(
      margin: const EdgeInsets.only(top: MpTokens.space12),
      decoration: BoxDecoration(
        color: s.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MpTokens.radiusXXL),
        ),
        boxShadow: MpTokens.raisedShadow,
      ),
      child: Column(
        children: [
          // Tirador, como en el mockup.
          Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: MpTokens.space12),
            decoration: BoxDecoration(
              color: s.borderStrong,
              borderRadius: BorderRadius.circular(MpTokens.radiusPill),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MpTokens.screenPadding,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Candidatos cerca'),
                    style: MpTokens.h2.copyWith(color: s.text, fontSize: 17),
                  ),
                ),
                if (visibles.isNotEmpty)
                  Text(
                    tr('Más cercanos'),
                    style: MpTokens.label.copyWith(color: s.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MpTokens.space12),
          Expanded(
            child: visibles.isEmpty ? _vacio() : _lista(visibles),
          ),
        ],
      ),
    );
  }

  Widget _vacio() {
    return SingleChildScrollView(
      child: MpEmptyState(
        icon: _data.error
            ? CupertinoIcons.exclamationmark_triangle
            : CupertinoIcons.map_pin_slash,
        title: _data.error
            ? tr('No pudimos cargar el mapa')
            : tr('Sin candidatos con ubicación'),
        message: _data.error
            ? tr('Revisá tu conexión y volvé a intentar.')
            : tr('Cuando haya talento con ubicación publicada lo vas a ver acá.'),
        actionLabel: _data.error ? tr('Reintentar') : null,
        onAction: _data.error ? _load : null,
      ),
    );
  }

  Widget _lista(List<CandidatoCercano> visibles) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        MpTokens.space20,
      ),
      itemCount: visibles.length,
      separatorBuilder: (_, __) => const SizedBox(height: MpTokens.space8),
      itemBuilder: (context, i) => _fila(visibles[i]),
    );
  }

  Widget _fila(CandidatoCercano candidato) {
    final s = context.mp;
    final activo = candidato.id == _seleccionado;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.all(MpTokens.space12),
      highlighted: activo,
      onTap: () => _abrirCandidato(candidato),
      child: Row(
        children: [
          MpAvatar(
            name: candidato.nombre,
            size: 46,
            image: (candidato.avatar?.isNotEmpty ?? false)
                ? NetworkImage(candidato.avatar!)
                : null,
          ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  candidato.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MpTokens.title.copyWith(color: s.text, fontSize: 15.5),
                ),
                if (candidato.headline.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    candidato.headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.label.copyWith(
                      color: MpTokens.primary,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Distancia REAL de la RPC; si no viene, no se muestra.
                    if (candidato.distancia != null)
                      _meta(CupertinoIcons.placemark, candidato.distancia!),
                    if (candidato.tieneVideo)
                      _meta(CupertinoIcons.play_circle, tr('Video de presentación')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => ChatInmailScreen(
                  targetUser: NexUser(
                    id: candidato.id,
                    name: candidato.nombre,
                    headline: candidato.headline,
                    avatarUrl: candidato.avatar,
                  ),
                ),
              ),
            ),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: MpTokens.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: const Icon(
                CupertinoIcons.chat_bubble_text,
                size: 17,
                color: MpTokens.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String label) {
    final s = context.mp;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: s.textTertiary),
        const SizedBox(width: 4),
        Text(
          label,
          style: MpTokens.caption.copyWith(
            color: s.textSecondary,
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}
