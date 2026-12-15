// ════════════════════════════════════════════════════════════════════════════
// Primera pantalla de la app en el celular (15/12/2026, muestra aprobada por
// Pedro): la portada de mploya.ai adaptada a una columna.
//
//   · Arriba, sobre el azul de la portada: marca, idioma, "Tu talento se ve.
//     Tu próxima oportunidad también.", la bajada y las 3 cifras.
//   · La onda amarilla y la tarjeta blanca "¿Cómo querés usar Mploya?" con las
//     5 opciones (Soy freelancer a lo ancho), Continuar y "¿Ya tenés cuenta?
//     Entrá".
//
// La pantalla no guarda estado: el rol elegido y las acciones vienen de
// SplashScreen, que sigue abriendo el mismo registro e inicio de sesión.
//
// En la compu (pantallas anchas) se usa InicioCompu, en inicio_compu.dart:
// la misma portada de mploya.ai en tres columnas.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors, SystemUiOverlayStyle;
import 'package:flutter_svg/flutter_svg.dart';

import '../../l10n/tr.dart';
import '../ds/mp_brand.dart';
import '../language_picker.dart';

part 'inicio_compu.dart';

/// Colores de la portada web (index.html de mploya.ai).
class _P {
  static const navy = Color(0xFF0B1433);
  static const ink = Color(0xFF0E1A3D);
  static const text = Color(0xFF4A5468);
  static const line = Color(0xFFE4E7EE);
  static const gold = Color(0xFFFFC531);
  static const goldDeep = Color(0xFFF2A900);
  static const goldWash = Color(0xFFFFF7DF);
  static const blue = Color(0xFF1F5ED9);
  static const font = 'Plus Jakarta Sans';
}

/// Una de las opciones de "¿Cómo querés usar Mploya?".
class InicioRol {
  final String valor;
  final String titulo;
  final String detalle;
  final String icono; // trazos SVG de 24×24, como en la portada
  final Color fondo;
  final Color color;

  const InicioRol(this.valor, this.titulo, this.detalle, this.icono, this.fondo, this.color);
}

/// Las cinco opciones, en el orden de la portada. El valor es el tipo de
/// cuenta que ya usa la app ('candidato', 'confidencial', 'empresa',
/// 'headhunter', 'freelancer').
List<InicioRol> inicioRoles() => [
      InicioRol('candidato', tr('Busco trabajo'), tr('Descubrí empresas y vacantes en video'),
          '<circle cx="12" cy="8" r="4"/><path d="M4.5 20.5c1-4 4-6 7.5-6s6.5 2 7.5 6"/>',
          const Color(0xFFFFEDB8), const Color(0xFFB97800)),
      InicioRol('confidencial', tr('Busco en privado'), tr('Tu empleador actual no te ve'),
          '<path d="M10.6 5.1A10.4 10.4 0 0 1 12 5c6 0 9.5 7 9.5 7a17 17 0 0 1-2.6 3.4M6.5 6.6C3.9 8.4 2.5 12 2.5 12s3.5 7 9.5 7a9.7 9.7 0 0 0 5.4-1.6"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2M3 3l18 18"/>',
          const Color(0xFFE3F6EC), const Color(0xFF1E9E6A)),
      InicioRol('empresa', tr('Busco talento'), tr('Publicá vacantes y mirá candidatos'),
          '<rect x="3" y="7" width="18" height="13" rx="2.5"/><path d="M8.5 7V5.5A1.5 1.5 0 0 1 10 4h4a1.5 1.5 0 0 1 1.5 1.5V7M3 12.5h18"/>',
          const Color(0xFFE4ECFD), _P.blue),
      InicioRol('headhunter', tr('Soy headhunter'), tr('Clientes, búsquedas y talento'),
          '<circle cx="10" cy="8" r="3.5"/><path d="M3.5 19.5c.8-3.4 3.4-5.2 6.5-5.2 1.3 0 2.5.3 3.5.9"/><circle cx="17" cy="16" r="3"/><path d="M19.2 18.2 21 20"/>',
          const Color(0xFFF0EBFF), const Color(0xFF6D4AE0)),
      InicioRol('freelancer', tr('Soy freelancer'), tr('Mostrá tus servicios y conseguí proyectos'),
          '<rect x="4" y="5" width="16" height="11" rx="2"/><path d="M2 19h20"/>',
          const Color(0xFFF0EBFF), const Color(0xFF6D4AE0)),
    ];

