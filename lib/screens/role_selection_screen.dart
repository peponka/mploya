import 'package:flutter/cupertino.dart';
import 'package:mploya/screens/candidate_profile_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../navigation/main_navigation.dart';
import '../screens/company_profile_form_screen.dart';
import '../screens/headhunter_profile_form_screen.dart';
import '../services/my_profile_service.dart';
import '../services/rol_al_entrar.dart';
import '../screens/splash_screen.dart';
import '../screens/stealth_profile_form_screen.dart';
import '../widgets/aviso_rol_cuenta.dart';
import '../widgets/ds/mp_brand.dart';
import '../widgets/web_centered.dart';
import '../l10n/tr.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  static const Color _accent = Color(0xFF1F5ED9);
  static const Color _textPrimary = Color(0xFF121826);
  static const Color _textSecondary = Color(0xFF6B7280);

  bool _isLoading = false;
  String _selectedRole = 'candidato';

  Future<void> _persistSelectedRole({required String role}) async {
    await setMyInitialRole(role: role, completeSelection: true);
  }

  Future<void> _selectRole(String elegido) async {
    var role = elegido;
    setState(() {
      _isLoading = true;
      _selectedRole = role;
    });
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        // Una cuenta, un rol (086): si la cuenta ya tiene rol, sigue con el
        // suyo. Si tocó otro (una empresa que toca candidato o freelancer),
        // se le avisa y puede entrar con otra cuenta para ese rol.
        Map<String, dynamic>? fila;
        try {
          fila = await loadMyProfile();
        } catch (_) {}
        final paso = fila?['onboarding_step'];
        final queda = rolQueSeQueda(
          elegido: role,
          deLaCuenta: fila?['account_type'] as String?,
          pasoAlta: paso is num ? paso.toInt() : 0,
        );
        if (queda != null) {
          if (familiaDeRol(queda) != familiaDeRol(role)) {
            if (!mounted) return;
            final conGoogle = user.appMetadata['provider'] == 'google';
            final r = await mostrarAvisoRolDeLaCuenta(
              context,
              rolCuenta: queda,
              elegido: role,
              conGoogle: conGoogle,
            );
            if (!mounted) return;
            if (r == RespuestaAvisoRol.otraCuenta) {
              await entrarConOtraCuenta(context, rol: role, conGoogle: conGoogle);
              return;
            }
          }
          role = queda;
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('mploya_account_type', role);
        // Guardamos primero la experiencia elegida. Si el servidor todavía
        // conserva un rol anterior, la navegación no puede devolver al usuario
        // al feed equivocado mientras se sincroniza.
        try {
          await _persistSelectedRole(role: role);
        } catch (e) {
          debugPrint('Rol activo guardado localmente; sync pendiente: $e');
        }
        // Una cuenta que ya terminó el registro (perfil + video) no vuelve a
        // pasar por el asistente al elegir experiencia: entra directo a la
        // app con el rol nuevo, igual que "Cambiar experiencia" (nov 2026).
        int step = 0;
        try {
          step = ((await loadMyProfile())?['onboarding_step'] as int?) ?? 0;
        } catch (_) {}
        if (!mounted) return;
        if (step >= 3) {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(builder: (_) => const MainNavigation()),
          );
          return;
        }
        if (role == 'confidencial') {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(
              builder: (_) => const StealthProfileFormScreen(),
            ),
          );
        } else if (role == 'candidato' || role == 'freelancer') {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(
              builder: (_) => const CandidateProfileFormScreen(),
            ),
          );
        } else if (role == 'headhunter') {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(
              builder: (_) => const HeadhunterProfileFormScreen(),
            ),
          );
        } else {
          Navigator.of(context).pushReplacement(
            CupertinoPageRoute(
              builder: (_) => const CompanyProfileFormScreen(),
            ),
          );
        }
      } else {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          CupertinoPageRoute(builder: (_) => const SplashScreen()),
        );
      }
    } catch (e) {
      debugPrint('Error saving role: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        showCupertinoDialog(
          context: context,
          builder: (context) => CupertinoAlertDialog(
            title: Text(tr('Error')),
            content: Text(e.toString()),
            actions: [
              CupertinoDialogAction(
                child: const Text('OK'),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 700;
    final cards = [
      _RoleCardData(
        title: tr('Talento'),
        subtitle: tr('Mostrá tu video y tus habilidades, y recibí oportunidades a tu medida.'),
        role: 'candidato',
        icon: CupertinoIcons.person_crop_circle_fill,
        tint: Color(0xFF1F5ED9),
        background: Color(0xFFE5F5FD),
      ),
      _RoleCardData(
        title: tr('Freelancer'),
        subtitle: tr('Mostrá tus servicios con precio y conseguí proyectos.'),
        role: 'freelancer',
        icon: CupertinoIcons.briefcase_fill,
        tint: Color(0xFF6D4FE0),
        background: Color(0xFFEEE8FF),
      ),
      _RoleCardData(
        title: tr('Confidencial'),
        subtitle: tr('Explorá oportunidades sin mostrar tu identidad.'),
        role: 'confidencial',
        icon: CupertinoIcons.eye_slash_fill,
        tint: Color(0xFF4F46E5),
        background: Color(0xFFEEF2FF),
        badge: 'Premium',
      ),
      _RoleCardData(
        title: tr('Empresa'),
        subtitle: tr('Publicá vacantes y descubrí talento en video.'),
        role: 'empresa',
        icon: CupertinoIcons.building_2_fill,
        tint: Color(0xFF0F766E),
        background: Color(0xFFECFDF5),
      ),
      _RoleCardData(
        title: 'Headhunter',
        subtitle: tr('Gestioná búsquedas y conectá empresas con candidatos.'),
        role: 'headhunter',
        icon: CupertinoIcons.person_2_square_stack_fill,
        tint: Color(0xFF1F5ED9),
        background: Color(0xFFE5F5FD),
      ),
    ];

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFFFFBF7),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFBF7), Color(0xFFEFF9FD), Color(0xFFFFFFFF)],
            stops: [0.0, 0.42, 1.0],
          ),
        ),
        child: SafeArea(
          child: WebCentered(
            maxWidth: 880,
            child: Stack(
              children: [
                Positioned(
                  top: -20,
                  right: isWide ? 40 : -30,
                  child: _GlowOrb(
                    size: isWide ? 230 : 180,
                    color: const Color(0x331F5ED9),
                  ),
                ),
                Positioned(
                  left: isWide ? 32 : -24,
                  bottom: 80,
                  child: _GlowOrb(
                    size: isWide ? 160 : 120,
                    color: const Color(0x14FDBA74),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    isWide ? 40 : 22,
                    isWide ? 34 : 20,
                    isWide ? 40 : 22,
                    18,
                  ),
                  child: _isLoading
                      ? const Center(
                          child: CupertinoActivityIndicator(radius: 18),
                        )
                      : Column(
                          children: [
                            const SizedBox(height: 6),
                            const _BrandLockup(),
                            const SizedBox(height: 22),
                            Text(
                              tr('¿Cómo querés usar\nMploya hoy?'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
      fontFamily: 'Titulos',
                                fontSize: 32.5,
                                fontWeight: FontWeight.w400,
                                letterSpacing: -1.4,
                                height: 1.02,
                                color: _textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                colors: [Color(0xFF1F5ED9), Color(0xFF65CDF3)],
                              ).createShader(bounds),
                              child: Text(
                                tr('Elegí tu punto de partida'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                  color: CupertinoColors.white,
                                  letterSpacing: -0.8,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: 560),
                              child: Text(
                                tr('Te llevamos al lugar correcto desde el primer paso. Si entrás como talento, te guiamos para armar tu perfil y grabar tu video.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.45,
                                  color: _textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 30),
                            Expanded(
                              child: GridView.builder(
                                physics: const BouncingScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: isWide ? 2 : 1,
                                      crossAxisSpacing: 16,
                                      mainAxisSpacing: 16,
                                      mainAxisExtent: isWide ? 214 : 188,
                                    ),
                                itemCount: cards.length,
                                itemBuilder: (context, index) {
                                  final card = cards[index];
                                  return _RoleCard(
                                    data: card,
                                    isSelected: _selectedRole == card.role,
                                    onTap: () => _selectRole(card.role),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              tr('Continuar con'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF9CA3AF),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              children: [
                                _AuthCta(
                                  label: tr('Email'),
                                  icon: CupertinoIcons.mail_solid,
                                ),
                                _AuthCta(
                                  label: 'Google',
                                  icon: CupertinoIcons.globe,
                                ),
                                _AuthCta(
                                  label: 'Apple',
                                  icon: CupertinoIcons.device_laptop,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              tr('Al continuar aceptás nuestros Términos y la Política de privacidad.'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF9CA3AF),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCardData {
  final String title;
  final String subtitle;
  final String role;
  final IconData icon;
  final Color tint;
  final Color background;
  final String? badge;

  const _RoleCardData({
    required this.title,
    required this.subtitle,
    required this.role,
    required this.icon,
    required this.tint,
    required this.background,
    this.badge,
  });
}

class _RoleCard extends StatelessWidget {
  final _RoleCardData data;
  final bool isSelected;
  final VoidCallback onTap;

  const _RoleCard({
    required this.data,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: CupertinoColors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isSelected
                ? _RoleSelectionScreenState._accent
                : const Color(0xFFDDEBFB),
            width: isSelected ? 2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  (isSelected
                          ? _RoleSelectionScreenState._accent
                          : const Color(0xFF1F5ED9))
                      .withValues(alpha: isSelected ? 0.18 : 0.08),
              blurRadius: isSelected ? 28 : 22,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: data.background,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(data.icon, size: 32, color: data.tint),
                ),
                const Spacer(),
                if (data.badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5F5FD),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Premium',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F5ED9),
                      ),
                    ),
                  )
                else
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _RoleSelectionScreenState._accent
                          : const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isSelected
                            ? _RoleSelectionScreenState._accent
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    child: Icon(
                      CupertinoIcons.check_mark,
                      size: 15,
                      color: isSelected
                          ? CupertinoColors.white
                          : const Color(0xFFD1D5DB),
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              data.title,
              style: const TextStyle(
      fontFamily: 'Titulos',
                fontSize: 20.5,
                fontWeight: FontWeight.w400,
                color: _RoleSelectionScreenState._textPrimary,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              data.subtitle,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: _RoleSelectionScreenState._textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  isSelected ? tr('Entrar ahora') : tr('Seleccionar'),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? _RoleSelectionScreenState._accent
                        : const Color(0xFF111827),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  CupertinoIcons.arrow_right,
                  size: 16,
                  color: isSelected
                      ? _RoleSelectionScreenState._accent
                      : const Color(0xFF111827),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandLockup extends StatelessWidget {
  const _BrandLockup();

  @override
  Widget build(BuildContext context) => const MployaLogo(alto: 52);
}

class _AuthCta extends StatelessWidget {
  final String label;
  final IconData icon;

  const _AuthCta({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: CupertinoColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: const Color(0x14000000).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF111827)),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111827),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
