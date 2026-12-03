import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/tr.dart';
import '../../screens/referral_screen.dart';
import '../../services/invita_service.dart';
import '../candidato/cand_pagina.dart';

/// Etapa 2 de marketing (3/12/2026, Pedro): insignia Fundador, banner
/// "Invitá y ganá" y tarjeta para compartir el perfil.

// ── Insignia Fundador ────────────────────────────────────────────────────────

/// Píldora "Fundador #N" para las primeras 1000 cuentas. No dibuja nada si la
/// cuenta no es fundadora.
class FundadorPill extends StatefulWidget {
  const FundadorPill({super.key, required this.userId, this.oscuro = false});
  final String userId;

  /// Para fondos oscuros (portada azul del perfil público).
  final bool oscuro;

  @override
  State<FundadorPill> createState() => _FundadorPillState();
}

class _FundadorPillState extends State<FundadorPill> {
  int? _n;

  @override
  void initState() {
    super.initState();
    InvitaService.instance.numeroFundador(widget.userId).then((n) {
      if (mounted && n != null) setState(() => _n = n);
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = _n;
    if (n == null) return const SizedBox.shrink();
    return Semantics(
      label: tr('Fundador número {1} de Mploya', {'1': n}),
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
        decoration: BoxDecoration(
          color: cpAmarillo,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: widget.oscuro ? const Color(0xFFFFFFFF) : cpInk,
              width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('⭐', style: TextStyle(fontSize: 12)),
            const SizedBox(width: 5),
            Text(tr('Fundador #{1}', {'1': n}),
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: cpInk)),
          ],
        ),
      ),
    );
  }
}

// ── Banner "Invitá y ganá" ───────────────────────────────────────────────────

/// Aparece en el Resumen cuando ya están hechos los primeros pasos.
class InvitaBanner extends StatefulWidget {
  const InvitaBanner({super.key, this.padding = EdgeInsets.zero});
  final EdgeInsets padding;

  @override
  State<InvitaBanner> createState() => _InvitaBannerState();
}

class _InvitaBannerState extends State<InvitaBanner> {
  bool _oculto = true;
  ResumenInvita? _r;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final oculto = await InvitaService.instance.bannerOculto();
    final r = oculto ? null : await InvitaService.instance.cargar();
    if (mounted) setState(() {
      _oculto = oculto;
      _r = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (_oculto || r == null) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: cpClic(
        onTap: () => Navigator.of(context).push(
            CupertinoPageRoute(builder: (_) => const ReferralScreen())),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 24),
          child: Row(
            children: [
              cpIcono('🎁', tam: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Invitá y ganá'),
                        style: const TextStyle(
                            fontFamily: 'Tinos', fontSize: 22, color: cpInk)),
                    const SizedBox(height: 2),
                    Text(
                      tr('Por cada persona que se sume y dé su primer paso, ganan los dos: {1}.',
                          {'1': InvitaService.premio(r.esEmpresa)}),
                      style: const TextStyle(
                          fontSize: 13.5, height: 1.35, color: cpInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  cpClic(
                    onTap: () async {
                      await InvitaService.instance.ocultarBanner();
                      if (mounted) setState(() => _oculto = true);
                    },
                    child: Semantics(
                      button: true,
                      label: tr('Ocultar'),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(CupertinoIcons.xmark,
                            size: 16, color: cpInk),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Icon(CupertinoIcons.chevron_right,
                      size: 18, color: cpInk),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Tarjeta para compartir el perfil ────────────────────────────────────────

bool _esConfidencial(String t) {
  final s = t.toLowerCase().trim();
  return s == 'stealth' || s.startsWith('confidenc') || s.startsWith('confidential');
}

/// Abre la hoja "Compartir perfil": muestra la tarjeta y deja compartirla
/// como imagen, por WhatsApp o copiar el link. El link lleva el código de
/// invitación de quien comparte, así que también suma como invitación.
Future<void> abrirCompartirPerfil(
  BuildContext context, {
  required String userId,
  required String nombre,
  required String headline,
  required String accountType,
  String? avatarUrl,
}) async {
  // Un perfil confidencial no se comparte con nombre: se comparte la
  // invitación a Mploya.
  if (_esConfidencial(accountType)) {
    await compartirInvitacion();
    return;
  }
  final codigo = await InvitaService.instance.miCodigo();
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Cerrar'),
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => _CompartirPerfil(
      userId: userId,
      nombre: nombre,
      headline: headline,
      empresa: accountType == 'empresa' || accountType == 'company',
      headhunter: accountType == 'headhunter',
      avatarUrl: avatarUrl,
      link: InvitaService.instance.linkPerfil(userId, codigo: codigo),
    ),
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

/// Comparte la invitación a Mploya con el código propio.
Future<void> compartirInvitacion() async {
  final r = await InvitaService.instance.cargar();
  final link = r == null
      ? InvitaService.base
      : InvitaService.instance.linkInvitacion(r.codigo);
  await Share.share(
    tr('Te invito a Mploya: las empresas te conocen por video, no por un CV. Es gratis.\n\n{1}',
        {'1': link}),
    subject: 'Mploya',
  );
}

class _CompartirPerfil extends StatefulWidget {
  const _CompartirPerfil({
    required this.userId,
    required this.nombre,
    required this.headline,
    required this.empresa,
    required this.headhunter,
    required this.link,
    this.avatarUrl,
  });
  final String userId;
  final String nombre;
  final String headline;
  final bool empresa;
  final bool headhunter;
  final String link;
  final String? avatarUrl;

  @override
  State<_CompartirPerfil> createState() => _CompartirPerfilState();
}

class _CompartirPerfilState extends State<_CompartirPerfil> {
  final _clave = GlobalKey();
  bool _generando = false;
  String? _aviso;

  String get _texto => widget.empresa
      ? tr('Conocé a {1} en Mploya y mirá su video.\n{2}',
          {'1': widget.nombre, '2': widget.link})
      : tr('Mirá el video de {1} en Mploya.\n{2}',
          {'1': widget.nombre, '2': widget.link});

  void _mostrar(String t) {
    setState(() => _aviso = t);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _aviso == t) setState(() => _aviso = null);
    });
  }

  Future<void> _compartirImagen() async {
    setState(() => _generando = true);
    try {
      final ro = _clave.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary) throw StateError('sin tarjeta');
      final img = await ro.toImage(pixelRatio: 3);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('sin imagen');
      await Share.shareXFiles(
        [
          XFile.fromData(bytes.buffer.asUint8List(),
              mimeType: 'image/png', name: 'mploya-perfil.png')
        ],
        text: _texto,
        subject: 'Mploya',
      );
    } catch (_) {
      // Navegadores sin "compartir archivos": queda el texto con el link.
      try {
        await Share.share(_texto, subject: 'Mploya');
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: widget.link));
        _mostrar(tr('Link copiado'));
      }
    } finally {
      if (mounted) setState(() => _generando = false);
    }
  }

  Future<void> _whatsapp() async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_texto)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: widget.link));
    HapticFeedback.selectionClick();
    _mostrar(tr('Link copiado'));
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: ancho < 440 ? ancho : 400),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: cpTarjeta(radio: 28, color: cpFondo),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(tr('Compartir perfil'),
                          style: const TextStyle(
                              fontFamily: 'Tinos',
                              fontSize: 26,
                              color: cpInk,
                              decoration: TextDecoration.none)),
                    ),
                    cpCirculo(CupertinoIcons.xmark,
                        () => Navigator.of(context).pop(),
                        etiqueta: tr('Cerrar'), tam: 36),
                  ],
                ),
                const SizedBox(height: 14),
                RepaintBoundary(
                  key: _clave,
                  child: _TarjetaPerfil(
                    userId: widget.userId,
                    nombre: widget.nombre,
                    headline: widget.headline,
                    empresa: widget.empresa,
                    headhunter: widget.headhunter,
                    avatarUrl: widget.avatarUrl,
                  ),
                ),
                const SizedBox(height: 16),
                cpPildora(tr('Compartir tarjeta'), _compartirImagen,
                    lleno: true, cargando: _generando, alto: 50),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                        child: cpPildora(tr('WhatsApp'), _whatsapp, alto: 46)),
                    const SizedBox(width: 10),
                    Expanded(
                        child:
                            cpPildora(tr('Copiar link'), _copiar, alto: 46)),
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
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF14A06A),
                                  decoration: TextDecoration.none)),
                        ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Si alguien se registra desde tu link, cuenta como invitación tuya.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: cpTexto2,
                      decoration: TextDecoration.none),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La imagen que se comparte: estilo póster de Mploya.
