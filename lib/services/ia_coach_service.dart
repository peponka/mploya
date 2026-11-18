import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/tr.dart';

// ─────────────────────────────────────────────────────────────────────────────
// IACoachService — Motor de coaching IA para Video-Pitches
//
// Analiza el video-pitch del candidato ANTES de publicarlo y devuelve
// feedback accionable en 4 categorías:
//   1. Comunicación: velocidad del habla, claridad, muletillas
//   2. Contenido: mención de experiencia, presentación, propuesta de valor
//   3. Técnico: (placeholder — requiere análisis de imagen server-side)
//   4. Impacto: energía, estructura, cierre
//
// Flujo:
//   1. Se envía el video (o su URL temporal) a la Edge Function `analyze-pitch`
//   2. La EF transcribe con Deepgram/Whisper + analiza con LLM
//   3. Devuelve PitchAnalysis con scores y tips
//   4. Si la EF no está disponible, se usa análisis local por transcripción
// ─────────────────────────────────────────────────────────────────────────────

/// Resultado del análisis de un video-pitch
class PitchAnalysis {
  final int overallScore;         // 0-100
  final CategoryScore communication;
  final CategoryScore content;
  final CategoryScore technical;
  final CategoryScore impact;
  final String summary;
  final List<String> topTips;
  final int wordCount;
  final int estimatedWPM;
  final int durationSeconds;

  const PitchAnalysis({
    required this.overallScore,
    required this.communication,
    required this.content,
    required this.technical,
    required this.impact,
    required this.summary,
    required this.topTips,
    required this.wordCount,
    required this.estimatedWPM,
    required this.durationSeconds,
  });
}

/// Score individual por categoría
class CategoryScore {
  final String name;
  final String emoji;
  final int score; // 0-100
  final String label; // "Excelente", "Bueno", "Mejorable"
  final List<String> tips;

  const CategoryScore({
    required this.name,
    required this.emoji,
    required this.score,
    required this.label,
    required this.tips,
  });
}

class IACoachService {
  IACoachService._();
  static final IACoachService instance = IACoachService._();

  final _supabase = Supabase.instance.client;

  /// Analiza un video-pitch completo.
  ///
  /// [videoUrl] — URL del video en Supabase Storage (ya subido temporalmente)
  /// [durationSeconds] — Duración del video en segundos
  ///
  /// Intenta usar la Edge Function `analyze-pitch` primero.
  /// Si falla, ejecuta análisis local con transcripción existente.
  Future<PitchAnalysis> analyzePitch({
    required String videoUrl,
    required int durationSeconds,
    String? existingTranscript,
  }) async {
    // ── Intentar Edge Function (análisis completo server-side) ──
    try {
      final response = await _supabase.functions.invoke(
        'analyze-pitch',
        body: {
          'video_url': videoUrl,
          'duration_seconds': durationSeconds,
          'language': appLanguage.value,
        },
      );

      if (response.status == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        return _parseServerResponse(data, durationSeconds);
      }
    } catch (e) {
      debugPrint('⚠️ Edge Function analyze-pitch no disponible: $e');
    }

    // ── Fallback: análisis local por transcripción ──
    return _analyzeLocally(
      transcript: existingTranscript ?? '',
      durationSeconds: durationSeconds,
    );
  }

  /// Parsea la respuesta del servidor (Edge Function)
  PitchAnalysis _parseServerResponse(
    Map<String, dynamic> data,
    int duration,
  ) {
    try {
      return PitchAnalysis(
        overallScore: (data['overall_score'] as num?)?.toInt() ?? 70,
        communication: _parseCategoryFromServer(
          data['communication'],
          tr('Comunicación'),
          '🗣️',
        ),
        content: _parseCategoryFromServer(
          data['content'],
          'Contenido',
          '📋',
        ),
        technical: _parseCategoryFromServer(
          data['technical'],
          'Técnico',
          '🎬',
        ),
        impact: _parseCategoryFromServer(
          data['impact'],
          'Impacto',
          '⚡',
        ),
        summary: data['summary']?.toString() ?? tr('Análisis completado.'),
        topTips: List<String>.from(data['top_tips'] ?? []),
        wordCount: (data['word_count'] as num?)?.toInt() ?? 0,
        estimatedWPM: (data['wpm'] as num?)?.toInt() ?? 0,
        durationSeconds: duration,
      );
    } catch (e) {
      debugPrint('❌ Error parsing server response: $e');
      return _analyzeLocally(transcript: '', durationSeconds: duration);
    }
  }

