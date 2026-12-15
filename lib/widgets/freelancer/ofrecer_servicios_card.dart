import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../screens/freelancer/pasar_a_freelancer_screen.dart';
import '../candidato/cand_pagina.dart';
import 'freelancer_ui.dart';

/// Tarjeta del Perfil de candidato y confidencial (15/12/2026, Pedro): "Ofrecé
/// tus servicios como freelancer". Abre el paso a freelancer con la misma
/// cuenta.
class FlOfrecerServiciosCard extends StatelessWidget {
  const FlOfrecerServiciosCard({super.key});

  static Future<void> abrir(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(
        CupertinoPageRoute(builder: (_) => const PasarAFreelancerScreen()),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cpTarjeta(radio: 20, color: flVioletaClaro),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cpIcono('🧑‍💻', tam: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Ofrecé tus servicios como freelancer'),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: cpInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('Con tu misma cuenta. Contás qué hacés, grabás un video nuevo y cargás tu primer servicio.'),
                      style: const TextStyle(
                          fontSize: 13.5, height: 1.4, color: cpTexto2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          cpPildora(tr('Empezar'), () => abrir(context), lleno: true, alto: 44),
        ],
      ),
    );
  }
}
