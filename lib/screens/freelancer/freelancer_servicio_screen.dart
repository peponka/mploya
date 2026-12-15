import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../l10n/tr.dart';
import '../../services/freelancer_service.dart';
import '../../utils/ocultar_contacto.dart';
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/freelancer/freelancer_ui.dart';

/// Crear o editar un servicio del freelancer (pantalla aprobada 14/12/2026).
///
/// Con [registro] es el paso 3 de 3 del alta: "Tu primer servicio", con
/// "Publicar mi perfil" y "Agregar otro servicio". Sin [registro] es el
/// formulario normal desde "Mis servicios", con pausar y borrar.
class FreelancerServicioScreen extends StatefulWidget {
  const FreelancerServicioScreen({
    super.key,
    this.servicio,
    this.registro = false,
    this.alTerminar,
    this.alConfirmar,
    this.textoConfirmar,
  });

  final ServicioFreelancer? servicio;
  final bool registro;

  /// Sólo en el registro: qué hacer al publicar o saltar este paso.
  final VoidCallback? alTerminar;

  /// "Pasar a freelancer" (15/12/2026): en vez de guardar el servicio, se lo
  /// pasa a quien abrió la pantalla, que lo guarda junto con el cambio de rol.
  /// Devuelve el error a mostrar, o null si salió bien. Con esto no hay
  /// "Agregar otro" ni "Lo hago después": el primer servicio es obligatorio.
  final Future<String?> Function(ServicioFreelancer servicio)? alConfirmar;

  /// Texto del botón principal cuando hay [alConfirmar].
  final String? textoConfirmar;

  @override
  State<FreelancerServicioScreen> createState() =>
      _FreelancerServicioScreenState();
}

class _FreelancerServicioScreenState extends State<FreelancerServicioScreen> {
  final _titulo = TextEditingController();
  final _descripcion = TextEditingController();
  final _precio = TextEditingController();
  int _dias = 15;
  bool _activo = true;
  bool _guardando = false;
  String? _error;
  int _cargadosEnRegistro = 0;

  ServicioFreelancer? get _original => widget.servicio;

