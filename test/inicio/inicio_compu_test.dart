import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/widgets/inicio/inicio_movil.dart';

/// Primera pantalla en la compu: entra sin desbordes en anchos de 720 a 1920,
/// marca la opción tocada, Continuar sigue y "Entrá" abre el inicio de sesión.
Future<void> _cargarLetra() async {
  final loader = FontLoader('Plus Jakarta Sans');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/plus_jakarta_sans/PlusJakartaSans-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Widget _app({required String rol, ValueChanged<String>? onElegir, VoidCallback? onEntrar, VoidCallback? onContinuar}) {
  return CupertinoApp(
    debugShowCheckedModeBanner: false,
    home: CupertinoPageScaffold(
      child: InicioCompu(
        rolElegido: rol,
        onElegir: onElegir ?? (_) {},
        textoContinuar: rol == 'freelancer' ? 'Continuar como freelancer' : 'Continuar como candidato',
        onContinuar: onContinuar ?? () {},
        onEntrar: onEntrar ?? () {},
        legal: const Text('Al continuar, aceptás los Términos de uso'),
      ),
    ),
  );
}

void main() {
  setUpAll(_cargarLetra);

  for (final tam in const [Size(720, 800), Size(1024, 768), Size(1280, 720), Size(1440, 900), Size(1920, 1080)]) {
    testWidgets('sin desbordes en ${tam.width.toInt()}×${tam.height.toInt()}', (t) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(rol: 'freelancer'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('¿Cómo querés usar Mploya?'), findsOneWidget);
      expect(find.text('Soy freelancer'), findsOneWidget);
      expect(find.text('Vacantes en video'), findsOneWidget);
    });
  }

  testWidgets('tocar una opción la elige, Continuar sigue y Entrá abre el inicio de sesión', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? elegido;
    var entro = false;
    var siguio = false;
    await t.pumpWidget(_app(
      rol: 'candidato',
      onElegir: (r) => elegido = r,
      onEntrar: () => entro = true,
      onContinuar: () => siguio = true,
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Soy headhunter'));
    expect(elegido, 'headhunter');
    await t.tap(find.text('Continuar como candidato'));
    expect(siguio, isTrue);
    await t.tap(find.textContaining('Entrá'));
    expect(entro, isTrue);
  });
}