  CategoryScore _parseCategoryFromServer(
    dynamic raw,
    String name,
    String emoji,
  ) {
    if (raw is! Map<String, dynamic>) {
      return CategoryScore(
        name: name,
        emoji: emoji,
        score: 70,
        label: tr('Bueno'),
        tips: [tr('Análisis no disponible para esta categoría.')],
      );
    }
    final score = (raw['score'] as num?)?.toInt() ?? 70;
    return CategoryScore(
      name: name,
      emoji: emoji,
      score: score,
      label: _scoreLabel(score),
      tips: List<String>.from(raw['tips'] ?? []),
    );
  }

  // ── Análisis Local (fallback inteligente) ──────────────────────────────────

  PitchAnalysis _analyzeLocally({
    required String transcript,
    required int durationSeconds,
  }) {
    final words = transcript
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final wordCount = words.length;
    final duration = durationSeconds > 0 ? durationSeconds : 30;
    final wpm = wordCount > 0 ? ((wordCount / duration) * 60).round() : 0;

    // ── Comunicación ──
    final commTips = <String>[];
    int commScore = 70;

    if (wordCount == 0) {
      commScore = 50;
      commTips.add(tr('No pudimos detectar audio. Hablá claro y cerca del micrófono.'));
    } else {
      if (wpm > 170) {
        commScore -= 15;
        commTips.add(tr('Hablaste a ~{1} palabras/min. Probá bajar a 130-150 para más claridad.', {'1': wpm}));
      } else if (wpm < 90) {
        commScore -= 10;
        commTips.add(tr('Tu ritmo fue de ~{1} palabras/min. Podés ser un poco más dinámico sin perder claridad.', {'1': wpm}));
      } else {
        commScore += 10;
        commTips.add(tr('Buen ritmo (~{1} palabras/min). Perfecto para transmitir confianza.', {'1': wpm}));
      }

      // Detectar muletillas comunes
      final fillerWords = ['ehh', 'emmm', 'este', 'bueno', 'o sea', 'tipo', 'como que', 'digamos'];
      final foundFillers = <String>[];
      final lowerTranscript = transcript.toLowerCase();
      for (final filler in fillerWords) {
        final count = RegExp(filler).allMatches(lowerTranscript).length;
        if (count >= 2) foundFillers.add('"$filler" (${count}x)');
      }
      if (foundFillers.isNotEmpty) {
        commScore -= 10;
        commTips.add(tr('Detectamos muletillas: {1}. Probá reemplazarlas con pausas breves.', {'1': foundFillers.join(", ")}));
      }
    }
    commScore = commScore.clamp(0, 100);

    // ── Contenido ──
    final contentTips = <String>[];
    int contentScore = 65;

    if (wordCount > 0) {
      final lower = transcript.toLowerCase();

      // ¿Se presentó?
      final hasIntro = lower.contains('soy ') || lower.contains('me llamo') ||
          lower.contains('mi nombre es') || lower.contains('hola');
      if (hasIntro) {
        contentScore += 10;
        contentTips.add(tr('✓ Buena presentación inicial.'));
      } else {
        contentTips.add(tr('No detectamos una presentación. Arrancá con "Hola, soy [tu nombre]..."'));
      }

      // ¿Mencionó experiencia?
      final hasExperience = lower.contains('experiencia') || lower.contains('trabajé') ||
          lower.contains('años') || lower.contains('proyecto') ||
          lower.contains('logré') || lower.contains('resultado') ||
          lower.contains('empresa') || lower.contains('equipo');
      if (hasExperience) {
        contentScore += 10;
        contentTips.add(tr('✓ Mencionaste experiencia concreta. Eso genera confianza.'));
      } else {
        contentTips.add(tr('Agregá un dato concreto de tu experiencia (años, logros, proyectos).'));
      }

      // ¿Propuesta de valor?
      final hasProposal = lower.contains('puedo aportar') || lower.contains('mi objetivo') ||
          lower.contains('me especializo') || lower.contains('valor') ||
          lower.contains('diferencia') || lower.contains('pasión');
      if (hasProposal) {
        contentScore += 10;
        contentTips.add(tr('✓ Tu propuesta de valor es clara.'));
      } else {
        contentTips.add(tr('Cerrá con tu propuesta de valor: ¿qué te hace diferente?'));
      }

      // ¿Call to action / cierre?
      final hasCTA = lower.contains('hablemos') || lower.contains('contacto') ||
          lower.contains('conectemos') || lower.contains('disponible');
      if (hasCTA) {
        contentScore += 5;
      } else {
        contentTips.add(tr('Agregá un cierre accionable: "Hablemos" o "Estoy disponible para..."'));
      }
    } else {
      contentTips.add(tr('Grabá tu video mencionando quién sos, qué hiciste y qué podés aportar.'));
    }
    contentScore = contentScore.clamp(0, 100);

    // ── Técnico (análisis limitado sin server-side) ──
    int techScore = 72;
    final techTips = <String>[];

    if (duration < 15) {
      techScore -= 15;
      techTips.add(tr('Tu video dura solo {1} seg. Apuntá a 30-60 segundos para un video completo.', {'1': duration}));
    } else if (duration > 90) {
      techScore -= 10;
      techTips.add(tr('Tu video dura {1} s. Tratá de mantenerlo en 60 s como máximo para no perder atención.', {'1': duration}));
    } else {
      techScore += 5;
      techTips.add(tr('✓ Buena duración ({1} seg). Ideal para tu video.', {'1': duration}));
    }

    techTips.add(tr('Consejo: grabá con buena luz (luz natural de frente), fondo limpio y audio sin ruido.'));
    techScore = techScore.clamp(0, 100);

    // ── Impacto ──
    int impactScore = 68;
    final impactTips = <String>[];

    if (wordCount > 0) {
      // Energía: ¿usa exclamaciones, pregunta retórica?
      final exclamations = '!'.allMatches(transcript).length;
      final questions = '?'.allMatches(transcript).length;
      if (exclamations > 0 || questions > 0) {
        impactScore += 8;
        impactTips.add(tr('✓ Buen uso de preguntas o énfasis. Eso conecta con el reclutador.'));
      }

      // Palabras de acción/logro
      final actionWords = ['logré', 'lideré', 'construí', 'optimicé', 'crecí',
          'implementé', 'reduje', 'aumenté', 'creé', 'mejoré', 'diseñé'];
      final foundActions = actionWords.where((w) => transcript.toLowerCase().contains(w)).toList();
      if (foundActions.isNotEmpty) {
        impactScore += 12;
        impactTips.add(tr('✓ Usaste verbos de impacto ({1}). Excelente.', {'1': foundActions.take(3).join(", ")}));
      } else {
        impactTips.add(tr('Usá verbos de acción: "Logré...", "Lideré...", "Construí..." para mayor impacto.'));
      }
    }

    if (duration >= 20 && duration <= 60 && wordCount >= 50) {
      impactScore += 5;
      impactTips.add(tr('✓ Tu video tiene buen balance entre duración y contenido.'));
    } else if (wordCount < 30 && wordCount > 0) {
      impactTips.add(tr('Tu mensaje es muy breve. Un buen video tiene al menos 50-80 palabras.'));
    }
    impactScore = impactScore.clamp(0, 100);

    // ── Score general (promedio ponderado) ──
    final overall = ((commScore * 0.25) + (contentScore * 0.35) + (techScore * 0.15) + (impactScore * 0.25)).round();

    // ── Top Tips (los 3 más importantes — priorizando los no-check) ──
    final allTips = <String>[
      ...commTips.where((t) => !t.startsWith('✓')),
      ...contentTips.where((t) => !t.startsWith('✓')),
      ...impactTips.where((t) => !t.startsWith('✓')),
      ...techTips.where((t) => !t.startsWith('✓')),
    ];
    final topTips = allTips.take(3).toList();
    if (topTips.isEmpty) {
      topTips.add(tr('¡Excelente video! Está listo para publicar.'));
    }

    // ── Summary ──
    String summary;
    if (overall >= 85) {
      summary = tr('¡Video excelente! Es muy completo y va a captar la atención de los reclutadores.');
    } else if (overall >= 70) {
      summary = tr('Buen video. Con algunos ajustes podés llevar tu presentación al siguiente nivel.');
    } else if (overall >= 50) {
      summary = tr('Tu video tiene potencial. Revisá los consejos para mejorar tu comunicación y contenido.');
    } else {
      summary = tr('Te recomendamos regrabar teniendo en cuenta los consejos. ¡Cada intento suma!');
    }

    return PitchAnalysis(
      overallScore: overall.clamp(0, 100),
      communication: CategoryScore(
        name: tr('Comunicación'),
        emoji: '🗣️',
        score: commScore,
        label: _scoreLabel(commScore),
        tips: commTips,
      ),
      content: CategoryScore(
        name: 'Contenido',
        emoji: '📋',
        score: contentScore,
        label: _scoreLabel(contentScore),
        tips: contentTips,
      ),
      technical: CategoryScore(
        name: 'Técnico',
        emoji: '🎬',
        score: techScore,
        label: _scoreLabel(techScore),
        tips: techTips,
      ),
      impact: CategoryScore(
        name: 'Impacto',
        emoji: '⚡',
        score: impactScore,
        label: _scoreLabel(impactScore),
        tips: impactTips,
      ),
      summary: summary,
      topTips: topTips,
      wordCount: wordCount,
      estimatedWPM: wpm,
      durationSeconds: duration,
    );
  }

  String _scoreLabel(int score) {
    if (score >= 85) return tr('Excelente');
    if (score >= 70) return tr('Bueno');
    if (score >= 50) return tr('Mejorable');
    return tr('Necesita trabajo');
  }
}
