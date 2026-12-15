// ════════════════════════════════════════════════════════════════════════════
// Primera pantalla de la app en la compu (15/12/2026): la portada de
// mploya.ai tal cual, en vez de la bienvenida del 26/11 ("Sí, el CV ya no
// alcanza").
//
//   · Izquierda: marca, "Tu talento se ve. Tu próxima oportunidad también.",
//     la bajada y las 3 cifras.
//   · Centro: el celular grabando la presentación, la tarjeta de match, los
//     CV que quedan atrás y la etiqueta "Vacantes en video".
//   · Derecha: la tarjeta blanca "¿Cómo querés usar Mploya?" con las 5
//     opciones, Continuar y "¿Ya tenés cuenta? Entrá".
//
// Entre 700 y 1080 px de ancho todo va en una columna, como la portada.
// ════════════════════════════════════════════════════════════════════════════

part of 'inicio_movil.dart';

class InicioCompu extends StatelessWidget {
  final String rolElegido;
  final ValueChanged<String> onElegir;
  final String textoContinuar;
  final VoidCallback onContinuar;
  final VoidCallback onEntrar;

  /// Línea legal debajo de "¿Ya tenés cuenta?" (términos y privacidad).
  final Widget? legal;

  const InicioCompu({
    super.key,
    required this.rolElegido,
    required this.onElegir,
    required this.textoContinuar,
    required this.onContinuar,
    required this.onEntrar,
    this.legal,
  });

  @override
  Widget build(BuildContext context) {
    // SizedBox.expand: CupertinoPageScaffold da medidas libres y el fondo
    // tiene que cubrir toda la ventana aunque el contenido sea más angosto.
    return SizedBox.expand(
      child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.5, -1),
          end: Alignment(0.5, 1),
          colors: [Color(0xFF0E1B44), _P.navy, Color(0xFF081029)],
          stops: [0, 0.55, 1],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final ancho = c.maxWidth;
          final tresColumnas = ancho > 1080;
          final onda = math.min(760.0, ancho * (tresColumnas ? 0.54 : 1.3));
          final altoOnda = onda * 260 / 900;
          // El fondo va dentro del scroll, como en la portada: si la pantalla
          // es baja, la onda amarilla queda al pie del contenido y no tapa
          // las cifras.
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Brillos azules, como los radial-gradient de la portada.
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.16, -0.1),
                          radius: 0.7,
                          colors: [Color(0xFF1C3270), Color(0x001C3270)],
                        ),
                      ),
                    ),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.88, -0.84),
                          radius: 0.55,
                          colors: [Color(0xFF15295E), Color(0x0015295E)],
                        ),
                      ),
                    ),
                  ),
                  const Positioned.fill(child: CustomPaint(painter: _Curvas())),
                  Positioned(
                    left: tresColumnas ? -ancho * 0.02 : -ancho * 0.4,
                    bottom: -1,
                    width: onda,
                    height: altoOnda,
                    child: const CustomPaint(painter: _OndaGrande()),
                  ),
                  tresColumnas
                      ? _tres(context, ancho, c.maxHeight, abajo: math.max(96.0, altoOnda * 0.62))
                      : _columna(context, ancho),
                ],
              ),
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _panel({required double ancho, bool bajo = false}) => _PanelRoles(
        ancho: ancho,
        bajo: bajo,
        rolElegido: rolElegido,
        onElegir: onElegir,
        textoContinuar: textoContinuar,
        onContinuar: onContinuar,
        onEntrar: onEntrar,
        legal: legal,
      );

  /// Más de 1080 px: marca arriba, y texto · celular · tarjeta en una fila.
  Widget _tres(BuildContext context, double ancho, double alto, {required double abajo}) {
    final angosta = ancho <= 1320;
    final panel = angosta ? 420.0 : 448.0;
    final lados = angosta ? 32.0 : 48.0;
    // La fila ocupa todo el alto libre, así el texto, el celular y la
    // tarjeta quedan centrados en la pantalla.
    final altoFila = math.max(alto, 720.0) - 34 - abajo - 56;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1480),
      child: Padding(
        padding: EdgeInsets.fromLTRB(lados, 34, lados, abajo),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 56),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: altoFila),
                child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: angosta ? 110 : 100,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _Texto(titulo: (ancho * 0.0375).clamp(40.0, 60.0)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: angosta ? 100 : 112,
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: _Escena(maximo: 500),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: _panel(ancho: panel, bajo: alto < 820),
                  ),
                ],
              ),
              ),
            ),
            const Positioned(left: 0, top: 0, child: _Marca()),
          ],
        ),
      ),
    );
  }

  /// De 700 a 1080 px: una columna de hasta 620 px, como la portada.
  Widget _columna(BuildContext context, double ancho) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerLeft, child: _Marca(chica: true)),
            const SizedBox(height: 34),
            _Texto(titulo: (ancho * 0.106).clamp(38.0, 58.0), compacto: true),
            const SizedBox(height: 46),
            _panel(ancho: double.infinity),
            const SizedBox(height: 22),
            const Center(child: _Escena(maximo: 440)),
          ],
        ),
      ),
    );
  }
}

