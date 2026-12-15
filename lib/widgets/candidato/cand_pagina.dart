import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors, MouseCursor;

import '../../l10n/tr.dart';
import '../../theme/mploya_tokens.dart';
import '../ds/mp_banda.dart';
import '../ds/mp_brand.dart';

/// Piezas compartidas por las pantallas de compu del candidato que se abren
/// encima del menú (Publicación, Historia, Video, Boost, Detalle de vacante).
/// Mismo lenguaje que mploya.ai: Tinos, azul #1F5ED9, píldoras negras y
/// sombra negra dura.

const cpInk = Color(0xFF0E1A3D);
const cpTexto2 = Color(0xFF4A5468);
const cpFondo = Color(0xFFF5F6FA);
const cpAmarillo = Color(0xFFFFC531);
const cpVerde = Color(0xFF7FE0B6);
const cpCeleste = Color(0xFF3E8EE8);
const cpNaranja = Color(0xFFF26B3A);
const cpVioleta = Color(0xFFB9A7FF);

/// Página completa con barra superior (cerrar + título + logo) y el contenido
/// centrado en una columna de [anchoMax].
class CandPaginaCompu extends StatelessWidget {
  const CandPaginaCompu({
    super.key,
    required this.titulo,
    required this.child,
    this.anchoMax = 1176,
    this.onCerrar,
    this.fondo = cpFondo,
  });

  final String titulo;
  final Widget child;
  final double anchoMax;
  final VoidCallback? onCerrar;
  final Color fondo;

  @override
  Widget build(BuildContext context) {
    // Montada como pestaña (sin pantalla a la que volver), la barra con la X
    // no tiene sentido y se veía como un encabezado repetido (1/12/2026).
    final conBarra = onCerrar != null || Navigator.of(context).canPop();
    // 2/12/2026: en el celular la barra respeta la hora y la batería (antes la
    // X quedaba encima de la hora), lleva flecha de volver y el contenido
    // usa márgenes de celular.
    final media = MediaQuery.of(context);
    final angosto = media.size.width < 700;
    final arriba = media.padding.top;
    return CupertinoPageScaffold(
      backgroundColor: fondo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!conBarra && angosto) SizedBox(height: arriba),
          if (conBarra)
          Container(
            height: 68 + arriba,
            padding: EdgeInsets.fromLTRB(
                angosto ? 16 : 40, arriba, angosto ? 16 : 40, 0),
            decoration: const BoxDecoration(
              color: Color(0xFFFFFFFF),
              border: Border(bottom: BorderSide(color: Color(0xFFE6E7EB))),
            ),
            child: Row(
              children: [
                Semantics(
                  button: true,
                  label: tr('Cerrar'),
                  child: cpClic(
                    onTap: onCerrar ?? () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: cpInk, width: 1.5),
                      ),
                      child: Icon(
                          angosto ? CupertinoIcons.back : CupertinoIcons.xmark,
                          size: angosto ? 19 : 17,
                          color: cpInk),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: cpInk,
                  ),
                ),
                const Spacer(),
                if (!angosto) const CandMarcaMploya(),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: anchoMax),
                  child: Padding(
                    padding: angosto
                        ? EdgeInsets.fromLTRB(16, 18, 16, 32 + media.padding.bottom)
                        : const EdgeInsets.fromLTRB(32, 34, 32, 56),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logo chico: cuadradito azul con la "m" y la palabra mploya.
class CandMarcaMploya extends StatelessWidget {
  const CandMarcaMploya({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MployaIsotipo(size: 32),
        const SizedBox(width: 8),
        const Text(
          'mploya',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: cpInk,
          ),
        ),
      ],
    );
  }
}

Widget cpClic({required VoidCallback? onTap, required Widget child}) =>
    MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );

/// Título grande en Tinos con bajada opcional.
Widget cpTitular(String titulo, {String? bajada, double tamano = 48}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: TextStyle(
            fontFamily: MpTokens.serif,
            fontSize: tamano,
            height: 1.04,
            letterSpacing: -1,
            color: cpInk,
          ),
        ),
        if (bajada != null) ...[
          const SizedBox(height: 8),
          Text(
            bajada,
            style: const TextStyle(fontSize: 17, height: 1.45, color: cpTexto2),
          ),
        ],
      ],
    );

/// Píldora de acción. [lleno] = negra; si no, contorno negro sobre blanco.
Widget cpPildora(
  String label,
  VoidCallback? onTap, {
  bool lleno = false,
  double alto = 48,
  bool cargando = false,
  Color? fondo,
}) =>
    cpClic(
      onTap: cargando ? null : onTap,
      child: Opacity(
        opacity: onTap == null && !cargando ? 0.45 : 1,
        child: Container(
          height: alto,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          alignment: Alignment.center,
          // Modelo D (8/12/2026): la llena es amarilla y rectangular.
          decoration: BoxDecoration(
            color: fondo ?? (lleno ? cpAmarillo : const Color(0xFFFFFFFF)),
            borderRadius: BorderRadius.circular(12),
            border: lleno || fondo != null
                ? null
                : Border.all(color: cpInk, width: 1.5),
          ),
          child: cargando
              ? const CupertinoActivityIndicator(color: cpInk)
              : Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: fondo != null && fondo.computeLuminance() < 0.5
                        ? const Color(0xFFFFFFFF)
                        : cpInk,
                  ),
                ),
        ),
      ),
    );

