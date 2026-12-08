import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../screens/candidate_profile_form_screen.dart';
import '../../screens/candidato/cand_vacantes_hub_screen.dart'
    show abrirVacantesCandidato;
import '../../screens/empresa/empresa_publicar_vacante_screen.dart';
import '../../screens/empresa/empresa_verificacion_screen.dart';
import '../../screens/headhunter/headhunter_client_form_screen.dart';
import '../../screens/headhunter/headhunter_edit_profile_screen.dart';
import '../../screens/headhunter/headhunter_publish_job_screen.dart';
import '../../screens/headhunter/headhunter_video_pitch_screen.dart';
import '../../screens/onboarding_pitch_screen.dart';
import '../../screens/stealth_profile_form_screen.dart';
import '../../services/primeros_pasos_service.dart';
import '../candidato/cand_pagina.dart';
import '../invita/invita.dart' show InvitaBanner;

/// Bienvenida, primeros pasos y festejos (3/12/2026, Pedro).

// ── Contenido por rol ────────────────────────────────────────────────────────

class _Rol {
  final String emoji;
  final Color color;
  final String frase;
  final List<(String, String)> beneficios;
  const _Rol(this.emoji, this.color, this.frase, this.beneficios);
}

_Rol _rol(String rol) => switch (rol) {
      'confidencial' => _Rol('🕶️', cpVioleta,
          tr('Buscá trabajo sin que nadie sepa quién sos.'), [
        ('🔒', tr('Tu nombre, tu foto y tu empresa quedan ocultos.')),
        ('✨', tr('La IA analiza tu video y te dice qué mejorar.')),
        ('🆓', tr('Para vos es gratis: paga la empresa que te desbloquea.')),
      ]),
      'empresa' => _Rol('🏢', cpVerde,
          tr('Conocé a tus candidatos antes de la primera entrevista.'), [
        ('🎥', tr('Candidatos con video, no solo un CV.')),
        ('✨', tr('La IA redacta tus vacantes y te dice qué candidato encaja mejor.')),
        ('📍', tr('Primero el talento que tenés cerca.')),
      ]),
      'headhunter' => _Rol('🎯', cpCeleste,
          tr('Tu cartera de talento, en video.'), [
        ('🗂️', tr('Clientes, búsquedas y pipeline en un solo lugar.')),
        ('✨', tr('Match con IA y entrevistas que la IA arma y resume.')),
        ('🔓', tr('Accedé al talento confidencial.')),
      ]),
      _ => _Rol('🎬', cpAmarillo,
          tr('Acá las empresas te conocen por video, no por un PDF.'), [
        ('🎥', tr('Un video de un minuto dice más que un CV.')),
        ('✨', tr('La IA analiza tu video y te dice qué mejorar.')),
        ('📍', tr('Primero las vacantes que tenés cerca.')),
      ]),
    };

// ── Adónde lleva cada paso ───────────────────────────────────────────────────

Future<void> abrirPaso(BuildContext context, String rol, String paso) async {
  final nav = Navigator.of(context);
  Future<void> ir(Widget w) =>
      nav.push(CupertinoPageRoute<void>(builder: (_) => w));
  switch (paso) {
    case 'video':
      await ir(rol == 'headhunter'
          ? const HeadhunterVideoPitchScreen()
          : OnboardingPitchScreen(isCompany: rol == 'empresa'));
    case 'foto' || 'habilidades' || 'titular' || 'ubicacion':
      await ir(switch (rol) {
        'headhunter' => const HeadhunterEditProfileScreen(),
        'confidencial' => const StealthProfileFormScreen(editando: true),
        _ => const CandidateProfileFormScreen(isEditing: true),
      });
    case 'logo' || 'descripcion':
      // La empresa edita su perfil desde la pestaña Perfil.
      nav.popUntil((r) => r.isFirst);
      requestEmpresaTabNotifier.value = 4;
    case 'vacante':
      await ir(const EmpresaPublicarVacanteScreen());
    case 'verificacion':
      await ir(const EmpresaVerificacionScreen());
    case 'busqueda':
      await ir(const HeadhunterPublishJobScreen());
    case 'cliente':
      await ir(const HeadhunterClientFormScreen());
    case 'postulacion':
      nav.popUntil((r) => r.isFirst);
      abrirVacantesCandidato(0);
  }
}

