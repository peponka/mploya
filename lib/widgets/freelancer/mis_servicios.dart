import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../screens/freelancer/freelancer_servicio_screen.dart';
import '../../services/freelancer_service.dart';
import '../candidato/cand_pagina.dart';
import 'freelancer_ui.dart';

/// Bloque del perfil propio del freelancer: "Mis servicios", "Trabajos
/// anteriores" (el portfolio de siempre) y "Reseñas" (todavía inactivas).
class FlPerfilPropioFreelancer extends StatelessWidget {
  const FlPerfilPropioFreelancer({
    super.key,
    required this.piezasPortfolio,
    required this.onAbrirPortfolio,
  });

  final int piezasPortfolio;
  final VoidCallback onAbrirPortfolio;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FlMisServicios(),
          const SizedBox(height: 14),
          FlSeccion(
            titulo: tr('Trabajos anteriores'),
            accion: flAgregar(onAbrirPortfolio),
            child: cpClic(
              onTap: onAbrirPortfolio,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    cpIcono('🗂️', fondo: flVioletaClaro),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        piezasPortfolio == 0
                            ? tr('Sumá videos de trabajos que hiciste. Es lo que más convence.')
                            : tr(piezasPortfolio == 1 ? '1 trabajo cargado' : '{1} trabajos cargados',
                                {'1': piezasPortfolio}),
                        style: const TextStyle(
                            fontSize: 14, height: 1.35, color: cpTexto2),
                      ),
                    ),
                    const Icon(CupertinoIcons.chevron_forward,
                        size: 15, color: cpTexto2),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const FlResenasProximamente(propio: true),
        ],
      );
}

/// "Mis servicios" con alta, edición y borrado.
class FlMisServicios extends StatefulWidget {
  const FlMisServicios({super.key});

  @override
  State<FlMisServicios> createState() => _FlMisServiciosState();
}

class _FlMisServiciosState extends State<FlMisServicios> {
  List<ServicioFreelancer>? _servicios;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await FreelancerService.instance.misServicios();
      if (mounted) {
        setState(() {
          _servicios = l;
          _error = false;
        });
      }
    } catch (e) {
      debugPrint('mis servicios: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _abrir([ServicioFreelancer? s]) async {
    final cambio = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => FreelancerServicioScreen(servicio: s),
      ),
    );
    if (cambio == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final l = _servicios;
    final lleno = (l?.length ?? 0) >= kMaxServiciosFreelancer;
    return FlSeccion(
      titulo: tr('Mis servicios'),
      accion: l == null || lleno ? null : flAgregar(() => _abrir()),
      child: _error
          ? cpClic(
              onTap: _cargar,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  tr('No pudimos cargar tus servicios. Tocá para reintentar.'),
                  style: const TextStyle(fontSize: 14, color: cpTexto2),
                ),
              ),
            )
          : l == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: CupertinoActivityIndicator(),
                )
              : FlServiciosLista(
                  servicios: l,
                  onTap: _abrir,
                  vacio: tr('Todavía no cargaste servicios. Sumá uno con precio para que las empresas te encuentren.'),
                ),
    );
  }
}