// ── Marca y texto ───────────────────────────────────────────────────────────

class _Marca extends StatelessWidget {
  final bool chica;
  const _Marca({this.chica = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: MployaIsotipo(size: chica ? 34 : 38, invertido: true),
        ),
        const SizedBox(width: 11),
        Text(
          'mploya',
          style: _estilo(chica ? 24 : 27, FontWeight.w800, const Color(0xFFFFFFFF), ls: -0.8),
        ),
      ],
    );
  }
}

class _Texto extends StatelessWidget {
  final double titulo;
  final bool compacto;
  const _Texto({required this.titulo, this.compacto = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Titulo(size: titulo),
        SizedBox(height: compacto ? 24 : 30),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Text(
            tr('La red profesional en video para conseguir trabajo, descubrir talento y conectar en minutos. Grabá tu presentación, mostrale al mundo quién sos y encontrá oportunidades reales.'),
            style: _estilo(compacto ? 16 : 17, FontWeight.w400, const Color(0xDBFFFFFF), h: 1.6),
          ),
        ),
        SizedBox(height: compacto ? 30 : 40),
        IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CifraGrande(svg: _icVideo, valor: '60 s', texto: tr('de video'), primera: true, compacta: compacto),
              _CifraGrande(svg: _icMundo, valor: '3', texto: tr('idiomas'), compacta: compacto),
              _CifraGrande(svg: _icRayo, valor: '\$0', texto: tr('para empezar'), compacta: compacto),
            ],
          ),
        ),
      ],
    );
  }
}

class _CifraGrande extends StatelessWidget {
  final String svg;
  final String valor;
  final String texto;
  final bool primera;
  final bool compacta;
  const _CifraGrande({
    required this.svg,
    required this.valor,
    required this.texto,
    this.primera = false,
    this.compacta = false,
  });

