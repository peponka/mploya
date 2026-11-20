import 'package:flutter/cupertino.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../../l10n/tr.dart';
import '../../widgets/language_picker.dart';

/// Shell de Empresa: barra inferior en móvil, barra lateral oscura en ancho.
///
/// Móvil, medido en `dashboard empresa.png` y `video pantalla completa
/// candidato.png`:
///     Talento · Vacantes · (+ Publicar) · Pipeline · Mensajes (nov 2026)
///
/// Ancho, medido en `analytics de vacantes.png` y `busqueda global de
/// talento.png`: barra lateral oscura fija con la marca arriba, los destinos en
/// el medio y el usuario abajo.
///
/// Los índices son los del `IndexedStack` de `main_navigation.dart`; el shell
/// sólo traduce entre las ranuras del diseño y esos índices, así que no cambia
/// la navegación real de la app.
class EmpresaShell extends StatelessWidget {
  /// Índice global activo.
  final int currentIndex;

  /// Navega a un índice global.
  final ValueChanged<int> onTap;

  /// Acción del botón central (+).
  final VoidCallback onPrimaryAction;

  final Widget body;
  final int unreadMessages;
  final String companyName;

  /// El contenedor visual es compartido por las tres experiencias. Empresa
  /// conserva estos valores por defecto para no alterar sus pantallas.
  final MpRole role;
  final List<int> bottomSlots;
  final String? centerLabel;

  /// Ancla para el coach mark del botón central (ver `MpBottomNav`).
  final GlobalKey? centerButtonKey;

  /// Los reels se muestran hasta el borde inferior, con la navegación por
  /// encima. Las pantallas de gestión conservan la barra fuera del contenido.
  final bool overlayNavigation;

  const EmpresaShell({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onPrimaryAction,
    required this.body,
    this.unreadMessages = 0,
    this.companyName = '',
    this.role = MpRole.empresa,
    this.bottomSlots = _bottomSlots,
    this.centerLabel,
    this.centerButtonKey,
    this.overlayNavigation = false,
  });

  /// Ranuras de la barra inferior → índice global.
  /// Vacantes (6) reemplaza a Herramientas (8) — ver mp_roles.dart.
  static const _bottomSlots = <int>[0, 6, 1, 5];

  /// Destinos de la barra lateral → índice global.
  ///
  /// Deliberadamente corta: es la MISMA experiencia que en móvil más los dos
  /// destinos que el dashboard enlaza, no un menú de administración. Perfil de
  /// empresa vive en el pie y Notificaciones en la campana del encabezado.
  /// Mismo orden que la barra móvil (nov 2026) y después lo que en móvil vive
  /// en "Tu empresa".
  static const _sidebarSlots = <int>[0, 6, 1, 5, 7, 2, 8];

  static List<MpSidebarItem> get _sidebarItems => <MpSidebarItem>[
    MpSidebarItem(icon: CupertinoIcons.play_rectangle, label: tr('Talento')),
    MpSidebarItem(icon: CupertinoIcons.briefcase, label: tr('Vacantes')),
    MpSidebarItem(icon: CupertinoIcons.person_2, label: tr('Candidatos')),
    MpSidebarItem(icon: CupertinoIcons.chat_bubble_2, label: tr('Mensajes')),
    MpSidebarItem(icon: CupertinoIcons.chart_bar, label: tr('Panel')),
    MpSidebarItem(icon: CupertinoIcons.placemark, label: tr('Mapa')),
    MpSidebarItem(icon: CupertinoIcons.square_grid_2x2, label: tr('Herramientas')),
  ];

  @override
  Widget build(BuildContext context) {
    return mpIsWide(context) ? _wide(context) : _narrow(context);
  }

  // ── Móvil ─────────────────────────────────────────────────────────────────

  Widget _narrow(BuildContext context) {
    final selected = bottomSlots.indexOf(currentIndex);
    final nav = MpBottomNav(
      items: role.navItems(unreadMessages: unreadMessages),
      currentIndex: selected,
      onTap: (slot) => onTap(bottomSlots[slot]),
      onCenterTap: onPrimaryAction,
      centerLabel: centerLabel ?? role.centerLabel,
      centerButtonKey: centerButtonKey,
    );

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: overlayNavigation
            ? Stack(
                children: [
                  Positioned.fill(child: body),
                  Align(alignment: Alignment.bottomCenter, child: nav),
                ],
              )
            : Column(
                children: [
                  Expanded(child: body),
                  nav,
                ],
              ),
      ),
    );
  }

  // ── Ancho ─────────────────────────────────────────────────────────────────

  Widget _wide(BuildContext context) {
    final selected = _sidebarSlots.indexOf(currentIndex);

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: Row(
          children: [
            MpSidebar(
              items: [
                for (var i = 0; i < _sidebarItems.length; i++)
                  i == 3
                      ? MpSidebarItem(
                          icon: _sidebarItems[i].icon,
                          label: _sidebarItems[i].label,
                          badge: unreadMessages,
                        )
                      : _sidebarItems[i],
              ],
              currentIndex: selected,
              onTap: (slot) => onTap(_sidebarSlots[slot]),
              header: const _SidebarHeader(),
              footer: _SidebarFooter(
                companyName: companyName,
                onPrimaryAction: onPrimaryAction,
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(MpTokens.radiusXXL),
                ),
                child: ColoredBox(color: MpTokens.lightBg, child: body),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader();

  @override
  Widget build(BuildContext context) {
    return const MpWordmark(
      style: MpWordmarkStyle.product,
      fontSize: 24,
      onDark: true,
    );
  }
}

class _SidebarFooter extends StatelessWidget {
  final String companyName;
  final VoidCallback onPrimaryAction;

  const _SidebarFooter({
    required this.companyName,
    required this.onPrimaryAction,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MpButton(
          label: tr('Publicar vacante'),
          icon: CupertinoIcons.add,
          expand: true,
          onPressed: onPrimaryAction,
        ),
        const SizedBox(height: MpTokens.space16),
        Row(
          children: [
            MpCompanyLogo(
              name: companyName.isEmpty ? 'Empresa' : companyName,
              color: MpTokens.primary,
              size: 34,
            ),
            const SizedBox(width: MpTokens.space8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    companyName.isEmpty ? tr('Tu empresa') : companyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.label.copyWith(color: MpTokens.darkText),
                  ),
                  Text(
                    tr('Empresa'),
                    style: MpTokens.micro.copyWith(
                      color: MpTokens.darkTextSecondary,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: MpTokens.space12),
        const Align(
          alignment: Alignment.centerLeft,
          child: LanguagePill(onDark: true),
        ),
      ],
    );
  }
}
