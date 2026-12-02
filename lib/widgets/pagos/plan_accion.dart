import 'package:flutter/cupertino.dart';

import '../../config/features.dart';
import '../../l10n/tr.dart';
import '../../services/pagos_service.dart';
import '../candidato/cand_pagina.dart';

/// Botones del plan (Confidencial o Headhunter) según el estado real:
/// probar gratis, pagar el mes o sumar días. Con el cobro apagado muestra el
/// botón de siempre, desactivado.
class PlanAccion extends StatefulWidget {
  const PlanAccion({
    super.key,
    required this.productKey,
    required this.precio,
  });

  final String productKey;
  final String precio;

  @override
  State<PlanAccion> createState() => _PlanAccionState();
}

class _PlanAccionState extends State<PlanAccion> {
  final _pagos = PagosService.instance;
  EstadoPlan? _e;
  bool _cargando = kPagosActivos;
  bool _trabajando = false;
  String? _error;

  static const _meses = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];

  @override
  void initState() {
    super.initState();
    if (kPagosActivos) _leer();
  }

  Future<void> _leer() async {
    final e = await _pagos.miPlan();
    if (!mounted) return;
    setState(() {
      _e = e;
      _cargando = false;
    });
  }

  Future<void> _probar() async {
    setState(() {
      _trabajando = true;
      _error = null;
    });
    final error = await _pagos.empezarPrueba();
    if (!mounted) return;
    setState(() {
      _trabajando = false;
      _error = error;
    });
    await _leer();
  }

  Future<void> _pagar() async {
    setState(() {
      _trabajando = true;
      _error = null;
    });
    final error = await _pagos.comprar(widget.productKey);
    if (!mounted) return;
    setState(() {
      _trabajando = false;
      _error = error;
    });
  }

  String _fecha(DateTime d) => '${d.day} ${tr(_meses[d.month - 1])}';

  Widget _nota(String t) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          t,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, height: 1.4, color: cpTexto2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!kPagosActivos) {
      return cpPildora('${tr('Suscribirme')} · ${tr('Próximamente')}', null,
          lleno: true);
    }
    if (_cargando) return cpPildora('', null, lleno: true, cargando: true);

    final e = _e;
    final puedePagar = _pagos.puedeComprarAca;
    final hijos = <Widget>[];

    if (e != null && e.activo) {
      final hasta = e.hasta == null ? '' : _fecha(e.hasta!);
      hijos.add(Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFDDF6EA),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          e.enPrueba
              ? tr('Prueba gratis activa hasta el {f}', {'f': hasta})
              : tr('Plan activo hasta el {f}', {'f': hasta}),
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 14, fontWeight: FontWeight.w700, color: cpInk),
        ),
      ));
      hijos.add(const SizedBox(height: 12));
      if (puedePagar) {
        hijos.add(cpPildora(
          e.enPrueba
              ? '${tr('Pagar el mes')} · ${widget.precio}'
              : '${tr('Sumar 30 días')} · ${widget.precio}',
          _pagar,
          lleno: e.enPrueba,
          cargando: _trabajando,
        ));
        hijos.add(_nota(tr('Los días que te quedan se suman.')));
      }
    } else if (e != null && e.pruebaDisponible) {
      hijos.add(cpPildora(
        tr('Probar {n} días gratis', {'n': '${e.diasPrueba}'}),
        _probar,
        lleno: true,
        cargando: _trabajando,
      ));
      hijos.add(_nota(tr('Sin tarjeta. Cuando termine, seguís con {p} por mes o volvés al plan gratis.',
          {'p': widget.precio})));
      if (puedePagar) {
        hijos.add(const SizedBox(height: 10));
        hijos.add(cpPildora('${tr('Pagar ahora')} · ${widget.precio}',
            _trabajando ? null : _pagar));
      }
    } else if (puedePagar) {
      hijos.add(cpPildora('${tr('Pagar el mes')} · ${widget.precio}', _pagar,
          lleno: true, cargando: _trabajando));
      hijos.add(_nota(tr('30 días. Tarjeta, transferencia o efectivo, según tu país.')));
    }

    if (!puedePagar && (e == null || !e.pruebaDisponible)) {
      hijos.add(_nota(tr('Para pagar, entrá a mploya.ai desde el navegador.')));
    }
    if (_error != null) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(_error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Color(0xFFB42318))),
      ));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: hijos,
    );
  }
}