class _TarjetaPerfil extends StatelessWidget {
  const _TarjetaPerfil({
    required this.userId,
    required this.nombre,
    required this.headline,
    required this.empresa,
    required this.headhunter,
    this.avatarUrl,
  });
  final String userId;
  final String nombre;
  final String headline;
  final bool empresa;
  final bool headhunter;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final color = empresa ? cpVerde : (headhunter ? cpCeleste : cpAmarillo);
    final inicial =
        nombre.trim().isEmpty ? '?' : nombre.trim()[0].toUpperCase();
    final frase = empresa
        ? tr('Mirá nuestra empresa en video')
        : (headhunter
            ? tr('Conocé cómo trabajo, en video')
            : tr('Mirá mi video de presentación'));
    const sinSubrayado = TextDecoration.none;
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cpInk, width: 2),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cpInk,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('m',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFFFFF),
                        decoration: sinSubrayado)),
              ),
              const SizedBox(width: 8),
              const Text('Mploya',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cpInk,
                      decoration: sinSubrayado)),
              const Spacer(),
              FundadorPill(userId: userId),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFFFFFF),
              border: Border.all(color: cpInk, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: (avatarUrl ?? '').isEmpty
                ? Text(inicial,
                    style: const TextStyle(
                        fontFamily: 'Tinos',
                        fontSize: 40,
                        color: cpInk,
                        decoration: sinSubrayado))
                : Image.network(
                    avatarUrl!,
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Text(inicial,
                        style: const TextStyle(
                            fontFamily: 'Tinos',
                            fontSize: 40,
                            color: cpInk,
                            decoration: sinSubrayado)),
                  ),
          ),
          const SizedBox(height: 14),
          Text(nombre,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontFamily: 'Tinos',
                  fontSize: 32,
                  height: 1.05,
                  letterSpacing: -0.5,
                  color: cpInk,
                  decoration: sinSubrayado)),
          if (headline.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(headline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: cpInk,
                    decoration: sinSubrayado)),
          ],
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            decoration: BoxDecoration(
              color: cpInk,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                const Text('▶',
                    style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFFFFFFF),
                        decoration: sinSubrayado)),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(frase,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFFFFFF),
                          decoration: sinSubrayado)),
                ),
                const Text('app.mploya.ai',
                    style: TextStyle(
                        fontSize: 12,
                        color: Color(0xCCFFFFFF),
                        decoration: sinSubrayado)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
