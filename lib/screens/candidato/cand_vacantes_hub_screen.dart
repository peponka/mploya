import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../widgets/candidato/cand_pagina.dart' show cpFondo;
import '../../widgets/ds/mp_banda.dart';
import '../../widgets/ds/mp_desk.dart' show MpShellScope;
import '../headhunter/headhunter_trabajo_screen.dart' show HhPestana;
import '../jobs_screen.dart';
import '../mis_postulaciones_screen.dart';
import '../ofertas_recibidas_screen.dart';
import '../saved_jobs_screen.dart';

/// Pestaña elegida dentro de "Vacantes" del candidato: 0 buscar,
/// 1 postulaciones, 2 ofertas, 3 guardadas.
final candVacantesPestanaNotifier = ValueNotifier<int>(0);

/// Abre "Vacantes" en la pestaña pedida, desde cualquier pantalla: vuelve a
/// la barra y cambia de pestaña, en vez de apilar otra copia suelta.
void abrirVacantesCandidato(int pestana) {
  candVacantesPestanaNotifier.value = pestana;
  requestEmpresaTabNotifier.value = 1;
}

/// Abre "Red" (ya no está en la barra: se entra desde Perfil e Inicio).
void abrirRedCandidato() => requestEmpresaTabNotifier.value = 2;

/// "Vacantes" del candidato (navegación nueva, 1/12/2026).
///
/// Todo lo que tiene que ver con conseguir trabajo, junto: buscar, ver dónde
/// te postulaste, las ofertas que te llegaron y lo que guardaste. Antes las
/// tres últimas vivían escondidas en tarjetas del Perfil y se abrían sin la
/// barra. Cada pestaña es la misma pantalla de siempre.
class CandVacantesHubScreen extends StatefulWidget {
  const CandVacantesHubScreen({super.key});

  @override
  State<CandVacantesHubScreen> createState() => _CandVacantesHubScreenState();
}

class _CandVacantesHubScreenState extends State<CandVacantesHubScreen> {
  final Set<int> _abiertas = {};

  @override
  void initState() {
    super.initState();
    _abiertas.add(candVacantesPestanaNotifier.value);
    candVacantesPestanaNotifier.addListener(_cambio);
  }

  @override
  void dispose() {
    candVacantesPestanaNotifier.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() => _abiertas.add(candVacantesPestanaNotifier.value));
  }

  Widget _pantalla(int i, bool compu) {
    if (!_abiertas.contains(i)) return const SizedBox.shrink();
    final Widget p = switch (i) {
      0 => const JobsScreen(),
      1 => const MisPostulacionesScreen(),
      2 => const OfertasRecibidasScreen(),
      _ => const SavedJobsScreen(),
    };
    // Las listas en la compu no se estiran a todo el ancho: se leen mejor
    // centradas, al ancho del resto de las pantallas.
    if (!compu || i == 0) return p;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: p,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compu = MpShellScope.isDesktop(context);
    final actual = candVacantesPestanaNotifier.value;
    final pestanas = [
      tr('Buscar'),
      tr('Postulaciones'),
      tr('Ofertas'),
      tr('Guardadas'),
    ];

    // Celular (15/12/2026): encabezado azul noche de la portada, con el
    // título y las pestañas adentro.
    if (!compu) {
      return ColoredBox(
        color: cpFondo,
        child: Column(
          children: [
            MpBanda(
              titulo: tr('Vacantes'),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
              abajo: MpBandaPestanas(
                textos: pestanas,
                elegida: actual,
                onElegir: (i) => candVacantesPestanaNotifier.value = i,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: MpEnHub(
                  child: IndexedStack(
                    index: actual,
                    children: [for (var i = 0; i < 4; i++) _pantalla(i, compu)],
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
                constraints: BoxConstraints(maxWidth: compu ? 1180 : 1368),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      compu ? 32 : 16, compu ? 18 : 10, compu ? 32 : 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < pestanas.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            HhPestana(
                              texto: pestanas[i],
                              elegida: actual == i,
                              onTap: () =>
                                  candVacantesPestanaNotifier.value = i,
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
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: IndexedStack(
                index: actual,
                children: [for (var i = 0; i < 4; i++) _pantalla(i, compu)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