  @override
  Widget build(BuildContext context) {
    final lado = compacta ? 22.0 : 30.0;
    return Container(
      padding: EdgeInsets.only(left: primera ? 0 : lado, right: lado),
      decoration: BoxDecoration(
        border: primera ? null : const Border(left: BorderSide(color: Color(0x29FFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.string(svg, width: 32, height: 32),
          const SizedBox(height: 10),
          Text(valor, style: _estilo(compacta ? 27 : 31, FontWeight.w800, const Color(0xFFFFFFFF), h: 1.05, ls: -1)),
          const SizedBox(height: 3),
          Text(texto, style: _estilo(compacta ? 14 : 15, FontWeight.w400, const Color(0xC7FFFFFF), h: 1.4)),
        ],
      ),
    );
  }
}

// ── Tarjeta blanca ──────────────────────────────────────────────────────────

class _PanelRoles extends StatelessWidget {
  final double ancho;

  /// Pantallas bajas (menos de 820 px): la tarjeta se aprieta un poco para
  /// que entre mejor en una notebook.
  final bool bajo;
  final String rolElegido;
  final ValueChanged<String> onElegir;
  final String textoContinuar;
  final VoidCallback onContinuar;
  final VoidCallback onEntrar;
  final Widget? legal;

  const _PanelRoles({
    required this.ancho,
    this.bajo = false,
    required this.rolElegido,
    required this.onElegir,
    required this.textoContinuar,
    required this.onContinuar,
    required this.onEntrar,
    required this.legal,
  });

  Widget _opcion(InicioRol r, {bool ancha = false}) => _Opcion(
        rol: r,
        elegida: rolElegido == r.valor,
        ancha: ancha,
        grande: true,
        onTap: () => onElegir(r.valor),
      );

  Widget _par(InicioRol a, InicioRol b) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _opcion(a)),
            const SizedBox(width: 12),
            Expanded(child: _opcion(b)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final roles = inicioRoles();
    final angosta = ancho.isFinite && ancho < 440;
    final tarjeta = Container(
      width: ancho.isFinite ? ancho : null,
      padding: EdgeInsets.fromLTRB(angosta ? 28 : 34, bajo ? 32 : 42, angosta ? 28 : 34, bajo ? 18 : 26),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x8C03081C), blurRadius: 90, offset: Offset(0, 40))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('¿Cómo querés usar Mploya?'),
            style: _estilo(bajo ? 28 : (angosta ? 31 : 34), FontWeight.w800, _P.ink, h: 1.08, ls: -1.2),
          ),
          SizedBox(height: bajo ? 6 : 10),
          Text(tr('Elegí una opción para empezar.'), style: _estilo(15, FontWeight.w400, _P.text, h: 1.5)),
          SizedBox(height: bajo ? 16 : 24),
          _par(roles[0], roles[1]),
          const SizedBox(height: 12),
          _par(roles[2], roles[3]),
          const SizedBox(height: 12),
          _opcion(roles[4], ancha: true),
          SizedBox(height: bajo ? 16 : 22),
          _BotonGrande(texto: textoContinuar, onTap: onContinuar, alto: bajo ? 50 : 56),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _P.line))),
              Semantics(
                button: true,
                label: tr('Entrá'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onEntrar,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Text.rich(
                        TextSpan(
                          style: _estilo(14, FontWeight.w400, _P.text),
                          children: [
                            TextSpan(text: '${tr('¿Ya tenés cuenta?')} '),
                            TextSpan(text: tr('Entrá'), style: _estilo(14, FontWeight.w700, _P.blue)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _P.line))),
            ],
          ),
          if (legal != null) ...[const SizedBox(height: 6), legal!],
        ],
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        tarjeta,
        // Selector de idioma montado sobre el borde de la tarjeta.
        Positioned(
          right: 18,
          top: -19,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x2E03081C), blurRadius: 20, offset: Offset(0, 8))],
            ),
            child: const MouseRegion(cursor: SystemMouseCursors.click, child: LanguagePill()),
          ),
        ),
      ],
    );
  }
}

