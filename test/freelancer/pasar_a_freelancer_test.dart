import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mploya/screens/freelancer/freelancer_servicio_screen.dart';
import 'package:mploya/screens/freelancer/pasar_a_freelancer_screen.dart';
import 'package:mploya/services/freelancer_service.dart';
import 'package:mploya/theme/app_theme.dart';
import 'package:mploya/widgets/freelancer/ofrecer_servicios_card.dart';

/// Pasar de candidato a freelancer con la misma cuenta (15/12/2026).
///
/// Prueba el recorrido entero con una API falsa: qué cambia → qué hacés →
/// video nuevo (obligatorio) → primer servicio → "Ya sos freelancer". El rol
/// cambia recién al confirmar el servicio, y si deja a la mitad se borra el
/// video que subió.

const _videoViejo =
    'https://x.supabase.co/storage/v1/object/public/videos/pitches/u1_100.mp4';
const _videoNuevo =
    'https://x.supabase.co/storage/v1/object/public/videos/pitches/u1_200.mp4';

const _servicio = ServicioFreelancer(
  id: '',
  freelancerId: '',
  titulo: 'Logo y manual de marca',
  descripcion: 'Tres propuestas y dos rondas de cambios.',
  precioDesdeUsd: 150,
  diasEntrega: 7,
);

class _ApiFalsa extends PasoFreelancerApi {
  _ApiFalsa({this.perfilFalso, this.errorAlPasar, this.errorAlSubir});

  final Map<String, dynamic>? perfilFalso;
  ErrorPasoAFreelancer? errorAlPasar;
  final String? errorAlSubir;

  DatosPasoAFreelancer? pasado;
  String? errorMostrado;
  final limpiados = <String?>[];
  String? rolRecordado;
  var subidas = 0;
  var entro = false;

  @override
  Future<Map<String, dynamic>?> perfil() async => perfilFalso;

  @override
  Future<XFile?> grabar(BuildContext context) async => XFile('video.mp4');

  @override
  Future<XFile?> elegir() async => XFile('video.mp4');

  @override
  Future<String> subir(XFile file) async {
    subidas++;
    if (errorAlSubir != null) throw errorAlSubir!;
    return _videoNuevo;
  }

  @override
  Future<ErrorPasoAFreelancer?> pasar(DatosPasoAFreelancer d) async {
    pasado = d;
    return errorAlPasar;
  }

  @override
  Future<void> limpiarVideos(String? activo) async => limpiados.add(activo);

  @override
  Future<void> recordarRol(String rol) async => rolRecordado = rol;

  @override
  void verVideo(BuildContext context, String url) {}

  /// Como el paso 3 de verdad: abre una pantalla cuyo botón confirma.
  @override
  Future<bool> abrirServicio(
    BuildContext context,
    Future<String?> Function(ServicioFreelancer) alConfirmar,
  ) async {
    final r = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              child: const Text('Confirmar servicio'),
              onPressed: () async {
                errorMostrado = await alConfirmar(_servicio);
              },
            ),
          ),
        ),
      ),
    );
    return r == true;
  }

  @override
  void entrar(BuildContext context) => entro = true;
}

const _candidata = {
  'account_type': 'candidato',
  'headline': 'Diseñadora gráfica',
  'city': 'Asunción',
  'video_url': _videoViejo,
  'tags': ['Figma', 'diseño', 'Illustrator'],
};

Future<void> _fuentes() async {
  final jakarta = FontLoader('Plus Jakarta Sans');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final b = File('assets/fonts/plus_jakarta_sans/PlusJakartaSans-$w.ttf')
        .readAsBytesSync();
    jakarta.addFont(Future.value(ByteData.view(b.buffer)));
  }
  await jakarta.load();
  final titulos = FontLoader('Titulos');
  final tb = File('assets/fonts/plus_jakarta_sans/PlusJakartaSans-ExtraBold.ttf')
      .readAsBytesSync();
  titulos.addFont(Future.value(ByteData.view(tb.buffer)));
  await titulos.load();
  const iconos =
      '/root/.pub-cache/hosted/pub.dev/cupertino_icons-1.0.9/assets/CupertinoIcons.ttf';
  if (File(iconos).existsSync()) {
    final ib = File(iconos).readAsBytesSync();
    for (final f in ['CupertinoIcons', 'packages/cupertino_icons/CupertinoIcons']) {
      await (FontLoader(f)..addFont(Future.value(ByteData.view(ib.buffer))))
          .load();
    }
  }
  const emoji = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';
  if (File(emoji).existsSync()) {
    final eb = File(emoji).readAsBytesSync();
    await (FontLoader('Noto Color Emoji')
          ..addFont(Future.value(ByteData.view(eb.buffer))))
        .load();
  }
}

