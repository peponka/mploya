import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/tr.dart';
import '../services/invita_service.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/invita/invita.dart';

/// Invitá y ganá (rediseño 3/12/2026, Pedro).
///
/// Ganan los dos cuando la persona invitada da su primer paso (video o primera
/// vacante/búsqueda). El premio lo entrega la base cada 30 minutos (072).
class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  ResumenInvita? _r;
  bool _cargando = true;
  String? _aviso;
  final _codigoCtrl = TextEditingController();
  bool _canjeando = false;
  String? _errorCanje;

  String get _uid => Supabase.instance.client.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _codigoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final r = await InvitaService.instance.cargar();
    if (mounted) setState(() {
      _r = r;
      _cargando = false;
    });
  }

  String get _link =>
      _r == null ? InvitaService.base : InvitaService.instance.linkInvitacion(_r!.codigo);

  String get _texto => tr(
      'Te invito a Mploya: las empresas te conocen por video, no por un CV. Es gratis.\n\n{1}',
      {'1': _link});

  void _mostrar(String t) {
    setState(() => _aviso = t);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _aviso == t) setState(() => _aviso = null);
    });
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _link));
    HapticFeedback.selectionClick();
    _mostrar(tr('Link copiado'));
  }

  Future<void> _whatsapp() => launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_texto)}'),
      mode: LaunchMode.externalApplication);

  Future<void> _canjear() async {
    final c = _codigoCtrl.text.trim();
    if (c.isEmpty) return;
    setState(() {
      _canjeando = true;
      _errorCanje = null;
    });
    final ok = await InvitaService.instance.canjear(c);
    if (!mounted) return;
    setState(() {
      _canjeando = false;
      _errorCanje = ok ? null : tr('Ese código no existe o ya usaste uno.');
      if (ok) _r = InvitaService.instance.ultimo;
    });
    if (ok) _mostrar(tr('¡Listo! Ganás tu premio cuando des tu primer paso.'));
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cpBarraInterna(context, tr('Invitá y ganá')),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: _cargando
                ? const Center(child: CupertinoActivityIndicator(radius: 14))
                : _r == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(tr('No pudimos cargar tus invitaciones. Probá de nuevo en un rato.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15, color: cpTexto2)),
                        ),
                      )
                    : _contenido(_r!),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contenido(ResumenInvita r) {
    final premio = InvitaService.premio(r.esEmpresa);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Portada ──
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                  decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          cpIcono('🎁', tam: 52),
                          const Spacer(),
                          FundadorPill(userId: _uid),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(tr('Invitá y ganan los dos'),
                          style: const TextStyle(
                              fontFamily: 'Titulos',
                              fontSize: 29,
                              height: 1.05,
                              letterSpacing: -0.6,
                              color: cpInk)),
                      const SizedBox(height: 8),
                      Text(
                        tr('Cuando alguien se suma con tu link y da su primer paso, vos y esa persona ganan {1}.',
                            {'1': premio}),
                        style: const TextStyle(fontSize: 15.5, height: 1.4, color: cpInk),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: cpNumeroChico('${r.invitados}', tr('se sumaron'), const Color(0xFFFFFFFF))),
                          const SizedBox(width: 10),
                          Expanded(child: cpNumeroChico('${r.premiados}/${r.tope}', tr('premios ganados'), cpVerde)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // ── Tu link ──
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  decoration: cpTarjeta(radio: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(tr('Tu link de invitación'),
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cpTexto2)),
                      const SizedBox(height: 8),
                      cpClic(
                        onTap: _copiar,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                          decoration: BoxDecoration(
                            color: cpFondo,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE6E7EB)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(_link,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: cpInk)),
                              ),
                              const SizedBox(width: 8),
                              const Icon(CupertinoIcons.doc_on_doc, size: 18, color: cpInk),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(tr('Código: {1}', {'1': r.codigo}),
                          style: const TextStyle(fontSize: 12.5, color: cpTexto2)),
                      const SizedBox(height: 14),
                      cpPildora(tr('Invitar por WhatsApp'), _whatsapp, lleno: true, alto: 50),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: cpPildora(tr('Copiar link'), _copiar, alto: 46)),
                          const SizedBox(width: 10),
                          Expanded(child: cpPildora(tr('Más opciones'), compartirInvitacion, alto: 46)),
                        ],
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        child: _aviso == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(_aviso!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF14A06A))),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // ── Cómo funciona ──
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                  decoration: cpTarjeta(radio: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(tr('Cómo funciona'),
                          style: const TextStyle(fontFamily: 'Titulos', fontSize: 19, color: cpInk)),
                      const SizedBox(height: 6),
                      _paso(1, tr('Mandá tu link'), tr('Por WhatsApp, redes o donde quieras.')),
                      _paso(2, tr('Se registra en Mploya'), tr('Candidato, empresa o headhunter: cualquiera suma.')),
                      _paso(3, tr('Da su primer paso'),
                          tr('Graba su video o publica su primera vacante o búsqueda.')),
                      _paso(4, tr('Ganan los dos'),
                          tr('Empresas y headhunters: 5 créditos. Candidatos: 7 días destacados.')),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr('Hasta {1} premios por persona. Si invitás más, igual suman a la comunidad.', {'1': r.tope}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, height: 1.35, color: cpTexto2),
                ),

                // ── ¿Te invitaron? ──
                if (r.puedoCanjear) ...[
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    decoration: cpTarjeta(radio: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('¿Te invitó alguien?'),
                            style: const TextStyle(fontFamily: 'Titulos', fontSize: 19, color: cpInk)),
                        const SizedBox(height: 4),
                        Text(tr('Poné su código y ganás tu premio cuando des tu primer paso.'),
                            style: const TextStyle(fontSize: 14, height: 1.35, color: cpTexto2)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: CupertinoTextField(
                                controller: _codigoCtrl,
                                placeholder: 'MPL-XXXXXX',
                                textCapitalization: TextCapitalization.characters,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cpInk),
                                decoration: BoxDecoration(
                                  color: cpFondo,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFD9DBE0)),
                                ),
                                onSubmitted: (_) => _canjear(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            cpPildora(tr('Usar'), _canjear, lleno: true, alto: 48, cargando: _canjeando),
                          ],
                        ),
                        if (_errorCanje != null) ...[
                          const SizedBox(height: 8),
                          Text(_errorCanje!,
                              style: const TextStyle(fontSize: 13, color: Color(0xFFD13B3B))),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _paso(int n, String titulo, String detalle) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cpInk,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$n',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cpInk)),
                  const SizedBox(height: 2),
                  Text(detalle, style: const TextStyle(fontSize: 13.5, height: 1.35, color: cpTexto2)),
                ],
              ),
            ),
          ],
        ),
      );
}
