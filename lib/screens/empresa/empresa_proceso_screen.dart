import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../widgets/candidato/cand_pagina.dart' show cpFondo;
import '../../widgets/ds/mp_banda.dart';
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../../widgets/empresa/empresa_header_actions.dart';
import '../headhunter/headhunter_trabajo_screen.dart' show HhPestana;
import 'empresa_dashboard_screen.dart';
import 'empresa_entrevistas_screen.dart';
import 'empresa_pipeline_screen.dart';
import 'empresa_vacantes_screen.dart';

/// Pestaña elegida dentro de "Candidatos" de la empresa: 0 resumen,
/// 1 candidatos, 2 entrevistas, 3 vacantes (sólo en el celular).
final empresaProcesoPestanaNotifier = ValueNotifier<int>(1);

/// "Candidatos" de la empresa (navegación nueva, 1/12/2026).
///
/// Junta todo el proceso de contratación: el Resumen (lo que antes era
/// "Inicio"/Panel), la lista de candidatos por etapa y la agenda de
/// entrevistas, que antes no estaba en ningún menú. Cada pestaña es la misma
/// pantalla de siempre, sin cambios de diseño.
class EmpresaProcesoScreen extends StatefulWidget {
  const EmpresaProcesoScreen({super.key, this.unreadNotifications = 0});

  final int unreadNotifications;

  @override
  State<EmpresaProcesoScreen> createState() => _EmpresaProcesoScreenState();
}

class _EmpresaProcesoScreenState extends State<EmpresaProcesoScreen> {
  final Set<int> _abiertas = {};

  @override
  void initState() {
    super.initState();
    _abiertas.add(empresaProcesoPestanaNotifier.value);
    empresaProcesoPestanaNotifier.addListener(_cambio);
  }

  @override
  void dispose() {
    empresaProcesoPestanaNotifier.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() => _abiertas.add(empresaProcesoPestanaNotifier.value));
  }

  Widget _pantalla(int i) {
    if (!_abiertas.contains(i)) return const SizedBox.shrink();
    return switch (i) {
      0 => EmpresaDashboardScreen(
          unreadNotifications: widget.unreadNotifications),
      1 => const EmpresaPipelineScreen(),
      2 => const EmpresaEntrevistasScreen(),
      // Celular (2/12/2026): Vacantes vive acá porque en la barra su lugar
      // lo ocupa Perfil.
      _ => const EmpresaVacantesScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final compu = MpShellScope.isDesktop(context);
    var actual = empresaProcesoPestanaNotifier.value;
    if (compu && actual == 3) actual = 0;
    // (índice, nombre) en el orden en que se muestran. Vacantes (3) sólo en
    // el celular: en la compu sigue en la barra de arriba.
    final pestanas = <(int, String)>[
      (0, tr('Resumen')),
      if (!compu) (3, tr('Vacantes')),
      (1, tr('Candidatos')),
      (2, tr('Entrevistas')),
    ];

    // Celular (15/12/2026): encabezado azul noche de la portada, con el
    // título, la campanita y "Tu empresa", y las pestañas adentro.
    if (!compu) {
      final i0 = pestanas.indexWhere((p) => p.$1 == actual);
      final elegida = i0 < 0 ? 0 : i0;
      return ColoredBox(
        color: cpFondo,
        child: Column(
          children: [
            MpBanda(
              titulo: tr('Candidatos'),
              acciones: const [EmpresaHeaderActions()],
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
              abajo: MpBandaPestanas(
                textos: [for (final p in pestanas) p.$2],
                elegida: elegida,
                onElegir: (i) =>
                    empresaProcesoPestanaNotifier.value = pestanas[i].$1,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: MpEnHub(
                  child: IndexedStack(
                    index: actual,
                    children: [for (var i = 0; i < 4; i++) _pantalla(i)],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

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
                  // Fila con scroll (no Wrap): en un Wrap cada pastilla se
                  // estiraba a todo el ancho.
                  child: Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    // Alineadas a la izquierda, como el título de arriba.
                    child: Row(
                      children: [
                        for (var i = 0; i < pestanas.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          HhPestana(
                            texto: pestanas[i].$2,
                            elegida: actual == pestanas[i].$1,
                            onTap: () => empresaProcesoPestanaNotifier.value =
                                pestanas[i].$1,
                          ),
                        ],
                      ],
                    ),
                  ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            // La barra de pestañas ya respetó el borde de arriba: las
            // pantallas de abajo no lo vuelven a sumar.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: IndexedStack(
                index: actual,
                children: [for (var i = 0; i < 4; i++) _pantalla(i)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
