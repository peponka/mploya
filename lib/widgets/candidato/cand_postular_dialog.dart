import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../theme/mploya_tokens.dart';
import 'cand_pagina.dart';

/// Lo que eligió el candidato en el diálogo de postulación de compu.
class EleccionPostulacion {
  const EleccionPostulacion({required this.videoNuevo, required this.anonimo});

  /// `true` = grabar un video nuevo para esta vacante.
  final bool videoNuevo;

  /// `true` = postulación anónima (sólo perfiles confidenciales).
  final bool anonimo;
}

/// Diálogo de compu "¿Con qué video te postulás?" (muestra aprobada
/// 26/11/2026). Reemplaza en compu a los dos avisos encadenados (video y
/// anónimo); el flujo que sigue después es el mismo de siempre.
///
/// Devuelve `null` si se cancela.
Future<EleccionPostulacion?> mostrarEleccionPostulacion(
  BuildContext context, {
  required String puesto,
  String? empresa,
  required bool tieneVideo,
  required bool esConfidencial,
}) {
  return showGeneralDialog<EleccionPostulacion>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Cerrar'),
    barrierColor: const Color(0x8C0B1220),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) => _DialogoPostular(
      puesto: puesto,
      empresa: empresa,
      tieneVideo: tieneVideo,
      esConfidencial: esConfidencial,
    ),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween(begin: 0.97, end: 1.0).animate(anim),
        child: child,
      ),
    ),
  );
}

class _DialogoPostular extends StatefulWidget {
  const _DialogoPostular({
    required this.puesto,
    required this.empresa,
    required this.tieneVideo,
    required this.esConfidencial,
  });

  final String puesto;
  final String? empresa;
  final bool tieneVideo;
  final bool esConfidencial;

  @override
  State<_DialogoPostular> createState() => _DialogoPostularState();
}

class _DialogoPostularState extends State<_DialogoPostular> {
  late bool _nuevo = !widget.tieneVideo;
  // El confidencial se postula en anónimo por defecto: su identidad sólo
  // se ve si la empresa lo desbloquea. Antes arrancaba apagado.
  late bool _anonimo = widget.esConfidencial;

