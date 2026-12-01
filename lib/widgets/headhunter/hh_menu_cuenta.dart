import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../screens/headhunter/headhunter_plan_screen.dart'
    show HeadhunterPlanScreen;
import '../../screens/headhunter/headhunter_settings_screen.dart';
import '../../services/cerrar_sesion.dart';
import '../candidato/cand_pagina.dart' show cpInk;
import '../ds/adaptive_sheet.dart' show showMpMenu, MpMenuItem;

/// Menú de la cuenta del headhunter (navegación nueva, 1/12/2026).
///
/// La barra quedó con lo que se usa todos los días (Inicio, Búsquedas,
/// Talento, Mensajes). Lo secundario vive acá, junto, en un solo lugar:
/// perfil, alertas, herramientas, plan, cuenta y cerrar sesión.
Future<void> mostrarMenuCuentaHeadhunter(BuildContext context) async {
  // showMpMenu: en la compu es un menú desplegable junto al botón; en el
  // celular, una hoja desde abajo (1/12/2026).
  final elegido = await showMpMenu<String>(
    context,
    title: tr('Tu cuenta'),
    cancelLabel: tr('Cancelar'),
    items: [
      MpMenuItem(label: tr('Mi perfil'), value: 'perfil',
          icon: CupertinoIcons.person_crop_circle),
      MpMenuItem(label: tr('Alertas'), value: 'alertas',
          icon: CupertinoIcons.bell),
      MpMenuItem(label: tr('Herramientas'), value: 'herramientas',
          icon: CupertinoIcons.square_grid_2x2),
      MpMenuItem(label: tr('Plan Headhunter'), value: 'plan',
          icon: CupertinoIcons.star),
      MpMenuItem(label: tr('Cuenta y seguridad'), value: 'cuenta',
          icon: CupertinoIcons.gear),
      MpMenuItem(label: tr('Cerrar sesión'), value: 'salir',
          icon: CupertinoIcons.square_arrow_right, destructive: true),
    ],
  );
  if (elegido == null || !context.mounted) return;
  void abrir(Widget w) => Navigator.of(context)
      .push(CupertinoPageRoute<void>(builder: (_) => w));
  switch (elegido) {
    case 'perfil':
      requestEmpresaTabNotifier.value = 9;
    case 'alertas':
      requestEmpresaTabNotifier.value = 3;
    case 'herramientas':
      requestEmpresaTabNotifier.value = 8;
    case 'plan':
      abrir(const HeadhunterPlanScreen());
    case 'cuenta':
      abrir(const HeadhunterSettingsScreen());
    case 'salir':
      await confirmarCerrarSesion(context);
  }
}

/// Botón redondo que abre el menú de la cuenta.
class BotonCuentaHeadhunter extends StatelessWidget {
  const BotonCuentaHeadhunter({super.key, this.tam = 40, this.claro = false});

  final double tam;

  /// Sobre video (feed): blanco translúcido.
  final bool claro;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Tu cuenta'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => mostrarMenuCuentaHeadhunter(context),
          child: Container(
            width: tam,
            height: tam,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: claro ? const Color(0x33FFFFFF) : const Color(0xFFFFFFFF),
              shape: BoxShape.circle,
              border: Border.all(
                  color: claro ? const Color(0x66FFFFFF) : cpInk, width: 1.5),
            ),
            child: Icon(CupertinoIcons.person_fill,
                size: tam * 0.45,
                color: claro ? const Color(0xFFFFFFFF) : cpInk),
          ),
        ),
      ),
    );
  }
}
