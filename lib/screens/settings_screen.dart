import 'referral_screen.dart';
import '../services/pais_service.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/ds/adaptive_sheet.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../theme/mploya_tokens.dart';
import '../services/auth_service.dart';
import '../services/blind_hiring_service.dart';
import '../services/push_notification_service.dart';
import '../services/revenuecat_service.dart';
import '../services/my_profile_service.dart';
import '../services/block_user_service.dart';
import '../services/connectivity_service.dart';
import 'premium_paywall_screen.dart';
import 'admin_dashboard_screen.dart';
import 'splash_screen.dart';
import '../l10n/tr.dart';
import '../widgets/language_picker.dart';
import '../main.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../config/features.dart';

// Claves de persistencia — únicas por preferencia
const _kPushNotif    = 'settings_push_notifications';
const _kEmailNotif   = 'settings_email_notifications';
const _kJobAlerts    = 'settings_job_alerts';
const _kDarkMode     = 'settings_dark_mode';
const _kBlindHiring  = 'settings_blind_hiring';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Valores iniciales conservadores hasta que SharedPreferences cargue
  bool _pushNotifications = true;
  bool _emailNotifications = true;
  bool _jobAlerts = true;
  String _themeMode = 'light'; // 'auto' | 'light' | 'dark'
  bool _blindHiring = false;
  bool _prefsLoaded = false;
  String _accountType = 'candidato';
  bool _isAdmin = false;
  String? _pais;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _checkAdmin();
    PaisService.instance.lugar.addListener(_alCambiarLugar);
    PaisService.instance.miPais().then((p) {
      if (mounted) setState(() => _pais = p);
    });
  }

  void _alCambiarLugar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PaisService.instance.lugar.removeListener(_alCambiarLugar);
    super.dispose();
  }

  /// Chequeo aislado de admin mediante la autoridad server-side.
  Future<void> _checkAdmin() async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;
      final isAdmin = await Supabase.instance.client.rpc('is_admin') == true;
      if (mounted && isAdmin) {
        setState(() => _isAdmin = true);
      }
    } catch (_) {/* RPC no disponible o sin permisos: no es admin */}
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _pushNotifications = prefs.getBool(_kPushNotif)  ?? true;
      _emailNotifications = prefs.getBool(_kEmailNotif) ?? true;
      _jobAlerts          = prefs.getBool(_kJobAlerts)  ?? true;
      _themeMode          = readThemeMode(prefs);
      _blindHiring        = prefs.getBool(_kBlindHiring) ?? false;
      _prefsLoaded        = true;
    });
    // Load account type and notification prefs from DB
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        final row = await loadMyProfile();
        if (row != null && mounted) {
          setState(() {
            _accountType = row['account_type']?.toString() ?? 'candidato';
            _blindHiring = row['blind_hiring_mode'] == true;
            // Sincronizar con DB (source of truth)
            _pushNotifications = row['push_enabled'] == true;
            _emailNotifications = row['email_notifications_enabled'] == true;
            _jobAlerts = row['job_alerts_enabled'] == true;
          });
          // Actualizar SharedPreferences con los valores del servidor
          final prefs2 = await SharedPreferences.getInstance();
          await prefs2.setBool(_kPushNotif, _pushNotifications);
          await prefs2.setBool(_kEmailNotif, _emailNotifications);
          await prefs2.setBool(_kJobAlerts, _jobAlerts);
        }
      }
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'settings_screen: guardar preferencias de notificaciones',
        fatal: false,
      );
    }
  }

  Future<void> _save(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    
    // Sincronizar preferencias de notificaciones con Supabase
    // para que la Edge Function send-fcm las respete
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      final Map<String, dynamic> updates = {};
      if (key == _kPushNotif) updates['push_enabled'] = value;
      if (key == _kEmailNotif) updates['email_notifications_enabled'] = value;
      if (key == _kJobAlerts) updates['job_alerts_enabled'] = value;
      if (updates.isNotEmpty) {
        try {
          for (final entry in updates.entries) {
            await updateMySetting(entry.key, entry.value == true);
          }
        } catch (e) {
          debugPrint('⚠️ Error syncing notification pref to DB: $e');
        }
      }
    }
  }

  Future<void> _signOut() async {
    // Ninguno de estos pasos puede impedir que la persona salga.
    try {
      await PushNotificationService.instance
          .clearToken()
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('MPLOYA signOut · clearToken: $e');
    }
    try {
      await RevenueCatService.instance.logout();
      BlockUserService.instance.clear();
    } catch (e) {
      debugPrint('MPLOYA signOut · limpieza: $e');
    }
    final error = await AuthService.instance.signOut();
    if (!mounted) return;
    if (error != null) {
      showCupertinoDialog(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('Error al cerrar sesión')),
          content: Text(error),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      );
      return;
    }
    // Navegar a la pantalla de rol/login eliminando toda la pila de navegación
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      CupertinoPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Muestra spinner mientras SharedPreferences carga (evita flash de valores incorrectos)
    if (!_prefsLoaded) {
      return CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cpBarraInterna(context, tr('Configuración')), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: Center(child: CupertinoActivityIndicator())))]),);
    }

    return CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cpBarraInterna(context, tr('Configuración')), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          children: [
            const SizedBox(height: 20),

            // ══════ Cuenta ══════
            _SectionHeader(title: tr('Cuenta').toUpperCase()),
            _SettingsGroup(
              children: [
                _SettingsTile(
                  icon: CupertinoIcons.person_fill,
                  iconBg: MpTokens.primary,
                  title: tr('Información de cuenta'),
                  onTap: _showAccountInfo,
                ),
                _SettingsTile(
                  icon: CupertinoIcons.lock_fill,
                  iconBg: const Color(0xFF1F5ED9),
                  title: tr('Contraseña y seguridad'),
                  onTap: _showChangePassword,
                ),
                _SettingsTile(
                  icon: CupertinoIcons.globe,
                  iconBg: MpTokens.accentDeep,
                  title: tr('Idioma'),
                  subtitle: languagePreference.value == 'auto'
                      ? tr('Automático ({lang})',
                          {'lang': kLanguageNames[deviceLanguage()]})
                      : kLanguageNames[languagePreference.value] ?? 'Español',
                  onTap: () => showLanguageSheet(context),
                ),
                // Ubicación del feed (como Tinder): tu GPS o una ciudad
                // elegida. El feed muestra primero lo que hay cerca.
                _SettingsTile(
                  icon: CupertinoIcons.map_pin_ellipse,
                  iconBg: const Color(0xFF12A46B),
                  title: tr('Ubicación del feed'),
                  subtitle: PaisService.instance.lugar.value?.nombre ??
                      nombrePais(_pais),
                  onTap: () => PaisService.instance.elegirLugar(context),
                ),
                // Invitá y ganá (3/12/2026).
                _SettingsTile(
                  icon: CupertinoIcons.gift_fill,
                  iconBg: const Color(0xFFE0A100),
                  title: tr('Invitá y ganá'),
                  subtitle: tr('Ganan los dos cuando se suma alguien'),
                  onTap: () => Navigator.of(context).push(CupertinoPageRoute(
                      builder: (_) => const ReferralScreen())),
                ),
              ],
            ),

            // ══════ Privacidad ══════
            _SectionHeader(title: tr('Privacidad').toUpperCase()),
            _SettingsGroup(
              children: [
                // "Visibilidad de perfil" se quitó (30/11/2026): se guardaba
                // solo en el teléfono y nadie la leía, así que no ocultaba
                // nada. La privacidad real es el modo confidencial.
                // ── Blind Hiring (solo para empresas) ──
                if (_accountType == 'empresa' || _accountType == 'headhunter')
                  _SettingsToggle(
                    icon: CupertinoIcons.eye_slash_fill,
                    iconBg: const Color(0xFF1F5ED9),
                    title: tr('Contratación a ciegas'),
                    value: _blindHiring,
                    onChanged: (v) {
                      setState(() => _blindHiring = v);
                      _save(_kBlindHiring, v);
                      BlindHiringService.instance.toggleBlindMode(v);
                    },
                  ),
                _SettingsTile(
                  icon: CupertinoIcons.doc_text_fill,
                  iconBg: const Color(0xFF666666),
                  title: tr('Datos y privacidad'),
                  subtitle: tr('Política de privacidad'),
                  onTap: () => _openUrl('https://mploya.ai/privacy'),
                ),
                _SettingsTile(
                  icon: CupertinoIcons.nosign,
                  iconBg: const Color(0xFFFF3B30),
                  title: tr('Usuarios bloqueados'),
                  subtitle: tr('{1} bloqueados', {'1': BlockUserService.instance.blockedIds.length}),
                  onTap: _showBlockedUsers,
                ),
              ],
            ),

            // ══════ Notificaciones ══════
            _SectionHeader(title: tr('Notificaciones').toUpperCase()),
            _SettingsGroup(
              children: [
                _SettingsToggle(
                  icon: CupertinoIcons.bell_fill,
                  iconBg: MployaTheme.danger,
                  title: tr('Notificaciones push'),
                  value: _pushNotifications,
                  onChanged: (v) {
                    setState(() => _pushNotifications = v);
                    _save(_kPushNotif, v);
                  },
                ),
                _SettingsToggle(
                  icon: CupertinoIcons.mail_solid,
                  iconBg: MpTokens.primary,
                  title: tr('Notificaciones por email'),
                  value: _emailNotifications,
                  onChanged: (v) {
                    setState(() => _emailNotifications = v);
                    _save(_kEmailNotif, v);
                  },
                ),
                _SettingsToggle(
                  icon: CupertinoIcons.briefcase_fill,
                  iconBg: MpTokens.primary,
                  title: tr('Alertas de trabajo'),
                  value: _jobAlerts,
                  onChanged: (v) {
                    setState(() => _jobAlerts = v);
                    _save(_kJobAlerts, v);
                  },
                ),
              ],
            ),

            // ══════ Apariencia ══════
            _SectionHeader(title: tr('Apariencia').toUpperCase()),
            _SettingsGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1F5ED9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(CupertinoIcons.moon_fill, size: 16, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            tr('Tema'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: context.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: CupertinoSlidingSegmentedControl<String>(
                          groupValue: _themeMode,
                          children: {
                            'auto': Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(tr('Automático'), style: TextStyle(fontSize: 13)),
                            ),
                            'light': Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(tr('Claro'), style: TextStyle(fontSize: 13)),
                            ),
                            'dark': Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(tr('Oscuro'), style: TextStyle(fontSize: 13)),
                            ),
                          },
                          onValueChanged: (v) async {
                            if (v == null) return;
                            setState(() => _themeMode = v);
                            applyThemeMode(v); // Actualizar tema global
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setString(kThemeModeKey, v);
                            // Mantener el bool viejo sincronizado por compatibilidad
                            await prefs.setBool(_kDarkMode, darkModeNotifier.value);
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('Automático sigue la configuración de tu teléfono.'),
                        style: TextStyle(fontSize: 12, color: context.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ══════ Premium ══════ (oculto hasta conectar pagos)
            if (kPagosActivos) const _SectionHeader(title: 'PREMIUM'),
            if (kPagosActivos) _SettingsGroup(
              children: [
                _SettingsTile(
                  icon: CupertinoIcons.star_fill,
                  iconBg: const Color(0xFFD4A843),
                  title: 'Mploya Pro',
                  subtitle: tr('Potenciá tu carrera'),
                  onTap: () {
                    Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) => const PremiumPaywallScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),

            // ══════ Administración (solo admins) ══════
            if (_isAdmin) ...[
              _SectionHeader(title: tr('Administración')),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    icon: CupertinoIcons.shield_lefthalf_fill,
                    iconBg: MpTokens.primary,
                    title: tr('Panel de administración'),
                    subtitle: tr('Usuarios, ofertas, reportes y métricas'),
                    onTap: () {
                      Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => const AdminDashboardScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],

            // ══════ Soporte ══════
            _SectionHeader(title: tr('Soporte').toUpperCase()),
            _SettingsGroup(
              children: [
                _SettingsTile(
                  icon: CupertinoIcons.question_circle_fill,
                  iconBg: MpTokens.primary,
                  title: tr('Centro de ayuda'),
                  onTap: () => _openUrl('https://mploya.ai/#como-funciona'),
                ),
                _SettingsTile(
                  icon: CupertinoIcons.chat_bubble_2_fill,
                  iconBg: const Color(0xFF057642),
                  title: tr('Contactar soporte'),
                  onTap: () => _openUrl('https://mploya.ai/#contacto'),
                ),
                _SettingsTile(
                  icon: CupertinoIcons.info_circle_fill,
                  iconBg: const Color(0xFF666666),
                  title: tr('Acerca de Mploya'),
                  subtitle: tr('Versión 1.0.0'),
                  onTap: _showAbout,
                ),
              ],
            ),

            // ══════ Zona de riesgo ══════
            const SizedBox(height: 20),
            _SettingsGroup(
              children: [
                _SettingsTile(
                  icon: CupertinoIcons.arrow_right_square_fill,
                  iconBg: MployaTheme.danger,
                  title: tr('Cerrar sesión'),
                  textColor: MployaTheme.danger,
                  onTap: () => _showSignOut(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _SettingsGroup(
              children: [
                _SettingsTile(
                  icon: CupertinoIcons.trash_fill,
                  iconBg: MployaTheme.danger,
                  title: tr('Eliminar cuenta'),
                  textColor: MployaTheme.danger,
                  onTap: () => _showDeleteAccount(context),
                ),
              ],
            ),

            const SizedBox(height: 40),
          ],
        ),
      )))]),);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Información de cuenta
  // ═══════════════════════════════════════════════════════════════════════════

  void _showAccountInfo() {
    final user = Supabase.instance.client.auth.currentUser;
    final email = user?.email ?? tr('No disponible');
    final provider = user?.appMetadata['provider']?.toString() ?? 'email';
    final createdAt = user?.createdAt ?? '';

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Información de cuenta')),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              _InfoRow(label: tr('Email'), value: email),
              const SizedBox(height: 6),
              _InfoRow(label: tr('Proveedor'), value: provider == 'email' ? 'Email/Contraseña' : provider.toUpperCase()),
              const SizedBox(height: 6),
              _InfoRow(label: tr('Miembro desde'), value: createdAt.isNotEmpty ? createdAt.substring(0, 10) : '—'),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cerrar')),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Cambiar contraseña
  // ═══════════════════════════════════════════════════════════════════════════

  void _showChangePassword() {
    final newPwCtrl = TextEditingController();
    final confirmPwCtrl = TextEditingController();

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Cambiar contraseña')),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              Text(
                tr('Mínimo 8 caracteres, una mayúscula y un número.'),
                style: TextStyle(fontSize: 12, color: CupertinoColors.systemGrey),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: newPwCtrl,
                placeholder: tr('Nueva contraseña'),
                obscureText: true,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: confirmPwCtrl,
                placeholder: tr('Confirmar contraseña'),
                obscureText: true,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              newPwCtrl.dispose();
              confirmPwCtrl.dispose();
            },
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () async {
              final newPw = newPwCtrl.text;
              final confirmPw = confirmPwCtrl.text;

              if (newPw != confirmPw) {
                _showAlert(tr('Las contraseñas no coinciden.'));
                return;
              }

              final error = await AuthService.instance.updatePassword(newPw);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              newPwCtrl.dispose();
              confirmPwCtrl.dispose();

              if (error != null) {
                _showAlert(error);
              } else {
                _showAlert(tr('✅ Contraseña actualizada correctamente.'));
              }
            },
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Eliminar cuenta (triple confirmación)
  // ═══════════════════════════════════════════════════════════════════════════

  void _showDeleteAccount(BuildContext context) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('¿Eliminar tu cuenta?')),
        content: Text(
          tr('Esta acción es PERMANENTE e irreversible.\n\nSe eliminarán:\n• Tu perfil y tu video\n• Todos tus matches y conexiones\n• Tus mensajes y notificaciones\n• Tus vacantes publicadas'),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _showDeleteConfirmation2();
            },
            child: Text(tr('Continuar')),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmation2() {
    final confirmCtrl = TextEditingController();

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Confirmar eliminación')),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              Text(
                tr('Para confirmar, escribí ELIMINAR en mayúsculas:'),
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: confirmCtrl,
                placeholder: 'ELIMINAR',
                textAlign: TextAlign.center,
                autocorrect: false,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              confirmCtrl.dispose();
            },
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              if (confirmCtrl.text.trim() != 'ELIMINAR') return;
              Navigator.pop(ctx);
              confirmCtrl.dispose();
              _executeDeleteAccount();
            },
            child: Text(tr('Eliminar para siempre')),
          ),
        ],
      ),
    );
  }

  Future<void> _executeDeleteAccount() async {
    showCupertinoDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => CupertinoAlertDialog(
        title: Text(tr('Eliminando tu cuenta…')),
        content: Padding(
          padding: EdgeInsets.only(top: 14),
          child: CupertinoActivityIndicator(),
        ),
      ),
    );
    final error = await AuthService.instance.deleteAccount();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (error != null) {
      _showAlert(error);
      return;
    }
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      CupertinoPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Helpers
  // ═══════════════════════════════════════════════════════════════════════════

  void _showSignOut(BuildContext context) {
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Cerrar sesión')),
        content: Text(tr('¿Seguro que querés salir de tu cuenta?')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _signOut();
            },
            child: Text(tr('Cerrar sesión')),
          ),
        ],
      ),
    );
  }

  void _showAbout() {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Mploya'),
        content: Padding(
          padding: EdgeInsets.only(top: 8),
          child: Column(
            children: [
              Text(tr('Versión 1.0.0 (Build 1)')),
              SizedBox(height: 8),
              Text(
                tr('La red profesional en video.\n© 2026 Mploya. Todos los derechos reservados.'),
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cerrar')),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) _showAlert(tr('No se pudo abrir: {1}', {'1': url}));
    }
  }

  void _showBlockedUsers() async {
    final blocked = await BlockUserService.instance.getBlockedUsersWithDetails();

    if (!mounted) return;

    if (blocked.isEmpty) {
      _showAlert(tr('No tenés usuarios bloqueados.'));
      return;
    }

    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => _BlockedUsersSheet(
        blockedUsers: blocked,
        onUnblock: (blockedId) async {
          final error = await BlockUserService.instance.unblockUser(blockedId);
          if (error != null && mounted) {
            _showAlert(error);
          } else if (mounted) {
            setState(() {}); // Refresh count
            _showAlert(tr('Usuario desbloqueado.'));
          }
        },
      ),
    );
  }

  void _showAlert(String message) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Subwidgets reutilizables
// ─────────────────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CupertinoColors.systemGrey,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 20, 16, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: context.textTertiary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(MployaTheme.radiusMD),
      ),
      child: Column(
        children: List.generate(children.length, (index) {
          return Column(
            children: [
              children[index],
              if (index < children.length - 1)
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 56,
                  color: context.dividerColor,
                ),
            ],
          );
        }),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final String title;
  final String? subtitle;
  final Color? textColor;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.iconBg,
    required this.title,
    this.subtitle,
    this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 17, color: CupertinoColors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      color: textColor ?? context.textPrimary,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_right,
              size: 15,
              color: context.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsToggle extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsToggle({
    required this.icon,
    required this.iconBg,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 17, color: CupertinoColors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                color: context.textPrimary,
              ),
            ),
          ),
          CupertinoSwitch(
            value: value,
            activeTrackColor: MpTokens.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Blocked Users Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _BlockedUsersSheet extends StatelessWidget {
  final List<Map<String, dynamic>> blockedUsers;
  final ValueChanged<String> onUnblock;

  const _BlockedUsersSheet({
    required this.blockedUsers,
    required this.onUnblock,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: CupertinoColors.systemBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: CupertinoColors.systemGrey4,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                tr('Usuarios bloqueados'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: blockedUsers.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = blockedUsers[index];
                  final user = item['users'] as Map<String, dynamic>? ?? {};
                  final name = user['name']?.toString() ?? tr('Usuario');
                  final headline = user['headline']?.toString() ?? '';
                  final blockedId = item['blocked_id']?.toString() ?? '';

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: CupertinoColors.systemGrey5,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.person_fill, size: 22, color: CupertinoColors.systemGrey),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                              ),
                              if (headline.isNotEmpty)
                                Text(
                                  headline,
                                  style: const TextStyle(fontSize: 13, color: CupertinoColors.systemGrey),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                          color: CupertinoColors.systemRed,
                          borderRadius: BorderRadius.circular(8),
                          onPressed: () {
                            Navigator.pop(context);
                            onUnblock(blockedId);
                          },
                          child: Text(
                            tr('Desbloquear'),
                            style: TextStyle(fontSize: 13, color: CupertinoColors.white),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
