import 'package:flutter/cupertino.dart';

import '../../config/features.dart';
import '../../l10n/tr.dart';
import '../../widgets/pagos/plan_accion.dart';
import '../../theme/mploya_tokens.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Precio del Plan Headhunter (catálogo `payment_products`, 30 días).
/// Con `kPagosActivos = false` la pantalla dice que el cobro no está activo;
/// con el cobro activo ofrece 15 días gratis sin tarjeta y pagar el mes.
const kPrecioPlanHeadhunter = 'US\$99';

/// Tarjeta chica del plan para el Panel (muestra aprobada 26/11/2026).
class HhTarjetaPlan extends StatelessWidget {
  const HhTarjetaPlan({super.key, required this.onVer});

  final VoidCallback onVer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: cpTarjeta(poster: true, radio: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              hhChip('⭐ ${tr('Plan Headhunter')}', cpInk, const Color(0xFFFFFFFF)),
              const Spacer(),
              hhChip(
                  kPagosActivos
                      ? tr('15 días gratis')
                      : tr('Cobro próximamente'),
                  const Color(0xFFEDE7FF),
                  const Color(0xFF5B21B6)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                kPrecioPlanHeadhunter,
                style: TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 38,
                  height: 1,
                  color: cpInk,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(tr('por mes'),
                    style: const TextStyle(fontSize: 14, color: cpTexto2)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            kPagosActivos
                ? tr('Incluye tus clientes, búsquedas, talento, entrevistas y métricas. Probalo 15 días gratis, sin tarjeta.')
                : tr('Incluye tus clientes, búsquedas, talento, entrevistas y métricas. Hoy lo seguís usando sin cargo.'),
            style: const TextStyle(fontSize: 13.5, height: 1.45, color: cpTexto2),
          ),
          const SizedBox(height: 14),
          cpPildora('${tr('Ver mi plan')} →', onVer, alto: 42),
        ],
      ),
    );
  }
}

/// Pantalla "Mi plan" del headhunter (muestra aprobada 26/11/2026).
class HeadhunterPlanScreen extends StatelessWidget {
  const HeadhunterPlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final incluye = [
      ('🏢', const Color(0xFFFFF4D6), tr('Clientes'),
          tr('Cargá las empresas para las que reclutás.')),
      ('🔎', const Color(0xFFE8F0FF), tr('Búsquedas'),
          tr('Publicá y seguí el avance de cada búsqueda.')),
      ('👥', const Color(0xFFDDF6EA), tr('Talento'),
          tr('Talento público de Mploya.')),
      ('📅', const Color(0xFFEDE7FF), tr('Entrevistas'),
          tr('Agendá y llevá tu agenda con candidatos.')),
      ('📊', const Color(0xFFFFE4DA), tr('Métricas y comisiones'),
          tr('Colocaciones, fees, cobrado y pendiente.')),
      ('🎥', const Color(0xFFE8F0FF), tr('Tu video'),
          tr('Presentate ante empresas y candidatos.')),
    ];
    final preguntas = [
      kPagosActivos
          ? (tr('¿Tengo que pagar ahora?'),
              tr('No. Tenés 15 días gratis, sin tarjeta. Después pagás el mes con tarjeta, transferencia o efectivo, según tu país.'))
          : (tr('¿Tengo que pagar ahora?'),
              tr('No. El cobro todavía no está activo. Te vamos a avisar antes de que empiece.')),
      (tr('¿Qué pasa con mis datos cuando se active?'),
          tr('Tus clientes, búsquedas y colocaciones siguen como están.')),
      (tr('¿Las comisiones que cobro pasan por Mploya?'),
          tr('No. Mploya solo te ayuda a registrar tus fees; los cobrás vos directo a tu cliente.')),
      (tr('¿Desbloquear un confidencial está incluido en el plan?'),
          tr('No. Se paga aparte, con créditos, cada vez que querés ver quién es una persona confidencial.')),
      kPagosActivos
          ? (tr('¿Puedo cancelar?'),
              tr('No hace falta: el plan no se renueva solo. Si no pagás el mes siguiente, volvés al plan gratis y tus datos quedan guardados.'))
          : (tr('¿Puedo cancelar?'),
              tr('Sí. Cuando el cobro esté activo vas a poder darte de baja desde esta pantalla.')),
    ];