final _tema = NexTheme.lightTheme.copyWith(
  textTheme: NexTheme.lightTheme.textTheme.copyWith(
    textStyle: NexTheme.lightTheme.textTheme.textStyle
        .copyWith(fontFamilyFallback: const ['Noto Color Emoji']),
  ),
);

/// Monta la pantalla encima de otra, como cuando se abre desde Perfil.
Future<void> _montar(
  WidgetTester t,
  _ApiFalsa api, {
  Size tam = const Size(390, 844),
  GlobalKey? captura,
}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: captura,
      child: CupertinoApp(
        debugShowCheckedModeBanner: false,
        theme: _tema,
        home: Builder(
          builder: (c) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                child: const Text('Abrir'),
                onPressed: () => Navigator.of(c).push(CupertinoPageRoute(
                  builder: (_) => PasarAFreelancerScreen(api: api),
                )),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Abrir'));
  await t.pumpAndSettle();
}

Future<void> _tocar(WidgetTester t, String texto) async {
  final f = find.text(texto);
  // Las listas arman sólo lo que está cerca de la pantalla.
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  }
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
  await t.tap(f.first);
  await t.pumpAndSettle();
}

/// El campo vacío que muestra esta ayuda (sube al principio y lo busca).
Future<void> _escribir(WidgetTester t, String ayuda, String texto) async {
  final lista = find.byType(Scrollable).first;
  await t.drag(lista, const Offset(0, 4000));
  await t.pumpAndSettle();
  final campo = find.ancestor(
    of: find.textContaining(ayuda),
    matching: find.byType(CupertinoTextField),
  );
  if (campo.evaluate().isEmpty) {
    await t.scrollUntilVisible(campo, 200, scrollable: lista);
  }
  await t.enterText(campo, texto);
  await t.pumpAndSettle();
}

const _queHaceBien =
    'Diseño logos, redes y pantallas de apps para pymes. Entrego todo listo para imprimir.';

Future<void> _completarQueHace(WidgetTester t) async {
  await _escribir(t, 'Ej.: Diseño logos', _queHaceBien);
}

Future<void> _guardar(WidgetTester t, GlobalKey key, String nombre) async {
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('/home/claude/shots/freelancer/$nombre.png');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

void main() {
  setUpAll(_fuentes);

  testWidgets('recorrido entero: queda freelancer con rubros, video nuevo y servicio',
      (t) async {
    final api = _ApiFalsa(perfilFalso: _candidata);
    await _montar(t, api);

    expect(find.text('Ofrecé tus servicios como freelancer'), findsOneWidget);
    expect(find.text('Son 3 pasos'), findsOneWidget);
    await _tocar(t, 'Empezar');

    // Paso 1: la especialidad y la ciudad vienen del perfil; el rubro
    // "Diseño" se marca solo porque ya lo tenía en sus habilidades.
    expect(find.text('Contá qué hacés'), findsOneWidget);
    expect(find.text('1 de 3'), findsOneWidget);
    await _tocar(t, 'Seguir');
    expect(find.textContaining('al menos 40 letras'), findsOneWidget);
    await _completarQueHace(t);
    await _tocar(t, 'Marketing');
    await _tocar(t, 'Seguir');

    // Paso 2: sin video no hay botón para seguir.
    expect(find.text('Grabá tu video de freelancer'), findsOneWidget);
    expect(find.text('2 de 3'), findsOneWidget);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(find.text('Seguir'), findsNothing);
    await _tocar(t, 'Grabar ahora');
    expect(api.subidas, 1);
    expect(find.text('Video listo'), findsOneWidget);

    // Paso 3: hasta confirmar, no cambió nada.
    await _tocar(t, 'Seguir');
    expect(api.pasado, isNull);
    await _tocar(t, 'Confirmar servicio');

    expect(api.errorMostrado, isNull);
    final d = api.pasado!;
    expect(d.especialidad, 'Diseñadora gráfica');
    expect(d.queHace, _queHaceBien);
    expect(d.ciudad, 'Asunción');
    expect(d.videoUrl, _videoNuevo);
    // Rubros primero, después lo que ya tenía, sin repetir "diseño".
    expect(d.rubros, ['Diseño', 'Marketing', 'Figma', 'Illustrator']);
    expect(d.toParams()['p_service_price'], 150);
    expect(api.rolRecordado, 'freelancer');
    expect(api.limpiados, [_videoNuevo]);

    expect(find.text('Ya sos freelancer'), findsOneWidget);
    expect(find.text('Sumá tus trabajos anteriores'), findsOneWidget);
    await _tocar(t, 'Entrar como freelancer');
    expect(api.entro, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('no deja más de 3 rubros', (t) async {
    final api = _ApiFalsa(perfilFalso: _candidata);
    await _montar(t, api);
    await _tocar(t, 'Empezar');
    await _tocar(t, 'Marketing');
    await _tocar(t, 'Ventas');
    await _tocar(t, 'Datos');
    expect(find.text('Podés elegir hasta 3 rubros.'), findsOneWidget);
  });

  testWidgets('pide ciudad y especialidad cuando no hay en el perfil', (t) async {
    final api = _ApiFalsa(perfilFalso: const {'account_type': 'candidato'});
    await _montar(t, api);
    await _tocar(t, 'Empezar');
    await _completarQueHace(t);
    await _tocar(t, 'Diseño');
    await _tocar(t, 'Seguir');
    expect(find.textContaining('Poné tu especialidad'), findsOneWidget);
    await _escribir(t, 'Ej.: Diseñadora de marcas', 'Diseñadora');
    await _tocar(t, 'Seguir');
    expect(find.text('Poné tu ciudad.'), findsOneWidget);
  });

  testWidgets('si la base rechaza, muestra el motivo y sigue siendo candidato',
      (t) async {
    final api = _ApiFalsa(
      perfilFalso: _candidata,
      errorAlPasar: ErrorPasoAFreelancer.faltaVideoNuevo,
    );
    await _montar(t, api);
    await _tocar(t, 'Empezar');
    await _completarQueHace(t);
    await _tocar(t, 'Seguir');
    await _tocar(t, 'Grabar ahora');
    await _tocar(t, 'Seguir');
    await _tocar(t, 'Confirmar servicio');
    expect(api.errorMostrado, contains('El de candidato no sirve'));
    expect(api.rolRecordado, isNull);
    expect(find.text('Ya sos freelancer'), findsNothing);
  });

  testWidgets('si no puede subir el video, lo dice y no sigue', (t) async {
    final api = _ApiFalsa(perfilFalso: _candidata, errorAlSubir: 'Sin conexión.');
    await _montar(t, api);
    await _tocar(t, 'Empezar');
    await _completarQueHace(t);
    await _tocar(t, 'Seguir');
    await _tocar(t, 'Grabar ahora');
    expect(find.text('Sin conexión.'), findsOneWidget);
    expect(find.text('Video listo'), findsNothing);
  });

  testWidgets('si deja a la mitad, se borra el video nuevo y sigue como estaba',
      (t) async {
    final api = _ApiFalsa(perfilFalso: _candidata);
    await _montar(t, api);
    await _tocar(t, 'Empezar');
    await _completarQueHace(t);
    await _tocar(t, 'Seguir');
    await _tocar(t, 'Grabar ahora');
    // Vuelve del video a qué hacés, y de ahí a la intro, y sale.
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await t.pumpAndSettle();
    expect(find.text('Contá qué hacés'), findsOneWidget);
    await nav.maybePop();
    await t.pumpAndSettle();
    await _tocar(t, 'Ahora no');
    expect(find.text('Abrir'), findsOneWidget);
    expect(api.pasado, isNull);
    expect(api.limpiados, [_videoViejo]);
  });

  testWidgets('confidencial ve el aviso de que deja de ser confidencial', (t) async {
    final api = _ApiFalsa(perfilFalso: {..._candidata, 'account_type': 'stealth'});
    await _montar(t, api);
    expect(find.textContaining('deja de ser confidencial'), findsOneWidget);
  });

  for (final tam in const [Size(360, 640), Size(390, 844), Size(1280, 800)]) {
    testWidgets('sin desbordes en ${tam.width.toInt()}×${tam.height.toInt()}',
        (t) async {
      final api = _ApiFalsa(
          perfilFalso: {..._candidata, 'account_type': 'confidencial'});
      await _montar(t, api, tam: tam);
      expect(t.takeException(), isNull);
      await _tocar(t, 'Empezar');
      expect(t.takeException(), isNull);
      await _completarQueHace(t);
      await _tocar(t, 'Seguir');
      expect(t.takeException(), isNull);
      await _tocar(t, 'Grabar ahora');
      expect(t.takeException(), isNull);
      await _tocar(t, 'Seguir');
      await _tocar(t, 'Confirmar servicio');
      expect(find.text('Ya sos freelancer'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('paso 3 de verdad: arma el servicio y muestra el error de la base',
      (t) async {
    ServicioFreelancer? recibido;
    String? respuesta = 'Grabá un video nuevo contando qué hacés.';
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: _tema,
      home: FreelancerServicioScreen(
        registro: true,
        textoConfirmar: 'Listo, pasarme a freelancer',
        alConfirmar: (s) async {
          recibido = s;
          return respuesta;
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Lo hago después'), findsNothing);
    expect(find.text('Agregar otro servicio'), findsNothing);
    await _tocar(t, 'Listo, pasarme a freelancer');
    expect(recibido, isNull);
    expect(find.text('Poné un nombre de al menos 3 letras.'), findsOneWidget);
    await _escribir(t, 'Ej.: Diseño de app móvil', 'Logo y manual de marca');
    await _escribir(t, '0', '150');
    await _tocar(t, 'Listo, pasarme a freelancer');
    expect(recibido!.titulo, 'Logo y manual de marca');
    expect(recibido!.precioDesdeUsd, 150);
    expect(find.text('Grabá un video nuevo contando qué hacés.'), findsOneWidget);
    expect(t.takeException(), isNull);
    respuesta = null;
  });

  group('capturas', () {

    for (final (nombre, tam) in const [
      ('movil', Size(390, 844)),
      ('compu', Size(1280, 800)),
    ]) {
      testWidgets('pantallas en $nombre', (t) async {
        debugDisableShadows = false;
        final key = GlobalKey();
        final api = _ApiFalsa(perfilFalso: _candidata);
        await _montar(t, api, tam: tam, captura: key);
        await _guardar(t, key, '${nombre}_1_intro');
        await _tocar(t, 'Empezar');
        await _completarQueHace(t);
        await _tocar(t, 'Marketing');
        await t.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await t.pumpAndSettle();
        await _guardar(t, key, '${nombre}_2a_que_haces');
        await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await t.pumpAndSettle();
        await _guardar(t, key, '${nombre}_2b_que_haces');
        await _tocar(t, 'Seguir');
        await _guardar(t, key, '${nombre}_3_video');
        await _tocar(t, 'Grabar ahora');
        await t.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await t.pumpAndSettle();
        await _guardar(t, key, '${nombre}_4_video_listo');
        await _tocar(t, 'Seguir');
        await _tocar(t, 'Confirmar servicio');
        await _guardar(t, key, '${nombre}_6_listo');
        debugDisableShadows = true;
      });
    }

    testWidgets('paso 3 en movil', (t) async {
      debugDisableShadows = false;
      final key = GlobalKey();
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          theme: _tema,
          home: FreelancerServicioScreen(
            registro: true,
            textoConfirmar: 'Listo, pasarme a freelancer',
            alConfirmar: (_) async => null,
          ),
        ),
      ));
      await t.pumpAndSettle();
      await _escribir(t, 'Ej.: Diseño de app móvil', 'Logo y manual de marca');
      await _escribir(t, 'Ej.: Pantallas en Figma', 'Tres propuestas, dos rondas de cambios y los archivos finales.');
      await _escribir(t, '0', '150');
      await t.drag(find.byType(Scrollable).first, const Offset(0, 4000));
      await t.pumpAndSettle();
      await _guardar(t, key, 'movil_5a_servicio');
      await t.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await t.pumpAndSettle();
      await _guardar(t, key, 'movil_5b_servicio');
      debugDisableShadows = true;
    });

    testWidgets('tarjeta del perfil', (t) async {
      debugDisableShadows = false;
      final key = GlobalKey();
      t.view.physicalSize = const Size(390, 260);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          theme: _tema,
          home: const CupertinoPageScaffold(
            backgroundColor: Color(0xFFF7F5F0),
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Align(
                alignment: Alignment.topCenter,
                child: FlOfrecerServiciosCard(),
              ),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _guardar(t, key, 'movil_0_tarjeta_perfil');
      debugDisableShadows = true;
    });
  });
}
