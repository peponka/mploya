import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:permission_handler/permission_handler.dart';

import '../l10n/tr.dart';
// Web: iframe de Jitsi. Celular: WebView de Jitsi. Las dos embebidas.
import '../widgets/jitsi_web_view_stub.dart'
    if (dart.library.html) '../widgets/jitsi_web_view.dart';

/// Videollamada dentro de Mploya con Jitsi Meet (28/11/2026). Reemplaza a
/// Agora: misma sala para los dos (el nombre del canal lo arma quien llama y
/// viaja en el mensaje "📹 CALL:…"), sin SDK nativo pesado y sin costo por
/// minuto.
class VideollamadaScreen extends StatefulWidget {
  final String channelName;
  final String displayName;
  final String otherName;

  const VideollamadaScreen({
    super.key,
    required this.channelName,
    required this.displayName,
    required this.otherName,
  });

  @override
  State<VideollamadaScreen> createState() => _VideollamadaScreenState();
}

class _VideollamadaScreenState extends State<VideollamadaScreen> {
  static const _tinta = Color(0xFF0B1220);

  /// null = pidiendo permisos; true = listos; false = el usuario los negó.
  bool? _permisos = kIsWeb ? true : null;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _pedirPermisos();
  }

  Future<void> _pedirPermisos() async {
    final r = await [Permission.camera, Permission.microphone].request();
    final ok = r.values.every((s) => s.isGranted || s.isLimited);
    if (mounted) setState(() => _permisos = ok);
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: _tinta,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Row(
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.all(8),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Icon(CupertinoIcons.back,
                        color: Color(0xFFFFFFFF)),
                  ),
                  Expanded(
                    child: Text(
                      tr('Videollamada con {1}', {'1': widget.otherName}),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    color: const Color(0xFFE5484D),
                    borderRadius: BorderRadius.circular(999),
                    minSize: 0,
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: Text(
                      tr('Colgar'),
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _cuerpo()),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_permisos == null) {
      return const Center(
        child: CupertinoActivityIndicator(radius: 14, color: Color(0xFFFFFFFF)),
      );
    }
    if (_permisos == false) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(CupertinoIcons.videocam,
                  size: 44, color: Color(0xFFFFFFFF)),
              const SizedBox(height: 14),
              Text(
                tr('Para la videollamada, Mploya necesita la cámara y el micrófono.'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              CupertinoButton.filled(
                borderRadius: BorderRadius.circular(999),
                onPressed: () async {
                  await openAppSettings();
                  if (mounted) _pedirPermisos();
                },
                child: Text(tr('Abrir ajustes')),
              ),
            ],
          ),
        ),
      );
    }
    return buildJitsiWebView(widget.channelName, widget.displayName);
  }
}
