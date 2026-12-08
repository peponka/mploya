import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'my_profile_service.dart';
import 'deep_link_service.dart';
import '../screens/messages_screen.dart';
import '../screens/notifications_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PushNotificationService — FCM + Supabase token persistence
//
// Responsabilidades:
//  • Inicializar Firebase Messaging
//  • Solicitar permisos (crítico para iOS)
//  • Persistir FCM token en tabla users.fcm_token
//  • Handlers: foreground, background, terminated
//  • Cleanup en logout
// ─────────────────────────────────────────────────────────────────────────────

/// Handler background (debe ser top-level function)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('📬 BG push: ${message.notification?.title}');
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  String? _fcmToken;
  String? get fcmToken => _fcmToken;
  StreamSubscription<String>? _tokenRefreshSub;

  // Callbacks externos
  void Function(RemoteMessage)? _onForegroundMessage;
  void Function(RemoteMessage)? _onNotificationTapped;

  // ── Inicialización completa ─────────────────────────────────────────────

  Future<void> initialize() async {
    try {
      // Registrar handler background
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Solicitar permisos
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      debugPrint('📱 Push permission: ${settings.authorizationStatus}');

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _getAndSaveToken();
        _listenTokenRefresh();
        _listenAuth();
        _setupHandlers();
        // App abierta tocando una notificación con la app cerrada.
        final inicial = await _messaging.getInitialMessage();
        if (inicial != null) _abrirDesdePush(inicial);
      }
    } catch (e) {
      debugPrint('Error inicializando Push: $e');
    }
  }

  // ── Método legacy estático (backward compatibility) ─────────────────────

  static Future<void> init() async {
    await instance.initialize();
  }

  // ── Token ───────────────────────────────────────────────────────────────

  Future<void> _getAndSaveToken() async {
    try {
      _fcmToken = await _messaging.getToken();
      debugPrint('📱 FCM Token obtenido');
      await _persistToken(_fcmToken);
    } catch (e) {
      debugPrint('Error obteniendo FCM token: $e');
    }
  }

  void _listenTokenRefresh() {
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
      _fcmToken = newToken;
      _persistToken(newToken);
    });
  }

  Future<void> _persistToken(String? token) async {
    if (token == null) return;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    try {
      await setMyFcmToken(token);
    } catch (e) {
      debugPrint('Error persistiendo FCM token: $e');
    }
  }

  // El token se guarda en la cuenta logueada. Si la app abre antes del login
  // (o se cambia de cuenta), hay que volver a guardarlo al entrar: si no, los
  // push le llegan a nadie o a la cuenta anterior.
  StreamSubscription<AuthState>? _authSub;
  void _listenAuth() {
    _authSub?.cancel();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn || e.event == AuthChangeEvent.initialSession) {
        if (e.session != null) _getAndSaveToken();
      }
    });
  }

  // ── Handlers ────────────────────────────────────────────────────────────

  StreamSubscription<RemoteMessage>? _fgSub;
  StreamSubscription<RemoteMessage>? _openSub;

  void _setupHandlers() {
    _fgSub?.cancel();
    _openSub?.cancel();
    // Con la app abierta Android no muestra la notificación: la mostramos
    // nosotros como un aviso arriba de la pantalla.
    _fgSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('📬 FG push: ${message.notification?.title}');
      if (_onForegroundMessage != null) {
        _onForegroundMessage!.call(message);
      } else {
        _mostrarAviso(message);
      }
    });

    // App abierta desde notificación (background → foreground)
    _openSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('📬 Opened from BG: ${message.data}');
      if (_onNotificationTapped != null) {
        _onNotificationTapped!.call(message);
      } else {
        _abrirDesdePush(message);
      }
    });
  }

  /// Mensajes y llamadas → bandeja de mensajes. Todo lo demás → notificaciones.
  void _abrirDesdePush(RemoteMessage m, [int intento = 0]) {
    final nav = DeepLinkService.navigatorKey.currentState;
    if (nav == null || Supabase.instance.client.auth.currentUser == null) {
      if (intento < 8) {
        Future.delayed(const Duration(milliseconds: 700), () => _abrirDesdePush(m, intento + 1));
      }
      return;
    }
    final tipo = m.data['type'] ?? '';
    final jobId = m.data['job_id'] ?? '';
    if (jobId.isNotEmpty) {
      DeepLinkService.instance.handleDeepLink(Uri.parse('https://app.mploya.ai/j/$jobId'));
      return;
    }
    final Widget destino = (tipo == 'message' || tipo == 'call')
        ? const MessagesScreen()
        : const NotificationsScreen();
    nav.push(CupertinoPageRoute<void>(builder: (_) => destino));
  }

  OverlayEntry? _aviso;
  void _mostrarAviso(RemoteMessage m) {
    final overlay = DeepLinkService.navigatorKey.currentState?.overlay;
    final titulo = m.notification?.title ?? '';
    final cuerpo = m.notification?.body ?? '';
    if (overlay == null || (titulo.isEmpty && cuerpo.isEmpty)) return;
    _aviso?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (ctx) {
      final top = MediaQuery.of(ctx).padding.top + 8;
      return Positioned(
        top: top, left: 12, right: 12,
        child: GestureDetector(
          onTap: () {
            if (entry.mounted) entry.remove();
            if (identical(_aviso, entry)) _aviso = null;
            _abrirDesdePush(m);
          },
          onVerticalDragEnd: (_) {
            if (entry.mounted) entry.remove();
            if (identical(_aviso, entry)) _aviso = null;
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF0D1A32),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Row(children: [
              Container(
                width: 34, height: 34,
                decoration: BoxDecoration(color: const Color(0xFF1F5ED9), borderRadius: BorderRadius.circular(10)),
                child: const Icon(CupertinoIcons.bell_fill, color: Color(0xFFFFFFFF), size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (titulo.isNotEmpty)
                    Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFFFFFFFF), fontWeight: FontWeight.w700, fontSize: 14, decoration: TextDecoration.none)),
                  if (cuerpo.isNotEmpty)
                    Text(cuerpo, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13, height: 1.3, decoration: TextDecoration.none)),
                ]),
              ),
            ]),
          ),
        ),
      );
    });
    _aviso = entry;
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 5), () {
      if (entry.mounted) entry.remove();
      if (identical(_aviso, entry)) _aviso = null;
    });
  }

  // ── Callbacks para conectar desde la UI ─────────────────────────────────

  void onForegroundMessage(void Function(RemoteMessage) callback) {
    _onForegroundMessage = callback;
  }

  void onNotificationTapped(void Function(RemoteMessage) callback) {
    _onNotificationTapped = callback;
  }

  /// Obtener mensaje que abrió la app desde terminated
  Future<RemoteMessage?> getInitialMessage() async {
    return await _messaging.getInitialMessage();
  }

  // ── Cleanup (llamar en sign-out) ────────────────────────────────────────

  Future<void> clearToken() async {
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    _fcmToken = null;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await setMyFcmToken(null);
    } catch (e) {
      debugPrint('⚠️ PushNotificationService.clearToken: $e');
    }
  }

  // ── Enviar push a otro usuario via Edge Function ────────────────────────

  /// Invoca la Edge Function `send-fcm` para enviar una notificación push
  /// a [targetUserId]. Útil como fallback o para eventos custom.
  ///
  /// Los Database Webhooks manejan: connections, reactions, comments.
  /// Esta función se usa para: mensajes de chat y notificaciones custom.
  /// Ya no se usa: los push los manda el servidor (triggers de mensajes y
  /// notificaciones) y send-fcm solo acepta la clave de servicio.
  @Deprecated('Los push los manda el servidor')
  static Future<void> sendPushToUser({
    required String targetUserId,
    required String title,
    required String body,
    Map<String, String>? data,
  }) async {}

}
