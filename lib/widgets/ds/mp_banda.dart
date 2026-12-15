import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../theme/mploya_tokens.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// ENCABEZADO AZUL NOCHE (estilo de la portada de mploya.ai, 15/12/2026)
///
/// Pedro aprobó la muestra de las cuatro pestañas del candidato y pidió el
/// mismo estilo en toda la app. Estas piezas son ese encabezado:
///  · [MpBanda]: bloque azul noche con brillo y franja amarilla abajo a la
///    izquierda. Llega hasta arriba de todo (detrás de la hora y la batería).
///  · [MpBandaBoton]: botón cuadrado translúcido para las acciones.
///  · [MpBandaPestana]: pastilla de pestaña sobre el azul (elegida: amarilla).
///  · [MpBandaBuscador]: buscador translúcido sobre el azul.
/// ─────────────────────────────────────────────────────────────────────────────

/// Letra de la portada.
const String mpLetra = 'Plus Jakarta Sans';

/// Marca que lo de adentro se dibuja sobre el azul noche. Los botones
/// redondos de la app (atrás, acciones, la cuenta) la consultan para pasar a
/// su versión translúcida.
class MpSobreAzul extends InheritedWidget {
  const MpSobreAzul({super.key, required super.child});

  static bool de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MpSobreAzul>() != null;

  @override
  bool updateShouldNotify(MpSobreAzul oldWidget) => false;
}

/// Marca que la pantalla va como pestaña dentro de un grupo (Vacantes,
/// Búsquedas, Candidatos) que ya muestra el título en su encabezado azul. Las
/// pantallas de adentro, al verla, no repiten su propio título.
class MpEnHub extends InheritedWidget {
  const MpEnHub({super.key, required super.child});

  static bool de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MpEnHub>() != null;

  @override
  bool updateShouldNotify(MpEnHub oldWidget) => false;
}

/// Acciones de la cuenta (campanita y "Tu empresa", menú del headhunter)
/// que el encabezado de un grupo ya muestra: las pantallas de adentro no las
/// repiten.
mixin MpAccionDeCuenta on Widget {}

/// Decoración del botón cuadrado translúcido que va sobre el azul.
BoxDecoration mpBotonAzulDeco({bool principal = false}) => BoxDecoration(
  color: principal ? MpTokens.gold : const Color(0x1FFFFFFF),
  borderRadius: BorderRadius.circular(12),
  border: principal ? null : Border.all(color: const Color(0x24FFFFFF)),
);

class MpBanda extends StatelessWidget {
  const MpBanda({
    super.key,
    this.titulo,
    this.subtitulo,
    this.acciones = const [],
    this.abajo,
    this.inicio,
    this.padding = const EdgeInsets.fromLTRB(18, 10, 18, 22),
    this.conBordeSuperior = true,
    this.franja = true,
    this.tituloChico = false,
  });

  /// Título de 19 px, para las pantallas que se abren encima (con atrás).
  final bool tituloChico;

  /// Título grande. Si falta, la banda muestra sólo [abajo].
  final String? titulo;
  final String? subtitulo;

  /// Botones a la derecha del título (normalmente [MpBandaBoton]).
  final List<Widget> acciones;

  /// Lo que va debajo del título dentro del azul: pestañas, buscador, filtros.
  final Widget? abajo;

  /// Algo antes del título (por ejemplo, el botón atrás).
  final Widget? inicio;

  final EdgeInsets padding;

  /// Suma el alto de la barra de estado del teléfono arriba.
  final bool conBordeSuperior;

  /// Dibuja la franja amarilla abajo a la izquierda.
  final bool franja;

