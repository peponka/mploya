import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/tr.dart';
import '../../models/models.dart';
import '../../screens/chat_inmail_screen.dart';
import '../../screens/empresa/empresa_candidato_perfil_screen.dart';
import '../../screens/empresa/empresa_pipeline_screen.dart';
import '../../screens/scheduling_screen.dart';
import '../../theme/mploya_tokens.dart';
import '../ds/mploya_ds.dart';
import '../ds/mp_desk.dart';

/// Panel lateral del feed de talento en escritorio.
///
/// En la compu el video ocupa una columna angosta (está grabado vertical) y
/// sobraba más de la mitad de la pantalla en negro. Este panel usa ese lugar
/// para lo que una empresa necesita decidir: quién es, qué sabe hacer, cuánto
/// coincide con la vacante y las acciones como botones reales, en vez de
/// íconos chicos encima del video.
class TalentCandidatePanel extends StatefulWidget {
  const TalentCandidatePanel({
    super.key,
    required this.candidate,
    required this.position,
    required this.total,
    required this.onSelectJob,
    required this.onMore,
    this.selectedJobTitle,
    this.matchPercentage,
    this.jobTags = const [],
  });

  final NexUser candidate;
  final int position;
  final int total;
  final String? selectedJobTitle;
  final int? matchPercentage;

  /// Etiquetas de la vacante elegida: las habilidades que coinciden se pintan
  /// en verde (muestra aprobada 26/11/2026).
  final List<String> jobTags;
  final VoidCallback onSelectJob;
  final VoidCallback onMore;

  @override
  State<TalentCandidatePanel> createState() => _TalentCandidatePanelState();
}

class _TalentCandidatePanelState extends State<TalentCandidatePanel> {
  bool _saved = false;

