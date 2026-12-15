import '../../services/cerrar_sesion.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../ds/adaptive_sheet.dart';

import '../../navigation/main_navigation.dart'
    show
        requestEmpresaTabNotifier,
        unreadNotificationsNotifier;
import '../../screens/empresa/empresa_mapa_screen.dart';
import '../../screens/settings_screen.dart';
import '../ds/mploya_ds.dart';
import '../../l10n/tr.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// ENCABEZADO DE EMPRESA · campanita + "Tu empresa"  (navegación nueva, nov 2026)
///
/// Va arriba a la derecha en todas las pantallas de gestión de Empresa
/// (Vacantes, Pipeline, Mensajes). Le da un lugar fijo a lo que antes sólo se
/// alcanzaba desde la hoja "Accesos" del botón +:
///   · campanita → Alertas (con puntito si hay sin leer);
///   · logo "Tu empresa" → perfil y cultura, panel, herramientas, mapa,
///     ajustes y "Cambiar experiencia" (que pide confirmación).
///
/// Los índices son los del `IndexedStack` de `main_navigation.dart`:
///   2 Mapa · 3 Alertas · 4 Perfil empresa · 7 Panel · 8 Herramientas.
/// ─────────────────────────────────────────────────────────────────────────────

const int _kAlertas = 3;
const int _kPerfil = 4;
const int _kPanel = 7;
const int _kHerramientas = 8;

class EmpresaHeaderActions extends StatelessWidget with MpAccionDeCuenta {
  const EmpresaHeaderActions({super.key});

  @override
  Widget build(BuildContext context) {
    // Sobre el encabezado azul (15/12/2026): campanita translúcida y "Tu
    // empresa" amarillo sin borde.
    final azul = MpSobreAzul.de(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: unreadNotificationsNotifier,
          builder: (context, unread, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              Semantics(
                button: true,
                label: tr('Alertas'),
                child: GestureDetector(
                  onTap: () => requestEmpresaTabNotifier.value = _kAlertas,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: azul ? 38 : 40,
                    height: azul ? 38 : 40,
                    decoration: azul
                        ? mpBotonAzulDeco()
                        : BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: const Color(0xFF0E1A3D), width: 1.5),
                          ),
                    child: Icon(CupertinoIcons.bell,
                        size: azul ? 18 : 17,
                        color: azul
                            ? const Color(0xFFFFFFFF)
                            : const Color(0xFF0E1A3D)),
                  ),
                ),
              ),
              if (unread > 0)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: azul ? MpTokens.gold : const Color(0xFFF26B3A),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: azul ? MpTokens.navy : const Color(0xFFFFFFFF),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: MpTokens.space8),
        GestureDetector(
          onTap: () => showEmpresaHub(context),
          behavior: HitTestBehavior.opaque,
          // "Tu empresa" (boceto 48): cuadrado amarillo con borde tinta.
          child: Semantics(
            button: true,
            label: tr('Tu empresa'),
            child: Container(
              width: azul ? 38 : 40,
              height: azul ? 38 : 40,
              decoration: azul
                  ? mpBotonAzulDeco(principal: true)
                  : BoxDecoration(
                      color: const Color(0xFFFFC531),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: const Color(0xFF0E1A3D), width: 1.5),
                    ),
              child: const Icon(
                CupertinoIcons.building_2_fill,
                size: 18,
                color: Color(0xFF0E1A3D),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hoja "Tu empresa": reemplaza a la vieja hoja "Accesos Empresa".
Future<void> showEmpresaHub(BuildContext context) {
  return showCupertinoModalPopup<void>(
    context: context,
    builder: (sheetContext) => const _EmpresaHubSheet(),
  );
}

class _EmpresaHubSheet extends StatelessWidget {
  const _EmpresaHubSheet();

  void _goTab(BuildContext context, int index) {
    Navigator.of(context).pop();
    requestEmpresaTabNotifier.value = index;
  }

  void _push(BuildContext context, Widget screen) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(CupertinoPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: Container(
        decoration: const BoxDecoration(
          color: MpTokens.lightBg,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MpTokens.radiusXXL),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          MpTokens.screenPadding,
          MpTokens.space12,
          MpTokens.screenPadding,
          MpTokens.space16 + bottom,
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MpTokens.lightBorderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: MpTokens.space16),
              Text(
                tr('Tu empresa'),
                style: MpTokens.h2.copyWith(color: MpTokens.lightText),
              ),
              const SizedBox(height: MpTokens.space4),
              Text(
                tr('Tu perfil, tus números y las herramientas, en un solo lugar.'),
                style: MpTokens.body.copyWith(
                  color: MpTokens.lightTextSecondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: MpTokens.space16),
              _grupo([
                _HubRow(
                  icon: CupertinoIcons.building_2_fill,
                  title: tr('Perfil y cultura'),
                  subtitle: tr('Cómo te ven los candidatos'),
                  onTap: () => _goTab(context, _kPerfil),
                ),
                _HubRow(
                  icon: CupertinoIcons.chart_bar_alt_fill,
                  // Es la pestaña Resumen de Candidatos (1/12/2026).
                  title: tr('Resumen'),
                  subtitle: tr('Tu proceso de contratación, en números'),
                  onTap: () => _goTab(context, _kPanel),
                ),
                _HubRow(
                  icon: CupertinoIcons.square_grid_2x2_fill,
                  title: tr('Herramientas'),
                  subtitle: tr('Match IA, plantillas y más'),
                  onTap: () => _goTab(context, _kHerramientas),
                ),
                _HubRow(
                  icon: CupertinoIcons.placemark_fill,
                  title: tr('Mapa de candidatos'),
                  subtitle: tr('Talento cerca de tu oficina'),
                  onTap: () => _push(context, const EmpresaMapaScreen()),
                ),
              ]),
              const SizedBox(height: MpTokens.space12),
              _grupo([
                _HubRow(
                  icon: CupertinoIcons.gear_alt_fill,
                  title: tr('Cuenta y seguridad'),
                  subtitle: tr('Cuenta, notificaciones y privacidad'),
                  onTap: () => _push(context, const SettingsScreen()),
                ),
              ]),
              const SizedBox(height: MpTokens.space16),
              const BotonCerrarSesion(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grupo(List<Widget> filas) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(MpTokens.radiusLG),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        children: [
          for (var i = 0; i < filas.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.only(left: 64),
                child: SizedBox(
                  height: 1,
                  child: ColoredBox(color: MpTokens.lightBorder),
                ),
              ),
            filas[i],
          ],
        ],
      ),
    );
  }
}

class _HubRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool muted;

  const _HubRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = muted ? MpTokens.lightTextSecondary : MpTokens.primary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MpTokens.space12,
          vertical: MpTokens.space12,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: Icon(icon, size: 19, color: tint),
            ),
            const SizedBox(width: MpTokens.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: MpTokens.bodyStrong.copyWith(
                      color: MpTokens.lightText,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.caption.copyWith(
                      color: MpTokens.lightTextSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              CupertinoIcons.chevron_right,
              size: 15,
              color: MpTokens.lightTextTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
