import 'package:flutter/cupertino.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/mploya_tokens.dart';
import 'mp_surface.dart';

/// Los mockups usan DOS logotipos y no son intercambiables:
///
///   [MpWordmarkStyle.dotAi]  "mploya" oscuro + ".ai" naranja
///                            → pantallas de entrada (bienvenida, login, alta)
///
///   [MpWordmarkStyle.product] "M" violeta + "ploya" oscuro
///                            → encabezados dentro del producto
enum MpWordmarkStyle { dotAi, product }

class MpWordmark extends StatelessWidget {
  final MpWordmarkStyle style;
  final double fontSize;

  /// Fuerza texto claro (barra lateral oscura del escritorio).
  final bool onDark;

  const MpWordmark({
    super.key,
    this.style = MpWordmarkStyle.product,
    this.fontSize = 26,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.mp;
    final base = onDark ? MpTokens.darkText : s.text;

    final textStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.2,
      height: 1.1,
    );

    return switch (style) {
      MpWordmarkStyle.dotAi => Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'mploya',
                style: textStyle.copyWith(color: base),
              ),
              TextSpan(
                text: '.ai',
                style: textStyle.copyWith(color: MpTokens.brandOrange),
              ),
            ],
          ),
        ),
      MpWordmarkStyle.product => Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'M',
                style: textStyle.copyWith(color: MpTokens.primary),
              ),
              TextSpan(
                text: 'ploya',
                style: textStyle.copyWith(color: base),
              ),
            ],
          ),
        ),
    };
  }
}


/// Logo oficial de Mploya: la "m" con el triángulo de play, blanca sobre el
/// cuadrado celeste oscuro de marca (#1F5ED9). Es el mismo dibujo que el ícono
/// de la app, el favicon y assets/icons/mploya_logo.svg (4/12/2026).
/// [invertido]: cuadrado blanco con la "m" celeste, para fondos de color.
class MployaIsotipo extends StatelessWidget {
  final double size;
  final bool invertido;

  const MployaIsotipo({super.key, this.size = 32, this.invertido = false});

  static const String _m1 = 'M20.68,7.2c-1.82,0-3.48,0.74-4.68,1.95c-1.2-1.2-2.86-1.95-4.68-1.95c-3.65,0-6.62,2.97-6.62,6.62v10.56 c0,0.24,0.19,0.43,0.43,0.43h3c0.24,0,0.43-0.19,0.43-0.43V13.81c0-1.63,1.44-2.94,3.11-2.72c1.38,0.18,2.38,1.42,2.38,2.82v6.33 c0,0.24,0.19,0.43,0.43,0.43h3c0.24,0,0.43-0.19,0.43-0.43v-6.42c0-1.63,1.43-2.94,3.11-2.72c1.39,0.18,2.39,1.42,2.39,2.82v2.55 c0,0.16,0.08,0.3,0.22,0.38l3,1.74c0.29,0.17,0.65-0.04,0.65-0.38v-4.38C27.3,10.16,24.34,7.2,20.68,7.2z';
  static const String _m2 = 'M27.07,21.04l-4.6-2.65c-0.32-0.18-0.71,0.05-0.71,0.41v5.31c0,0.37,0.4,0.59,0.71,0.41l4.6-2.65 C27.38,21.68,27.38,21.22,27.07,21.04z';

  @override
  Widget build(BuildContext context) {
    final fondo = invertido ? '#FFFFFF' : '#1F5ED9';
    final letra = invertido ? '#1F5ED9' : '#FFFFFF';
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
        '<rect width="32" height="32" rx="7" fill="$fondo"/>'
        '<path fill="$letra" d="$_m1"/><path fill="$letra" d="$_m2"/></svg>';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// Isotipo anterior; ahora dibuja el logo oficial.
class MpLogoMark extends StatelessWidget {
  final double size;

  const MpLogoMark({super.key, this.size = 72});

  @override
  Widget build(BuildContext context) => MployaIsotipo(size: size);
}

/// Cuadrado de logo de empresa con monograma.
/// → "TP", "N", "G", "H", "LG" en `headhunter clientes.png`.
class MpCompanyLogo extends StatelessWidget {
  final String name;
  final Color color;
  final double size;

  /// Imagen real; si es nula se dibuja el monograma.
  final ImageProvider? image;

  const MpCompanyLogo({
    super.key,
    required this.name,
    required this.color,
    this.size = 56,
    this.image,
  });

  /// Iniciales: dos letras si el nombre es CamelCase o tiene dos palabras.
  String get _monogram {
    final clean = name.trim();
    if (clean.isEmpty) return '?';

    final words = clean.split(RegExp(r'\s+'));
    if (words.length >= 2) {
      return (words[0][0] + words[1][0]).toUpperCase();
    }

    // "TechPro" → "TP", "NovaSoft" → "NS"
    final caps = RegExp(r'[A-Z]').allMatches(clean).toList();
    if (caps.length >= 2) {
      return (clean[caps[0].start] + clean[caps[1].start]).toUpperCase();
    }
    return clean[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.28),
        image: image == null
            ? null
            : DecorationImage(image: image!, fit: BoxFit.cover),
      ),
      child: image != null
          ? null
          : Center(
              child: Text(
                _monogram,
                style: TextStyle(
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFFFFFFF),
                  letterSpacing: -0.5,
                ),
              ),
            ),
    );
  }
}

/// Avatar circular con anillo de acento y punto de conexión opcionales.
class MpAvatar extends StatelessWidget {
  final ImageProvider? image;
  final String? name;
  final double size;

  /// Anillo violeta alrededor (perfil propio, historias sin ver).
  final bool ring;

  /// Punto verde de "en línea" abajo a la derecha.
  final bool online;

  const MpAvatar({
    super.key,
    this.image,
    this.name,
    this.size = 44,
    this.ring = false,
    this.online = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.mp;

    Widget avatar = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: s.fill,
        shape: BoxShape.circle,
        image: image == null
            ? null
            : DecorationImage(image: image!, fit: BoxFit.cover),
      ),
      child: image != null
          ? null
          : Center(
              child: Text(
                (name?.trim().isNotEmpty ?? false)
                    ? name!.trim()[0].toUpperCase()
                    : '?',
                style: TextStyle(
                  fontSize: size * 0.38,
                  fontWeight: FontWeight.w700,
                  color: s.textSecondary,
                ),
              ),
            ),
    );

    if (ring) {
      avatar = Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: s.accent, width: 2),
        ),
        child: avatar,
      );
    }

    if (!online) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: size * 0.26,
            height: size * 0.26,
            decoration: BoxDecoration(
              color: MpTokens.success,
              shape: BoxShape.circle,
              border: Border.all(color: s.card, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sello de verificado junto a un nombre.
class MpVerifiedBadge extends StatelessWidget {
  final double size;
  final Color? color;

  const MpVerifiedBadge({super.key, this.size = 15, this.color});

  @override
  Widget build(BuildContext context) {
    return Icon(
      CupertinoIcons.checkmark_seal_fill,
      size: size,
      color: color ?? MpTokens.primary,
    );
  }
}