// ── Bienvenida ───────────────────────────────────────────────────────────────

/// Se llama al abrir la app: si la cuenta es nueva y no vio la bienvenida
/// en este dispositivo, se la muestra.
Future<void> bienvenidaAlAbrir(BuildContext context) async {
  final s = PrimerosPasosService.instance;
  final p = await s.cargar();
  if (p == null || !context.mounted) return;
  if (!await s.bienvenidaPendiente(p) || !context.mounted) return;
  await s.marcarBienvenidaVista();
  if (!context.mounted) return;
  final paso = await showGeneralDialog<String>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => _Bienvenida(p),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
  if (paso != null && context.mounted) await abrirPaso(context, p.rol, paso);
}

class _Bienvenida extends StatelessWidget {
  const _Bienvenida(this.p);
  final PrimerosPasos p;

  @override
  Widget build(BuildContext context) {
    final r = _rol(p.rol);
    final sig = p.siguiente;
    final ancho = MediaQuery.sizeOf(context).width;
    final movil = ancho < 600;
    final hola = p.nombre.isEmpty
        ? tr('¡Te damos la bienvenida!')
        : tr('¡Hola, {n}!', {'n': p.nombre});

    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: r.color,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: cpInk, width: 1.5),
                boxShadow: const [
                  BoxShadow(color: cpInk, offset: Offset(0, 5)),
                ],
              ),
              child: Text(r.emoji, style: const TextStyle(fontSize: 40)),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFE6E7EB)),
              ),
              child: Text(tr('Bienvenida a Mploya'),
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: cpTexto2)),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          hola,
          style: TextStyle(
            fontFamily: 'Tinos',
            fontSize: movil ? 38 : 44,
            height: 1.05,
            letterSpacing: -0.6,
            color: cpInk,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          r.frase,
          style: const TextStyle(fontSize: 17, height: 1.4, color: cpTexto2),
        ),
        const SizedBox(height: 20),
        for (final b in r.beneficios)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                cpIcono(b.$1, tam: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(b.$2,
                      style: const TextStyle(
                          fontSize: 15, height: 1.35, color: cpInk)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          decoration: cpTarjeta(radio: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Tus primeros pasos'),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: cpTexto2)),
              const SizedBox(height: 8),
              for (var i = 0; i < p.pasos.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      _Marca(numero: i + 1, hecho: p.pasos[i].hecho),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          p.pasos[i].titulo,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: p.pasos[i].hecho
                                ? FontWeight.w400
                                : FontWeight.w600,
                            color: p.pasos[i].hecho ? cpTexto2 : cpInk,
                            decoration: p.pasos[i].hecho
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        if (sig != null)
          cpPildora('${tr('Empezar')}: ${sig.titulo}',
              () => Navigator.of(context).pop(sig.id),
              lleno: true, alto: 52)
        else
          cpPildora(tr('Empezar'), () => Navigator.of(context).pop(),
              lleno: true, alto: 52),
        const SizedBox(height: 10),
        Center(
          child: cpClic(
            onTap: () => Navigator.of(context).pop(),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(tr('Explorar primero'),
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cpTexto2)),
            ),
          ),
        ),
      ],
    );

    return DefaultTextStyle(
      style: const TextStyle(
          color: cpInk, decoration: TextDecoration.none, fontSize: 15),
      child: Align(
        alignment: movil ? Alignment.bottomCenter : Alignment.center,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(context).height * (movil ? 0.94 : 0.9),
          ),
          child: Container(
            margin: movil ? EdgeInsets.zero : const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cpFondo,
              borderRadius: movil
                  ? const BorderRadius.vertical(top: Radius.circular(28))
                  : BorderRadius.circular(28),
              border: movil ? null : Border.all(color: cpInk, width: 1.5),
              boxShadow: movil
                  ? null
                  : const [BoxShadow(color: cpInk, offset: Offset(0, 8))],
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  24, 26, 24, 18 + MediaQuery.paddingOf(context).bottom),
              child: contenido,
            ),
          ),
        ),
      ),
    );
  }
}