    return CandPaginaCompu(
      titulo: tr('Mi plan'),
      anchoMax: 1304,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 2/12/2026: en el celular texto y precio van uno debajo del otro
          // (antes en una fila y el título quedaba letra por letra).
          LayoutBuilder(builder: (context, c) {
            final angosto = c.maxWidth < 760;
            final textos = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                hhChip('⭐ ${tr('Plan Headhunter')}', cpInk,
                    const Color(0xFFFFFFFF)),
                const SizedBox(height: 14),
                Text(
                  tr('Todo para reclutar en un solo lugar'),
                  style: TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: angosto ? 34 : 54,
                    height: 1.05,
                    letterSpacing: angosto ? -0.6 : -1.2,
                    color: cpInk,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Text(
                    tr('Tus clientes, tus búsquedas, el talento y tus comisiones, sin planillas sueltas.'),
                    style: TextStyle(
                        fontSize: angosto ? 15.5 : 17,
                        height: 1.5,
                        color: const Color(0xFF3A2A00)),
                  ),
                ),
              ],
            );
            final precio = Container(
              padding: EdgeInsets.all(angosto ? 20 : 24),
              decoration: cpTarjeta(poster: true, radio: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(tr('Plan Headhunter'),
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: cpInk)),
                      ),
                      const SizedBox(width: 8),
                      const Spacer(),
                      hhChip(
                          kPagosActivos
                              ? tr('Mes a mes')
                              : tr('Cobro próximamente'),
                          const Color(0xFFEDE7FF),
                          const Color(0xFF5B21B6)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        kPrecioPlanHeadhunter,
                        style: TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: angosto ? 48 : 64,
                          height: 1,
                          color: cpInk,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(tr('por mes'),
                            style:
                                const TextStyle(fontSize: 15, color: cpTexto2)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    kPagosActivos
                        ? tr('Se paga por 30 días, sin renovación automática. Te avisamos antes de que venza.')
                        : tr('El cobro todavía no está activo: hoy seguís usando todo sin cargo. Te avisamos antes de activarlo.'),
                    style: const TextStyle(
                        fontSize: 14, height: 1.45, color: cpTexto2),
                  ),
                  const SizedBox(height: 18),
                  const PlanAccion(
                    productKey: 'plan_headhunter',
                    precio: kPrecioPlanHeadhunter,
                  ),
                ],
              ),
            );
            return Container(
              padding: angosto
                  ? const EdgeInsets.fromLTRB(20, 24, 20, 20)
                  : const EdgeInsets.fromLTRB(40, 38, 40, 38),
              decoration:
                  cpTarjeta(poster: true, color: cpAmarillo, radio: angosto ? 24 : 30),
              child: angosto
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [textos, const SizedBox(height: 20), precio],
                    )
                  : Row(
                      children: [
                        Expanded(child: textos),
                        const SizedBox(width: 36),
                        SizedBox(
                          width: 400,
                          child: Transform.rotate(angle: 0.026, child: precio),
                        ),
                      ],
                    ),
            );
          }),
          const SizedBox(height: 36),
          // Qué es gratis y qué pide el plan, con la regla real (28/11/2026).
          // Antes la página listaba secciones pero no decía qué se cobra.
          Text(tr('Qué es gratis y qué pide el plan'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 27.5, color: cpInk)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final angosto = c.maxWidth < 760;
            Widget caja(String titulo, Color fondo, List<String> items) =>
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: fondo,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo,
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 20.5,
                              color: cpInk)),
                      const SizedBox(height: 10),
                      for (final it in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('•  $it',
                              style: const TextStyle(
                                  fontSize: 15, height: 1.4, color: cpInk)),
                        ),
                    ],
                  ),
                );
            final gratis = caja(tr('Gratis'), const Color(0xFFDDF6EA), [
              tr('Mirar el feed: candidatos, confidenciales y empresas.'),
              tr('Ver perfiles y videos de candidatos y empresas.'),
              tr('Ver puesto, habilidades y sueldo de un confidencial.'),
            ]);
            final plan = caja(tr('Con el Plan Headhunter'),
                const Color(0xFFFFF4D6), [
              tr('Escribirle a un candidato o a una empresa.'),
              tr('Marcar "Me interesa".'),
              tr('Responder a quien te escribió.'),
            ]);
            final aparte = caja(tr('Aparte, con créditos'),
                const Color(0xFFEDE7FF), [
              tr('Desbloquear un confidencial para ver su nombre, foto, empresa y video.'),
            ]);
            if (angosto) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  gratis,
                  const SizedBox(height: 12),
                  plan,
                  const SizedBox(height: 12),
                  aparte,
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: gratis),
                  const SizedBox(width: 16),
                  Expanded(child: plan),
                  const SizedBox(width: 16),
                  Expanded(child: aparte),
                ],
              ),
            );
          }),
          const SizedBox(height: 36),
          Text(tr('Qué incluye'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 27.5, color: cpInk)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            const gap = 16.0;
            final cols = c.maxWidth < 520 ? 1 : (c.maxWidth < 860 ? 2 : 3);
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final it in incluye)
                  Container(
                    width: w,
                    height: 160,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: it.$2,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cpIcono(it.$1, tam: 46),
                        const Spacer(),
                        Text(it.$3,
                            style: const TextStyle(
                                fontFamily: MpTokens.serif,
                                fontSize: 20.5,
                                color: cpInk)),
                        Text(it.$4,
                            style: const TextStyle(
                                fontSize: 14, color: cpTexto2)),
                      ],
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: 36),
          Text(tr('Preguntas frecuentes'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 27.5, color: cpInk)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            const gap = 16.0;
            final w = c.maxWidth < 620 ? c.maxWidth : (c.maxWidth - gap) / 2;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final p in preguntas)
                  Container(
                    width: w,
                    padding: const EdgeInsets.all(20),
                    decoration: cpTarjeta(radio: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.$1,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: cpInk)),
                        const SizedBox(height: 6),
                        Text(p.$2,
                            style: const TextStyle(
                                fontSize: 14.5, height: 1.5, color: cpTexto2)),
                      ],
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
