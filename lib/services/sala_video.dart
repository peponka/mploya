import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Videollamada propia de Mploya (30/11/2026). Reemplaza a Jitsi, que en su
// servidor gratis pedía login de organizador y cortaba a los 5 minutos.
//
// Cómo funciona:
//   · El video y el audio van DIRECTO entre los dispositivos (WebRTC). No hay
//     servidor de video ni costo por minuto.
//   · Supabase Realtime sirve solo para que se encuentren: "presence" dice
//     quién está en la sala y "broadcast" lleva las ofertas/respuestas/ICE.
//   · Malla de hasta [kMaxParticipantes] personas: cada uno conecta con cada
//     otro. Más que eso se vuelve pesado para celulares y conexiones lentas.
//   · Para no chocar, de cada par llama el que tiene el id más chico.
//
// Para redes muy cerradas (firewalls de oficina, algunos datos móviles) hay
// un relé TURN gratis configurado en [_configIce].
// ─────────────────────────────────────────────────────────────────────────────

const int kMaxParticipantes = 5;

// Relé TURN de Metered (plan gratis de 20 GB por mes, sin excedentes: si se
// llega al tope, el relé se apaga hasta el mes siguiente y no se cobra nada).
// Se usa solo cuando la conexión directa no pasa (firewalls, algunos datos
// móviles). Estas credenciales quedan dentro de la app, como en cualquier app
// con relé: si alguien las usara, a lo sumo gasta la cuota del mes; en ese
// caso se generan otras en dashboard.metered.ca (app "mploya").
const String _turnUsuario = 'f06dfd6d4ddaf9aab309ea66';
const String _turnClave = 'nLSFaZzihOfsxcUE';

const Map<String, dynamic> _configIce = {
  'iceServers': [
    {
      'urls': [
        'stun:stun.l.google.com:19302',
        'stun:stun.relay.metered.ca:80',
      ],
    },
    {
      'urls': [
        'turn:global.relay.metered.ca:80',
        'turn:global.relay.metered.ca:80?transport=tcp',
        'turn:global.relay.metered.ca:443',
        'turns:global.relay.metered.ca:443?transport=tcp',
      ],
      'username': _turnUsuario,
      'credential': _turnClave,
    },
  ],
  'sdpSemantics': 'unified-plan',
};

/// Sala nueva para una entrevista: 32 caracteres al azar, imposible de
/// adivinar. Es también lo que lleva el link de invitado.
String nuevaSala() {
  final r = Random.secure();
  const c = 'abcdefghijkmnopqrstuvwxyz23456789';
  return List.generate(32, (_) => c[r.nextInt(c.length)]).join();
}

/// Link que se guarda en la entrevista y que la empresa comparte con sus
/// compañeros: abre la web, pide el nombre y entra a la sala.
String linkDeSala(String sala) => 'https://app.mploya.ai/?sala=$sala';

/// Saca el nombre de la sala de un link guardado: el nuevo
/// (`app.mploya.ai/?sala=…`) o uno viejo de Jitsi (`meet.jit.si/<sala>`).
String? salaDeLink(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  final q = u.queryParameters['sala'];
  if (q != null && q.isNotEmpty) return q;
  if (u.pathSegments.isNotEmpty && u.pathSegments.last.isNotEmpty) {
    return u.pathSegments.last;
  }
  return null;
}

/// Una persona en la sala (no yo).
class Participante {
  final String id;
  String nombre;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  RTCPeerConnection? pc;
  bool conectado = false;
  bool tieneVideo = false;
  final List<RTCIceCandidate> _pendientes = [];
  bool _remotaLista = false;

  Participante(this.id, this.nombre);
}

enum EstadoSala { conectando, enSala, llena, error }

class SalaVideo extends ChangeNotifier {
  SalaVideo({required this.sala, required this.miNombre});

  final String sala;
  final String miNombre;
  final String miId = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
  late final int _entreA = DateTime.now().millisecondsSinceEpoch;

  final RTCVideoRenderer miVideo = RTCVideoRenderer();
  MediaStream? _local;
  RealtimeChannel? _canal;

  final Map<String, Participante> participantes = {};
  EstadoSala estado = EstadoSala.conectando;
  String? error;
  bool micOn = true;
  bool camOn = true;
  bool _cerrada = false;

