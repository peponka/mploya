import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../l10n/tr.dart';
import '../../theme/mploya_tokens.dart';
import '../../widgets/ds/mp_banda.dart';
import '../../widgets/candidato/cand_pagina.dart' show cpInk, cpFondo;
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/headhunter/hh_menu_cuenta.dart';
import 'headhunter_busquedas_screen.dart';
import 'headhunter_clients_screen.dart';
import 'headhunter_dashboard_screen.dart';
import 'headhunter_interviews_screen.dart';
import 'headhunter_talent_pool_screen.dart';
import '../empresa/empresa_confidenciales_screen.dart';

/// Pestaña elegida dentro de "Búsquedas": 0 resumen, 1 búsquedas,
/// 2 clientes, 3 entrevistas. El Resumen va primero (1/12/2026): es lo que
/// orienta — cómo viene todo y qué sigue. Otras pantallas la usan para llevar directo a
/// Clientes o al Resumen (antes eran secciones aparte de la barra).
final hhTrabajoPestanaNotifier = ValueNotifier<int>(0);

/// "Búsquedas" del headhunter (navegación nueva, 1/12/2026).
///
/// Junta en un solo lugar lo que antes estaba repartido en la barra
/// (Panel, Clientes, Búsquedas) y escondido en Herramientas (Entrevistas):
/// todo es el mismo trabajo — clientes que piden búsquedas, candidatos que
/// se entrevistan y los números de cómo viene. Cada pestaña es la misma
/// pantalla de siempre, sin cambios de diseño.
class HeadhunterTrabajoScreen extends StatefulWidget {
  const HeadhunterTrabajoScreen({super.key});

  @override
  State<HeadhunterTrabajoScreen> createState() =>
      _HeadhunterTrabajoScreenState();
}

class _HeadhunterTrabajoScreenState extends State<HeadhunterTrabajoScreen> {
  // Se montan recién la primera vez que se abren, para no disparar las
  // consultas de las cuatro pantallas al entrar.
  final Set<int> _abiertas = {0};

  @override
  void initState() {
    super.initState();
    _abiertas.add(hhTrabajoPestanaNotifier.value);
    hhTrabajoPestanaNotifier.addListener(_cambio);
  }

  @override
  void dispose() {
    hhTrabajoPestanaNotifier.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() => _abiertas.add(hhTrabajoPestanaNotifier.value));
  }

  Widget _pantalla(int i) {
    if (!_abiertas.contains(i)) return const SizedBox.shrink();
    return switch (i) {
      0 => const HeadhunterDashboardScreen(),
      1 => const HeadhunterBusquedasScreen(),
      2 => const HeadhunterClientsScreen(),
      3 => const HeadhunterInterviewsScreen(),
      // Celular (2/12/2026): Talento vive acá porque en la barra de abajo su
      // lugar lo ocupa Perfil.
      _ => const HeadhunterTalentoScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final compu = MpShellScope.isDesktop(context);
    // (índice, nombre) en el orden en que se muestran. Talento (4) sólo en el
    // celular: en la compu sigue en la barra de arriba.
    final pestanas = <(int, String)>[
      (0, tr('Resumen')),
      (1, tr('Búsquedas')),
      if (!compu) (4, tr('Talento')),
      (2, tr('Clientes')),
      (3, tr('Entrevistas')),
    ];
    var actual = hhTrabajoPestanaNotifier.value;
    if (compu && actual == 4) actual = 0;

    // Celular (15/12/2026): encabezado azul noche de la portada, con el
    // título, la cuenta y las pestañas adentro.
    if (!compu) {
      final elegida = pestanas.indexWhere((p) => p.$1 == actual);
      return ColoredBox(
        color: cpFondo,
        child: Column(
          children: [
            MpBanda(
              titulo: tr('Búsquedas'),
              acciones: const [BotonCuentaHeadhunter(tam: 38)],
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
              abajo: MpBandaPestanas(
                textos: [for (final p in pestanas) p.$2],
                elegida: elegida < 0 ? 0 : elegida,
                onElegir: (i) =>
                    hhTrabajoPestanaNotifier.value = pestanas[i].$1,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: MpEnHub(
                  child: IndexedStack(
                    index: actual,
                    children: [for (var i = 0; i < 5; i++) _pantalla(i)],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final barra = Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < pestanas.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  HhPestana(
                    texto: pestanas[i].$2,
                    elegida: actual == pestanas[i].$1,
                    onTap: () =>
                        hhTrabajoPestanaNotifier.value = pestanas[i].$1,
                  ),
                ],
              ],
            ),
          ),
        ),
        // En el celular el menú de la cuenta va acá (en la compu está en la
        // barra de arriba).
        if (!compu) ...[
          const SizedBox(width: 10),
          const BotonCuentaHeadhunter(tam: 38),
        ],
      ],
    );

    return ColoredBox(
      color: cpFondo,
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1368),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      compu ? 32 : 16, compu ? 18 : 10, compu ? 32 : 16, 4),
                  child: barra,
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: IndexedStack(
                index: actual,
                children: [for (var i = 0; i < 5; i++) _pantalla(i)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HhPestana extends StatelessWidget {
  const HhPestana(
      {required this.texto, required this.elegida, required this.onTap});

  final String texto;
  final bool elegida;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: elegida,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // Elegida en amarillo, como en la portada (15/12/2026).
              color: elegida ? MpTokens.gold : const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                  color: elegida ? MpTokens.gold : const Color(0xFFD6DAE1),
                  width: 1.2),
            ),
            child: Text(
              texto,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: cpInk,
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Pestaña elegida dentro de "Talento": 0 públicos, 1 confidenciales.
final hhTalentoPestanaNotifier = ValueNotifier<int>(0);

/// "Talento" del headhunter (navegación nueva, 1/12/2026): el talento
/// público y los confidenciales, uno al lado del otro. Antes los
/// confidenciales estaban escondidos detrás de un link.
class HeadhunterTalentoScreen extends StatefulWidget {
  const HeadhunterTalentoScreen({super.key});

  @override
  State<HeadhunterTalentoScreen> createState() =>
      _HeadhunterTalentoScreenState();
}

class _HeadhunterTalentoScreenState extends State<HeadhunterTalentoScreen> {
  final Set<int> _abiertas = {0};

  @override
  void initState() {
    super.initState();
    _abiertas.add(hhTalentoPestanaNotifier.value);
    hhTalentoPestanaNotifier.addListener(_cambio);
  }

  @override
  void dispose() {
    hhTalentoPestanaNotifier.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() => _abiertas.add(hhTalentoPestanaNotifier.value));
  }

  @override
  Widget build(BuildContext context) {
    final compu = MpShellScope.isDesktop(context);
    final actual = hhTalentoPestanaNotifier.value;
    final pestanas = [tr('Públicos'), tr('Confidenciales')];

    return ColoredBox(
      color: cpFondo,
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1368),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      compu ? 32 : 16, compu ? 18 : 10, compu ? 32 : 16, 4),
                  child: Row(
                    children: [
                      for (var i = 0; i < pestanas.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        HhPestana(
                          texto: pestanas[i],
                          elegida: actual == i,
                          onTap: () => hhTalentoPestanaNotifier.value = i,
                        ),
                      ],
                      const Spacer(),
                      if (!compu && !MpEnHub.de(context))
                        const BotonCuentaHeadhunter(tam: 38),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: actual,
              children: [
                const HeadhunterTalentPoolScreen(),
                _abiertas.contains(1)
                    ? const EmpresaConfidencialesScreen()
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
