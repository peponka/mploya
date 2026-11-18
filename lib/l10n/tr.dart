// ════════════════════════════════════════════════════════════════════════════
// Idiomas de la app (nov 2026): español, português e English.
// ════════════════════════════════════════════════════════════════════════════
//
// Cómo funciona:
//   * El texto en español ES la clave: `tr('Busco trabajo')`. Si falta una
//     traducción, se muestra el español — nunca una clave rara ni un vacío.
//   * Las traducciones viven en `translations_en.dart` y `translations_pt.dart`
//     (mapas español → idioma).
//   * Textos con datos: `tr('{n} de {total} secciones', {'n': 4, 'total': 6})`.
//   * La preferencia se guarda en SharedPreferences ('mploya_lang'):
//     'auto' (idioma del teléfono / navegador), 'es', 'pt' o 'en'.
//   * Al cambiar de idioma, la raíz de la app se reconstruye entera
//     (ver `MployaApp` en main.dart), así que no hace falta que cada pantalla
//     escuche el cambio.
//
// Los datos que escribe cada persona (vacantes, perfiles, mensajes) no se
// traducen: sólo los textos propios de la app.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations_en.dart';
import 'translations_pt.dart';

/// Idiomas que la app sabe mostrar.
const List<String> kAppLanguages = ['es', 'pt', 'en'];

/// Nombre de cada idioma en su propio idioma (para el selector).
const Map<String, String> kLanguageNames = {
  'es': 'Español',
  'pt': 'Português',
  'en': 'English',
};

const String _prefsKey = 'mploya_lang';

/// Preferencia elegida: 'auto', 'es', 'pt' o 'en'.
final ValueNotifier<String> languagePreference = ValueNotifier<String>('auto');

/// Idioma efectivo en uso: 'es', 'pt' o 'en'.
final ValueNotifier<String> appLanguage = ValueNotifier<String>('es');

/// Idioma del teléfono o navegador, llevado a uno de los tres soportados.
/// Cualquier otro idioma abre en inglés.
String deviceLanguage() {
  final code = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
  if (kAppLanguages.contains(code)) return code;
  return 'en';
}

String _resolve(String pref) =>
    kAppLanguages.contains(pref) ? pref : deviceLanguage();

/// Se llama una vez al arrancar, antes de `runApp`.
void initLanguage(SharedPreferences prefs) {
  final saved = prefs.getString(_prefsKey) ?? 'auto';
  languagePreference.value = saved;
  appLanguage.value = _resolve(saved);
  // Si la persona está en automático y cambia el idioma del teléfono con la
  // app abierta, se acompaña el cambio.
  PlatformDispatcher.instance.onLocaleChanged = () {
    if (languagePreference.value == 'auto') {
      appLanguage.value = deviceLanguage();
    }
  };
}

/// Cambia el idioma y lo recuerda. `pref` = 'auto', 'es', 'pt' o 'en'.
Future<void> setLanguagePreference(String pref) async {
  languagePreference.value = pref;
  appLanguage.value = _resolve(pref);
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, pref);
  } catch (e) {
    debugPrint('No se pudo guardar el idioma: $e');
  }
}

/// Traduce un texto de la app. `es` es el texto en español; `args`
/// reemplaza `{nombre}` por su valor.
String tr(String es, [Map<String, Object?>? args]) {
  String out;
  switch (appLanguage.value) {
    case 'en':
      out = translationsEn[es] ?? es;
      break;
    case 'pt':
      out = translationsPt[es] ?? es;
      break;
    default:
      out = es;
  }
  if (args != null) {
    args.forEach((k, v) => out = out.replaceAll('{$k}', '${v ?? ''}'));
  }
  return out;
}

/// "Hace 3 días" → "3 days ago" / "Há 3 dias". `one` y `other` son la unidad
/// en español, en singular y plural.
String trAgo(num n, String one, String other) =>
    tr('Hace {1} {2}', {'1': n, '2': tr(n == 1 ? one : other)});

/// "18 de noviembre" → "November 18" / "18 de novembro". `mes` va en español.
String trDayMonth(int day, String mes) =>
    tr('{1} de {2}', {'1': day, '2': tr(mes)});