class _BotonGrande extends StatelessWidget {
  final String texto;
  final VoidCallback onTap;
  final double alto;
  const _BotonGrande({required this.texto, required this.onTap, this.alto = 56});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label: texto,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: alto,
            decoration: BoxDecoration(
              color: _P.ink,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [BoxShadow(color: Color(0x470E1A3D), blurRadius: 30, offset: Offset(0, 14))],
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _estilo(17, FontWeight.w800, const Color(0xFFFFFFFF)),
                  ),
                ),
                const SizedBox(width: 10),
                SvgPicture.string(
                  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
                  width: 20,
                  height: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Escena del celular (500 × 660, se achica para entrar) ──────────────────

class _Escena extends StatelessWidget {
  final double maximo;
  const _Escena({required this.maximo});

  static const _rad = math.pi / 180;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maximo),
        child: AspectRatio(
          aspectRatio: 500 / 660,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: 500,
              height: 660,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned(left: 150, top: 60, width: 380, height: 440, child: CustomPaint(painter: _Estela())),
                  Positioned(
                    left: 0,
                    top: 40,
                    child: Transform.rotate(angle: -17 * _rad, child: const _Hoja(ancho: 128, alto: 168, lineas: 7)),
                  ),
                  Positioned(
                    left: 418,
                    top: 270,
                    child: Opacity(
                      opacity: 0.5,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 0.6, sigmaY: 0.6),
                        child: Transform.rotate(angle: 16 * _rad, child: const _Hoja(ancho: 112, alto: 146, lineas: 6)),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 40,
                    top: 530,
                    child: Opacity(
                      opacity: 0.45,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 1.4, sigmaY: 1.4),
                        child: Transform.rotate(angle: -22 * _rad, child: const _Hoja(ancho: 132, alto: 170, lineas: 6)),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 404,
                    top: 0,
                    child: SvgPicture.string(_chispa('#FFC531'), width: 34, height: 34),
                  ),
                  Positioned(
                    left: 110,
                    top: 112,
                    child: Transform.rotate(angle: 8 * _rad, child: const _Celular()),
                  ),
                  Positioned(
                    left: 250,
                    top: 46,
                    child: Transform.rotate(angle: 9 * _rad, child: const _EtiquetaVideo()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una hoja de CV que queda atrás.
class _Hoja extends StatelessWidget {
  final double ancho;
  final double alto;
  final int lineas;
  const _Hoja({required this.ancho, required this.alto, required this.lineas});

  @override
  Widget build(BuildContext context) {
    final util = ancho - 32;
    return Container(
      width: ancho,
      height: alto,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDFDFE), Color(0xFFE6EAF1)],
        ),
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 40, offset: Offset(0, 18))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CURRICULUM',
            maxLines: 1,
            overflow: TextOverflow.clip,
            softWrap: false,
            style: _estilo(9, FontWeight.w700, const Color(0xFF8A93A6), ls: 2.4),
          ),
          const SizedBox(height: 4),
          for (var i = 1; i <= lineas; i++)
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: util * (i % 3 == 0 ? 0.72 : (i % 4 == 0 ? 0.86 : 1)),
              height: 5,
              decoration: BoxDecoration(color: const Color(0xFFCBD1DC), borderRadius: BorderRadius.circular(3)),
            ),
        ],
      ),
    );
  }
}

