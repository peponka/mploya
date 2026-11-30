import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/tr.dart';
import '../services/sala_video.dart';

/// Videollamada propia de Mploya (30/11/2026): video directo entre los
/// participantes (WebRTC), hasta [kMaxParticipantes] personas, gratis y sin
/// límite de minutos. Reemplaza a Jitsi. Ver `services/sala_video.dart`.
///
/// [channelName] es la sala: la de la entrevista o la del chat.
/// [linkInvitado]: si viene, aparece "Invitar" para que la empresa sume a sus
/// compañeros con un link (entran desde la web, sin cuenta).
class VideollamadaScreen extends StatefulWidget {
  final String channelName;
  final String displayName;
  final String otherName;
  final String? linkInvitado;

  const VideollamadaScreen({
    super.key,
    required this.channelName,
    required this.displayName,
    required this.otherName,
    this.linkInvitado,
  });

  @override
  State<VideollamadaScreen> createState() => _VideollamadaScreenState();
}

class _VideollamadaScreenState extends State<VideollamadaScreen> {
  static const _tinta = Color(0xFF0B1220);
  static const _panel = Color(0xFF162033);
  static const _blanco = Color(0xFFFFFFFF);
  static const _rojo = Color(0xFFE5484D);

  late final SalaVideo _sala =
      SalaVideo(sala: widget.channelName, miNombre: widget.displayName);

  /// null = pidiendo permisos; true = listos; false = el usuario los negó.
  bool? _permisos = kIsWeb ? true : null;