class InicioMovil extends StatelessWidget {
  final String rolElegido;
  final ValueChanged<String> onElegir;
  final String textoContinuar;
  final VoidCallback onContinuar;
  final VoidCallback onEntrar;

  /// Línea legal debajo de todo (términos y privacidad).
  final Widget? legal;

  const InicioMovil({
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
    final pad = MediaQuery.of(context).padding;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.35, -1),
            end: Alignment(0.35, 1),
            colors: [Color(0xFF0E1B44), _P.navy, Color(0xFF081029)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Stack(
          children: [
            // Brillo azul detrás del título, como en la portada.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.4, -0.62),
                    radius: 0.85,
                    colors: [Color(0xFF1C3270), Color(0x001C3270)],
                  ),
                ),
              ),
            ),
            CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _Portada(top: pad.top)),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Tarjeta(
                    roles: inicioRoles(),
                    rolElegido: rolElegido,
                    onElegir: onElegir,
                    textoContinuar: textoContinuar,
                    onContinuar: onContinuar,
                    onEntrar: onEntrar,
                    legal: legal,
                    abajo: pad.bottom,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Parte azul ──────────────────────────────────────────────────────────────

class _Portada extends StatelessWidget {
  final double top;
  const _Portada({required this.top});

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.of(context).size.width;
    final titulo = (ancho * 0.105).clamp(32.0, 46.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + 14, 20, 0),
          child: Row(
            children: [
              const MployaIsotipo(size: 32, invertido: true),
              const SizedBox(width: 9),
              Text(
                'mploya',
                style: _estilo(22, FontWeight.w800, const Color(0xFFFFFFFF), ls: -0.6),
              ),
              const Spacer(),
              const LanguagePill(onDark: true),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Titulo(size: titulo),
              const SizedBox(height: 20),
              Text(
                tr('La red profesional en video para conseguir trabajo, descubrir talento y conectar en minutos.'),
                style: _estilo(15, FontWeight.w400, const Color(0xD6FFFFFF), h: 1.55),
              ),
              const SizedBox(height: 24),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Cifra(svg: _icVideo, valor: '60 s', texto: tr('de video'), primera: true),
                    _Cifra(svg: _icMundo, valor: '3', texto: tr('idiomas')),
                    _Cifra(svg: _icRayo, valor: '\$0', texto: tr('para empezar')),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        // Onda amarilla y el borde redondeado de la tarjeta blanca.
        SizedBox(
          height: 56,
          child: Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _Onda())),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 30,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    boxShadow: [BoxShadow(color: Color(0x33030818), blurRadius: 24, offset: Offset(0, -6))],
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD6DAE3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Tu talento se ve. / Tu próxima *oportunidad* / también." — la palabra
/// entre asteriscos va en amarillo, cursiva y subrayada a mano.
class _Titulo extends StatelessWidget {
  final double size;
  const _Titulo({required this.size});

  @override
  Widget build(BuildContext context) {
    final base = _estilo(size, FontWeight.w800, const Color(0xFFFFFFFF), h: 1.04, ls: -size * 0.037);
    final texto = tr('Tu talento se ve.\nTu próxima *oportunidad*\ntambién.');
    final partes = texto.split('*');
    if (partes.length != 3) return Text(texto.replaceAll('*', ''), style: base);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: partes[0]),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Text(partes[1], style: base.copyWith(color: _P.gold, fontStyle: FontStyle.italic)),
                Positioned(
                  right: -2,
                  bottom: -size * 0.2,
                  child: CustomPaint(size: Size(size * 3.0, size * 0.26), painter: const _Subrayado()),
                ),
              ],
            ),
          ),
          TextSpan(text: partes[2]),
        ],
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  final String svg;
  final String valor;
  final String texto;
  final bool primera;
  const _Cifra({required this.svg, required this.valor, required this.texto, this.primera = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.only(left: primera ? 0 : 12, right: 8),
        decoration: BoxDecoration(
          border: primera ? null : const Border(left: BorderSide(color: Color(0x29FFFFFF))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SvgPicture.string(svg, width: 24, height: 24),
            const SizedBox(height: 7),
            Text(valor, style: _estilo(24, FontWeight.w800, const Color(0xFFFFFFFF), h: 1.05, ls: -0.8)),
            const SizedBox(height: 2),
            Text(texto, style: _estilo(12.5, FontWeight.w400, const Color(0xC2FFFFFF), h: 1.3)),
          ],
        ),
      ),
    );
  }
}