class _EtiquetaVideo extends StatelessWidget {
  const _EtiquetaVideo();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 34, offset: Offset(0, 14))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x99465EA0), Color(0xB3182656)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x4DFFFFFF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.string(
                  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18" fill="#fff"><path d="M4 2.5v13l11-6.5z"/></svg>',
                  width: 18,
                  height: 18,
                ),
                const SizedBox(width: 12),
                Text(tr('Vacantes en video'), style: _estilo(15, FontWeight.w700, const Color(0xFFFFFFFF))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El celular grabando la presentación, con la tarjeta de match encima.
class _Celular extends StatelessWidget {
  const _Celular();

  static const _w = 244.0; // pantalla: 262 − 2 × 9
  static const _h = 522.0; // pantalla: 540 − 2 × 9

  Widget _pastilla({
    required double l,
    required double t,
    required double w,
    double? h,
    required Widget child,
    double radio = 999,
    Color color = const Color(0xFF1F2330),
  }) =>
      Positioned(
        left: _w * l,
        top: _h * t,
        width: _w * w,
        height: h == null ? _w * w : _h * h,
        child: Container(
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radio)),
          alignment: Alignment.center,
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pantalla = ClipRRect(
      borderRadius: BorderRadius.circular(36),
      child: SizedBox(
        width: _w,
        height: _h,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF20263A))),
            Positioned.fill(
              child: Image.asset('assets/images/inicio_lucia_video.jpg', fit: BoxFit.cover),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x2E000000), Color(0x00000000), Color(0x00000000), Color(0x80060A16)],
                    stops: [0, 0.16, 0.6, 1],
                  ),
                ),
              ),
            ),
            _pastilla(
              l: 0.03,
              t: 0.01,
              w: 0.41,
              h: 0.074,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF3B3B),
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Color(0x40FF3B3B), spreadRadius: 3)],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('00:58', style: _estilo(15, FontWeight.w700, const Color(0xFFFFFFFF), ls: 0.3)),
                ],
              ),
            ),
            _pastilla(
              l: 0.82,
              t: 0.014,
              w: 0.16,
              child: SvgPicture.string(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2" stroke-linejoin="round"><path d="M13 2 4 14h7l-1 8 9-12h-7z"/><path d="M3 3l18 18" stroke-linecap="round"/></svg>',
                width: _w * 0.08,
                height: _w * 0.08,
              ),
            ),
            _pastilla(
              l: 0.01,
              t: 0.706,
              w: 0.69,
              h: 0.108,
              radio: 15,
              color: const Color(0xFF2A2E3A),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.string(
                    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2" stroke-linejoin="round"><rect x="2.5" y="6" width="13" height="12" rx="2.5"/><path d="M15.5 10.5 21 7.5v9l-5.5-3z"/></svg>',
                    width: 18,
                    height: 18,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      tr('Mi presentación'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _estilo(12.5, FontWeight.w600, const Color(0xFFFFFFFF)),
                    ),
                  ),
                ],
              ),
            ),
            _pastilla(
              l: 0.03,
              t: 0.833,
              w: 0.182,
              color: const Color(0xFF2A2E3A),
              child: SvgPicture.string(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="#fff"><rect x="6" y="5" width="4" height="14" rx="1.2"/><rect x="14" y="5" width="4" height="14" rx="1.2"/></svg>',
                width: _w * 0.182 * 0.38,
                height: _w * 0.182 * 0.38,
              ),
            ),
            Positioned(
              left: _w * 0.324,
              top: _h * 0.826,
              width: _w * 0.25,
              height: _w * 0.25,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF171B27),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: _w * 0.25 * 0.42,
                  height: _w * 0.25 * 0.42,
                  decoration: BoxDecoration(color: const Color(0xFFFF3434), borderRadius: BorderRadius.circular(5)),
                ),
              ),
            ),
            _pastilla(l: 0.66, t: 0.85, w: 0.19, color: const Color(0xFF2A2E3A), child: const SizedBox()),
          ],
        ),
      ),
    );

    return SizedBox(
      width: 262,
      height: 540,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Marco metálico del celular.
          Container(
            width: 262,
            height: 540,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(44),
              gradient: const LinearGradient(
                begin: Alignment(-0.6, -1),
                end: Alignment(0.6, 1),
                colors: [Color(0xFFD3D8E2), Color(0xFF6A7182), Color(0xFF262C40), Color(0xFF10141F)],
                stops: [0, 0.16, 0.38, 1],
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x8C000000), blurRadius: 70, offset: Offset(0, 40)),
                BoxShadow(color: Color(0x59000000), blurRadius: 22, offset: Offset(0, 10)),
              ],
            ),
          ),
          Positioned(
            left: 3,
            top: 3,
            right: 3,
            bottom: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(color: const Color(0xFF0A0D16), borderRadius: BorderRadius.circular(41)),
            ),
          ),
          Positioned(left: 9, top: 9, child: pantalla),
          Positioned(
            left: 262 * 0.66,
            top: 540 * 0.45,
            child: Transform.rotate(angle: -6 * math.pi / 180, child: const _TarjetaMatch()),
          ),
        ],
      ),
    );
  }
}

