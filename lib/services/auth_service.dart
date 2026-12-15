import 'primeros_pasos_service.dart' show festejar, Hito;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import 'feed_service.dart';
import 'my_profile_service.dart';
import 'rol_al_entrar.dart' show debeGuardarRolInicial;
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AuthService — Singleton centralizado para toda la lógica de autenticación.
//
// Métodos públicos:
//  • signInWithEmail(email, password)  — Solo login; nunca registra automáticamente
//  • signUpWithEmail(email, password)  — Solo registro de cuenta nueva
//  • signInWithGoogle()                — OAuth Google
//  • signInWithApple()                 — OAuth Apple
//  • upsertUserProfile(user)           — Fallback para crear fila en public.users
//  • updatePitchUrl(url)               — Guarda URL del Video-Pitch propio
//  • signOut()                         — Cierra sesión activa
//
// Todos los métodos devuelven null en éxito, String en español si fallan.
// AuthErrorCode.noAccount se emite cuando el email no existe, para que la UI
// pueda ofrecer "¿No tienes cuenta? Regístrate" sin mezclar flujos.
// ─────────────────────────────────────────────────────────────────────────────

/// Código especial que la UI puede inspeccionar para distinguir
/// "credenciales incorrectas" de "este email no está registrado".
const String kAuthErrorNoAccount = 'AUTH_NO_ACCOUNT';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  // ── Rate Limiting — Protección anti brute-force ─────────────────────────
  static const int _maxAttempts = 5;
  static const Duration _lockoutDuration = Duration(seconds: 60);
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  /// Verifica si el login está bloqueado por exceso de intentos.
  bool get isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);

  /// Segundos restantes de bloqueo (0 si no está bloqueado).
  int get lockoutSecondsRemaining => isLockedOut
      ? _lockoutUntil!.difference(DateTime.now()).inSeconds
      : 0;

  /// Resetea el contador de intentos (llamar tras login exitoso).
  void _resetAttempts() {
    _failedAttempts = 0;
    _lockoutUntil = null;
  }

  /// Registra un intento fallido y activa lockout si supera el límite.
  void _recordFailedAttempt() {
    _failedAttempts++;
    if (_failedAttempts >= _maxAttempts) {
      _lockoutUntil = DateTime.now().add(_lockoutDuration);
      debugPrint('🔒 Login locked for ${_lockoutDuration.inSeconds}s after $_failedAttempts failed attempts');
    }
  }

  // ── Estado de sesión ─────────────────────────────────────────────────────

  /// Sesión activa o null si el usuario no está autenticado.
  Session? get currentSession => _client.auth.currentSession;

  /// Stream de eventos de auth para reaccionar a signIn / signOut en la UI.
  Stream<AuthState> get authStateStream => _client.auth.onAuthStateChange;

  // ── Email + Contraseña ── login y registro son flujos separados ─────────

  /// Inicia sesión con email y contraseña.
  ///
  /// Retorna null en éxito, [kAuthErrorNoAccount] si el email no existe
  /// (para que la UI ofrezca registro), o un String de error en español.
  Future<String?> signInWithEmail(String email, String password) async {
    // ── Rate limiting check ──
    if (isLockedOut) {
      return tr('Demasiados intentos fallidos. Esperá {1}s antes de intentar de nuevo.', {'1': lockoutSecondsRemaining});
    }

    if (!RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(email)) {
      return tr('Ingresá un email válido.');
    }
    if (password.length < 6) return tr('La contraseña tiene que tener al menos 6 caracteres.');

    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      _resetAttempts(); // Login exitoso → resetear contador
      return null;
    } on AuthException catch (e) {
      _recordFailedAttempt(); // Login fallido → incrementar contador
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'signInWithEmail');
    }
  }

  /// Registra una cuenta nueva con email y contraseña.
  ///
  /// Separado intencionalmente de [signInWithEmail] para evitar registros
  /// accidentales al escribir mal la contraseña en el login.
  /// Retorna null en éxito, String de error en español si falla.
  Future<String?> signUpWithEmail(String email, String password) async {
    if (!RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(email)) {
      return tr('Ingresá un email válido.');
    }
    if (password.length < 8) return tr('La contraseña tiene que tener al menos 8 caracteres.');
    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return tr('La contraseña tiene que incluir al menos una mayúscula.');
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return tr('La contraseña tiene que incluir al menos un número.');
    }

    try {
      await _client.auth.signUp(email: email, password: password);
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'signUpWithEmail');
    }
  }

  /// Envía un correo con el enlace o PIN para restaurar la contraseña.
  /// Retorna null en éxito, String de error si falla.
  Future<String?> resetPasswordForEmail(String email) async {
    if (!email.contains('@')) return tr('Ingresá un email válido para recuperar la cuenta.');
    try {
      await _client.auth.resetPasswordForEmail(email);
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'resetPasswordForEmail');
    }
  }

  // ── OAuth ────────────────────────────────────────────────────────────────

  /// Inicia sesión con Google (OAuth). Abre el navegador/WebView del sistema.
  ///
  /// [elegirCuenta]: Google muestra la lista de cuentas aunque ya haya una
  /// abierta (para entrar con otro mail, 15/12/2026).
  Future<String?> signInWithGoogle({bool elegirCuenta = false}) async {
    try {
      // En web usamos la URL actual del navegador (funciona en local y en producción).
      // En Android/iOS el scheme io.supabase.mploya captura el callback via intent-filter.
      final redirectTo = kIsWeb
          ? '${Uri.base.origin}/app/'
          : 'io.supabase.mploya://login-callback';
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTo,
        queryParams: elegirCuenta ? const {'prompt': 'select_account'} : null,
      );
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'signInWithGoogle');
    }
  }

  /// Inicia sesión con Apple (OAuth). Solo disponible en iOS/macOS.
  Future<String?> signInWithApple() async {
    try {
      await _client.auth.signInWithOAuth(
        OAuthProvider.apple,
        redirectTo: 'io.supabase.mploya://login-callback',
      );
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'signInWithApple');
    }
  }

  // ── Perfil de usuario ────────────────────────────────────────────────────

  /// Garantiza que exista la fila del usuario en public.users.
  /// Solo escribe id + email + onboarding_step=0.
  /// NO deriva name del email para evitar datos basura que engañen al routing.
  /// El trigger on_auth_user_created es la fuente primaria; este método
  /// actúa como fallback en caso de que el trigger no esté activo.
  Future<void> upsertUserProfile(User user) async {
    try {
      // 15/12/2026 (Pedro): una cuenta que ya existe no cambia de rol por
      // entrar. Antes esto corría en cada ingreso y, si la persona tocaba
      // otro botón ("Soy candidato" siendo empresa), la cuenta cambiaba de
      // rol sin avisar. Sólo escribe si la fila no existe o todavía está en
      // el paso 0 (cuenta recién creada, sin rol elegido).
      final Map<String, dynamic>? fila;
      try {
        fila = await loadMyProfile(client: _client);
      } catch (e) {
        debugPrint('upsertUserProfile: no se pudo leer el perfil, no se toca: $e');
        return;
      }
      if (!debeGuardarRolInicial(fila)) return;

      const rolesValidos = {
        'candidato',
        'empresa',
        'headhunter',
        'confidencial',
        'stealth',
        // Freelancer (15/12/2026): sin esta línea, cada vez que un freelancer
        // abría la app o entraba, la fila volvía a 'candidato'.
        'freelancer',
      };
      final metadataRole = user.userMetadata?['account_type']?.toString();

      // ADENDA 30/8/2026. El fallback asumía 'candidato' cuando el metadata
      // no traía rol, que es SIEMPRE en el alta por email —Supabase no lo
      // pone—. Con eso, una empresa recién registrada nacía como candidato
      // y la pantalla la corregía un instante después: dos escrituras
      // peleando por la misma fila. El rol elegido en la pantalla inicial
      // ya quedó en preferencias antes del alta, así que se usa ese.
      String? prefsRole;
      try {
        final prefs = await SharedPreferences.getInstance();
        prefsRole = prefs.getString('mploya_account_type');
      } catch (_) {
        prefsRole = null;
      }

      final initialRole = rolesValidos.contains(metadataRole)
          ? metadataRole!
          : (rolesValidos.contains(prefsRole) ? prefsRole! : 'candidato');
      await setMyInitialRole(
        role: initialRole,
        completeSelection: false,
        client: _client,
      );
    } catch (e) {
      // Fallo silencioso: si RLS bloquea el upsert, el trigger ya creó la fila.
      debugPrint('⚠️ AuthService.upsertUserProfile (non-blocking): $e');
    }
  }

  /// Guarda la URL pública del Video-Pitch en el perfil del usuario.
  ///
  /// Usa UPSERT en lugar de UPDATE para garantizar que la fila existe
  /// aunque el trigger de Postgres no haya creado el registro previo.
  /// Un UPDATE sobre 0 filas retorna 200 OK vacío sin excepción — este
  /// patrón elimina ese fallo silencioso definitivamente.
  /// Guarda la URL del Video-Pitch y marca onboarding_step = 3.
  /// Usa UPDATE (no UPSERT) porque la fila siempre existe en este punto del flujo.
  Future<String?> updatePitchUrl(String videoUrl, [List<String>? tags]) async {
    try {
      // Se lee el video actual ANTES de reemplazarlo, para poder borrar el
      // archivo viejo después (nov 2026: cada regrabación dejaba el anterior
      // ocupando espacio del plan gratis).
      String? previousUrl;
      try {
        previousUrl =
            (await loadMyProfile(client: _client))?['video_url']?.toString();
      } catch (_) {}

      await setMyProfileVideo(
        videoUrl: videoUrl,
        tags: tags != null && tags.isNotEmpty ? tags : null,
        completeOnboarding: true,
        client: _client,
      );

      // Primer video de la cuenta: confeti (3/12/2026).
      if ((previousUrl ?? '').trim().isEmpty && videoUrl.trim().isNotEmpty) {
        festejar(Hito.primerVideo);
      }

      await _deleteReplacedPitch(previousUrl, videoUrl);
      final uid = _client.auth.currentUser?.id;
      if (uid != null) await _limpiarPitchesHuerfanos(uid, videoUrl);
      return null;
    } catch (e) {
      debugPrint('🔴 updatePitchUrl error: $e');
      return _classifyNetworkError(e, context: 'updatePitchUrl');
    }
  }

  /// Borra los videos propios que no son [videoActivo]: el anterior después
  /// de pasar a freelancer, o el nuevo si dejó el cambio a la mitad.
  /// De mejor esfuerzo, como [_limpiarPitchesHuerfanos].
  Future<void> limpiarVideosSinUsar(String? videoActivo) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _limpiarPitchesHuerfanos(uid, videoActivo ?? '');
  }

  /// Borra del bucket "videos" el pitch que acaba de ser reemplazado.
  ///
  /// Sólo toca archivos propios (`pitches/<uid>_…`) y nunca el que quedó
  /// activo. Es de mejor esfuerzo: si falla (red, permisos) el perfil ya está
  /// guardado con el video nuevo y no se le muestra error a la persona.
  Future<void> _deleteReplacedPitch(String? previousUrl, String newUrl) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null || previousUrl == null || previousUrl.isEmpty) return;
    if (previousUrl == newUrl) return;

    const marker = '/storage/v1/object/public/videos/';
    final i = previousUrl.indexOf(marker);
    if (i < 0) return;
    final path = Uri.decodeComponent(
      previousUrl.substring(i + marker.length).split('?').first,
    );
    if (!path.startsWith('pitches/${uid}_')) return;

    try {
      await _client.storage.from('videos').remove([path]);
    } catch (e) {
      debugPrint('No se pudo borrar el pitch anterior ($path): $e');
    }
  }

  /// 1/12/2026: además del anterior, borra cualquier otro pitch propio que no
  /// sea el activo (regrabaciones viejas o subidas que nunca se guardaron).
  /// Había 30 de estos ocupando 237 MB. Sólo corre después de que el perfil
  /// ya quedó guardado con el video nuevo, así nunca se borra el que está en
  /// uso.
  Future<void> _limpiarPitchesHuerfanos(String uid, String newUrl) async {
    try {
      final archivos = await _client.storage.from('videos').list(
            path: 'pitches',
            searchOptions: SearchOptions(search: uid, limit: 100),
          );
      final huerfanos = archivos
          .map((f) => 'pitches/${f.name}')
          .where((p) => p.startsWith('pitches/${uid}_') && !newUrl.contains(p))
          .toList();
      if (huerfanos.isNotEmpty) {
        await _client.storage.from('videos').remove(huerfanos);
      }
    } catch (e) {
      debugPrint('No se pudieron limpiar pitches viejos: $e');
    }
  }

  // ── Cerrar sesión ────────────────────────────────────────────────────────

  /// Cierra la sesión activa. Retorna null si OK, mensaje de error si falla.
  Future<String?> signOut() async {
    try {
      // Limpiar caché del feed para evitar mezcla de datos entre cuentas
      FeedService.instance.invalidateCache();
      // Limpiar el tipo de cuenta cacheado: si no, al cambiar de cuenta queda
      // pegado el rol anterior (empresa/candidato) y la nav/feed se confunden.
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('mploya_account_type');
      } catch (e, stackTrace) {
        FirebaseCrashlytics.instance.recordError(
          e,
          stackTrace,
          reason: 'auth_service.signOut: limpiar mploya_account_type',
          fatal: false,
        );
      }
      try {
        await _client.auth.signOut().timeout(const Duration(seconds: 6));
      } catch (_) {
        // Si el servidor no responde o falla, igual cerramos la sesión en este
        // dispositivo: quien toca "Salir" tiene que poder salir siempre.
        await _client.auth.signOut(scope: SignOutScope.local);
      }
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'signOut');
    }
  }

  // ── Forzar cierre de sesión corrupta ─────────────────────────────────────

  /// Se llama desde el global error handler cuando Supabase lanza
  /// `refresh_token_already_used`.
  /// Hace signOut local (scope: local) para limpiar tokens sin contactar
  /// el servidor — porque el token ya es inválido y el servidor lo rechazaría.
  /// NO lanza excepciones — es fire-and-forget.
  bool _isForceSigningOut = false;
  Future<void> forceSignOutCorruptSession() async {
    if (_isForceSigningOut) return; // Evitar recursión
    _isForceSigningOut = true;
    debugPrint('🔴 forceSignOutCorruptSession: limpiando sesión corrupta...');
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (e) {
      debugPrint('⚠️ forceSignOut fallback: $e');
    } finally {
      _isForceSigningOut = false;
    }
  }

  // ── Cambiar contraseña ──────────────────────────────────────────────────

  /// Actualiza la contraseña del usuario autenticado.
  /// Retorna null si OK, String de error si falla.
  Future<String?> updatePassword(String newPassword) async {
    if (newPassword.length < 8) {
      return AppStrings.passwordTooShort;
    }
    if (!RegExp(r'[A-Z]').hasMatch(newPassword)) {
      return AppStrings.passwordNeedsUppercase;
    }
    if (!RegExp(r'[0-9]').hasMatch(newPassword)) {
      return AppStrings.passwordNeedsNumber;
    }

    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
      return null;
    } on AuthException catch (e) {
      return _translateAuthError(e.message, e.statusCode);
    } catch (e) {
      return _classifyNetworkError(e, context: 'updatePassword');
    }
  }

  // ── Eliminar cuenta ─────────────────────────────────────────────────────

  /// Cierre temporal no destructivo hasta tener una baja server-side.
  /// La futura función derivará el actor del JWT y manejará retención,
  /// cancelación y limpieza auditada sin aceptar IDs desde Flutter.
  /// Elimina la cuenta propia (nov 2026, requisito de Google Play).
  ///
  /// 1. Borra los archivos propios del bucket "videos" (de mejor esfuerzo:
  ///    Supabase no deja borrarlos desde SQL).
  /// 2. Llama a `delete_my_account()`, que borra la cuenta o, si un registro
  ///    histórico lo impide, la anonimiza y bloquea el acceso.
  /// 3. Cierra la sesión local.
  ///
  /// Devuelve null si salió bien, o el mensaje a mostrar.
  Future<String?> deleteAccount() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return AppStrings.noSession;

    await _deleteOwnFiles(uid);

    try {
      await _client.rpc('delete_my_account');
    } catch (e, stackTrace) {
      debugPrint('🔴 deleteAccount error: $e');
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'auth_service: delete_my_account',
        fatal: false,
      );
      final raw = e.toString().toLowerCase();
      if (raw.contains('delete_my_account') && raw.contains('does not exist')) {
        return AppStrings.deleteServiceUnavailable;
      }
      return AppStrings.deleteAccountFailed;
    }

    // La cuenta ya no existe en el servidor: el cierre de sesión remoto puede
    // fallar, pero lo importante es limpiar lo local.
    await signOut();
    return null;
  }

  Future<void> _deleteOwnFiles(String uid) async {
    final bucket = _client.storage.from('videos');
    final paths = <String>['avatars/$uid.jpg'];
    for (final folder in const ['pitches', 'stories', 'culture']) {
      try {
        final files = await bucket.list(
          path: folder,
          searchOptions: SearchOptions(search: uid, limit: 100),
        );
        for (final f in files) {
          if (f.name.startsWith('${uid}_')) paths.add('$folder/${f.name}');
        }
      } catch (e) {
        debugPrint('No se pudieron listar archivos en $folder: $e');
      }
    }
    try {
      await bucket.remove(paths);
    } catch (e) {
      debugPrint('No se pudieron borrar todos los archivos propios: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers privados
  // ─────────────────────────────────────────────────────────────────────────

  String _classifyNetworkError(Object e, {required String context}) {
    final raw = e.toString().toLowerCase();

    if (raw.contains('failed to fetch') ||
        raw.contains('xmlhttprequest') ||
        raw.contains('cors')) {
      return AppStrings.networkError;
    }
    if (raw.contains('clientexception')) {
      return AppStrings.networkError;
    }
    if (raw.contains('socketexception') ||
        raw.contains('connection refused') ||
        raw.contains('network is unreachable') ||
        raw.contains('no address associated')) {
      return AppStrings.noInternet;
    }
    if (raw.contains('timeout') || raw.contains('timed out')) {
      return AppStrings.requestTimeout;
    }
    return AppStrings.unexpectedError(context);
  }

  String _translateAuthError(String message, String? statusCode) {
    final m = message.toLowerCase();

    // Token corrupto — forzar sign-out silencioso
    if (m.contains('refresh_token') || m.contains('already_used') || m.contains('already used')) {
      forceSignOutCorruptSession();
      return AppStrings.sessionExpired;
    }

    if (m.contains('email not confirmed')) {
      return AppStrings.emailNotConfirmed;
    }
    if (m.contains('invalid login') ||
        m.contains('user not found') ||
        m.contains('invalid credentials')) {
      return AppStrings.invalidCredentials;
    }
    if (m.contains('email rate limit') || m.contains('rate limit')) {
      return AppStrings.rateLimitExceeded;
    }
    if (m.contains('email already registered') || m.contains('already exists')) {
      return AppStrings.emailAlreadyRegistered;
    }
    if (m.contains('signup disabled') || m.contains('signups not allowed')) {
      return AppStrings.signupDisabled;
    }
    if (m.contains('weak password') || m.contains('should be at least')) {
      return AppStrings.weakPassword;
    }
    if (m.contains('network') || m.contains('fetch')) {
      return AppStrings.networkError;
    }
    return AppStrings.authError(message);
  }
}
