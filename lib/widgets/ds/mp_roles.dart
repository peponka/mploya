import 'package:flutter/cupertino.dart';

import '../../theme/mploya_tokens.dart';
import 'mp_nav.dart';
import 'mp_surface.dart';
import '../../l10n/tr.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// PATRONES POR ROL
///
/// Leído de los 87 PNG: los tres roles comparten tokens y componentes, y se
/// diferencian en tres cosas concretas. Nada más. Codificarlas acá evita que
/// cada pantalla vuelva a inventarlas.
///
///   1. SUPERFICIE POR DEFECTO
///      Candidato  → mezcla: oscura en consumo de video (feed, historias,
///                   notificaciones, llamada), clara en gestión (perfil,
///                   postulaciones, formularios).
///      Empresa    → clara siempre.
///      Headhunter → clara siempre.
///
///   2. BARRA INFERIOR (siempre 4 pestañas + acción central)
///      Candidato  Inicio · Explorar · (+) · Mensajes · Perfil
///      Empresa    Talento · Vacantes · (+) · Candidatos · Mensajes
///      Headhunter Dashboard · Clientes · (+) · Búsquedas · Talent Pool
///
///   3. COLOR DE CATEGORÍA del rol, usado en la selección de rol y en avatares
///      o etiquetas que distinguen de quién es una tarjeta.
///
/// El color de ACCIÓN es violeta en los tres. El naranja es solo de la
/// superficie de entrada.
/// ─────────────────────────────────────────────────────────────────────────────

enum MpRole { candidato, confidencial, empresa, headhunter }

extension MpRolePattern on MpRole {
  /// Etiqueta tal como aparece en la pantalla de bienvenida.
  String get title => switch (this) {
    MpRole.candidato => tr('Busco trabajo'),
    MpRole.confidencial => tr('Busco trabajo en privado'),
    MpRole.empresa => tr('Busco talento'),
    MpRole.headhunter => tr('Soy headhunter'),
  };

  String get tagline => switch (this) {
    MpRole.candidato => tr('Busco oportunidades'),
    MpRole.confidencial => tr('Exploro en privado'),
    MpRole.empresa => tr('Publico vacantes'),
    MpRole.headhunter => tr('Busco talento'),
  };

  IconData get icon => switch (this) {
    MpRole.candidato => CupertinoIcons.person_fill,
    MpRole.confidencial => CupertinoIcons.eye_slash_fill,
    MpRole.empresa => CupertinoIcons.building_2_fill,
    MpRole.headhunter => CupertinoIcons.briefcase_fill,
  };

  /// Color del círculo de la tarjeta de rol. Medidos en
  /// `01_Bienvenida_SeleccionRol.png`.
  Color get color => switch (this) {
    MpRole.candidato => MpTokens.catOrange,
    MpRole.confidencial => MpTokens.catIndigo,
    MpRole.empresa => MpTokens.catGreen,
    MpRole.headhunter => MpTokens.catPurple,
  };

  /// Superficie de las pantallas de gestión de este rol.
  MpSurfaceKind get surface => MpSurfaceKind.light;

  /// Las 4 pestañas de la barra inferior. La acción central va aparte.
  List<MpNavItem> navItems({int unreadMessages = 0}) => switch (this) {
    MpRole.candidato || MpRole.confidencial => [
      MpNavItem(icon: CupertinoIcons.house_fill, label: tr('Inicio')),
      MpNavItem(icon: CupertinoIcons.briefcase_fill, label: tr('Vacantes')),
      MpNavItem(
        icon: CupertinoIcons.chat_bubble_2_fill,
        label: tr('Mensajes'),
        badge: unreadMessages,
      ),
      MpNavItem(
        icon: CupertinoIcons.square_grid_2x2,
        label: tr('Herramientas'),
      ),
    ],
    // Navegación nueva (nov 2026), igual que mploya.ai:
    // Talento · Vacantes · (+ Publicar) · Candidatos · Mensajes. El perfil de
    // empresa, el panel, Herramientas, Alertas y el Mapa viven en el logo
    // "Tu empresa" de los encabezados.
    MpRole.empresa => [
      MpNavItem(icon: CupertinoIcons.play_rectangle, label: tr('Talento')),
      MpNavItem(icon: CupertinoIcons.briefcase, label: tr('Vacantes')),
      MpNavItem(icon: CupertinoIcons.person_2, label: tr('Candidatos')),
      MpNavItem(
        icon: CupertinoIcons.chat_bubble_2,
        label: tr('Mensajes'),
        badge: unreadMessages,
      ),
    ],
    // Navegación nueva (1/12/2026): Inicio · Búsquedas · (+ Publicar) ·
    // Talento · Mensajes, igual que en la compu. Lo demás, en el menú de la
    // cuenta.
    MpRole.headhunter => [
      MpNavItem(icon: CupertinoIcons.play_rectangle, label: tr('Inicio')),
      MpNavItem(icon: CupertinoIcons.briefcase, label: tr('Búsquedas')),
      MpNavItem(icon: CupertinoIcons.person_3, label: tr('Talento')),
      MpNavItem(
        icon: CupertinoIcons.chat_bubble_2,
        label: tr('Mensajes'),
        badge: unreadMessages,
      ),
    ],
  };

  /// Etiqueta bajo el botón central. Antes iba sin texto en Empresa y
  /// Headhunter (medido en `dashboard empresa.png`), pero ese botón en la
  /// práctica abre el menú principal de esos roles, no solo "crear" — así
  /// que lleva etiqueta para no leerse como un simple botón de publicar.
  String? get centerLabel => switch (this) {
    MpRole.candidato || MpRole.confidencial => tr('Publicar'),
    // Empresa: el "+" crea (Publicar vacante), ya no abre un menú.
    MpRole.empresa => tr('Publicar'),
    MpRole.headhunter => tr('Publicar'),
  };
}