// ── Tarjeta blanca ──────────────────────────────────────────────────────────

class _Tarjeta extends StatelessWidget {
  final List<InicioRol> roles;
  final String rolElegido;
  final ValueChanged<String> onElegir;
  final String textoContinuar;
  final VoidCallback onContinuar;
  final VoidCallback onEntrar;
  final Widget? legal;
  final double abajo;

  const _Tarjeta({
    required this.roles,
    required this.rolElegido,
    required this.onElegir,
    required this.textoContinuar,
    required this.onContinuar,
    required this.onEntrar,
    required this.legal,
    required this.abajo,
  });

  Widget _par(InicioRol a, InicioRol b) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _Opcion(rol: a, elegida: rolElegido == a.valor, onTap: () => onElegir(a.valor))),
            const SizedBox(width: 10),
            Expanded(child: _Opcion(rol: b, elegida: rolElegido == b.valor, onTap: () => onElegir(b.valor))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final libre = roles[4];
    return Container(
      color: const Color(0xFFFFFFFF),
      padding: EdgeInsets.fromLTRB(16, 4, 16, abajo + 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('¿Cómo querés usar Mploya?'),
            textAlign: TextAlign.center,
            style: _estilo(25, FontWeight.w800, _P.ink, h: 1.1, ls: -0.8),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Elegí una opción para empezar.'),
            textAlign: TextAlign.center,
            style: _estilo(14, FontWeight.w400, _P.text),
          ),
          const SizedBox(height: 18),
          _par(roles[0], roles[1]),
          const SizedBox(height: 10),
          _par(roles[2], roles[3]),
          const SizedBox(height: 10),
          _Opcion(rol: libre, elegida: rolElegido == libre.valor, ancha: true, onTap: () => onElegir(libre.valor)),
          const SizedBox(height: 18),
          _BotonContinuar(texto: textoContinuar, onTap: onContinuar),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _P.line))),
              Semantics(
                button: true,
                label: tr('Entrá'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onEntrar,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    child: Text.rich(
                      TextSpan(
                        style: _estilo(13.5, FontWeight.w400, _P.text),
                        children: [
                          TextSpan(text: '${tr('¿Ya tenés cuenta?')} '),
                          TextSpan(text: tr('Entrá'), style: _estilo(13.5, FontWeight.w700, _P.blue)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Expanded(child: SizedBox(height: 1, child: ColoredBox(color: _P.line))),
            ],
          ),
          if (legal != null) ...[const SizedBox(height: 8), legal!],
        ],
      ),
    );
  }
}

class _Opcion extends StatelessWidget {
  final InicioRol rol;
  final bool elegida;
  final bool ancha;

  /// Medidas de la compu (íconos de 40/46 y textos un poco más grandes).
  final bool grande;
  final VoidCallback onTap;

  const _Opcion({
    required this.rol,
    required this.elegida,
    required this.onTap,
    this.ancha = false,
    this.grande = false,
  });

