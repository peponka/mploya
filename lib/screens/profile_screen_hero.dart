part of 'profile_screen.dart';

class _CandidateTimelineScreen extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isOwnProfile;

  /// Abre la edición del perfil (sólo en el perfil propio).
  final VoidCallback? onEditar;

  const _CandidateTimelineScreen({
    required this.profile,
    required this.facts,
    required this.isOwnProfile,
    this.onEditar,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: NexTheme.shellBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 26),
          children: [
            _ScreenHeader(
              title: tr('Trayectoria profesional'),
              subtitle:
                  tr('El recorrido completo de {1}', {'1': profile.name.split(' ').first}),
              onShare: () => ShareService.instance.shareProfile(
                name: profile.name,
                headline: profile.headline,
                userId: profile.id,
                accountType: profile.accountType,
                avatarUrl: profile.avatarUrl,
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 980;
                final hero = _LightSummaryHero(
                  profile: profile,
                  facts: facts,
                  ctaLabel: tr('Ver perfil público'),
                );
                // En el perfil propio muestra "Perfil listo" y no una
                // "Afinidad estimada 0%" con uno mismo (6/12/2026).
                final summary = _SignalSummaryCard(
                  facts: facts,
                  ownMode: isOwnProfile,
                );
                if (stacked) {
                  return Column(
                    children: [hero, const SizedBox(height: 16), summary],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: hero),
                    const SizedBox(width: 16),
                    SizedBox(width: 240, child: summary),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            _TabStrip(
              items: [
                'Experiencia',
                'Educación',
                tr('Certificaciones'),
                tr('Logros'),
                tr('Todo'),
              ],
              selectedIndex: 4,
              onChanged: (_) {},
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _LargeMetric(
                    label: tr('Experiencia total'),
                    value: facts.experienceYearsLabel,
                  ),
                ),
                Expanded(
                  child: _LargeMetric(
                    label: tr('Proyectos'),
                    value: '${facts.portfolio.length}',
                  ),
                ),
                Expanded(
                  child: _LargeMetric(
                    label: tr('Empresas'),
                    value: '${profile.experience.length}',
                  ),
                ),
                Expanded(
                  child: _LargeMetric(
                    label: tr('Habilidades aplicadas'),
                    value: '${profile.skills.length}+',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 980;
                final timeline = _TimelineRail(profile: profile, facts: facts);
                final sidebar = _TimelineSidebar(facts: facts);
                if (stacked) {
                  return Column(
                    children: [timeline, const SizedBox(height: 16), sidebar],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: timeline),
                    const SizedBox(width: 16),
                    Expanded(flex: 3, child: sidebar),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            // 2/12/2026: rediseñada. Antes título, texto y botón iban en una
            // fila: en el celular el texto quedaba en una columna de pocas
            // letras ("Tu recor / rido ya / está…") y el botón no hacía nada.
            _CierreTrayectoria(
              titulo: isOwnProfile
                  ? tr('Tu recorrido ya está listo para impresionar')
                  : tr('¿Querés conocer más sobre {1}?',
                      {'1': profile.name.split(' ').first}),
              texto: isOwnProfile
                  ? tr('Sumá experiencia, estudios y logros: es lo que las empresas leen después de tu video.')
                  : tr('Esta trayectoria está conectada con su video y su portfolio.'),
              boton: isOwnProfile ? tr('Editar experiencia') : tr('Volver al perfil'),
              icono: isOwnProfile ? CupertinoIcons.pencil : CupertinoIcons.person,
              onTap: isOwnProfile
                  ? onEditar
                  : () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Referencias (rediseñada el 2/12/2026).
///
/// Antes copiaba un diseño de escritorio: en el celular el encabezado y el
/// nombre quedaban en una columna de pocas letras, y había pestañas, métricas
/// en 0 % y un texto "de la IA" que no hacían nada ni eran datos reales.
/// Ahora muestra sólo lo que existe: las valoraciones que tiene la persona y
/// cómo van a funcionar las referencias.
class _CandidateReferencesScreen extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isOwnProfile;

  const _CandidateReferencesScreen({
    required this.profile,
    required this.facts,
    required this.isOwnProfile,
  });

  @override
  Widget build(BuildContext context) {
    final tiene = profile.ratingCount > 0;
    final confidencial = profile.isConfidential;
    final primerNombre = profile.name.split(' ').first;

    return CupertinoPageScaffold(
      backgroundColor: NexTheme.shellBg,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  18, 10, 18, 28 + MediaQuery.paddingOf(context).bottom),
              children: [
                _ScreenHeader(
                  title: tr('Referencias'),
                  subtitle: isOwnProfile
                      ? tr('Lo que dicen de tu trabajo quienes trabajaron con vos.')
                      : tr('Lo que dicen de {1} quienes trabajaron con esta persona.',
                          {'1': primerNombre}),
                ),
                const SizedBox(height: 20),
                // ── Resumen ──
                MployaShellCard(
                  child: Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tiene
                              ? const Color(0xFFFFF4D6)
                              : const Color(0xFFF1F4F8),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          tiene ? profile.ratingStars.toStringAsFixed(1) : '–',
                          style: TextStyle(
                            fontFamily: 'Titulos',
                            fontSize: 20.5,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                for (var k = 1; k <= 5; k++)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 2),
                                    child: Icon(
                                      k <= profile.ratingStars.round()
                                          ? CupertinoIcons.star_fill
                                          : CupertinoIcons.star,
                                      size: 16,
                                      color: tiene
                                          ? const Color(0xFFF2A900)
                                          : context.textSecondary
                                              .withValues(alpha: 0.4),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tiene
                                  ? tr(profile.ratingCount == 1
                                          ? '{1} valoración'
                                          : '{1} valoraciones',
                                      {'1': profile.ratingCount})
                                  : tr('Todavía sin valoraciones'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tiene
                                  ? (isOwnProfile ? tr('Promedio de quienes trabajaron con vos.') : tr('Promedio de quienes trabajaron con {1}.', {'1': primerNombre}))
                                  : (isOwnProfile
                                      ? tr('Cuando alguien te valore, lo vas a ver acá.')
                                      : tr('Esta persona todavía no tiene valoraciones.')),
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // ── Cómo funciona ──
                MployaShellCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tr('Cómo funcionan'),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: context.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEDE7FF),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              tr('Próximamente'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF5B3FD6),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _PasoReferencia(
                        numero: '1',
                        color: const Color(0xFFFFC93C),
                        titulo: tr('Pedís una referencia'),
                        texto: tr('A un ex jefe, cliente o compañero, desde tu perfil.'),
                      ),
                      _PasoReferencia(
                        numero: '2',
                        color: const Color(0xFF7FE0B6),
                        titulo: tr('Te valora en un minuto'),
                        texto: tr('Recibe un link, pone estrellas y unas líneas sobre tu trabajo.'),
                      ),
                      _PasoReferencia(
                        numero: '3',
                        color: const Color(0xFFB9A7FF),
                        titulo: tr('Las empresas la ven en tu perfil'),
                        texto: confidencial
                            ? tr('En modo confidencial, sólo la ven las empresas que te desbloquean.')
                            : tr('Suma confianza junto a tu video y tu trayectoria.'),
                        ultimo: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PasoReferencia extends StatelessWidget {
  final String numero;
  final Color color;
  final String titulo;
  final String texto;
  final bool ultimo;

  const _PasoReferencia({
    required this.numero,
    required this.color,
    required this.titulo,
    required this.texto,
    this.ultimo = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: ultimo ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF0B1220), width: 1.5),
            ),
            child: Text(
              numero,
              style: const TextStyle(
                fontFamily: 'Titulos',
                fontSize: 17,
                color: Color(0xFF0B1220),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  texto,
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

class _TopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final String shareLabel;
  final VoidCallback onShare;
  final VoidCallback onMore;

  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.shareLabel,
    required this.onShare,
    required this.onMore,
  });

  Widget _iconButton({
    required BuildContext context,
    required IconData icon,
    required VoidCallback? onPressed,
    required String semanticLabel,
  }) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Semantics(
        label: semanticLabel,
        button: true,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.shellBorder),
          ),
          child: Icon(icon, color: const Color(0xFF111827), size: 20),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _iconButton(
          context: context,
          icon: CupertinoIcons.back,
          onPressed: () => Navigator.of(context).maybePop(),
          semanticLabel: tr('Volver'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: context.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _iconButton(
          context: context,
          icon: CupertinoIcons.share,
          onPressed: onShare,
          semanticLabel: shareLabel,
        ),
        const SizedBox(width: 8),
        _iconButton(
          context: context,
          icon: CupertinoIcons.ellipsis,
          onPressed: onMore,
          semanticLabel: tr('Más opciones'),
        ),
      ],
    );
  }
}

class _OwnedHero extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isMobile;
  final VoidCallback onPickAvatar;

  const _OwnedHero({
    required this.profile,
    required this.facts,
    required this.isMobile,
    required this.onPickAvatar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF151A2B),
            const Color(0xFF0B1020),
            NexTheme.brandAccent.withValues(alpha: 0.82),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF151A2B).withValues(alpha: 0.26),
            blurRadius: 34,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 18 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MployaPill(
                        label: profile.isOpenToWork
                            ? tr('Disponible ahora')
                            : 'Perfil activo',
                        icon: CupertinoIcons.circle_fill,
                        color: profile.isOpenToWork
                            ? NexTheme.brandMint
                            : NexTheme.brandSky,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        profile.name,
                        style: const TextStyle(
      fontFamily: 'Titulos',
                          fontSize: 29,
                          height: 1.0,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        profile.headline.isNotEmpty
                            ? profile.headline
                            : tr('Perfil en construcción'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: NexTheme.brandAccentDark,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          _HeroMeta(
                            icon: CupertinoIcons.location_solid,
                            label: facts.locationLabel,
                          ),
                          _HeroMeta(
                            icon: CupertinoIcons.briefcase_fill,
                            label: facts.modalityLabel,
                          ),
                          _HeroMeta(
                            icon: CupertinoIcons.money_dollar_circle_fill,
                            label: facts.salaryLabel,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Column(
                  children: [
                    GestureDetector(
                      onTap: onPickAvatar,
                      child: Container(
                        width: isMobile ? 84 : 112,
                        height: isMobile ? 84 : 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          image:
                              profile.avatarUrl != null &&
                                  profile.avatarUrl!.isNotEmpty
                              ? DecorationImage(
                                  image: NetworkImage(profile.avatarUrl!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        child:
                            profile.avatarUrl == null ||
                                profile.avatarUrl!.isEmpty
                            ? Center(
                                child: Text(
                                  profile.initials,
                                  style: const TextStyle(
      fontFamily: 'Titulos',
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _ScoreRing(
                      score: facts.profileStrengthScore,
                      label: tr('Perfil listo'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: _GlassActionMetric(
                    title: tr('Video de presentación'),
                    value:
                        profile.videoUrl != null && profile.videoUrl!.isNotEmpty
                        ? 'Activo'
                        : 'Pendiente',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GlassActionMetric(
                    title: tr('Portfolio'),
                    value: '${facts.portfolio.length} piezas',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GlassActionMetric(
                    title: tr('Visibilidad'),
                    value: '${facts.viewCount} vistas',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PublicHero extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isMobile;
  final VoidCallback onContact;
  final VoidCallback onInvite;
  final VoidCallback onToggleSaved;
  final VoidCallback onShowMore;
  final String connectionStatus;
  final bool isLoadingConnection;
  final bool isSavedProfile;
  final bool isSavingProfile;

  const _PublicHero({
    required this.profile,
    required this.facts,
    required this.isMobile,
    required this.onContact,
    required this.onInvite,
    required this.onToggleSaved,
    required this.onShowMore,
    required this.connectionStatus,
    required this.isLoadingConnection,
    required this.isSavedProfile,
    required this.isSavingProfile,
  });

  @override
  Widget build(BuildContext context) {
    final isCompany = profile.isCompanyAct;
    final hasContextualScore = !isCompany && profile.matchPercentage > 0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        color: const Color(0xFF141A28),
      ),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 18 : 24),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: isMobile ? 72 : 120,
                  height: isMobile ? 72 : 120,
                  decoration: BoxDecoration(
                    shape: isCompany ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius: isCompany
                        ? BorderRadius.circular(isMobile ? 18 : 24)
                        : null,
                    border: Border.all(color: Colors.white, width: 3),
                    image:
                        profile.avatarUrl != null &&
                            profile.avatarUrl!.isNotEmpty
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
                            style: TextStyle(
      fontFamily: 'Titulos',
                              color: Colors.white,
                              fontSize: isMobile ? 28 : 34,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        )
                      : null,
                ),
                SizedBox(width: isMobile ? 14 : 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
      fontFamily: 'Titulos',
                          fontSize: isMobile ? 28 : 34,
                          height: 1.05,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 3/12/2026: el titular ocupa todo el ancho; antes
                      // compartía la fila con la píldora y en el celular se
                      // partía letra por letra.
                      Text(
                        profile.headline.isNotEmpty
                            ? profile.headline
                            : (isCompany
                                  ? tr('Empresa empleadora')
                                  : tr('Perfil profesional')),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isMobile ? 16 : 20,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          MployaPill(
                            label: isCompany
                                ? (profile.isHiring
                                      ? tr('Buscando talento')
                                      : 'Empresa')
                                : (profile.isOpenToWork
                                      ? tr('Abierta a oportunidades')
                                      : 'Perfil activo'),
                            color: isCompany
                                ? NexTheme.brandAccentDark
                                : (profile.isOpenToWork
                                      ? NexTheme.brandAccentDark
                                      : NexTheme.brandMint),
                            active: true,
                          ),
                          FundadorPill(userId: profile.id, oscuro: true),
                          if ((profile.location ?? '').trim().isNotEmpty)
                            _HeroMeta(
                              icon: CupertinoIcons.location_solid,
                              label: facts.locationLabel,
                            ),
                          if (!isCompany && profile.isOpenToWork)
                            _HeroMeta(
                              icon: CupertinoIcons.airplane,
                              label: facts.availabilityLine,
                            ),
                          // La empresa que busca talento ya lo dice la
                          // píldora: no se repite.
                          if (!isCompany &&
                              facts.modalityLabel != 'Modalidad no informada')
                            _HeroMeta(
                              icon: CupertinoIcons.briefcase_fill,
                              label: facts.modalityLabel,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isMobile && hasContextualScore)
                  Container(
                    width: 220,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ScoreRing(
                          score: facts.contextualScore,
                          label: tr('Afinidad estimada'),
                          darkMode: true,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr('Según el match disponible para esta búsqueda'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.76),
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (isMobile && hasContextualScore) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: _ScoreRing(
                  score: facts.contextualScore,
                  label: tr('Afinidad estimada'),
                  darkMode: true,
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (!isMobile)
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  MployaPrimaryButton(
                    label: tr('Contactar'),
                    icon: CupertinoIcons.paperplane_fill,
                    onPressed: onContact,
                  ),
                  MployaSecondaryButton(
                    label: _connectionLabel(connectionStatus),
                    icon: CupertinoIcons.calendar,
                    onPressed: isLoadingConnection ? null : onInvite,
                  ),
                  MployaSecondaryButton(
                    label: isSavedProfile ? tr('Guardado') : tr('Guardar'),
                    icon: isSavedProfile
                        ? CupertinoIcons.bookmark_fill
                        : CupertinoIcons.bookmark,
                    onPressed: isSavingProfile ? null : onToggleSaved,
                  ),
                  MployaSecondaryButton(
                    label: tr('Más'),
                    icon: CupertinoIcons.ellipsis,
                    onPressed: onShowMore,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _PublicMetricsStrip extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;

  const _PublicMetricsStrip({required this.profile, required this.facts});

  @override
  Widget build(BuildContext context) {
    return MployaShellCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          if (profile.experience.isNotEmpty)
            _MiniMetric(
              icon: CupertinoIcons.briefcase_fill,
              title: facts.experienceYearsLabel,
              subtitle: tr('Experiencia'),
            ),
          if (profile.headline.isNotEmpty)
            _MiniMetric(
              icon: CupertinoIcons.sparkles,
              title: facts.specialtyLabel,
              subtitle: tr('Especialidad'),
            ),
          if (profile.isOpenToWork)
            _MiniMetric(
              icon: CupertinoIcons.time,
              title: facts.availabilityShort,
              subtitle: tr('Disponibilidad'),
            ),
          if (facts.modalityLabel != 'Modalidad no informada')
            _MiniMetric(
              icon: CupertinoIcons.house_alt_fill,
              title: facts.modalityLabel,
              subtitle: tr('Modalidad'),
            ),
          if (facts.languages.isNotEmpty)
            _MiniMetric(
              icon: CupertinoIcons.globe,
              title: facts.languagesSummary,
              subtitle: tr('Idiomas'),
            ),
        ],
      ),
    );
  }
}

class _PrivateActionDeck extends StatelessWidget {
  final VoidCallback onOpenEdit;
  final VoidCallback onOpenVideoPitch;
  final VoidCallback onOpenPitchCamera;
  final VoidCallback onShare;
  final VoidCallback onShowMore;

  const _PrivateActionDeck({
    required this.onOpenEdit,
    required this.onOpenVideoPitch,
    required this.onOpenPitchCamera,
    required this.onShare,
    required this.onShowMore,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      _ActionDeckItem(
        icon: CupertinoIcons.pencil,
        label: tr('Editar'),
        onTap: onOpenEdit,
      ),
      _ActionDeckItem(
        icon: CupertinoIcons.play_rectangle_fill,
        label: tr('Video de presentación'),
        onTap: onOpenVideoPitch,
      ),
      _ActionDeckItem(
        icon: CupertinoIcons.camera_fill,
        label: tr('Grabar'),
        onTap: onOpenPitchCamera,
      ),
      _ActionDeckItem(
        icon: CupertinoIcons.share,
        label: tr('Compartir'),
        onTap: onShare,
      ),
      _ActionDeckItem(
        icon: CupertinoIcons.ellipsis,
        label: tr('Más'),
        onTap: onShowMore,
      ),
    ];

    return MployaShellCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        children:
            items
                .map((item) => Expanded(child: item))
                .expand((widget) => [widget, const SizedBox(width: 8)])
                .toList()
              ..removeLast(),
      ),
    );
  }
}

class _ActionDeckItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionDeckItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F8FD),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: context.primaryAccent),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Tarjeta final de la trayectoria: título y texto a todo el ancho y el
/// botón abajo, también a todo el ancho en el celular.
class _CierreTrayectoria extends StatelessWidget {
  final String titulo;
  final String texto;
  final String boton;
  final IconData icono;
  final VoidCallback? onTap;

  const _CierreTrayectoria({
    required this.titulo,
    required this.texto,
    required this.boton,
    required this.icono,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final angosto = c.maxWidth < 620;
      final textos = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              fontSize: angosto ? 20 : 22,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            texto,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: context.textSecondary,
            ),
          ),
        ],
      );
      final accion = MployaPrimaryButton(
        label: boton,
        icon: icono,
        onPressed: onTap,
      );
      return MployaShellCard(
        child: angosto
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [textos, const SizedBox(height: 16), accion],
              )
            : Row(
                children: [
                  Expanded(child: textos),
                  const SizedBox(width: 20),
                  accion,
                ],
              ),
      );
    });
  }
}