  @override
  Widget build(BuildContext context) {
    final empresa = (widget.empresa ?? '').trim();
    final anonimoPosible = widget.esConfidencial && !_nuevo;
    // Celular: hoja que sube desde abajo (boceto 45).
    final movil = MediaQuery.sizeOf(context).width < 700;

    Widget opcion({
      required bool elegida,
      required bool habilitada,
      required Color fondo,
      required Widget arriba,
      required String titulo,
      required String detalle,
      String? etiqueta,
      required VoidCallback onTap,
    }) =>
        Expanded(
          child: cpClic(
            onTap: habilitada ? onTap : null,
            child: Opacity(
              opacity: habilitada ? 1 : 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: elegida ? cpInk : const Color(0xFFE0E2E7),
                    width: elegida ? 2 : 1,
                  ),
                  boxShadow: elegida
                      ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))]
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: movil ? 92 : 160,
                      color: fondo,
                      child: Stack(
                        children: [
                          Center(child: arriba),
                          if (elegida)
                            Positioned(
                              right: 12,
                              top: 12,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(
                                  color: cpInk,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(CupertinoIcons.checkmark,
                                    size: 14, color: Color(0xFFFFFFFF)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: movil
                          ? const EdgeInsets.fromLTRB(12, 10, 12, 12)
                          : const EdgeInsets.fromLTRB(18, 16, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titulo,
                            style: TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: movil ? 19 : 25,
                              height: 1.05,
                              color: cpInk,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            detalle,
                            style: TextStyle(
                                fontSize: movil ? 12.5 : 14,
                                height: 1.4,
                                color: cpTexto2),
                          ),
                          if (etiqueta != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDDF6EA),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                etiqueta,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF065F46),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    Widget circulo(IconData icono, {bool blanco = true}) => Container(
          width: movil ? 50 : 64,
          height: movil ? 50 : 64,
          decoration: BoxDecoration(
            color: blanco ? const Color(0xFFFFFFFF) : const Color(0x26FFFFFF),
            shape: BoxShape.circle,
            border: Border.all(color: cpInk, width: 2),
          ),
          child: Icon(icono, size: 28, color: cpInk),
        );

    return Align(
      alignment: movil ? Alignment.bottomCenter : Alignment.center,
      child: Padding(
        padding: movil
            ? EdgeInsets.fromLTRB(
                10, 0, 10, MediaQuery.paddingOf(context).bottom + 10)
            : const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Container(
            padding: movil
                ? const EdgeInsets.fromLTRB(18, 16, 18, 18)
                : const EdgeInsets.fromLTRB(30, 28, 30, 30),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: cpInk, width: 1.5),
              boxShadow: const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4D6),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '💼 ${[widget.puesto, if (empresa.isNotEmpty) empresa].join(' · ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      button: true,
                      label: tr('Cerrar'),
                      child: cpClic(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: cpInk, width: 1.5),
                          ),
                          child: const Icon(CupertinoIcons.xmark,
                              size: 16, color: cpInk),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                cpTitular(
                  tr('¿Con qué video te postulás?'),
                  bajada: tr('La empresa va a ver tu video primero. Podés mandar el de tu perfil o grabar uno pensado para esta vacante.'),
                  tamano: movil ? 26 : 38,
                ),
                SizedBox(height: movil ? 14 : 20),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      opcion(
                        elegida: !_nuevo,
                        habilitada: widget.tieneVideo,
                        fondo: MpTokens.primary,
                        arriba: circulo(CupertinoIcons.play_fill),
                        titulo: tr('Usar el de mi perfil'),
                        detalle: widget.tieneVideo
                            ? tr('Tu video de presentación de 1 minuto.')
                            : tr('Todavía no tenés video en tu perfil.'),
                        etiqueta: widget.tieneVideo ? tr('Más rápido') : null,
                        onTap: () => setState(() => _nuevo = false),
                      ),
                      SizedBox(width: movil ? 10 : 16),
                      opcion(
                        elegida: _nuevo,
                        habilitada: true,
                        fondo: const Color(0xFFEF4136),
                        arriba: circulo(CupertinoIcons.videocam_fill),
                        titulo: tr('Grabar uno nuevo'),
                        detalle: empresa.isEmpty
                            ? tr('Contá por qué sos para este puesto.')
                            : tr('Contale a {1} por qué sos para este puesto.',
                                {'1': empresa}),
                        onTap: () => setState(() {
                          _nuevo = true;
                          _anonimo = false;
                        }),
                      ),
                    ],
                  ),
                ),
                if (widget.esConfidencial) ...[
                  const SizedBox(height: 16),
                  Opacity(
                    opacity: anonimoPosible ? 1 : 0.55,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F5F7),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Text('🕶️', style: TextStyle(fontSize: 22)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Postularme en anónimo'),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: cpInk,
                                  ),
                                ),
                                Text(
                                  anonimoPosible
                                      ? tr('La empresa ve tu identidad sólo si la desbloquea.')
                                      : tr('Disponible con el video de tu perfil.'),
                                  style: const TextStyle(
                                      fontSize: 13, color: cpTexto2),
                                ),
                              ],
                            ),
                          ),
                          CupertinoSwitch(
                            value: anonimoPosible && _anonimo,
                            onChanged: anonimoPosible
                                ? (v) => setState(() => _anonimo = v)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                SizedBox(height: movil ? 16 : 22),
                Row(
                  children: [
                    cpPildora(tr('Cancelar'), () => Navigator.of(context).pop(),
                        alto: movil ? 48 : 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: cpPildora(
                        _nuevo
                            ? '${tr('Grabar y postularme')} →'
                            : '${tr('Enviar postulación')} →',
                        () => Navigator.of(context).pop(
                          EleccionPostulacion(
                            videoNuevo: _nuevo,
                            anonimo: anonimoPosible && _anonimo,
                          ),
                        ),
                        lleno: true,
                        alto: movil ? 48 : 54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
