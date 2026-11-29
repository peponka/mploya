import 'package:flutter/cupertino.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/tr.dart';
import '../services/job_offer_service.dart';
import 'ds/mploya_ds.dart';

/// Contrato en PDF adjunto a una oferta (migración 063). Lo ven la empresa
/// dueña y el candidato; se abre con un link temporal de una hora.
class ContratoOfertaCard extends StatefulWidget {
  const ContratoOfertaCard({
    super.key,
    required this.oferta,
    this.leido,
    this.onLeidoChanged,
  });

  final JobOffer oferta;

  /// Solo del lado del candidato, con la oferta abierta: casilla "Leí el
  /// contrato", obligatoria para aceptar.
  final bool? leido;
  final ValueChanged<bool>? onLeidoChanged;

  @override
  State<ContratoOfertaCard> createState() => _ContratoOfertaCardState();
}

class _ContratoOfertaCardState extends State<ContratoOfertaCard> {
  bool _abriendo = false;
  String? _error;

  Future<void> _abrir() async {
    final ruta = widget.oferta.contractPath;
    if (ruta == null || _abriendo) return;
    setState(() {
      _abriendo = true;
      _error = null;
    });
    try {
      final url = await linkContratoOferta(ruta);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('abrir contrato: $e');
      if (mounted) setState(() => _error = tr('No pudimos abrir el contrato.'));
    }
    if (mounted) setState(() => _abriendo = false);
  }

  String _fecha(DateTime d) {
    final l = d.toLocal();
    String dd(int n) => n.toString().padLeft(2, '0');
    return '${dd(l.day)}/${dd(l.month)}/${l.year} ${dd(l.hour)}:${dd(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.oferta;
    if (o.contractPath == null) return const SizedBox.shrink();
    final s = context.mp;

    return Container(
      padding: const EdgeInsets.all(MpTokens.space16),
      decoration: BoxDecoration(
        color: s.card,
        borderRadius: BorderRadius.circular(MpTokens.radiusLG),
        border: Border.all(color: s.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.doc_text, size: 18, color: MpTokens.ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Contrato'),
                  style: MpTokens.label.copyWith(
                      color: s.text, fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              MpButton(
                label: tr('Abrir PDF'),
                variant: MpButtonVariant.outline,
                size: MpButtonSize.small,
                loading: _abriendo,
                onPressed: _abrir,
              ),
            ],
          ),
          if (o.contractAcceptedAt != null) ...[
            const SizedBox(height: MpTokens.space8),
            Text(
              tr('El candidato aceptó la oferta con este contrato el {1}.',
                  {'1': _fecha(o.contractAcceptedAt!)}),
              style: MpTokens.caption.copyWith(color: MpTokens.successDeep),
            ),
          ],
          if (widget.leido != null) ...[
            const SizedBox(height: MpTokens.space12),
            GestureDetector(
              onTap: () => widget.onLeidoChanged?.call(!widget.leido!),
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Icon(
                    widget.leido!
                        ? CupertinoIcons.checkmark_square_fill
                        : CupertinoIcons.square,
                    size: 20,
                    color: widget.leido! ? MpTokens.primary : s.textTertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('Leí el contrato y estoy de acuerdo'),
                      style: MpTokens.body.copyWith(color: s.text, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Queda registrado cuándo aceptaste. No reemplaza una firma digital con validez legal.'),
              style: MpTokens.micro.copyWith(color: s.textTertiary),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: MpTokens.space8),
            Text(_error!, style: MpTokens.caption.copyWith(color: MpTokens.danger)),
          ],
        ],
      ),
    );
  }
}