/// Tarjeta blanca; con [poster] lleva borde negro y sombra negra dura.
BoxDecoration cpTarjeta({bool poster = false, Color color = const Color(0xFFFFFFFF), double radio = 24}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radio),
      border: poster
          ? Border.all(color: cpInk, width: 1.5)
          : Border.all(color: const Color(0xFFE6E7EB)),
      boxShadow:
          poster ? const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))] : null,
    );

/// Cuadradito con emoji y borde negro, como en los íconos de la landing.
Widget cpIcono(String emoji, {Color fondo = const Color(0xFFFFFFFF), double tam = 44}) =>
    Container(
      width: tam,
      height: tam,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(tam * 0.28),
        border: Border.all(color: cpInk, width: 1.5),
      ),
      child: Text(emoji, style: TextStyle(fontSize: tam * 0.44)),
    );

// ── Celular (bocetos 40–77, aprobados 26/11/2026) ──────────────────────────

/// Botón redondo con borde tinta (atrás, buscar, configuración…).
Widget cpCirculo(IconData icono, VoidCallback? onTap,
        {String? etiqueta, Color? fondo, double tam = 40}) =>
    Builder(builder: (context) {
      // Sobre el encabezado azul (15/12/2026): cuadrado translúcido; la
      // acción principal (fondo tinta) pasa a amarillo.
      final azul = MpSobreAzul.de(context);
      final principal = fondo == cpInk;
      return Semantics(
        button: true,
        label: etiqueta,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: azul ? 38 : tam,
            height: azul ? 38 : tam,
            decoration: azul
                ? mpBotonAzulDeco(principal: principal)
                : BoxDecoration(
                    color: fondo,
                    shape: BoxShape.circle,
                    border: Border.all(color: cpInk, width: 1.5),
                  ),
            child: Icon(icono,
                size: azul ? 18 : tam * 0.42,
                color: azul
                    ? (principal ? cpInk : const Color(0xFFFFFFFF))
                    : (principal ? const Color(0xFFFFFFFF) : cpInk)),
          ),
        ),
      );
    });

/// Encabezado de pestaña en celular: título serif grande y acciones a la
/// derecha. Respeta la barra de estado.
Widget cpCabeceraMovil(
  BuildContext context,
  String titulo, {
  List<Widget> acciones = const [],
  Widget? antes,
  EdgeInsets padding = const EdgeInsets.fromLTRB(18, 8, 18, 12),
}) {
  // Dentro de un grupo con pestañas el título ya está en el encabezado azul
  // de arriba: acá quedan sólo las acciones (15/12/2026).
  if (MpEnHub.de(context) && antes == null) {
    acciones = [
      for (final a in acciones)
        if (a is! MpAccionDeCuenta) a,
    ];
    if (acciones.isEmpty) return const SizedBox(height: 10);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          const Spacer(),
          for (var i = 0; i < acciones.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            acciones[i],
          ],
        ],
      ),
    );
  }
  // Estilo de la portada (15/12/2026): encabezado azul noche con la franja
  // amarilla, que llega hasta arriba de todo.
  return MpBanda(
    titulo: titulo,
    inicio: antes,
    acciones: acciones,
    padding: EdgeInsets.fromLTRB(padding.left, 10, padding.right, 24),
  );
}

/// Barra de pantalla interna en celular: atrás + título chico.
///
/// 1/12/2026: cuando la pantalla va como pestaña (no hay a dónde volver), la
/// flecha y el título sobran —la pestaña ya dice dónde estás—, así que sólo
/// quedan las acciones, si hay.
Widget cpBarraInterna(BuildContext context, String titulo,
    {List<Widget?> acciones = const [], VoidCallback? onVolver}) {
  final comoPestana = onVolver == null && !Navigator.of(context).canPop();
  if (comoPestana) {
    final enHub = MpEnHub.de(context);
    final acc = [
      for (final a in acciones.whereType<Widget>())
        if (!(enHub && a is MpAccionDeCuenta)) a,
    ];
    if (acc.isEmpty) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          const Spacer(),
          for (var i = 0; i < acc.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            acc[i],
          ],
        ],
      ),
    );
  }
  return _cpBarraInternaConVolver(context, titulo, acciones, onVolver);
}

Widget _cpBarraInternaConVolver(BuildContext context, String titulo,
        List<Widget?> acciones, VoidCallback? onVolver) =>
    // Estilo de la portada (15/12/2026): azul noche con la franja amarilla.
    MpBanda(
      tituloChico: true,
      titulo: titulo,
      inicio: cpCirculo(CupertinoIcons.chevron_back,
          onVolver ?? () => Navigator.of(context).maybePop(),
          etiqueta: tr('Volver')),
      acciones: acciones.whereType<Widget>().toList(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
    );

/// Píldora de filtro (activa negra, inactiva blanca con borde).
Widget cpFiltro(String label, bool activo, VoidCallback onTap) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // Elegido en amarillo, como en la portada (15/12/2026).
          color: activo ? MpTokens.gold : const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: activo ? MpTokens.gold : const Color(0xFFD6DAE1)),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 13,
            fontWeight: activo ? FontWeight.w700 : FontWeight.w600,
            color: cpInk,
          ),
        ),
      ),
    );

/// Casilla de número con fondo de color (métricas de celular).
Widget cpNumeroChico(String n, String etiqueta, Color fondo) => Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              n,
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 24,
                height: 1,
                color: cpInk,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            etiqueta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: cpInk,
            ),
          ),
        ],
      ),
    );