  NexUser get c => widget.candidate;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final me = Supabase.instance.client.auth.currentUser?.id;
      if (me == null) return;
      final row = await Supabase.instance.client
          .from('saved_profiles')
          .select('saved_user_id')
          .eq('user_id', me)
          .eq('saved_user_id', c.id)
          .maybeSingle();
      if (mounted) setState(() => _saved = row != null);
    } catch (_) {}
  }

  Future<void> _toggleSaved() async {
    final next = !_saved;
    setState(() => _saved = next);
    try {
      final me = Supabase.instance.client.auth.currentUser?.id;
      if (me == null) return;
      if (next) {
        await Supabase.instance.client.from('saved_profiles').upsert(
          {'user_id': me, 'saved_user_id': c.id},
          onConflict: 'user_id,saved_user_id',
        );
      } else {
        await Supabase.instance.client
            .from('saved_profiles')
            .delete()
            .eq('user_id', me)
            .eq('saved_user_id', c.id);
      }
    } catch (_) {
      if (mounted) setState(() => _saved = !next);
    }
  }

  void _push(Widget screen) => Navigator.of(context)
      .push(CupertinoPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final confidential = c.isConfidential;
    final name = confidential ? tr('Candidato confidencial') : c.name;
    final headline = c.headline.trim();
    final about = (c.about ?? '').trim();
    final location = (c.location ?? '').trim();
    final currentJob = c.experience.isNotEmpty ? c.experience.first : null;

    return Container(
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MpTokens.ink, width: 1.5),
        boxShadow: MpTokens.hardShadow(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((c.videoUrl ?? '').isNotEmpty) ...[
                    const _VideoBadge(),
                    const SizedBox(height: 16),
                  ],
                  // ── Encabezado ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MpInitialsAvatar(
                        name: name,
                        size: 64,
                        imageUrl: confidential ? null : c.avatarUrl,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      color: MpTokens.lightText,
                                      fontSize: 32,
                                      height: 1.05,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                ),
                                if (c.isVerified) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    CupertinoIcons.checkmark_seal_fill,
                                    size: 17,
                                    color: MpTokens.primary,
                                  ),
                                ],
                              ],
                            ),
                            if (headline.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                headline,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: MpTokens.body.copyWith(
                                  color: MpTokens.lightTextSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      _IconSquare(
                        icon: CupertinoIcons.ellipsis,
                        tooltip: tr('Más opciones'),
                        onTap: widget.onMore,
                      ),
                    ],
                  ),

                  // ── Datos rápidos ──
                  if (location.isNotEmpty || currentJob != null) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        if (currentJob != null && !confidential)
                          _Fact(
                            icon: CupertinoIcons.briefcase,
                            text: currentJob.company.isEmpty
                                ? currentJob.role
                                : '${currentJob.role} · ${currentJob.company}',
                          ),
                        if (location.isNotEmpty)
                          _Fact(icon: CupertinoIcons.location, text: location),
                      ],
                    ),
                  ],

                  const SizedBox(height: 20),
                  _MatchBox(
                    jobTitle: widget.selectedJobTitle,
                    match: widget.matchPercentage,
                    onSelectJob: widget.onSelectJob,
                  ),

                  if (c.skills.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionLabel(tr('Habilidades')),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in c.skills.take(10))
                          _Skill(label: s, hit: _isHit(s)),
                      ],
                    ),
                  ],

                  if (about.isNotEmpty && !confidential) ...[
                    const SizedBox(height: 22),
                    _SectionLabel(tr('Sobre mí')),
                    const SizedBox(height: 8),
                    Text(
                      about,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.body.copyWith(
                        color: MpTokens.lightText,
                        height: 1.5,
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  MpButton(
                    label: tr('Ver perfil completo'),
                    variant: MpButtonVariant.ghost,
                    size: MpButtonSize.small,
                    trailingArrow: true,
                    onPressed: () => _push(
                      EmpresaCandidatoPerfilScreen(candidatoId: c.id),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Acciones: una sola fila, como en la muestra ──
          Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: MpTokens.lightBorder)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 12,
                  child: MpButton(
                    label: tr('Me interesa'),
                    icon: CupertinoIcons.hand_thumbsup_fill,
                    expand: true,
                    onPressed: () => _push(const EmpresaPipelineScreen()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: MpButton(
                    label: tr('Mensaje'),
                    icon: CupertinoIcons.chat_bubble,
                    variant: MpButtonVariant.outline,
                    expand: true,
                    onPressed: () => _push(ChatInmailScreen(targetUser: c)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: MpButton(
                    label: tr('Entrevista'),
                    icon: CupertinoIcons.calendar,
                    variant: MpButtonVariant.outline,
                    expand: true,
                    onPressed: () =>
                        _push(const SchedulingScreen(isCompany: true)),
                  ),
                ),
                const SizedBox(width: 10),
                _IconSquare(
                  icon: _saved
                      ? CupertinoIcons.bookmark_fill
                      : CupertinoIcons.bookmark,
                  tooltip: _saved ? tr('Guardado') : tr('Guardar'),
                  active: _saved,
                  size: 48,
                  onTap: _toggleSaved,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _isHit(String skill) {
    final k = skill.trim().toLowerCase();
    if (k.isEmpty) return false;
    for (final t in widget.jobTags) {
      final tt = t.trim().toLowerCase();
      if (tt.isEmpty) continue;
      if (tt == k || tt.contains(k) || k.contains(tt)) return true;
    }
    return false;
  }
}

/// "● Tiene video de presentación" en verde.
class _VideoBadge extends StatelessWidget {
  const _VideoBadge();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFDDF6EA),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFF0E7A4F),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              tr('Tiene video de presentación'),
              style: const TextStyle(
                color: Color(0xFF0E7A4F),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}


class _MatchBox extends StatelessWidget {
  const _MatchBox({
    required this.jobTitle,
    required this.match,
    required this.onSelectJob,
  });

  final String? jobTitle;
  final int? match;
  final VoidCallback onSelectJob;

  @override
  Widget build(BuildContext context) {
    final hasJob = jobTitle != null;
    return GestureDetector(
      onTap: onSelectJob,
      behavior: HitTestBehavior.opaque,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F5F7),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Container(
                height: 48,
                constraints: const BoxConstraints(minWidth: 64),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: MpTokens.ink,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: hasJob && match != null
                    ? Text(
                        '$match%',
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : const Icon(CupertinoIcons.sparkles,
                        size: 19, color: Color(0xFFFFFFFF)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasJob
                          ? tr('Coincide con {1}', {'1': jobTitle!})
                          : tr('Match IA'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.bodyStrong
                          .copyWith(color: MpTokens.lightText),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasJob
                          ? tr('Calculado por la IA con su perfil y la vacante.')
                          : tr('Elegí una vacante para ver cuánto coincide'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.caption
                          .copyWith(color: MpTokens.lightTextSecondary),
                    ),
                  ],
                ),
              ),
              const Icon(CupertinoIcons.chevron_right,
                  size: 15, color: MpTokens.lightTextTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: MpTokens.label.copyWith(
          color: MpTokens.lightTextSecondary,
          fontWeight: FontWeight.w700,
        ),
      );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: MpTokens.lightTextTertiary),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MpTokens.caption.copyWith(
                color: MpTokens.lightTextSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      );
}

class _Skill extends StatelessWidget {
  const _Skill({required this.label, this.hit = false});
  final String label;
  final bool hit;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: hit ? const Color(0xFFDDF6EA) : null,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: hit ? const Color(0xFF9FDDBF) : MpTokens.lightBorderStrong,
          ),
        ),
        child: Text(
          label,
          style: MpTokens.caption.copyWith(
            color: MpTokens.lightText,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _IconSquare extends StatefulWidget {
  const _IconSquare({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.size = 34,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final double size;

  @override
  State<_IconSquare> createState() => _IconSquareState();
}

class _IconSquareState extends State<_IconSquare> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.active
                  ? const Color(0x141F5ED9)
                  : (_hover ? MpTokens.lightFill : MpTokens.lightCard),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: widget.active ? MpTokens.primary : MpTokens.lightBorder,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 18,
              color:
                  widget.active ? MpTokens.primary : MpTokens.lightTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
