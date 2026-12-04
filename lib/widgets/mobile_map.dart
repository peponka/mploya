import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Implementación MÓVIL del mapa: un WebView con el mismo mapa Leaflet que usamos
// en web. flutter_map en Android (Impeller y Skia) descarga los tiles pero no los
// pinta → mapa gris con los pines flotando. Leaflet los dibuja como <img> reales
// del WebView del sistema, así que se ven siempre (mismo fix que en web, pero acá
// con webview_flutter en vez de <iframe>).
//
// Puente Flutter ⇄ JS:
//   JS → Dart:  MployaMap.postMessage(JSON.stringify({ready:true}))  y  {pinTap:<id>}
//   Dart → JS:  window.mployaSetView(lat,lng,zoom)  y  window.mployaSetPins(pins, selectedId)
//
// PINES (11/9/2026): agrupa pines cercanos con Leaflet.markercluster (un solo
// círculo azul de marca, no el semáforo por densidad del plugin) y agrega
// una insignia de video sobre el pin cuando `has_video` es real. Espejo exacto
// de `web/map.html` — cualquier cambio acá tiene que replicarse ahí también.

Widget buildMobileMap({
  required double centerLat,
  required double centerLng,
  required double zoom,
  required List<Map<String, dynamic>> pins,
  String? selectedId,
  required void Function(String id) onPinTap,
  bool colorful = false,
}) {
  return _MobileMap(
    centerLat: centerLat,
    centerLng: centerLng,
    zoom: zoom,
    pins: pins,
    selectedId: selectedId,
    onPinTap: onPinTap,
  );
}

class _MobileMap extends StatefulWidget {
  final double centerLat;
  final double centerLng;
  final double zoom;
  final List<Map<String, dynamic>> pins;
  final String? selectedId;
  final void Function(String id) onPinTap;

  const _MobileMap({
    required this.centerLat,
    required this.centerLng,
    required this.zoom,
    required this.pins,
    required this.selectedId,
    required this.onPinTap,
  });

  @override
  State<_MobileMap> createState() => _MobileMapState();
}

class _MobileMapState extends State<_MobileMap> {
  late final WebViewController _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF8F9FB))
      ..addJavaScriptChannel('MployaMap', onMessageReceived: _onJsMessage)
      // baseUrl: OpenStreetMap exige un Referer válido; sin él bloquea los tiles.
      ..loadHtmlString(_html, baseUrl: 'https://mploya.ai/');
  }

  void _onJsMessage(JavaScriptMessage message) {
    try {
      final data = jsonDecode(message.message);
      if (data is! Map) return;
      if (data['ready'] == true) {
        _ready = true;
        _pushView();
        _pushPins();
      } else if (data['pinTap'] != null) {
        widget.onPinTap(data['pinTap'].toString());
      }
    } catch (_) {
      // Mensaje no-JSON: ignorar.
    }
  }

  void _pushView() {
    _controller.runJavaScript(
        'window.mployaSetView(${widget.centerLat}, ${widget.centerLng}, ${widget.zoom});');
  }

  void _pushPins() {
    final pinsJson = jsonEncode(widget.pins);
    final sel = jsonEncode(widget.selectedId ?? '');
    _controller.runJavaScript('window.mployaSetPins($pinsJson, $sel);');
  }

  @override
  void didUpdateWidget(covariant _MobileMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready) return;
    // Recentrar cuando cambia la selección O el centro/zoom (cambio de ciudad,
    // botón "Mi ubicación"). Antes solo miraba selectedId: al elegir otra ciudad
    // el mapa se quedaba donde estaba aunque la etiqueta ya mostrara la nueva.
    final movio = widget.centerLat != oldWidget.centerLat ||
        widget.centerLng != oldWidget.centerLng ||
        widget.zoom != oldWidget.zoom;
    if (movio || widget.selectedId != oldWidget.selectedId) _pushView();
    _pushPins();
  }

  @override
  Widget build(BuildContext context) {
    // EagerGestureRecognizer: el WebView reclama los gestos aunque esté dentro de
    // un scroll/sheet, así el mapa panea y hace zoom sin robárselos el contenedor.
    return WebViewWidget(
      controller: _controller,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
    );
  }
}