class _TarjetaMatch extends StatelessWidget {
  const _TarjetaMatch();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 212,
      constraints: const BoxConstraints(minHeight: 272),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFFBF0)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _P.gold, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x1FFFC531), spreadRadius: 6),
          BoxShadow(color: Color(0x73000000), blurRadius: 50, offset: Offset(0, 24)),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x2E0E1A3D), blurRadius: 14, offset: Offset(0, 4))],
                  image: const DecorationImage(
                    image: AssetImage('assets/images/inicio_lucia.jpg'),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Lucía Martínez',
                style: _estilo(17, FontWeight.w800, _P.ink, ls: -0.3).copyWith(fontStyle: FontStyle.italic),
              ),
              Text(
                tr('Diseñadora UX'),
                style: _estilo(13, FontWeight.w600, const Color(0xFF6B7486)).copyWith(fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: const Color(0xFFE3F6EC), borderRadius: BorderRadius.circular(999)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.string(
                      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" fill="none" stroke="#11744C" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M3 8.5l3.2 3L13 4.5"/></svg>',
                      width: 14,
                      height: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tr('92% match'),
                      style: _estilo(13.5, FontWeight.w800, const Color(0xFF11744C))
                          .copyWith(fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            right: -2,
            top: -4,
            child: SvgPicture.string(
              '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#0E1A3D" stroke-width="2.2" stroke-linejoin="round"><path d="M6 3h12v18l-6-4-6 4z"/></svg>',
              width: 18,
              height: 18,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Dibujos del fondo ───────────────────────────────────────────────────────

/// Las líneas azules que cruzan el fondo (svg "curves" de la portada, 1440 × 900).
class _Curvas extends CustomPainter {
  const _Curvas();

  @override
  void paint(Canvas canvas, Size s) {
    final x = s.width / 1440, y = s.height / 900;
    Shader azul(double alfa) => LinearGradient(
          colors: [
            const Color(0x003A5BB0),
            const Color(0xFF3A5BB0).withValues(alpha: alfa),
            const Color(0x003A5BB0),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(Offset.zero & s);

    Path camino(List<double> p) => Path()
      ..moveTo(p[0] * x, p[1] * y)
      ..cubicTo(p[2] * x, p[3] * y, p[4] * x, p[5] * y, p[6] * x, p[7] * y)
      ..cubicTo(
        2 * p[6] * x - p[4] * x, 2 * p[7] * y - p[5] * y, p[8] * x, p[9] * y, p[10] * x, p[11] * y);

    // Banda ancha y tenue.
    canvas.drawPath(
      camino([-40, 760, 300, 640, 520, 820, 820, 610, 1280, 380, 1500, 300]),
      Paint()
        ..shader = azul(0.4 * 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 90 * y,
    );
    final fina = Paint()
      ..shader = azul(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawPath(camino([-40, 120, 260, 60, 520, 210, 760, 150, 1180, 40, 1500, 90]), fina);
    canvas.drawPath(camino([-40, 840, 380, 720, 640, 880, 980, 700, 1360, 520, 1500, 470]), fina);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// La onda amarilla de abajo a la izquierda (svg "wave", 900 × 260).
class _OndaGrande extends CustomPainter {
  const _OndaGrande();

  @override
  void paint(Canvas canvas, Size s) {
    final x = s.width / 900, y = s.height / 260;
    final amarilla = Path()
      ..moveTo(0, 110 * y)
      ..cubicTo(120 * x, 96 * y, 250 * x, 150 * y, 400 * x, 210 * y)
      ..cubicTo(520 * x, 254 * y, 680 * x, 260 * y, 900 * x, 260 * y)
      ..lineTo(0, 260 * y)
      ..close();
    canvas.drawPath(
      amarilla,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFD25A), _P.goldDeep],
        ).createShader(Offset.zero & s),
    );
    final oscura = Path()
      ..moveTo(0, 168 * y)
      ..cubicTo(150 * x, 146 * y, 290 * x, 200 * y, 450 * x, 244 * y)
      ..cubicTo(530 * x, 260 * y, 600 * x, 260 * y, 660 * x, 260 * y)
      ..lineTo(0, 260 * y)
      ..close();
    canvas.drawPath(oscura, Paint()..color = const Color(0xFF0A1330));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Las dos estelas doradas detrás del celular (svg "swoosh", 380 × 440).
class _Estela extends CustomPainter {
  const _Estela();

  @override
  void paint(Canvas canvas, Size s) {
    final dorada = const LinearGradient(
      colors: [Color(0x00FFC531), Color(0x99FFC531), Color(0x00FFC531)],
      stops: [0, 0.55, 1],
    ).createShader(Offset.zero & s);
    final larga = Path()
      ..moveTo(10, 430)
      ..cubicTo(120, 350, 250, 350, 305, 210)
      ..cubicTo(360, 70, 362, 40, 374, 6);
    canvas.drawPath(
      larga,
      Paint()
        ..shader = dorada
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final corta = Path()
      ..moveTo(60, 438)
      ..cubicTo(170, 370, 285, 350, 335, 220);
    canvas.drawPath(
      corta,
      Paint()
        ..shader = dorada
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x99FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