  @override
  void initState() {
    super.initState();
    final s = _original;
    if (s != null) {
      _titulo.text = s.titulo;
      _descripcion.text = s.descripcion ?? '';
      _precio.text = s.precioDesdeUsd == s.precioDesdeUsd.truncateToDouble()
          ? s.precioDesdeUsd.toInt().toString()
          : s.precioDesdeUsd.toStringAsFixed(2);
      _dias = s.diasEntrega;
      _activo = s.activo;
    }
    for (final c in [_titulo, _descripcion, _precio]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _titulo.dispose();
    _descripcion.dispose();
    _precio.dispose();
    super.dispose();
  }

  double? get _precioNumero =>
      double.tryParse(_precio.text.trim().replaceAll(',', '.'));

  String? _validar() {
    final t = _titulo.text.trim();
    if (t.length < 3) return tr('Poné un nombre de al menos 3 letras.');
    if (t.length > 80) return tr('El nombre puede tener hasta 80 letras.');
    if (_descripcion.text.trim().length > 600) {
      return tr('Lo que incluye puede tener hasta 600 letras.');
    }
    final p = _precioNumero;
    if (p == null || p <= 0) return tr('Poné desde cuánto cobrás, en dólares.');
    if (p > 9999999) return tr('Revisá el precio.');
    return null;
  }

  ServicioFreelancer _armar() => ServicioFreelancer(
        id: _original?.id ?? '',
        freelancerId: _original?.freelancerId ?? '',
        titulo: _titulo.text.trim(),
        descripcion: _descripcion.text.trim(),
        precioDesdeUsd: _precioNumero ?? 0,
        diasEntrega: _dias,
        orden: _original?.orden ?? _cargadosEnRegistro,
        activo: _activo,
      );

  Future<bool> _guardar() async {
    final e = _validar();
    if (e != null) {
      setState(() => _error = e);
      return false;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final confirmar = widget.alConfirmar;
      if (confirmar != null) {
        final error = await confirmar(_armar());
        if (error != null) {
          if (mounted) setState(() => _error = error);
          return false;
        }
        return true;
      }
      await FreelancerService.instance.guardar(_armar());
      return true;
    } catch (err) {
      debugPrint('servicio freelancer · guardar: $err');
      if (mounted) {
        setState(() => _error = err.toString().contains('max_10')
            ? tr('Podés tener hasta 10 servicios.')
            : tr('No pudimos guardar el servicio. Probá de nuevo.'));
      }
      return false;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _publicar() async {
    if (!await _guardar() || !mounted) return;
    if (widget.alConfirmar != null) return;
    if (widget.registro) {
      widget.alTerminar?.call();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _agregarOtro() async {
    if (!await _guardar() || !mounted) return;
    setState(() {
      _cargadosEnRegistro++;
      _titulo.clear();
      _descripcion.clear();
      _precio.clear();
      _dias = 15;
    });
    showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Servicio guardado')),
        content: Text(tr('Cargá el siguiente o publicá tu perfil.')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  Future<void> _borrar() async {
    final s = _original;
    if (s == null) return;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('¿Borrar este servicio?')),
        content: Text(tr('Deja de verse en tu perfil. No se puede deshacer.')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Borrar')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FreelancerService.instance.borrar(s.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('servicio freelancer · borrar: $e');
      if (mounted) {
        setState(() => _error = tr('No pudimos borrar el servicio.'));
      }
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final registro = widget.registro;
    final confirmando = widget.alConfirmar != null;
    final editando = _original != null;
    final hayContacto = tieneDatosDeContacto(_titulo.text) ||
        tieneDatosDeContacto(_descripcion.text);

    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: Column(
        children: [
          cpBarraInterna(
            context,
            registro
                ? ''
                : editando
                    ? tr('Editar servicio')
                    : tr('Nuevo servicio'),
            acciones: [
              if (registro && !confirmando)
                cpClic(
                  onTap: widget.alTerminar,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      tr('Lo hago después'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: cpTexto2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                      20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (registro) ...[
                      _pasos(),
                      const SizedBox(height: 16),
                      cpTitular(
                        tr('Tu primer servicio'),
                        bajada: tr('Lo que vendés, cuánto sale y en cuánto lo entregás.'),
                        tamano: 30,
                      ),
                      const SizedBox(height: 20),
                    ],
                    _etiqueta(tr('Nombre del servicio')),
                    _campo(
                      _titulo,
                      placeholder: tr('Ej.: Diseño de app móvil'),
                      max: 80,
                      fuerte: true,
                    ),
                    const SizedBox(height: 16),
                    _etiqueta(tr('Qué incluye')),
                    _campo(
                      _descripcion,
                      placeholder: tr('Ej.: Pantallas en Figma, prototipo navegable y dos rondas de cambios.'),
                      max: 600,
                      lineas: 3,
                    ),
                    if (hayContacto) ...[
                      const SizedBox(height: 10),
                      FlAvisoContactoOculto(
                        texto: tr('Los teléfonos, mails y redes se ocultan al guardar. Las empresas te escriben por Mploya.'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _precioCampo()),
                        const SizedBox(width: 12),
                        Expanded(child: _diasCampo()),
                      ],
                    ),
                    if (editando) ...[
                      const SizedBox(height: 16),
                      _activoFila(),
                    ],
                    const SizedBox(height: 22),
                    _vistaPrevia(),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        style: const TextStyle(
                            fontSize: 13.5, color: Color(0xFFB42318)),
                      ),
                    ],
                    const SizedBox(height: 22),
                    cpPildora(
                      confirmando
                          ? (widget.textoConfirmar ?? tr('Publicar mi perfil'))
                          : registro
                              ? tr('Publicar mi perfil')
                              : tr('Guardar servicio'),
                      _publicar,
                      lleno: true,
                      alto: 52,
                      cargando: _guardando,
                    ),
                    if (registro && !confirmando) ...[
                      const SizedBox(height: 10),
                      cpPildora(tr('Agregar otro servicio'),
                          _guardando ? null : _agregarOtro,
                          alto: 52),
                    ],
                    if (editando) ...[
                      const SizedBox(height: 6),
                      CupertinoButton(
                        onPressed: _guardando ? null : _borrar,
                        child: Text(
                          tr('Borrar servicio'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB42318),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pasos() => Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Expanded(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: cpInk,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          const SizedBox(width: 4),
          Text(
            tr('{1} de {2}', {'1': 3, '2': 3}),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: cpInk,
            ),
          ),
        ],
      );

  Widget _etiqueta(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: cpInk,
          ),
        ),
      );

  Widget _campo(
    TextEditingController c, {
    required String placeholder,
    required int max,
    int lineas = 1,
    bool fuerte = false,
  }) =>
      CupertinoTextField(
        controller: c,
        placeholder: placeholder,
        maxLength: max,
        maxLines: lineas,
        minLines: lineas,
        textCapitalization: TextCapitalization.sentences,
        padding: EdgeInsets.symmetric(
            horizontal: 14, vertical: lineas > 1 ? 12 : 15),
        style: TextStyle(
          fontSize: lineas > 1 ? 14.5 : 15,
          fontWeight: fuerte ? FontWeight.w500 : FontWeight.w400,
          color: cpInk,
          height: 1.45,
        ),
        placeholderStyle:
            const TextStyle(fontSize: 14.5, color: Color(0xFF7A8494)),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: fuerte ? cpInk : const Color(0xFFD6DAE1),
            width: fuerte ? 1.5 : 1,
          ),
        ),
      );

  Widget _precioCampo() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _etiqueta(tr('Precio desde')),
          CupertinoTextField(
            controller: _precio,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              LengthLimitingTextInputFormatter(10),
            ],
            placeholder: '0',
            prefix: const Padding(
              padding: EdgeInsets.only(left: 12),
              child: Text(
                'US\$',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: cpTexto2,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(6, 15, 12, 15),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cpInk,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD6DAE1)),
            ),
          ),
        ],
      );

  Widget _diasCampo() {
    Widget boton(IconData i, String etiqueta, VoidCallback? onTap) =>
        Semantics(
          button: true,
          label: etiqueta,
          child: cpClic(
            onTap: onTap,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F4F8),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(i,
                  size: 16,
                  color: onTap == null ? const Color(0xFFB8BFCA) : cpInk),
            ),
          ),
        );
    final paso = _dias < 15 ? 1 : (_dias < 60 ? 5 : 15);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _etiqueta(tr('Entrega en')),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFD6DAE1)),
          ),
          child: Row(
            children: [
              boton(CupertinoIcons.minus, tr('Menos días'),
                  _dias <= 1 ? null : () => setState(() {
                        _dias = (_dias - (_dias <= 15 ? 1 : paso)).clamp(1, 365);
                      })),
              Expanded(
                child: Text(
                  _dias == 1 ? tr('1 día') : tr('{1} días', {'1': _dias}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: cpInk,
                  ),
                ),
              ),
              boton(CupertinoIcons.add, tr('Más días'),
                  _dias >= 365 ? null : () => setState(() {
                        _dias = (_dias + paso).clamp(1, 365);
                      })),
            ],
          ),
        ),
      ],
    );
  }

  Widget _activoFila() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD6DAE1)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Visible en mi perfil'),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: cpInk,
                    ),
                  ),
                  Text(
                    tr('Si lo pausás, las empresas no lo ven.'),
                    style: const TextStyle(fontSize: 12.5, color: cpTexto2),
                  ),
                ],
              ),
            ),
            CupertinoSwitch(
              value: _activo,
              activeTrackColor: cpInk,
              onChanged: (v) => setState(() => _activo = v),
            ),
          ],
        ),
      );

  Widget _vistaPrevia() {
    final titulo = _titulo.text.trim();
    final vacio = titulo.isEmpty && (_precioNumero ?? 0) <= 0;
    final s = _armar();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Así lo ven las empresas'),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: cpTexto2,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cpInk, width: 1.5),
          ),
          child: vacio
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    tr('Completá el nombre y el precio para ver cómo queda.'),
                    style: const TextStyle(fontSize: 13.5, color: cpTexto2),
                  ),
                )
              : FlServicioFila(
                  servicio: ServicioFreelancer(
                    id: s.id,
                    freelancerId: s.freelancerId,
                    titulo: ocultarContacto(
                        titulo.isEmpty ? tr('Tu servicio') : titulo),
                    precioDesdeUsd: s.precioDesdeUsd,
                    diasEntrega: s.diasEntrega,
                  ),
                  ultima: true,
                ),
        ),
      ],
    );
  }
}
