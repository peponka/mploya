import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../screens/headhunter/headhunter_plan_screen.dart'
    show HeadhunterPlanScreen;
import '../../screens/headhunter/headhunter_settings_screen.dart';
import '../../services/cerrar_sesion.dart';
import '../candidato/cand_pagina.dart' show cpInk;

/// Menú de la cuenta del headhunter (navegación nueva, 1/12/2026).
///
/// La barra quedó con lo que se usa todos los días (Inicio, Búsquedas,
/// Talento, Mensajes). Lo secundario vive acá, junto, en un solo lugar:
/// perfil, alertas, herramientas, plan, cuenta y cerrar sesión.
Future<void> mostrarMenuCuentaHeadhunter(BuildContext context) {
  void irATab(int i) => requestEmpresaTabNotifier.value = i;
  void abrir(Widget w) => Navigator.of(context)
      .push(CupertinoPageRoute<void>(builder: (_) => w));

  return showCupertinoModalPopup<void>(
    context: context,
    builder: (ctx) => CupertinoActionSheet(
      title: Text(tr('Tu cuenta')),
      actions: [
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.pop(ctx);
            irATab(9);
          },
          child: Text(tr('Mi perfil')),
        ),
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.pop(ctx);
            irATab(3);
          },
          child: Text(tr('Alertas')),
        ),
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.pop(ctx);
            irATab(8);
          },
          child: Text(tr('Herramientas')),
        ),
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.pop(ctx);
            abrir(const HeadhunterPlanScreen());
          },
          child: Text(tr('Plan Headhunter')),
        ),
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.pop(ctx);
            abrir(const HeadhunterSettingsScreen());
          },
          child: Text(tr('Cuenta y seguridad')),
        ),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () {
            Navigator.pop(ctx);
            confirmarCerrarSesion(context);
          },
          child: Text(tr('Cerrar sesión')),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(ctx),
        child: Text(tr('Cancelar')),
      ),
    ),
  );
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
