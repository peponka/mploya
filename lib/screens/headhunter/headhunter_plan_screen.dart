import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../theme/mploya_tokens.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Precio acordado del Plan Headhunter (config/features.dart). El cobro
/// todavía no está conectado (`kPagosActivos = false`): la pantalla lo dice
/// y el botón de suscribirse queda desactivado.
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
              hhChip(tr('Cobro próximamente'), const Color(0xFFEDE7FF),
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
                  fontSize: 44,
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
            tr('Incluye tus clientes, búsquedas, Talent Pool, entrevistas y métricas. Hoy lo seguís usando sin cargo.'),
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
      ('👥', const Color(0xFFDDF6EA), tr('Talent Pool'),
          tr('Talento público de Mploya.')),
      ('📅', const Color(0xFFEDE7FF), tr('Entrevistas'),
          tr('Agendá y llevá tu agenda con candidatos.')),
      ('📊', const Color(0xFFFFE4DA), tr('Métricas y comisiones'),
          tr('Colocaciones, fees, cobrado y pendiente.')),
      ('🎥', const Color(0xFFE8F0FF), tr('Tu video'),
          tr('Presentate ante empresas y candidatos.')),
    ];
    final preguntas = [
      (tr('¿Tengo que pagar ahora?'),
          tr('No. El cobro todavía no está activo. Te vamos a avisar antes de que empiece.')),
      (tr('¿Qué pasa con mis datos cuando se active?'),
          tr('Tus clientes, búsquedas y colocaciones siguen como están.')),
      (tr('¿Las comisiones que cobro pasan por Mploya?'),
          tr('No. Mploya solo te ayuda a registrar tus fees; los cobrás vos directo a tu cliente.')),
      (tr('¿Puedo cancelar?'),
          tr('Sí. Cuando el cobro esté activo vas a poder darte de baja desde esta pantalla.')),
    ];

    return CandPaginaCompu(
      titulo: tr('Mi plan'),
      anchoMax: 1304,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(40, 38, 40, 38),
            decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 30),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      hhChip('⭐ ${tr('Plan Headhunter')}', cpInk,
                          const Color(0xFFFFFFFF)),
                      const SizedBox(height: 14),
                      Text(
                        tr('Todo para reclutar en un solo lugar'),
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 54,
                          height: 1.02,
                          letterSpacing: -1.2,
                          color: cpInk,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Text(
                          tr('Tus clientes, tus búsquedas, el talento y tus comisiones, sin planillas sueltas.'),
                          style: const TextStyle(
                              fontSize: 17, height: 1.5, color: Color(0xFF3A2A00)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 36),
                SizedBox(
                  width: 400,
                  child: Transform.rotate(
                    angle: 0.026,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: cpTarjeta(poster: true, radio: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(tr('Plan Headhunter'),
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: cpInk)),
                              const Spacer(),
                              hhChip(tr('Cobro próximamente'),
                                  const Color(0xFFEDE7FF), const Color(0xFF5B21B6)),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                kPrecioPlanHeadhunter,
                                style: TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 64,
                                  height: 1,
                                  color: cpInk,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(tr('por mes'),
                                    style: const TextStyle(
                                        fontSize: 15, color: cpTexto2)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr('El cobro todavía no está activo: hoy seguís usando todo sin cargo. Te avisamos antes de activarlo.'),
                            style: const TextStyle(
                                fontSize: 14, height: 1.45, color: cpTexto2),
                          ),
                          const SizedBox(height: 18),
                          cpPildora(
                              '${tr('Suscribirme')} · ${tr('Próximamente')}', null,
                              lleno: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 36),
          Text(tr('Qué incluye'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 32, color: cpInk)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            const gap = 16.0;
            final w = (c.maxWidth - gap * 2) / 3;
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
                                fontSize: 24,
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
                  fontFamily: MpTokens.serif, fontSize: 32, color: cpInk)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            const gap = 16.0;
            final w = (c.maxWidth - gap) / 2;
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
