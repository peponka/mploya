import 'package:flutter/cupertino.dart';

import '../../theme/mploya_tokens.dart';
import '../candidato/cand_pagina.dart';

export '../candidato/cand_pagina.dart';

/// Piezas de compu del headhunter (muestras aprobadas 26/11/2026). Mismo
/// lenguaje que el candidato: Tinos, azul #1F5ED9, píldoras negras, sombra
/// negra dura y bloques de color.

const hhPoster = [
  cpAmarillo,
  cpVerde,
  cpVioleta,
  Color(0xFF9CC3F5),
  Color(0xFFF7A27F),
];

const hhSuaves = [
  Color(0xFFFFF4D6),
  Color(0xFFDDF6EA),
  Color(0xFFEDE7FF),
  Color(0xFFE8F0FF),
];

/// Color estable para una tarjeta según un texto (id o nombre).
Color hhColorDe(String clave) =>
    hhPoster[(clave.hashCode & 0x7fffffff) % hhPoster.length];

String hhIniciales(String nombre) {
  final partes = nombre
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p[0].toUpperCase())
      .join();
  return partes.isEmpty ? '?' : partes;
}

/// Contenedor de página de compu: columna centrada con margen.
class HhPagina extends StatelessWidget {
  const HhPagina({super.key, required this.child, this.onRefresh});

  final Widget child;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: cpFondo,
      child: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1304),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 26, 32, 48),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

Widget hhChip(String texto, Color fondo, Color tinta) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: tinta,
        ),
      ),
    );

Widget hhAvatar(String nombre, {String? foto, double tam = 40, Color? fondo}) {
  final hay = (foto ?? '').isNotEmpty;
  return Container(
    width: tam,
    height: tam,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: fondo ?? hhSuaves[(nombre.hashCode & 0x7fffffff) % hhSuaves.length],
      shape: BoxShape.circle,
      border: Border.all(color: cpInk, width: tam > 50 ? 3 : 2),
      image: hay
          ? DecorationImage(image: NetworkImage(foto!), fit: BoxFit.cover)
          : null,
    ),
    child: hay
        ? null
        : Text(
            hhIniciales(nombre),
            style: TextStyle(
              fontSize: tam * 0.32,
              fontWeight: FontWeight.w800,
              color: cpInk,
            ),
          ),
  );
}

Widget hhLogo(String nombre, {double tam = 54, Color fondo = const Color(0xFFFFFFFF)}) =>
    Container(
      width: tam,
      height: tam,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(tam * 0.26),
        border: Border.all(color: cpInk, width: 1.5),
      ),
      child: Text(
        nombre.trim().isEmpty ? '?' : nombre.trim()[0].toUpperCase(),
        style: TextStyle(
          fontSize: tam * 0.4,
          fontWeight: FontWeight.w800,
          color: cpInk,
        ),
      ),
    );

/// Bloque con número grande en Tinos y etiqueta, para resúmenes y filtros.
Widget hhNumero(
  String n,
  String etiqueta, {
  Color fondo = const Color(0xFFFFFFFF),
  bool activo = false,
  VoidCallback? onTap,
  String? bajada,
  bool poster = false,
}) =>
    cpClic(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 140),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        decoration: BoxDecoration(
          color: activo ? cpInk : fondo,
          borderRadius: BorderRadius.circular(18),
          border: poster
              ? Border.all(color: cpInk, width: 1.5)
              : (fondo == const Color(0xFFFFFFFF) && !activo
                  ? Border.all(color: const Color(0xFFE2E5EA))
                  : null),
          boxShadow: poster
              ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              n,
              style: TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: poster ? 46 : 34,
                height: 1.05,
                color: activo ? const Color(0xFFFFFFFF) : cpInk,
              ),
            ),
            Text(
              etiqueta,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: activo ? const Color(0xFFFFFFFF) : cpInk,
              ),
            ),
            if (bajada != null)
              Text(
                bajada,
                style: const TextStyle(fontSize: 12.5, color: cpTexto2),
              ),
          ],
        ),
      ),
    );

/// Buscador redondo blanco con borde negro.
Widget hhBuscador({
  required TextEditingController controller,
  required String placeholder,
  required ValueChanged<String> onChanged,
  double alto = 54,
  bool sombraAzul = false,
}) =>
    Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: cpInk, width: 1.5),
        boxShadow: sombraAzul
            ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))]
            : null,
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.search,
              size: 18, color: MpTokens.lightTextTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: CupertinoTextField(
              controller: controller,
              placeholder: placeholder,
              placeholderStyle: const TextStyle(
                  fontSize: 15.5, color: MpTokens.lightTextTertiary),
              style: const TextStyle(fontSize: 15.5, color: cpInk),
              decoration: null,
              padding: EdgeInsets.zero,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );

/// Carta decorativa inclinada para los bloques de color.
Widget hhCarta(Color c, double angulo, {double w = 170, double h = 200, Widget? child}) =>
    Transform.rotate(
      angle: angulo,
      child: Container(
        width: w,
        height: h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(26),
        ),
        child: child,
      ),
    );

/// Barra de avance negra.
Widget hhBarra(double valor) => ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        height: 8,
        child: Stack(
          children: [
            Container(color: const Color(0xFFEDEEF1)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: valor.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: cpInk,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ],
        ),
      ),
    );

/// Estados de búsqueda → etiqueta y colores.
(String, Color, Color) hhEstadoBusqueda(String? s, String Function(String) tr) =>
    switch (s) {
      'en_proceso' => (tr('En proceso'), const Color(0xFFE8F0FF), const Color(0xFF1E40AF)),
      'en_pausa' => (tr('En pausa'), const Color(0xFFFFF4D6), const Color(0xFF7A4B00)),
      'cerrada' => (tr('Cerrada'), const Color(0xFFEDEEF1), cpTexto2),
      _ => (tr('Abierta'), const Color(0xFFDDF6EA), const Color(0xFF065F46)),
    };
