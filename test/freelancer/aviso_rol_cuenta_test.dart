import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/theme/app_theme.dart';
import 'package:mploya/widgets/aviso_rol_cuenta.dart';

/// Empresa que toca "Soy freelancer" (15/12/2026, Pedro eligió "otro mail"):
/// su cuenta queda como está y puede entrar con otra cuenta de Google.
Future<RespuestaAvisoRol?> _abrir(WidgetTester t,
    {required bool conGoogle, required String tocar}) async {
  RespuestaAvisoRol? r;
  await t.pumpWidget(CupertinoApp(
    home: Builder(
      builder: (c) => CupertinoButton(
        child: const Text('Abrir'),
        onPressed: () async => r = await mostrarAvisoRolDeLaCuenta(c,
            rolCuenta: 'empresa', elegido: 'freelancer', conGoogle: conGoogle),
      ),
    ),
  ));
  await t.tap(find.text('Abrir'));
  await t.pumpAndSettle();
  expect(find.text('Este mail ya es de una cuenta de empresa'), findsOneWidget);
  expect(find.textContaining('como freelancer'), findsOneWidget);
  expect(find.text('Seguir como empresa'), findsOneWidget);
  await t.tap(find.text(tocar));
  await t.pumpAndSettle();
  return r;
}

void main() {
  testWidgets('con Google ofrece entrar con otra cuenta de Google', (t) async {
    final r = await _abrir(t,
        conGoogle: true, tocar: 'Entrar con otra cuenta de Google');
    expect(r, RespuestaAvisoRol.otraCuenta);
  });

  testWidgets('con mail ofrece usar otro mail', (t) async {
    final r = await _abrir(t, conGoogle: false, tocar: 'Usar otro mail');
    expect(r, RespuestaAvisoRol.otraCuenta);
  });

  testWidgets('puede seguir como empresa sin cambiar nada', (t) async {
    final r = await _abrir(t, conGoogle: true, tocar: 'Seguir como empresa');
    expect(r, RespuestaAvisoRol.seguir);
  });

  testWidgets('captura del aviso', (t) async {
    await t.runAsync(() async {
      // El aviso usa la letra del sistema; en la captura va la de la app.
      for (final familia in [
        'Plus Jakarta Sans',
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF UI Text',
        '.SF UI Display',
        '.SF Pro Text',
      ]) {
        final f = FontLoader(familia);
        for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          final b = File('assets/fonts/plus_jakarta_sans/PlusJakartaSans-$w.ttf')
              .readAsBytesSync();
          f.addFont(Future.value(ByteData.view(b.buffer)));
        }
        await f.load();
      }
    });
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: CupertinoApp(
        debugShowCheckedModeBanner: false,
        theme: NexTheme.lightTheme,
        home: Builder(
          builder: (c) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                child: const Text('Abrir'),
                onPressed: () => mostrarAvisoRolDeLaCuenta(c,
                    rolCuenta: 'empresa',
                    elegido: 'freelancer',
                    conGoogle: true),
              ),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 2);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      final out = File('/home/claude/shots/freelancer/movil_aviso_otra_cuenta.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes!.buffer.asUint8List());
      img.dispose();
    });
  });
}