  @override
  void initState() {
    super.initState();
    _sala.addListener(_cambio);
    if (kIsWeb) {
      _sala.entrar();
    } else {
      _pedirPermisos();
    }
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  Future<void> _pedirPermisos() async {
    final r = await [Permission.camera, Permission.microphone].request();
    final ok = r.values.every((s) => s.isGranted || s.isLimited);
    if (!mounted) return;
    setState(() => _permisos = ok);
    if (ok) _sala.entrar();
  }

  @override
  void dispose() {
    _sala.removeListener(_cambio);
    _sala.dispose();
    super.dispose();
  }

  Future<void> _colgar() async {
    await _sala.salir();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _invitar() async {
    final link = widget.linkInvitado;
    if (link == null) return;
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Link copiado')),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            children: [
              Text(tr('Mandáselo a tus compañeros. Entran desde el navegador, ponen su nombre y listo, sin crear cuenta.')),
              const SizedBox(height: 10),
              SelectableText(link, style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 8),
              Text(
                tr('Hasta {1} personas en total. El link deja de funcionar cuando la entrevista termina o se cancela.',
                    {'1': '$kMaxParticipantes'}),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cantidad = _sala.participantes.length + 1;
    return PopScope(
      onPopInvokedWithResult: (_, __) => _sala.salir(),
      child: CupertinoPageScaffold(
        backgroundColor: _tinta,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                child: Row(
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.all(8),
                      onPressed: _colgar,
                      child: const Icon(CupertinoIcons.back, color: _blanco),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Videollamada con {1}', {'1': widget.otherName}),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _blanco,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_sala.estado == EstadoSala.enSala)
                            Text(
                              cantidad == 1
                                  ? tr('Solo vos en la sala')
                                  : tr('{1} personas en la sala', {'1': '$cantidad'}),
                              style: const TextStyle(
                                  color: Color(0xFF9AA4B5), fontSize: 12.5),
                            ),
                        ],
                      ),
                    ),
                    if (widget.linkInvitado != null) ...[
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        color: _panel,
                        borderRadius: BorderRadius.circular(999),
                        minSize: 0,
                        onPressed: _invitar,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.person_add, size: 16, color: _blanco),
                            const SizedBox(width: 6),
                            Text(tr('Invitar'),
                                style: const TextStyle(
                                    color: _blanco, fontSize: 14, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      color: _rojo,
                      borderRadius: BorderRadius.circular(999),
                      minSize: 0,
                      onPressed: _colgar,
                      child: Text(
                        tr('Colgar'),
                        style: const TextStyle(
                            color: _blanco, fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: _cuerpo()),
              if (_sala.estado == EstadoSala.enSala) _controles(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mensaje(IconData icono, String titulo, String detalle, {VoidCallback? accion, String? textoAccion}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 44, color: _blanco),
            const SizedBox(height: 14),
            Text(titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _blanco, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(detalle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFB8C0CC), fontSize: 14, height: 1.4)),
            if (accion != null) ...[
              const SizedBox(height: 18),
              CupertinoButton.filled(onPressed: accion, child: Text(textoAccion ?? '')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_permisos == false || (_sala.estado == EstadoSala.error && _sala.error == 'camara')) {
      return _mensaje(
        CupertinoIcons.videocam,
        tr('Mploya necesita la cámara y el micrófono'),
        kIsWeb
            ? tr('Permitilos en el candado de la barra de direcciones del navegador y volvé a entrar.')
            : tr('Activalos en los permisos de la app y volvé a entrar.'),
        accion: kIsWeb ? null : openAppSettings,
        textoAccion: tr('Abrir permisos'),
      );
    }
    if (_sala.estado == EstadoSala.error) {
      return _mensaje(
        CupertinoIcons.wifi_exclamationmark,
        tr('No pudimos conectarte a la sala'),
        tr('Revisá tu conexión a internet y volvé a entrar.'),
      );
    }
    if (_sala.estado == EstadoSala.llena) {
      return _mensaje(
        CupertinoIcons.person_3,
        tr('La sala está llena'),
        tr('Ya hay {1} personas, que es el máximo.', {'1': '$kMaxParticipantes'}),
      );
    }
    if (_permisos == null || _sala.estado == EstadoSala.conectando) {
      return const Center(child: CupertinoActivityIndicator(radius: 14, color: _blanco));
    }

    final otros = _sala.participantes.values.toList();

    // Solo yo: mi video grande y el aviso de espera.
    if (otros.isEmpty) {
      return Stack(
        children: [
          Positioned.fill(child: _tileYo(grande: true)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xCC0B1220),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  tr('Esperando a que entren los demás…'),
                  style: const TextStyle(color: _blanco, fontSize: 14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Dos personas: la otra grande y yo en una ventanita.
    if (otros.length == 1) {
      return Stack(
        children: [
          Positioned.fill(child: _tile(otros.first)),
          Positioned(
            right: 14,
            bottom: 14,
            width: 120,
            height: 160,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: _tileYo(),
            ),
          ),
        ],
      );
    }

    // Tres o más: cuadrícula con todos.
    return LayoutBuilder(builder: (context, c) {
      final total = otros.length + 1;
      final ancho = c.maxWidth > 700;
      final columnas = ancho ? (total <= 4 ? 2 : 3) : (total <= 2 ? 1 : 2);
      final filas = (total / columnas).ceil();
      final alto = (c.maxHeight - 8 * (filas + 1)) / filas;
      final anchoTile = (c.maxWidth - 8 * (columnas + 1)) / columnas;
      final tiles = [_tileYo(), for (final p in otros) _tile(p)];
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final t in tiles)
              SizedBox(
                width: anchoTile,
                height: alto,
                child: ClipRRect(borderRadius: BorderRadius.circular(14), child: t),
              ),
          ],
        ),
      );
    });
  }

  Widget _etiqueta(String nombre, {bool micApagado = false}) {
    return Positioned(
      left: 10,
      bottom: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xB30B1220),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (micApagado) ...[
              const Icon(CupertinoIcons.mic_slash_fill, size: 13, color: _blanco),
              const SizedBox(width: 4),
            ],
            Text(nombre,
                style: const TextStyle(color: _blanco, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _tileYo({bool grande = false}) {
    return Container(
      color: _panel,
      child: Stack(
        children: [
          if (_sala.camOn)
            Positioned.fill(
              child: RTCVideoView(
                _sala.miVideo,
                mirror: true,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            )
          else
            const Center(child: Icon(CupertinoIcons.video_camera, size: 36, color: Color(0xFF6B7585))),
          _etiqueta(tr('Vos'), micApagado: !_sala.micOn),
        ],
      ),
    );
  }

  Widget _tile(Participante p) {
    return Container(
      color: _panel,
      child: Stack(
        children: [
          Positioned.fill(
            child: RTCVideoView(
              p.renderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            ),
          ),
          if (!p.conectado)
            Positioned.fill(
              child: Container(
                color: const Color(0x990B1220),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CupertinoActivityIndicator(color: _blanco),
                      const SizedBox(height: 8),
                      Text(tr('Conectando…'),
                          style: const TextStyle(color: _blanco, fontSize: 13)),
                    ],
                  ),
                ),
              ),
            ),
          _etiqueta(p.nombre),
        ],
      ),
    );
  }

  Widget _controles() {
    Widget boton(IconData icono, String etiqueta, VoidCallback onTap,
        {bool activo = true, Color? color}) {
      return Semantics(
        button: true,
        label: etiqueta,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: color ?? (activo ? _panel : _blanco),
              shape: BoxShape.circle,
            ),
            child: Icon(icono,
                size: 22, color: color != null ? _blanco : (activo ? _blanco : _tinta)),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          boton(
            _sala.micOn ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill,
            _sala.micOn ? tr('Apagar micrófono') : tr('Prender micrófono'),
            _sala.alternarMic,
            activo: _sala.micOn,
          ),
          const SizedBox(width: 14),
          boton(
            _sala.camOn ? CupertinoIcons.videocam_fill : CupertinoIcons.video_camera,
            _sala.camOn ? tr('Apagar cámara') : tr('Prender cámara'),
            _sala.alternarCamara,
            activo: _sala.camOn,
          ),
          if (!kIsWeb) ...[
            const SizedBox(width: 14),
            boton(CupertinoIcons.camera_rotate, tr('Girar cámara'), _sala.girarCamara),
          ],
          const SizedBox(width: 14),
          boton(CupertinoIcons.phone_down_fill, tr('Colgar'), _colgar, color: _rojo),
        ],
      ),
    );
  }
}