  /// Pide cámara y micrófono y entra a la sala.
  Future<void> entrar() async {
    try {
      await miVideo.initialize();
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 640},
          'height': {'ideal': 360},
          'frameRate': {'ideal': 24},
        },
      });
      // La vista propia muestra solo el video: así nunca se escucha el
      // propio micrófono por los parlantes.
      final soloVideo = await createLocalMediaStream('yo-$miId');
      for (final t in _local!.getVideoTracks()) {
        await soloVideo.addTrack(t);
      }
      miVideo.srcObject = soloVideo;
      // En el celular (app), WebRTC manda el audio al auricular de llamada,
      // muy bajito si el teléfono no está en la oreja: se pasa al altavoz.
      if (!kIsWeb) {
        try {
          await Helper.setSpeakerphoneOn(true);
        } catch (e) {
          debugPrint('sala · altavoz: $e');
        }
      }
    } catch (e) {
      debugPrint('sala · cámara/micrófono: $e');
      estado = EstadoSala.error;
      error = 'camara';
      notifyListeners();
      return;
    }

    final canal = Supabase.instance.client.channel(
      'mploya-sala-$sala',
      opts: RealtimeChannelConfig(key: miId, self: false),
    );
    _canal = canal;
    canal
      ..onBroadcast(event: 'senal', callback: _alRecibirSenal)
      ..onPresenceSync((_) => _sincronizar())
      ..onPresenceLeave((_) => _sincronizar())
      ..subscribe((status, err) async {
        if (status == RealtimeSubscribeStatus.subscribed) {
          await canal.track({'id': miId, 'nombre': miNombre, 'desde': _entreA});
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          debugPrint('sala · canal: $status $err');
          if (estado == EstadoSala.conectando) {
            estado = EstadoSala.error;
            error = 'red';
            notifyListeners();
          }
        }
      });
  }

  /// Quién está en la sala según presence. Entran los primeros
  /// [kMaxParticipantes] por orden de llegada; si yo no estoy entre ellos,
  /// la sala está llena.
  Future<void> _sincronizar() async {
    final canal = _canal;
    if (canal == null || _cerrada) return;
    final presentes = <String, Map<String, dynamic>>{};
    for (final s in canal.presenceState()) {
      for (final p in s.presences) {
        final id = p.payload['id']?.toString();
        if (id != null && id.isNotEmpty) presentes[id] = p.payload;
      }
    }
    if (!presentes.containsKey(miId)) return; // todavía no se registró mi track

    final orden = presentes.values.toList()
      ..sort((a, b) => ((a['desde'] as num?) ?? 0).compareTo((b['desde'] as num?) ?? 0));
    final admitidos = orden.take(kMaxParticipantes).map((p) => p['id'].toString()).toSet();
    if (!admitidos.contains(miId)) {
      estado = EstadoSala.llena;
      notifyListeners();
      await salir();
      return;
    }

    estado = EstadoSala.enSala;

    // Se fueron.
    for (final id in participantes.keys.toList()) {
      if (!admitidos.contains(id)) await _quitar(id);
    }
    // Llegaron.
    for (final id in admitidos) {
      if (id == miId) continue;
      final nombre = (presentes[id]?['nombre'] ?? 'Invitado').toString();
      final ya = participantes[id];
      if (ya != null) {
        ya.nombre = nombre;
        continue;
      }
      final p = await _crear(id, nombre);
      if (miId.compareTo(id) < 0) await _llamar(p);
    }
    notifyListeners();
  }

  Future<Participante> _crear(String id, String nombre) async {
    final p = Participante(id, nombre);
    participantes[id] = p;
    await p.renderer.initialize();
    final pc = await createPeerConnection(_configIce);
    p.pc = pc;
    for (final t in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
      await pc.addTrack(t, _local!);
    }
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _enviar(id, {
        'tipo': 'ice',
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };
    pc.onTrack = (ev) {
      if (ev.streams.isEmpty) return;
      p.renderer.srcObject = ev.streams.first;
      if (ev.track.kind == 'video') p.tieneVideo = true;
      notifyListeners();
    };
    pc.onConnectionState = (s) {
      p.conectado = s == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      notifyListeners();
      // Si la conexión se cae (por ejemplo, el celular pasa de datos a WiFi),
      // se reconecta rápido: "Failed" tarda ~30 s en llegar, así que también
      // se actúa si sigue "Disconnected" 4 s. Llama de nuevo quien había
      // llamado; el otro le pide que lo haga.
      final caida =
          s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
              s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected;
      if (caida) {
        final espera = s == RTCPeerConnectionState.RTCPeerConnectionStateFailed
            ? 1
            : 4;
        Future.delayed(Duration(seconds: espera), () {
          if (_cerrada || participantes[id] != p || p.conectado) return;
          if (miId.compareTo(id) < 0) {
            _reintentar(id);
          } else {
            _enviar(id, {'tipo': 'reconectar'});
          }
        });
      }
    };
    return p;
  }

  /// Personas con una reconexión en curso, para no abrir dos a la vez.
  final Set<String> _reintentando = {};

  Future<void> _reintentar(String id) async {
    if (_cerrada || _reintentando.contains(id)) return;
    final viejo = participantes[id];
    if (viejo == null || viejo.conectado) return;
    _reintentando.add(id);
    try {
      final nombre = viejo.nombre;
      await _quitar(id);
      final p = await _crear(id, nombre);
      await _llamar(p);
      notifyListeners();
    } finally {
      // Se libera después de un rato, para dar tiempo a que conecte.
      Future.delayed(const Duration(seconds: 6), () => _reintentando.remove(id));
    }
  }

  Future<void> _llamar(Participante p) async {
    final pc = p.pc;
    if (pc == null) return;
    final oferta = await pc.createOffer();
    await pc.setLocalDescription(oferta);
    _enviar(p.id, {'tipo': 'oferta', 'sdp': oferta.sdp, 'nombre': miNombre});
  }

  Future<void> _alRecibirSenal(Map<String, dynamic> crudo) async {
    if (_cerrada) return;
    // Según la versión, los datos vienen directos o dentro de "payload".
    final m = crudo['payload'] is Map
        ? Map<String, dynamic>.from(crudo['payload'] as Map)
        : crudo;
    if (m['para'] != miId) return;
    final de = m['de']?.toString();
    if (de == null) return;

    try {
      switch (m['tipo']) {
        case 'oferta':
          // Una oferta nueva de alguien con quien ya había conexión = se
          // está reconectando: se arranca de cero con esa persona.
          if (participantes[de]?._remotaLista ?? false) await _quitar(de);
          final p = participantes[de] ??
              await _crear(de, (m['nombre'] ?? 'Invitado').toString());
          final pc = p.pc!;
          await pc.setRemoteDescription(RTCSessionDescription(m['sdp'], 'offer'));
          await _vaciarPendientes(p);
          final resp = await pc.createAnswer();
          await pc.setLocalDescription(resp);
          _enviar(de, {'tipo': 'respuesta', 'sdp': resp.sdp});
          notifyListeners();
        case 'respuesta':
          final p = participantes[de];
          if (p?.pc == null) return;
          await p!.pc!.setRemoteDescription(RTCSessionDescription(m['sdp'], 'answer'));
          await _vaciarPendientes(p);
        case 'reconectar':
          // La otra persona perdió la conexión y pide que la llamen de nuevo.
          if (miId.compareTo(de) < 0) await _reintentar(de);
        case 'ice':
          final p = participantes[de];
          if (p == null) return;
          final c = RTCIceCandidate(
            m['candidate'] as String?,
            m['sdpMid'] as String?,
            (m['sdpMLineIndex'] as num?)?.toInt(),
          );
          if (p._remotaLista) {
            await p.pc?.addCandidate(c);
          } else {
            p._pendientes.add(c);
          }
      }
    } catch (e) {
      debugPrint('sala · señal ${m['tipo']}: $e');
    }
  }

  Future<void> _vaciarPendientes(Participante p) async {
    p._remotaLista = true;
    for (final c in p._pendientes) {
      await p.pc?.addCandidate(c);
    }
    p._pendientes.clear();
  }

  void _enviar(String para, Map<String, dynamic> datos) {
    _canal?.sendBroadcastMessage(
      event: 'senal',
      payload: {...datos, 'de': miId, 'para': para},
    );
  }

  Future<void> _quitar(String id) async {
    final p = participantes.remove(id);
    if (p == null) return;
    try {
      await p.pc?.close();
      p.renderer.srcObject = null;
      await p.renderer.dispose();
    } catch (_) {}
  }

  void alternarMic() {
    micOn = !micOn;
    for (final t in _local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = micOn;
    }
    notifyListeners();
  }

  void alternarCamara() {
    camOn = !camOn;
    for (final t in _local?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = camOn;
    }
    notifyListeners();
  }

  Future<void> girarCamara() async {
    final v = _local?.getVideoTracks();
    if (v == null || v.isEmpty) return;
    try {
      await Helper.switchCamera(v.first);
    } catch (e) {
      debugPrint('sala · girar cámara: $e');
    }
  }

  Future<void> salir() async {
    if (_cerrada) return;
    _cerrada = true;
    try {
      await _canal?.untrack();
      await _canal?.unsubscribe();
    } catch (_) {}
    for (final id in participantes.keys.toList()) {
      await _quitar(id);
    }
    try {
      for (final t in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _local?.dispose();
      miVideo.srcObject = null;
      await miVideo.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    salir();
    super.dispose();
  }
}