const String _html = r'''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=5.0" />
  <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />
  <link rel="stylesheet" href="https://unpkg.com/leaflet.markercluster@1.5.3/dist/MarkerCluster.css" />
  <link rel="stylesheet" href="https://unpkg.com/leaflet.markercluster@1.5.3/dist/MarkerCluster.Default.css" />
  <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
  <script src="https://unpkg.com/leaflet.markercluster@1.5.3/dist/leaflet.markercluster.js"></script>
  <style>
    html, body, #map { height: 100%; margin: 0; padding: 0; background: #F8F9FB; }
    .leaflet-div-icon { background: transparent; border: none; }
    .leaflet-control-attribution { font-size: 9px; background: rgba(255,255,255,0.7) !important; }
    /* Un solo círculo azul de marca con el número adentro, no el
       semáforo verde/amarillo/rojo por densidad que trae el plugin por
       defecto — mismo criterio de "un acento, no arcoíris" del resto de la app. */
    .mp-cluster {
      width: 40px; height: 40px; border-radius: 50%;
      background: #1F5ED9; color: #fff; border: 3px solid #fff;
      box-shadow: 0 2px 8px rgba(0,0,0,.35);
      display: flex; align-items: center; justify-content: center;
      font: 700 14px -apple-system, sans-serif;
    }
  </style>
</head>
<body>
  <div id="map"></div>
  <script>
    var map = L.map('map', { zoomControl: false, attributionControl: true })
      .setView([-34.6037, -58.3816], 13);
    // Mapa base: OpenStreetMap (gratis, sin clave). Si sus tiles fallan, cae al
    // World_Street_Map de Esri que se usaba antes. (CARTO se descartó: ahora
    // exige clave y devuelve tiles con marca de agua en vez de un error.)
    var mpTileSources = [
      { url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        attr: '&copy; OpenStreetMap', sub: 'abc' },
      { url: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
        attr: 'Esri', sub: 'abc' }
    ];
    var mpTileIndex = 0, mpTileErrors = 0, mpTileLayer = null;
    function mpUseTiles(i) {
      if (mpTileLayer) map.removeLayer(mpTileLayer);
      var src = mpTileSources[i];
      mpTileErrors = 0;
      mpTileLayer = L.tileLayer(src.url, {
        maxZoom: 19, subdomains: src.sub, attribution: src.attr
      });
      mpTileLayer.on('tileerror', function () {
        mpTileErrors++;
        if (mpTileErrors >= 4 && mpTileIndex < mpTileSources.length - 1) {
          mpTileIndex++;
          mpUseTiles(mpTileIndex);
        }
      });
      mpTileLayer.addTo(map);
    }
    mpUseTiles(0);

    // ── Pines con caras y logos (4/12/2026, Pedro) ─────────────────────────
    // Persona = círculo con su foto; empresa = cuadrado redondeado con su logo.
    // Sin foto: iniciales sobre un color suave fijo por nombre. Cuando hay
    // varios juntos, el grupo muestra hasta 3 caras superpuestas y el total.
    var MP_FONDOS = ['#DDF6EA', '#E8F0FF', '#FFF4D6', '#EDE7FF', '#FFE3DA'];
    function mpEscH(t) { return String(t || '').replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
    function mpIni(n) {
      var w = String(n || '').trim().split(/\s+/).filter(Boolean);
      if (!w.length) return '?';
      return (w.length === 1 ? w[0][0] : w[0][0] + w[1][0]).toUpperCase();
    }
    function mpFondo(n) {
      var h = 0, s = String(n || '');
      for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0;
      return MP_FONDOS[Math.abs(h) % MP_FONDOS.length];
    }
    function mpCara(p, size, borde, color) {
      var emp = p.type === 'empresa';
      var radio = emp ? Math.round(size * 0.3) + 'px' : '50%';
      var img = p.avatar
        ? '<img src="' + mpEscH(p.avatar) + '" onerror="this.remove()" style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover"/>'
        : '';
      return '<div style="position:relative;flex:none;width:' + size + 'px;height:' + size + 'px;border-radius:' + radio
        + ';border:' + borde + 'px solid ' + color + ';background:' + mpFondo(p.name) + ';overflow:hidden;box-sizing:border-box;'
        + 'display:flex;align-items:center;justify-content:center;font:700 ' + Math.round(size * 0.36) + 'px -apple-system,Segoe UI,sans-serif;color:#0B1220">'
        + mpEscH(mpIni(p.name)) + img + '</div>';
    }
    function mpPinIcon(p, sel) {
      var size = sel ? 56 : 46;
      var color = p.type === 'empresa' ? '#0B1220' : '#1F5ED9';
      var badge = p.video
        ? '<div style="position:absolute;right:-3px;bottom:-3px;width:18px;height:18px;border-radius:50%;background:#1F5ED9;border:2px solid #fff;'
          + 'display:flex;align-items:center;justify-content:center;color:#fff;font-size:8px;line-height:1">&#9654;</div>'
        : '';
      var html = '<div style="position:relative;width:' + size + 'px;height:' + size + 'px;filter:drop-shadow(0 3px 6px rgba(11,18,32,.28))">'
        + mpCara(p, size, sel ? 4 : 3, sel ? '#FFC93C' : color) + badge + '</div>';
      return L.divIcon({ html: html, className: '', iconSize: [size, size], iconAnchor: [size / 2, size / 2] });
    }
    // Celular (4/12/2026): grupo un 20% más chico que en la compu para que
    // varios grupos no se pisen ni tapen las calles.
    function mpGrupoIcon(cluster) {
      var hijos = cluster.getAllChildMarkers();
      var total = cluster.getChildCount();
      var caras = '';
      var n = Math.min(3, hijos.length);
      for (var i = 0; i < n; i++) {
        var p = hijos[i].options.mp || {};
        caras += '<div style="margin-left:' + (i ? -10 : 0) + 'px;z-index:' + (3 - i) + ';position:relative">'
          + mpCara(p, 28, 2, '#fff') + '</div>';
      }
      var ancho = 28 + (n - 1) * 18 + 10 + (total > 9 ? 26 : 18) + 8;
      var html = '<div style="display:flex;align-items:center;height:38px;padding:0 7px 0 4px;box-sizing:border-box;width:' + ancho + 'px;'
        + 'background:#fff;border:1.5px solid #0B1220;border-radius:999px;box-shadow:0 2px 0 #0B1220">'
        + caras + '<div style="margin-left:7px;font:800 13px -apple-system,Segoe UI,sans-serif;color:#0B1220">' + total + '</div></div>';
      return L.divIcon({ html: html, className: '', iconSize: [ancho, 38], iconAnchor: [ancho / 2, 19] });
    }

    // Personas en el MISMO punto (la ubicación se guarda redondeada): se
    // acomodan en espiral, ~100 m entre sí, para que de cerca se vean
    // separadas y no apiladas (4/12/2026). No es su ubicación exacta.
    function mpSeparar(pins) {
      var vistos = {};
      return (pins || []).map(function (p) {
        var k = Number(p.lat).toFixed(4) + ',' + Number(p.lng).toFixed(4);
        var n = vistos[k] = (vistos[k] || 0) + 1;
        if (n === 1) return p;
        var ang = n * 2.39996; // ángulo de oro: espiral pareja
        var r = 0.0009 * Math.sqrt(n - 1); // ~100 m por vuelta
        var q = {};
        for (var key in p) q[key] = p[key];
        q.lat = p.lat + r * Math.cos(ang);
        q.lng = p.lng + r * Math.sin(ang) / Math.max(0.2, Math.cos(p.lat * Math.PI / 180));
        return q;
      });
    }

    var clusterGroup = L.markerClusterGroup({
      maxClusterRadius: 50,
      showCoverageOnHover: false,
      spiderfyOnMaxZoom: true,
      spiderfyDistanceMultiplier: 1.8,
      // Tocar un grupo acerca el mapa; los que están en el mismo lugar se
      // abren en abanico.
      iconCreateFunction: mpGrupoIcon,
    });
    map.addLayer(clusterGroup);

    window.mployaSetPins = function (pins, selectedId) {
      clusterGroup.clearLayers();
      mpSeparar(pins).forEach(function (p) {
        var sel = (p.id === selectedId);
        var mk = L.marker([p.lat, p.lng], { icon: mpPinIcon(p, sel), mp: p, zIndexOffset: sel ? 1000 : 0 });
        mk.on('click', function () { MployaMap.postMessage(JSON.stringify({ pinTap: p.id })); });
        clusterGroup.addLayer(mk);
      });
    };

    window.mployaSetView = function (lat, lng, zoom) {
      map.setView([lat, lng], zoom, { animate: true });
    };

    setTimeout(function () { map.invalidateSize(); }, 200);
    MployaMap.postMessage(JSON.stringify({ ready: true }));
  </script>
</body>
</html>
''';