  @override
  Widget build(BuildContext context) {
    final lado = ancha ? (grande ? 46.0 : 44.0) : (grande ? 40.0 : 38.0);
    final icono = Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(color: rol.fondo, borderRadius: BorderRadius.circular(11)),
      alignment: Alignment.center,
      child: SvgPicture.string(_trazos(rol.icono, rol.color), width: lado * 0.5, height: lado * 0.5),
    );
    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rol.titulo,
          style: _estilo(ancha ? (grande ? 16.5 : 15) : (grande ? 15.5 : 14.5), FontWeight.w800, _P.ink,
              h: 1.25, ls: grande ? -0.2 : 0),
        ),
        SizedBox(height: grande ? 3 : 2),
        Text(rol.detalle, style: _estilo(grande ? (ancha ? 13 : 12.5) : 12, FontWeight.w400, _P.text, h: 1.4)),
      ],
    );
    return Semantics(
      button: true,
      selected: elegida,
      label: rol.titulo,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: ancha
              ? (grande ? const EdgeInsets.fromLTRB(16, 14, 40, 14) : const EdgeInsets.fromLTRB(13, 13, 36, 13))
              : (grande ? const EdgeInsets.fromLTRB(14, 15, 14, 14) : const EdgeInsets.fromLTRB(11, 13, 11, 12)),
          decoration: BoxDecoration(
            color: elegida ? _P.goldWash : (ancha ? null : const Color(0xFFFFFFFF)),
            gradient: ancha && !elegida
                ? const LinearGradient(colors: [Color(0xFFFBF9FF), Color(0xFFF4F0FF)])
                : null,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: elegida ? _P.goldDeep : (ancha ? const Color(0xFFDCD3FB) : _P.line),
              width: elegida ? 2.5 : 1.5,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (ancha)
                Row(children: [icono, SizedBox(width: grande ? 16 : 12), Expanded(child: textos)])
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [icono, SizedBox(height: grande ? 12 : 10), textos],
                ),
              if (elegida)
                Positioned(right: ancha ? (grande ? -30 : -26) : -2, top: -4, child: const _Tilde())
              else if (ancha && grande)
                Positioned(
                  right: -30,
                  top: -2,
                  child: SvgPicture.string(_chispa('#F2A900'), width: 24, height: 24),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _Tilde extends StatelessWidget {
  const _Tilde();

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(color: _P.ink, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: SvgPicture.string(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 14 14" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7.3l2.6 2.5L11 4.3"/></svg>',
          width: 12,
          height: 12,
        ),
      );
}

class _BotonContinuar extends StatelessWidget {
  final String texto;
  final VoidCallback onTap;
  const _BotonContinuar({required this.texto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: texto,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: _P.ink,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [BoxShadow(color: Color(0x420E1A3D), blurRadius: 26, offset: Offset(0, 12))],
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _estilo(16, FontWeight.w800, const Color(0xFFFFFFFF)),
                ),
              ),
              const SizedBox(width: 9),
              SvgPicture.string(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
                width: 19,
                height: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Dibujos ─────────────────────────────────────────────────────────────────

class _Onda extends CustomPainter {
  const _Onda();

  @override
  void paint(Canvas canvas, Size s) {
    final x = s.width / 360, y = s.height / 56;
    final p = Path()
      ..moveTo(0, 8 * y)
      ..cubicTo(70 * x, 2 * y, 140 * x, 26 * y, 220 * x, 40 * y)
      ..cubicTo(280 * x, 54 * y, 330 * x, 52 * y, 360 * x, 50 * y)
      ..lineTo(360 * x, 56 * y)
      ..lineTo(0, 56 * y)
      ..close();
    canvas.drawPath(p, Paint()..color = _P.gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Subrayado extends CustomPainter {
  const _Subrayado();

  @override
  void paint(Canvas canvas, Size s) {
    final x = s.width / 120, y = s.height / 18;
    final p = Path()
      ..moveTo(3 * x, 13 * y)
      ..cubicTo(34 * x, 4 * y, 80 * x, 2 * y, 117 * x, 6 * y);
    canvas.drawPath(
      p,
      Paint()
        ..color = _P.gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * y
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

TextStyle _estilo(double size, FontWeight w, Color c, {double? h, double ls = 0}) => TextStyle(
      fontFamily: _P.font,
      fontSize: size,
      fontWeight: w,
      color: c,
      height: h,
      letterSpacing: ls,
      decoration: TextDecoration.none,
    );

String _trazos(String cuerpo, Color c) {
  final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" '
      'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">$cuerpo</svg>';
}

const _icVideo =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" fill="none" stroke="#FFC531" stroke-width="2.2"><rect x="4" y="4" width="24" height="24" rx="7"/><path d="M13 11.2v9.6l8-4.8z" fill="#FFC531" stroke-linejoin="round"/></svg>';
const _icMundo =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" fill="none" stroke="#FFC531" stroke-width="2.2"><circle cx="16" cy="16" r="12"/><path d="M4 16h24M16 4c3.6 3.3 5.4 7.3 5.4 12S19.6 24.7 16 28c-3.6-3.3-5.4-7.3-5.4-12S12.4 7.3 16 4z"/></svg>';
const _icRayo =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" fill="none" stroke="#FFC531" stroke-width="2.2" stroke-linejoin="round"><path d="M18 3 7 18h8l-2 11 12-16h-8z"/></svg>';

/// Las tres rayitas amarillas de la portada.
String _chispa(String color) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 34 34" fill="none" stroke="$color" '
    'stroke-width="3.4" stroke-linecap="round"><path d="M6 4l4 9M18 2l-1 10M30 10l-8 6"/></svg>';