  @override
  Widget build(BuildContext context) {
    final arriba = conBordeSuperior ? MediaQuery.paddingOf(context).top : 0.0;
    final hayTitulo = titulo != null && titulo!.isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.35, -1),
            end: Alignment(0.35, 1),
            colors: [MpTokens.navyTop, MpTokens.navy, MpTokens.navyBottom],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Stack(
          children: [
            // Brillo azul arriba a la derecha, como en la portada.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.9, -1.1),
                    radius: 1.1,
                    colors: [Color(0x8C1C3270), Color(0x001C3270)],
                  ),
                ),
              ),
            ),
            if (franja)
              Positioned(
                left: 0,
                bottom: 0,
                child: Container(
                  width: 150,
                  height: 12,
                  decoration: const BoxDecoration(
                    color: MpTokens.gold,
                    borderRadius: BorderRadius.only(
                      topRight: Radius.circular(60),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: padding.copyWith(top: padding.top + arriba),
              child: MpSobreAzul(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hayTitulo || inicio != null || acciones.isNotEmpty)
                      Row(
                        children: [
                          if (inicio != null) ...[
                            inicio!,
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hayTitulo)
                                  Text(
                                    titulo!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: mpLetra,
                                      fontSize: tituloChico ? 19 : 26,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.6,
                                      color: Color(0xFFFFFFFF),
                                    ),
                                  ),
                                if (subtitulo != null &&
                                    subtitulo!.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitulo!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: mpLetra,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xB3FFFFFF),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          for (final a in acciones) ...[
                            const SizedBox(width: 8),
                            a,
                          ],
                        ],
                      ),
                    if (abajo != null) ...[
                      if (hayTitulo || acciones.isNotEmpty)
                        const SizedBox(height: 14),
                      abajo!,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón de acción del encabezado azul: cuadrado translúcido de 38 px.
class MpBandaBoton extends StatelessWidget {
  const MpBandaBoton({
    super.key,
    required this.icono,
    this.onTap,
    this.badge = 0,
    this.etiqueta,
  });

  final IconData icono;
  final VoidCallback? onTap;
  final int badge;
  final String? etiqueta;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: etiqueta,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: mpBotonAzulDeco(),
              child: Icon(icono, size: 18, color: const Color(0xFFFFFFFF)),
            ),
            if (badge > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: MpTokens.gold,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: MpTokens.navy, width: 2),
                  ),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: const TextStyle(
                      fontFamily: mpLetra,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: MpTokens.ink,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pastilla de pestaña sobre el azul: sin elegir, borde blanco tenue; elegida,
/// amarilla con letra azul noche.
class MpBandaPestana extends StatelessWidget {
  const MpBandaPestana({
    super.key,
    required this.texto,
    required this.elegida,
    required this.onTap,
    this.alto = 36,
  });

  final String texto;
  final bool elegida;
  final VoidCallback onTap;
  final double alto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: elegida,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: alto,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: elegida ? MpTokens.gold : const Color(0x0FFFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: elegida ? MpTokens.gold : const Color(0x4DFFFFFF),
              width: 1.2,
            ),
          ),
          child: Text(
            texto,
            maxLines: 1,
            style: TextStyle(
              fontFamily: mpLetra,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: elegida ? MpTokens.ink : const Color(0xFFFFFFFF),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila horizontal de [MpBandaPestana] con scroll, para poner en `abajo`.
class MpBandaPestanas extends StatelessWidget {
  const MpBandaPestanas({
    super.key,
    required this.textos,
    required this.elegida,
    required this.onElegir,
  });

  final List<String> textos;
  final int elegida;
  final ValueChanged<int> onElegir;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < textos.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            MpBandaPestana(
              texto: textos[i],
              elegida: i == elegida,
              onTap: () => onElegir(i),
            ),
          ],
        ],
      ),
    );
  }
}

/// Buscador translúcido para poner dentro del azul.
class MpBandaBuscador extends StatelessWidget {
  const MpBandaBuscador({
    super.key,
    required this.placeholder,
    this.controller,
    this.onChanged,
  });

  final String placeholder;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0x1AFFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x29FFFFFF)),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.search, size: 16, color: Color(0xB3FFFFFF)),
          const SizedBox(width: 8),
          Expanded(
            child: CupertinoTextField(
              controller: controller,
              onChanged: onChanged,
              placeholder: placeholder,
              padding: EdgeInsets.zero,
              decoration: null,
              cursorColor: MpTokens.gold,
              maxLines: 1,
              style: const TextStyle(
                fontFamily: mpLetra,
                fontSize: 14.5,
                color: Color(0xFFFFFFFF),
              ),
              placeholderStyle: const TextStyle(
                fontFamily: mpLetra,
                fontSize: 14.5,
                color: Color(0x99FFFFFF),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
