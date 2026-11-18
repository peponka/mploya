import 'package:flutter/cupertino.dart';

import '../l10n/tr.dart';
import '../theme/mploya_tokens.dart';

/// Hoja para elegir idioma: Automático (idioma del teléfono) o uno fijo.
/// Al elegir, la app se reconstruye con los textos nuevos.
Future<void> showLanguageSheet(BuildContext context) {
  final current = languagePreference.value;
  CupertinoActionSheetAction option(String value, String label,
      {String? detail}) {
    final selected = current == value;
    return CupertinoActionSheetAction(
      onPressed: () {
        Navigator.pop(context);
        if (!selected) setLanguagePreference(value);
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              detail == null ? label : '$label · $detail',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (selected) ...[
            const SizedBox(width: 8),
            const Icon(CupertinoIcons.checkmark_alt, size: 18),
          ],
        ],
      ),
    );
  }

  return showCupertinoModalPopup<void>(
    context: context,
    builder: (ctx) => CupertinoActionSheet(
      title: Text(tr('Idioma')),
      message: Text(
        tr('Cambia los textos de la app. Los videos, vacantes y mensajes quedan como los escribió cada persona.'),
      ),
      actions: [
        option(
          'auto',
          tr('Automático'),
          detail: kLanguageNames[deviceLanguage()],
        ),
        for (final code in kAppLanguages) option(code, kLanguageNames[code]!),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(ctx),
        child: Text(tr('Cancelar')),
      ),
    ),
  );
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
                  fontFamily: 'DM Sans',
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
