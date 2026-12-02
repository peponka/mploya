part of 'profile_screen.dart';

class _ExperienceColumn extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final VoidCallback onOpenTimeline;

  const _ExperienceColumn({
    required this.profile,
    required this.facts,
    required this.onOpenTimeline,
  });

  @override
  Widget build(BuildContext context) {
    return MployaShellCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                tr('Experiencia'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const Spacer(),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: onOpenTimeline,
                child: Text(tr('Ver toda mi experiencia')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (profile.experience.isEmpty)
            Text(
              tr('No hay experiencia visible todavía.'),
              style: TextStyle(fontSize: 14.5, color: context.textSecondary),
            )
          else
            Column(
              children: profile.experience.map((experience) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _TimelinePreviewItem(
                    title: experience.role,
                    subtitle: experience.company,
                    meta: experience.duration,
                    description:
                        experience.description ??
                        tr('Experiencia cargada en el perfil.'),
                    tags: _extractTags(
                      experience.description,
                      fallback: facts.primarySkills.take(3).toList(),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _ExperienceSideColumn extends StatelessWidget {
  final _ProfileFacts facts;

  const _ExperienceSideColumn({required this.facts});

  @override
  Widget build(BuildContext context) {
    return Column(
      // Las tarjetas a todo el ancho (antes las cortas quedaban centradas
      // y angostas).
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SkillsSection(
          title: tr('Habilidades principales'),
          skills: facts.primarySkills,
          extra: facts.secondarySkills,
          metricMode: true,
        ),
        // Sin intereses cargados la tarjeta quedaba sola con el título
        // (2/12/2026): no se muestra.
        if (facts.preferences.isNotEmpty) ...[
        const SizedBox(height: 16),
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Intereses profesionales'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: facts.preferences
                    .map(
                      (item) => MployaPill(
                        label: item,
                        color: NexTheme.brandAccentDark,
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        ],
        const SizedBox(height: 16),
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Conexiones en común'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                facts.connectionsSummary,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.5,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProjectShowcase extends StatelessWidget {
  final List<PortfolioVideo> portfolio;
  final VoidCallback onOpenPortfolio;
  final bool isMobile;

  const _ProjectShowcase({
    required this.portfolio,
    required this.onOpenPortfolio,
    required this.isMobile,
  });

  @override
  Widget build(BuildContext context) {
    return MployaShellCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                tr('Proyectos destacados'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const Spacer(),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: onOpenPortfolio,
                child: Text(tr('Ver todos')),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (portfolio.isEmpty)
            Text(
              tr('Todavía no hay piezas visuales publicadas en este portfolio.'),
              style: TextStyle(fontSize: 14.5, color: context.textSecondary),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final width = isMobile
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 24) / 3;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: portfolio.take(3).map((video) {
                    return SizedBox(
                      width: width,
                      child: _CompactProjectCard(video: video),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _CompactProjectCard extends StatelessWidget {
  final PortfolioVideo video;

  const _CompactProjectCard({required this.video});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FD),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 140,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF2B3155),
                  Color(0xFF0E1726),
                  Color(0xFF1B2441),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Center(
              child: Icon(
                CupertinoIcons.play_circle,
                color: Colors.white,
                size: 42,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  (video.description ?? tr('Proyecto profesional visual')).trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: context.textSecondary,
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

class _ScreenHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onShare;
  final String? primaryAction;

  const _ScreenHeader({
    required this.title,
    required this.subtitle,
    this.onShare,
    this.primaryAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).maybePop(),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: context.shellBorder),
            ),
            child: const Icon(CupertinoIcons.back, color: Color(0xFF111827)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
      fontFamily: 'Tinos',
                  fontSize: 30,
                  fontWeight: FontWeight.w400,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(fontSize: 15, color: context.textSecondary),
              ),
            ],
          ),
        ),
        if (primaryAction != null) ...[
          MployaSecondaryButton(
            label: primaryAction!,
            icon: CupertinoIcons.plus,
            onPressed: null,
          ),
          const SizedBox(width: 10),
        ],
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: onShare,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: context.shellBorder),
            ),
            child: Icon(
              onShare == null ? CupertinoIcons.ellipsis : CupertinoIcons.share,
              color: const Color(0xFF111827),
            ),
          ),
        ),
      ],
    );
  }
}

class _DarkSummaryHero extends StatelessWidget {
  final NexUser profile;

  const _DarkSummaryHero({required this.profile});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              image: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(profile.avatarUrl!),
                      fit: BoxFit.cover,
                    )
                  : null,
              color: Colors.white.withValues(alpha: 0.10),
            ),
            child: profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                ? Center(
                    child: Text(
                      profile.initials,
                      style: const TextStyle(
      fontFamily: 'Tinos',
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(
      fontFamily: 'Tinos',
                    fontSize: 28,
                    fontWeight: FontWeight.w400,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  profile.headline.isNotEmpty
                      ? profile.headline
                      : tr('Perfil profesional'),
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${profile.location ?? 'Ubicación por definir'} • ${profile.isOpenToWork ? tr('Disponible para trabajar') : 'Perfil activo'}',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: Colors.white.withValues(alpha: 0.74),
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

class _LightSummaryHero extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final String ctaLabel;

  const _LightSummaryHero({
    required this.profile,
    required this.facts,
    required this.ctaLabel,
  });

  @override
  Widget build(BuildContext context) {
    return MployaShellCard(
      child: Row(
        children: [
          Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              image: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(profile.avatarUrl!),
                      fit: BoxFit.cover,
                    )
                  : null,
              color: const Color(0xFFF1F3FD),
            ),
            child: profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                ? Center(
                    child: Text(
                      profile.initials,
                      style: TextStyle(
      fontFamily: 'Tinos',
                        color: context.primaryAccent,
                        fontSize: 28,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: TextStyle(
      fontFamily: 'Tinos',
                    fontSize: 28,
                    fontWeight: FontWeight.w400,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  profile.headline.isNotEmpty
                      ? profile.headline
                      : tr('Perfil profesional'),
                  style: TextStyle(fontSize: 18, color: context.textPrimary),
                ),
                const SizedBox(height: 12),
                Text(
                  '${facts.locationLabel} • ${facts.availabilityLine}',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: context.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => launchUrl(
                    Uri.parse(ShareService.instance.profileUrl(profile.id)),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(ctaLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineRail extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;

  const _TimelineRail({required this.profile, required this.facts});

  @override
  Widget build(BuildContext context) {
    final items = <_TimelineNode>[
      ...profile.experience.map(
        (item) => _TimelineNode(
            leftLabel: item.duration.isEmpty ? 'Experiencia' : item.duration,
            title: item.role,
            subtitle: item.company,
          description:
              item.description ??
              tr('Experiencia profesional en el perfil.'),
          tags: _extractTags(
            item.description,
            fallback: facts.primarySkills.take(4).toList(),
          ),
        ),
      ),
      ...facts.education.map(
        (item) => _TimelineNode(
            leftLabel: item.years,
            title: item.degree,
            subtitle: item.school,
          description:
              item.field ??
              tr('Formación.'),
            tags: _extractTags(item.field, fallback: const ['Educación']),
            accent: const Color(0xFF2563EB),
        ),
      ),
    ];

    return MployaShellCard(
      child: Column(
        children: List.generate(items.length, (index) {
          final item = items[index];
          return Padding(
            padding: EdgeInsets.only(
              bottom: index == items.length - 1 ? 0 : 18,
            ),
            child: _TimelineRailItem(item: item),
          );
        }),
      ),
    );
  }
}

class _TimelineSidebar extends StatelessWidget {
  final _ProfileFacts facts;

  const _TimelineSidebar({required this.facts});

  @override
  Widget build(BuildContext context) {
    return Column(
      // Las tarjetas a todo el ancho (antes las cortas quedaban centradas
      // y angostas).
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Vista rápida'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              _SignalRow(
                label: tr('Experiencia'),
                value: facts.experienceYearsLabel,
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
              const SizedBox(height: 10),
              _SignalRow(
                label: tr('Empresas'),
                value: '${facts.experience.length}',
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
              const SizedBox(height: 10),
              _SignalRow(
                label: tr('Industrias'),
                value: '${facts.preferences.length}',
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
              const SizedBox(height: 10),
              _SignalRow(
                label: tr('Habilidades'),
                value: '${facts.primarySkills.length}+ ',
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
            ],
          ),
        ),
        // Industrias: sólo si hay datos, y como etiquetas. Antes eran barras
        // con porcentajes inventados y, sin datos, una tarjeta vacía.
        if (facts.preferences.isNotEmpty) ...[
          const SizedBox(height: 16),
          MployaShellCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Industrias'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in facts.preferences.take(6))
                      MployaPill(label: item, color: NexTheme.brandAccentDark),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Logros destacados'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              _AchievementLine(
                title: tr('Perfil con video'),
                subtitle: tr('Conecta video, habilidades y experiencia'),
              ),
              const SizedBox(height: 12),
              _AchievementLine(
                title: tr('Portfolio activo'),
                subtitle:
                    tr('{1} piezas listas para revisión', {'1': facts.portfolio.length}),
              ),
              const SizedBox(height: 12),
              _AchievementLine(
                title: tr('Señal profesional'),
                subtitle: tr('{1}% de lectura contextual', {'1': facts.contextualScore}),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReferenceSidebar extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isOwnProfile;

  const _ReferenceSidebar({
    required this.profile,
    required this.facts,
    required this.isOwnProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Estado de verificaciones'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('Todavía no hay referencias verificadas.'),
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Lo que ve la IA'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Con los datos reales ya visibles, el perfil destaca por ${facts.primarySkills.take(2).join(' y ').toLowerCase()}, una narrativa clara en video y una identidad profesional consistente.',
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        MployaShellCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Solicitudes de referencia'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              _SignalRow(
                label: tr('Pendientes'),
                value: '0',
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
              const SizedBox(height: 10),
              _SignalRow(
                label: tr('Expiradas'),
                value: '0',
                foreground: context.textPrimary,
                subtitle: context.textSecondary,
              ),
              const SizedBox(height: 14),
              Text(
                isOwnProfile
                    ? tr('Pronto vas a poder pedir referencias.')
                    : tr('Las respuestas verificadas van a aparecer acá cuando estén disponibles.'),
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReferencesHero extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;

  const _ReferencesHero({required this.profile, required this.facts});

  @override
  Widget build(BuildContext context) {
    return MployaShellCard(
      child: Row(
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              image: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(profile.avatarUrl!),
                      fit: BoxFit.cover,
                    )
                  : null,
              color: const Color(0xFFF3F4FA),
            ),
            child: profile.avatarUrl == null || profile.avatarUrl!.isEmpty
                ? Center(
                    child: Text(
                      profile.initials,
                      style: TextStyle(
      fontFamily: 'Tinos',
                        color: context.primaryAccent,
                        fontSize: 26,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: TextStyle(
      fontFamily: 'Tinos',
                    fontSize: 26,
                    fontWeight: FontWeight.w400,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  profile.headline.isNotEmpty
                      ? profile.headline
                      : tr('Perfil profesional'),
                  style: TextStyle(fontSize: 16.5, color: context.textPrimary),
                ),
                const SizedBox(height: 12),
                Text(
                  '${facts.locationLabel} • ${facts.modalityLabel}',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: context.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          _ScoreRing(
            score: math.max(0, (profile.ratingStars * 20).round()),
            label: tr('Reputación'),
          ),
        ],
      ),
    );
  }
}

class _TimelinePreviewItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final String meta;
  final String description;
  final List<String> tags;
  final Color accent;

  const _TimelinePreviewItem({
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.description,
    this.tags = const [],
    this.accent = NexTheme.brandAccent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(CupertinoIcons.circle_fill, size: 16, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    meta,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: context.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: context.textSecondary,
                ),
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: tags
                      .map((tag) => MployaPill(label: tag, color: accent))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