class _Marca extends StatelessWidget {
  const _Marca({required this.numero, required this.hecho});
  final int numero;
  final bool hecho;

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: hecho ? const Color(0xFF14A06A) : const Color(0xFFFFFFFF),
          shape: BoxShape.circle,
          border: hecho ? null : Border.all(color: cpInk, width: 1.5),
        ),
        child: hecho
            ? const Icon(CupertinoIcons.checkmark,
                size: 14, color: Color(0xFFFFFFFF))
            : Text('$numero',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800, color: cpInk)),
      );
}

// ── Tarjeta "Tus primeros pasos" (empresa y headhunter) ─────────────────────

class PrimerosPasosCard extends StatefulWidget {
  const PrimerosPasosCard({super.key, this.padding = EdgeInsets.zero});
  final EdgeInsets padding;

  @override
  State<PrimerosPasosCard> createState() => _PrimerosPasosCardState();
}

class _PrimerosPasosCardState extends State<PrimerosPasosCard> {
  PrimerosPasos? _p;
  bool _oculta = true;

  @override
  void initState() {
    super.initState();
    _cargar();
    hitoLogrado.addListener(_cargar);
  }

  @override
  void dispose() {
    hitoLogrado.removeListener(_cargar);
    super.dispose();
  }

  Future<void> _cargar() async {
    final s = PrimerosPasosService.instance;
    final oculta = await s.tarjetaOculta();
    // Se carga igual aunque esté oculta: completa, pasa al banner de invitar.
    final p = await s.cargar();
    if (!mounted) return;
    setState(() {
      _oculta = oculta;
      _p = p;
    });
  }

