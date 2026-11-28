import 'package:flutter/cupertino.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

// Implementación CELULAR (Android / iPhone): la sala de Jitsi embebida en un
// WebView dentro de Mploya (28/11/2026). Reemplaza a Agora, que sumaba más de
// 200 MB a la app y cobra por minuto pasado el plan gratis. En web se usa el
// iframe de jitsi_web_view.dart.

/// URL de la sala con la configuración en el fragmento: sin pantalla previa,
/// sin el aviso de "abrí la app de Jitsi" y con el nombre ya puesto.
String urlSalaJitsi(String room, String displayName) {
  final name = Uri.encodeComponent('"$displayName"');
  return 'https://meet.jit.si/$room'
      '#config.prejoinConfig.enabled=false'
      '&config.prejoinPageEnabled=false'
      '&config.disableDeepLinking=true'
      '&userInfo.displayName=$name';
}

Widget buildJitsiWebView(String room, String displayName) =>
    _JitsiMovil(room: room, displayName: displayName);

class _JitsiMovil extends StatefulWidget {
  const _JitsiMovil({required this.room, required this.displayName});

  final String room;
  final String displayName;

  @override
  State<_JitsiMovil> createState() => _JitsiMovilState();
}

class _JitsiMovilState extends State<_JitsiMovil> {
  late final WebViewController _controller;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();

    PlatformWebViewControllerCreationParams params =
        const PlatformWebViewControllerCreationParams();
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      // iPhone: video dentro de la página y sin esperar un toque para sonar.
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    }

    _controller = WebViewController.fromPlatformCreationParams(
      params,
      // La cámara y el micrófono ya los pidió la pantalla de la llamada al
      // sistema; acá se le dan a la página de Jitsi.
      onPermissionRequest: (request) => request.grant(),
    )
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _cargando = false);
          },
        ),
      );

    final plataforma = _controller.platform;
    if (plataforma is AndroidWebViewController) {
      plataforma.setMediaPlaybackRequiresUserGesture(false);
    }

    _controller.loadRequest(
      Uri.parse(urlSalaJitsi(widget.room, widget.displayName)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _controller)),
        if (_cargando)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0xFF0B1220),
              child: Center(
                child: CupertinoActivityIndicator(
                  radius: 14,
                  color: Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
