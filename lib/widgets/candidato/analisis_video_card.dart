import 'package:flutter/cupertino.dart';

import '../../l10n/tr.dart';
import '../../services/video_pitch_analysis_service.dart';
import '../../theme/mploya_tokens.dart';
import 'cand_ui.dart';

/// "Análisis de tu video con IA" (3/12/2026, Pedro).
///
/// La función `analyze-video-pitch` existía pero ninguna pantalla la llamaba:
/// el candidato grababa su video y la IA nunca decía nada. Esta tarjeta va en
/// el perfil propio, debajo del video:
///   • si el video actual no tiene análisis, lo pide sola (una vez) y muestra
///     "Analizando…";
///   • muestra el puntaje, las cuatro notas, fortalezas, habilidades y qué
///     mejorar (sale de las notas más bajas).
class AnalisisVideoCard extends StatefulWidget {
  const AnalisisVideoCard({super.key, required this.videoUrl, this.onGrabar});

  final String videoUrl;
  final VoidCallback? onGrabar;

  @override
  State<AnalisisVideoCard> createState() => _AnalisisVideoCardState();
}

/// Videos para los que ya se pidió análisis en esta sesión: evita pedirlo de
/// nuevo cada vez que se reconstruye el perfil.
final Set<String> _yaPedidos = {};

class _AnalisisVideoCardState extends State<AnalisisVideoCard> {
  Map<String, dynamic>? _a;
  bool _cargando = true;
  bool _analizando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(covariant AnalisisVideoCard old) {
    super.didUpdateWidget(old);
    if (old.videoUrl != widget.videoUrl) _cargar();
  }

