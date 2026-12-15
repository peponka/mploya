import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/widgets/inicio/inicio_movil.dart';

/// Primera pantalla del celular: entra sin desbordes en teléfonos chicos y
/// grandes, marca la opción tocada y "Entrá" abre el inicio de sesión.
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
      child: InicioMovil(
        rolElegido: rol,
        onElegir: onElegir ?? (_) {},
        textoContinuar: rol == 'freelancer' ? 'Continuar como freelancer' : 'Continuar como candidato',
        onContinuar: onContinuar ?? () {},
        onEntrar: onEntrar ?? () {},
      ),
    ),
  );
}

void main() {
  setUpAll(_cargarLetra);

  for (final tam in const [Size(320, 568), Size(360, 760), Size(390, 844), Size(430, 932)]) {
    testWidgets('sin desbordes en ${tam.width.toInt()}×${tam.height.toInt()}', (t) async {
      t.view.physicalSize = tam * 3;
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(rol: 'candidato'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Busco trabajo'), findsOneWidget);
      expect(find.text('Soy freelancer'), findsOneWidget);
    });
  }

  testWidgets('tocar una opción la elige y Entrá abre el inicio de sesión', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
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
    await t.ensureVisible(find.text('Soy freelancer'));
    await t.pumpAndSettle();
    await t.tap(find.text('Soy freelancer'));
    expect(elegido, 'freelancer');
    await t.ensureVisible(find.textContaining('Entrá'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Entrá'));
    expect(entro, isTrue);
    await t.ensureVisible(find.text('Continuar como candidato'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continuar como candidato'));
    expect(siguio, isTrue);
  });
}
