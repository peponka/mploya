import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../services/freelancer_service.dart';
import '../candidato/cand_pagina.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Piezas del perfil freelancer (pantallas aprobadas por Pedro el 14/12/2026).
// Mismo lenguaje que el resto de Modelo D: tarjetas blancas con borde gris,
// títulos en negrita, píldora amarilla para agregar. El acento del freelancer
// es violeta (#EEE8FF con borde #B9A7FF).
// ─────────────────────────────────────────────────────────────────────────────

const flVioletaClaro = Color(0xFFEEE8FF);
const flBorde = Color(0xFFE2E5EA);
const flLinea = Color(0xFFEEF0F3);

/// Si el `account_type` es freelancer.
bool esFreelancer(String? accountType) =>
    (accountType ?? '').trim().toLowerCase() == 'freelancer';

/// Etiqueta "Freelancer". [sobreOscuro] para usarla encima de un video.
class FreelancerTag extends StatelessWidget {
  const FreelancerTag({super.key, this.sobreOscuro = false, this.chica = false});

  final bool sobreOscuro;
  final bool chica;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: chica ? 8 : 10, vertical: chica ? 3 : 4),
      decoration: BoxDecoration(
        color: flVioletaClaro,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
            color: sobreOscuro ? flVioletaClaro : cpVioleta, width: 1),
      ),
      child: Text(
        tr('Freelancer'),
        style: TextStyle(
          fontSize: chica ? 11.5 : 12.5,
          fontWeight: FontWeight.w700,
          color: cpInk,
        ),
      ),
    );
  }
}

/// Tarjeta blanca con título y, opcional, una acción a la derecha.
class FlSeccion extends StatelessWidget {
  const FlSeccion({
    super.key,
    required this.titulo,
    required this.child,
    this.accion,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 6),
  });

  final String titulo;
  final Widget child;
  final Widget? accion;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: flBorde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: cpInk,
                  ),
                ),
              ),
              if (accion != null) accion!,
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

/// Píldora amarilla chica de "Agregar".
Widget flAgregar(VoidCallback onTap, {String? label}) => cpClic(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: cpAmarillo,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: cpInk, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(CupertinoIcons.add, size: 14, color: cpInk),
            const SizedBox(width: 5),
            Text(
              label ?? tr('Agregar'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cpInk,
              ),
            ),
          ],
        ),
      ),
    );

/// Una fila de servicio: nombre, plazo y "desde US$X".
class FlServicioFila extends StatelessWidget {
  const FlServicioFila({
    super.key,
    required this.servicio,
    this.ultima = false,
    this.onTap,
  });

  final ServicioFreelancer servicio;
  final bool ultima;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = servicio;
    return cpClic(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: ultima
              ? null
              : const Border(bottom: BorderSide(color: flLinea)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.titulo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                      ),
                      if (!s.activo) ...[
                        const SizedBox(width: 8),
                        Text(
                          tr('Pausado'),
                          style: const TextStyle(
                              fontSize: 12, color: cpTexto2),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('Entrega en {1}', {'1': s.plazoTexto}),
                    style: const TextStyle(fontSize: 13, color: cpTexto2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  tr('desde'),
                  style: const TextStyle(fontSize: 11.5, color: cpTexto2),
                ),
                Text(
                  s.precioTexto,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: cpInk,
                  ),
                ),
              ],
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              const Icon(CupertinoIcons.chevron_right,
                  size: 15, color: cpTexto2),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lista de servicios ya cargada.
class FlServiciosLista extends StatelessWidget {
  const FlServiciosLista({
    super.key,
    required this.servicios,
    this.onTap,
    this.vacio,
  });

  final List<ServicioFreelancer> servicios;
  final void Function(ServicioFreelancer)? onTap;
  final String? vacio;

  @override
  Widget build(BuildContext context) {
    if (servicios.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
        child: Text(
          vacio ?? tr('Todavía no hay servicios cargados.'),
          style: const TextStyle(fontSize: 13.5, color: cpTexto2),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < servicios.length; i++)
          FlServicioFila(
            servicio: servicios[i],
            ultima: i == servicios.length - 1,
            onTap: onTap == null ? null : () => onTap!(servicios[i]),
          ),
      ],
    );
  }
}

/// Reseñas: se activan cuando haya trabajos cobrados por Mploya.
class FlResenasProximamente extends StatelessWidget {
  const FlResenasProximamente({super.key, required this.propio});

  /// true: lo ve el freelancer en su perfil. false: lo ve una empresa.
  final bool propio;

  @override
  Widget build(BuildContext context) {
    return FlSeccion(
      titulo: tr('Reseñas'),
      padding: const EdgeInsets.all(16),
      accion: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F4F8),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          tr('Próximamente'),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: cpTexto2,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFDDF7EC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cpInk, width: 1.5),
              ),
              child: const Icon(CupertinoIcons.checkmark_shield,
                  size: 20, color: cpInk),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                propio
                    ? tr('Cuando cobres un trabajo por Mploya, la empresa te deja su reseña y sumás el sello Trabajo verificado. Eso te sube en el feed.')
                    : tr('Todavía no tiene trabajos cobrados por Mploya. Las reseñas y el sello Trabajo verificado salen solo de esos trabajos.'),
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: cpTexto2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso de datos de contacto ocultos (perfil visto por empresa y chat).
class FlAvisoContactoOculto extends StatelessWidget {
  const FlAvisoContactoOculto({super.key, this.texto});

  final String? texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(CupertinoIcons.lock, size: 16, color: cpInk),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto ??
                  tr('Su teléfono y su mail no se muestran. Le escribís por Mploya.'),
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: cpTexto2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