  bool _esDelVideoActual(Map<String, dynamic>? a) =>
      a != null && (a['video_url']?.toString() ?? '') == widget.videoUrl;

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    Map<String, dynamic>? a;
    try {
      a = await getMyPitchAnalysis();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _a = a;
      _cargando = false;
    });
    // Video nuevo sin análisis: se pide solo, una vez por video.
    if (!_esDelVideoActual(a) && !_yaPedidos.contains(widget.videoUrl)) {
      _analizar();
    }
  }

  Future<void> _analizar() async {
    _yaPedidos.add(widget.videoUrl);
    setState(() {
      _analizando = true;
      _error = null;
    });
    final r = await requestPitchAnalysis();
    if (!mounted) return;
    setState(() {
      _analizando = false;
      if (r.ok) {
        _a = r.analysis;
      } else {
        _error = _mensaje(r.error ?? '');
      }
    });
  }

  String _mensaje(String e) {
    if (e.contains('video_sin_voz') || e.contains('transcripcion')) {
      return tr('La IA no pudo escuchar lo que decís. Grabalo de nuevo en un lugar tranquilo y hablando cerca del celular.');
    }
    if (e.contains('sin_video_pitch') || e.contains('video_vacio')) {
      return tr('Todavía no encontramos tu video. Si recién lo subiste, probá de nuevo en un minuto.');
    }
    if (e.contains('404') || e.contains('GEMINI')) {
      return tr('El análisis con IA no está disponible en este momento.');
    }
    return tr('No pudimos analizar el video. Probá de nuevo en un rato.');
  }

  double _nota(String k) {
    final v = _a?[k];
    final n = v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    return n.clamp(0, 5).toDouble();
  }

  List<String> _lista(String k) {
    final v = _a?[k];
    if (v is List) return v.map((e) => '$e').where((s) => s.trim().isNotEmpty).toList();
    return const [];
  }

  /// Consejos según las notas más bajas (menos de 4 sobre 5).
  List<String> _mejoras() {
    final consejos = <String, String>{
      'clarity_score': tr('Ordená el mensaje: quién sos, qué hacés y qué buscás, en ese orden.'),
      'confidence_score': tr('Mirá a la cámara y hablá un poco más fuerte: transmite seguridad.'),
      'communication_score': tr('Usá frases cortas y un ejemplo concreto de algo que lograste.'),
      'authenticity_score': tr('Contá algo propio, no solo el puesto: qué te gusta de tu trabajo.'),
    };
    final notas = consejos.keys.map((k) => MapEntry(k, _nota(k))).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return notas.where((e) => e.value < 4).take(2).map((e) => consejos[e.key]!).toList();
  }

  @override
  Widget build(BuildContext context) {
    // Mismo lenguaje que el perfil del candidato: tarjeta póster con borde
    // y sombra tinta.
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _tinta, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('✨', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('Análisis de tu video con IA'),
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 19,
                        color: MpTokens.lightText)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_cargando || _analizando) _estadoAnalizando()
          else if (_error != null) _estadoError()
          else if (_esDelVideoActual(_a)) _resultado()
          else _estadoError(),
        ],
      ),
    );
  }

  static const _tinta = Color(0xFF0B1220);

  Widget _estadoAnalizando() => Row(
        children: [
          const CupertinoActivityIndicator(),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _analizando
                  ? tr('La IA está mirando tu video. Tarda unos 20 segundos…')
                  : tr('Cargando…'),
              style: const TextStyle(fontSize: 14, height: 1.35, color: MpTokens.lightTextSecondary),
            ),
          ),
        ],
      );

  Widget _estadoError() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_error ?? tr('Tu video todavía no tiene análisis.'),
              style: const TextStyle(fontSize: 14, height: 1.4, color: MpTokens.lightTextSecondary)),
          const SizedBox(height: 12),
          Row(
            children: [
              _boton(tr('Analizar con IA'), _analizar, lleno: true),
              if (widget.onGrabar != null) ...[
                const SizedBox(width: 10),
                _boton(tr('Grabar de nuevo'), widget.onGrabar!),
              ],
            ],
          ),
        ],
      );

  Widget _resultado() {
    final total = ((_a?['overall_score'] as num?) ?? 0).round().clamp(0, 100);
    final color = total >= 75
        ? MpTokens.success
        : (total >= 50 ? const Color(0xFFE0A100) : const Color(0xFFD13B3B));
    final fortalezas = _lista('strengths');
    final habilidades = _lista('skills');
    final mejoras = _mejoras();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 5),
              ),
              child: Text('$total',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800, color: color)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                children: [
                  _barra(tr('Comunicación'), _nota('communication_score')),
                  _barra(tr('Claridad'), _nota('clarity_score')),
                  _barra(tr('Autenticidad'), _nota('authenticity_score')),
                  _barra(tr('Confianza'), _nota('confidence_score')),
                ],
              ),
            ),
          ],
        ),
        if (fortalezas.isNotEmpty) ...[
          const SizedBox(height: 14),
          _subtitulo(tr('Lo que hacés bien')),
          for (final f in fortalezas.take(3)) _punto('✅', f),
        ],
        if (mejoras.isNotEmpty) ...[
          const SizedBox(height: 12),
          _subtitulo(tr('Qué mejorar')),
          for (final m in mejoras) _punto('💡', m),
        ],
        if (habilidades.isNotEmpty) ...[
          const SizedBox(height: 12),
          _subtitulo(tr('Habilidades que detectó')),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final h in habilidades.take(8)) CandChip(h, compacto: true)],
          ),
        ],
        const SizedBox(height: 12),
        Text(
          tr('La IA ayuda, no decide: las empresas siempre ven tu video completo.'),
          style: const TextStyle(fontSize: 12, height: 1.35, color: MpTokens.lightTextTertiary),
        ),
        if (widget.onGrabar != null && total < 75) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _boton(tr('Grabar de nuevo'), widget.onGrabar!),
          ),
        ],
      ],
    );
  }

  Widget _barra(String t, double v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text(t,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: MpTokens.lightTextSecondary)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: SizedBox(
                  height: 7,
                  child: Stack(
                    children: [
                      Container(color: const Color(0xFFE6E8EC)),
                      FractionallySizedBox(
                        widthFactor: v / 5,
                        child: Container(color: MpTokens.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: MpTokens.lightText)),
          ],
        ),
      );

  Widget _subtitulo(String t) => Text(t,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: MpTokens.lightText));

  Widget _punto(String emoji, String t) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t,
                  style: const TextStyle(fontSize: 13.5, height: 1.4, color: MpTokens.lightTextSecondary)),
            ),
          ],
        ),
      );

  Widget _boton(String t, VoidCallback onTap, {bool lleno = false}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: lleno ? MpTokens.lightText : const Color(0x00000000),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: MpTokens.lightText, width: 1.5),
          ),
          child: Text(t,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: lleno ? const Color(0xFFFFFFFF) : MpTokens.lightText)),
        ),
      );
}
