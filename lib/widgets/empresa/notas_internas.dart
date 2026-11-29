import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;

import '../../l10n/tr.dart';
import '../../services/notas_internas_service.dart';
import '../ds/adaptive_sheet.dart';
import '../ds/mploya_ds.dart';

/// Notas internas de la empresa sobre un candidato. El candidato no las ve
/// nunca (policy de `candidate_notes`, migración 062).
class NotasInternasCard extends StatefulWidget {
  const NotasInternasCard({super.key, required this.candidatoId});

  final String candidatoId;

  @override
  State<NotasInternasCard> createState() => _NotasInternasCardState();
}

class _NotasInternasCardState extends State<NotasInternasCard> {
  final _texto = TextEditingController();
  List<NotaInterna> _notas = const [];
  bool _cargando = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(covariant NotasInternasCard old) {
    super.didUpdateWidget(old);
    if (old.candidatoId != widget.candidatoId) {
      _texto.clear();
      _cargar();
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final n = await NotasInternasService.de(widget.candidatoId);
      if (!mounted) return;
      setState(() {
        _notas = n;
        _cargando = false;
      });
    } catch (e) {
      debugPrint('notas internas: $e');
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = tr('No pudimos cargar las notas.');
      });
    }
  }

  Future<void> _agregar() async {
    final t = _texto.text.trim();
    if (t.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    try {
      await NotasInternasService.agregar(widget.candidatoId, t);
      _texto.clear();
      await _cargar();
    } catch (e) {
      debugPrint('notas internas · agregar: $e');
      if (mounted) setState(() => _error = tr('No pudimos guardar la nota.'));
    }
    if (mounted) setState(() => _guardando = false);
  }

  Future<void> _borrar(NotaInterna n) async {
    try {
      await NotasInternasService.borrar(n.id);
      if (!mounted) return;
      setState(() => _notas = _notas.where((x) => x.id != n.id).toList());
    } catch (e) {
      debugPrint('notas internas · borrar: $e');
    }
  }

  String _fecha(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    String dd(int n) => n.toString().padLeft(2, '0');
    final hoy = DateTime.now();
    final esHoy = l.year == hoy.year && l.month == hoy.month && l.day == hoy.day;
    final hora = '${dd(l.hour)}:${dd(l.minute)}';
    return esHoy ? tr('Hoy {1}', {'1': hora}) : '${dd(l.day)}/${dd(l.month)} $hora';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.mp;
    return Container(
      padding: const EdgeInsets.all(MpTokens.space16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(MpTokens.radiusLG),
        border: Border.all(color: const Color(0xFFF2D27A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.lock, size: 15, color: Color(0xFF8A6A00)),
              const SizedBox(width: 6),
              Text(
                tr('Notas internas'),
                style: MpTokens.label.copyWith(
                  color: s.text,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            tr('Solo las ve tu empresa. El candidato no se entera.'),
            style: MpTokens.caption.copyWith(color: s.textSecondary),
          ),
          const SizedBox(height: MpTokens.space12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MpTextField(
                  controller: _texto,
                  placeholder: tr('Ej: buena entrevista, pedir referencias'),
                  maxLines: 2,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: MpTokens.space8),
              MpButton(
                label: _guardando ? '…' : tr('Guardar'),
                onPressed: _texto.text.trim().isEmpty || _guardando ? null : _agregar,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: MpTokens.space8),
            Text(_error!, style: MpTokens.caption.copyWith(color: MpTokens.danger)),
          ],
          if (_cargando)
            const Padding(
              padding: EdgeInsets.only(top: MpTokens.space12),
              child: CupertinoActivityIndicator(),
            )
          else
            for (final n in _notas)
              Padding(
                padding: const EdgeInsets.only(top: MpTokens.space12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            n.texto,
                            style: MpTokens.body.copyWith(color: s.text, fontSize: 14.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _fecha(n.creada),
                            style: MpTokens.micro.copyWith(color: s.textTertiary),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: tr('Borrar nota'),
                      child: GestureDetector(
                        onTap: () => _borrar(n),
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(CupertinoIcons.trash, size: 15, color: Color(0xFF8A93A3)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Las mismas notas en una hoja, para abrir desde el pipeline.
Future<void> mostrarNotasInternas(
  BuildContext context, {
  required String candidatoId,
  required String nombreCandidato,
}) {
  return showCupertinoModalPopup<void>(
    context: context,
    builder: (ctx) {
      final ancho = MediaQuery.of(ctx).size.width;
      return Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: ancho > 640 ? 560 : ancho),
          child: MpSurface(
            style: MpSurfaceStyle.light,
            child: Builder(builder: (context) {
              final s = context.mp;
              return Container(
                decoration: BoxDecoration(
                  color: s.bg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(MpTokens.radiusXL),
                  ),
                ),
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.85,
                ),
                padding: EdgeInsets.only(
                  left: MpTokens.screenPadding,
                  right: MpTokens.screenPadding,
                  top: MpTokens.space16,
                  bottom: MediaQuery.of(context).viewInsets.bottom + MpTokens.space24,
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          nombreCandidato,
                          style: MpTokens.h2.copyWith(color: s.text),
                        ),
                        const SizedBox(height: MpTokens.space12),
                        NotasInternasCard(candidatoId: candidatoId),
                        const SizedBox(height: MpTokens.space12),
                        MpButton(
                          label: tr('Cerrar'),
                          expand: true,
                          variant: MpButtonVariant.ghost,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      );
    },
  );
}
