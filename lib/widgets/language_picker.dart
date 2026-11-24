import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'ds/adaptive_sheet.dart';

import '../l10n/tr.dart';
import '../theme/mploya_tokens.dart';

/// Elegir idioma: Automático (idioma del dispositivo) o uno fijo.
/// En la compu es un menú flotante junto al botón; en el celular, la hoja de
/// iOS. Al elegir, la app se reconstruye con los textos nuevos.
Future<void> showLanguageSheet(BuildContext context) async {
  final current = languagePreference.value;
  final choice = await showMpMenu<String>(
    context,
    title: tr('Idioma'),
    message: tr('Cambia los textos de la app. Los videos, vacantes y mensajes quedan como los escribió cada persona.'),
    cancelLabel: tr('Cancelar'),
    items: [
      MpMenuItem(
        value: 'auto',
        label: tr('Automático'),
        detail: kLanguageNames[deviceLanguage()],
        selected: current == 'auto',
      ),
      for (final code in kAppLanguages)
        MpMenuItem(
          value: code,
          label: kLanguageNames[code]!,
          selected: current == code,
        ),
    ],
  );
  if (choice != null && choice != current) setLanguagePreference(choice);
}

/// Pastilla chica con el globo y el idioma en uso ("ES ▾"), para las
/// pantallas de entrada donde todavía no hay sesión ni Ajustes.
class LanguagePill extends StatelessWidget {
  final bool onDark;

  const LanguagePill({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final fg = onDark ? const Color(0xFFFFFFFF) : MpTokens.ink;
    final border = onDark ? const Color(0x59FFFFFF) : MpTokens.lightBorderStrong;
    return Semantics(
      button: true,
      label: tr('Cambiar idioma'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showLanguageSheet(context),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.globe, size: 16, color: fg),
              const SizedBox(width: 5),
              Text(
                appLanguage.value.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
              const SizedBox(width: 2),
              Icon(CupertinoIcons.chevron_down, size: 12, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