  Future<void> _ir(String paso) async {
    final p = _p;
    if (p == null) return;
    await abrirPaso(context, p.rol, paso);
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p != null && p.completo) {
      // Primeros pasos hechos: pasa a invitar (Etapa 2, 3/12/2026).
      return InvitaBanner(padding: widget.padding);
    }
    if (_oculta || p == null) return const SizedBox.shrink();
    final pct = p.hechos / p.pasos.length;
    return Padding(
      padding: widget.padding,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        decoration: cpTarjeta(poster: true, radio: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Tus primeros pasos'),
                          style: const TextStyle(
                              fontFamily: 'Tinos',
                              fontSize: 24,
                              color: cpInk)),
                      const SizedBox(height: 2),
                      Text(
                        tr('{1} de {2} listos', {
                          '1': p.hechos,
                          '2': p.pasos.length,
                        }),
                        style: const TextStyle(fontSize: 13.5, color: cpTexto2),
                      ),
                    ],
                  ),
                ),
                cpClic(
                  onTap: () async {
                    await PrimerosPasosService.instance.ocultarTarjeta();
                    if (mounted) setState(() => _oculta = true);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(tr('Ocultar'),
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: cpTexto2)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 8,
                child: Stack(
                  children: [
                    Container(color: const Color(0xFFE6E8EC)),
                    FractionallySizedBox(
                      widthFactor: pct,
                      child: Container(color: const Color(0xFF14A06A)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < p.pasos.length; i++)
              cpClic(
                onTap: p.pasos[i].hecho ? null : () => _ir(p.pasos[i].id),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : const Border(
                            top: BorderSide(color: Color(0xFFEDEEF1))),
                  ),
                  child: Row(
                    children: [
                      _Marca(numero: i + 1, hecho: p.pasos[i].hecho),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.pasos[i].titulo,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: p.pasos[i].hecho
                                    ? FontWeight.w400
                                    : FontWeight.w700,
                                color: p.pasos[i].hecho ? cpTexto2 : cpInk,
                                decoration: p.pasos[i].hecho
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (!p.pasos[i].hecho)
                              Text(p.pasos[i].detalle,
                                  style: const TextStyle(
                                      fontSize: 13, color: cpTexto2)),
                          ],
                        ),
                      ),
                      if (!p.pasos[i].hecho)
                        const Icon(CupertinoIcons.chevron_right,
                            size: 16, color: cpInk),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Festejo con confeti ──────────────────────────────────────────────────────

(String, String, String) _textoHito(Hito h) => switch (h) {
      Hito.primerVideo => (
          '🎬',
          tr('¡Tu video ya está publicado!'),
          tr('Desde ahora te pueden conocer en video. Es lo que más te destaca en Mploya.'),
        ),
      Hito.primeraVacante => (
          '📣',
          tr('¡Publicaste tu primera vacante!'),
          tr('Te avisamos apenas lleguen candidatos.'),
        ),
      Hito.primeraBusqueda => (
          '🎯',
          tr('¡Abriste tu primera búsqueda!'),
          tr('Sumá candidatos al pipeline cuando quieras.'),
        ),
      Hito.primeraPostulacion => (
          '🚀',
          tr('¡Te postulaste por primera vez!'),
          tr('La empresa ya puede ver tu perfil. Te avisamos cuando responda.'),
        ),
    };

Future<void> mostrarFestejo(BuildContext context, Hito h) async {
  final t = _textoHito(h);
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: tr('Cerrar'),
    barrierColor: const Color(0x80000000),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _Festejo(emoji: t.$1, titulo: t.$2, texto: t.$3),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: 0.94, end: 1.0)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
  );
}

class _Festejo extends StatefulWidget {
  const _Festejo({required this.emoji, required this.titulo, required this.texto});
  final String emoji;
  final String titulo;
  final String texto;

  @override
  State<_Festejo> createState() => _FestejoState();
}

class _FestejoState extends State<_Festejo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..forward();
  late final List<_Papel> _papeles = List.generate(90, (i) => _Papel(i));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducido = MediaQuery.of(context).disableAnimations;
    return DefaultTextStyle(
      style: const TextStyle(
          color: cpInk, decoration: TextDecoration.none, fontSize: 15),
      child: Stack(
        children: [
          if (!reducido)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(
                    painter: _Confeti(_papeles, _c.value),
                  ),
                ),
              ),
            ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                  decoration: cpTarjeta(poster: true, radio: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.emoji, style: const TextStyle(fontSize: 56)),
                      const SizedBox(height: 12),
                      Text(
                        widget.titulo,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontFamily: 'Tinos',
                            fontSize: 30,
                            height: 1.1,
                            color: cpInk),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.texto,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 15.5, height: 1.45, color: cpTexto2),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: cpPildora(tr('¡Genial!'),
                            () => Navigator.of(context).pop(),
                            lleno: true, alto: 50),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Papel {
  _Papel(int i)
      : x = _r.nextDouble(),
        retraso = _r.nextDouble() * 0.25,
        velocidad = 0.7 + _r.nextDouble() * 0.6,
        deriva = (_r.nextDouble() - 0.5) * 0.3,
        giro = _r.nextDouble() * math.pi * 2,
        ancho = 6 + _r.nextDouble() * 6,
        color = _colores[i % _colores.length];

  static final _r = math.Random();
  static const _colores = [
    cpAmarillo,
    cpVerde,
    cpCeleste,
    cpNaranja,
    cpVioleta,
    cpInk,
  ];

  final double x, retraso, velocidad, deriva, giro, ancho;
  final Color color;
}

class _Confeti extends CustomPainter {
  _Confeti(this.papeles, this.t);
  final List<_Papel> papeles;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in papeles) {
      final local = ((t - p.retraso) / (1 - p.retraso)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y = -20 + local * p.velocidad * (size.height + 40);
      final x = (p.x + p.deriva * local) * size.width +
          math.sin(local * 10 + p.giro) * 14;
      final opacidad = local > 0.85 ? (1 - local) / 0.15 : 1.0;
      final paint = Paint()..color = p.color.withValues(alpha: opacidad);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.giro + local * 12);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.ancho, height: p.ancho * 0.5),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confeti old) => old.t != t;
}
