part of 'profile_screen.dart';

class _CandidatoOwnProfileBody extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final VoidCallback onOpenEdit;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenVideoPitch;
  final VoidCallback onOpenPitchCamera;
  final VoidCallback onPickAvatar;
  final VoidCallback onShare;
  final VoidCallback onOpenPortfolio;
  final VoidCallback onOpenTimeline;
  final VoidCallback onOpenReferences;
  final VoidCallback onOpenTools;
  final VoidCallback onOpenSaved;

  const _CandidatoOwnProfileBody({
    required this.profile,
    required this.facts,
    required this.onOpenEdit,
    required this.onOpenSettings,
    required this.onOpenVideoPitch,
    required this.onOpenPitchCamera,
    required this.onPickAvatar,
    required this.onShare,
    required this.onOpenPortfolio,
    required this.onOpenTimeline,
    required this.onOpenReferences,
    required this.onOpenTools,
    required this.onOpenSaved,
  });

  bool get _esConfidencial {
    final t = profile.accountType.toLowerCase();
    return t == 'confidencial' || t == 'stealth';
  }

  /// Freelancer (dic 2026): el perfil de candidato más sus servicios.
  bool get _esFreelancer => esFreelancer(profile.accountType);

  /// Sólo números que existen de verdad: vistas medidas, conexiones guardadas y
  /// el puntaje de completitud, que se calcula sobre el propio perfil.
  List<CandMetrica> get _metricas => [
    CandMetrica('${facts.viewCount}', 'Vistas'),
    CandMetrica('${profile.connections}', 'Conexiones'),
    CandMetrica('${facts.profileStrengthScore}%', 'Perfil'),
  ];

  List<String> get _skills {
    final chips = <String>{
      ...profile.skills.map((s) => s.trim()),
      ...profile.tags.map((t) => t.trim()),
    }..removeWhere((s) => s.isEmpty);
    return chips.take(8).toList();
  }

  List<CandExperienciaItem> get _experiencia => profile.experience
      .map(
        (e) => CandExperienciaItem(
          rol: e.role,
          empresa: e.company,
          periodo: e.duration,
          logoUrl: e.companyLogoUrl,
        ),
      )
      .toList();

  List<CandAcceso> get _accesos => [
    CandAcceso(
      icono: CupertinoIcons.wrench_fill,
      titulo: tr('Mis herramientas'),
      detalle: tr('CV, referidos, impulsar perfil'),
      onTap: onOpenTools,
    ),
    CandAcceso(
      icono: CupertinoIcons.bookmark_fill,
      titulo: tr('Guardados'),
      detalle: tr('Vacantes que guardaste'),
      onTap: onOpenSaved,
    ),
    CandAcceso(
      icono: CupertinoIcons.collections,
      titulo: tr('Portfolio'),
      detalle: facts.portfolio.isEmpty
          ? tr('Todavía sin piezas')
          : '${facts.portfolio.length} '
                '${tr(facts.portfolio.length == 1 ? 'pieza' : 'piezas')}',
      onTap: onOpenPortfolio,
    ),
    CandAcceso(
      icono: CupertinoIcons.time,
      titulo: tr('Trayectoria'),
      detalle: profile.experience.isEmpty
          ? tr('Todavía sin experiencia cargada')
          : '${profile.experience.length} '
                '${tr(profile.experience.length == 1 ? 'experiencia' : 'experiencias')}',
      onTap: onOpenTimeline,
    ),
    CandAcceso(
      icono: CupertinoIcons.star_fill,
      titulo: tr('Referencias'),
      detalle: profile.ratingCount > 0
          ? '${profile.ratingCount} '
                '${tr(profile.ratingCount == 1 ? 'valoración' : 'valoraciones')}'
          : tr('Todavía sin valoraciones'),
      onTap: onOpenReferences,
    ),
    if (profile.isVerified)
      CandAcceso(
        icono: CupertinoIcons.checkmark_shield_fill,
        titulo: tr('Verificación'),
        detalle: tr('Perfil verificado'),
        verde: true,
      ),
  ];

  String get _resumenOculto {
    final partes = [
      profile.headline.trim(),
      (profile.location ?? '').trim(),
    ].where((p) => p.isNotEmpty);
    return partes.join(' · ');
  }

  // ── Piezas compartidas por los tres formatos ──

  Widget get _portada =>
      CandPerfilPortada(onCompartir: onShare, onConfiguracion: onOpenSettings);

  Widget _identidad({bool ancho = false}) => CandPerfilIdentidad(
    nombre: profile.name,
    headline: profile.headline,
    ubicacion: (profile.location ?? '').trim(),
    avatarUrl: profile.avatarUrl,
    verificado: profile.isVerified,
    abiertaOfertas: profile.isOpenToWork,
    ancho: ancho,
    onAvatarTap: onPickAvatar,
    userId: profile.id,
  );

  Widget get _videoPitch => CandPerfilVideoPitch(
    tieneVideo: (profile.videoUrl ?? '').isNotEmpty,
    onVer: onOpenVideoPitch,
    onGrabar: onOpenPitchCamera,
  );

  Widget get _progreso => CandPerfilProgreso(
    porcentaje: facts.profileStrengthScore,
    tieneVideo: (profile.videoUrl ?? '').trim().isNotEmpty,
    tieneExperiencia: profile.experience.isNotEmpty,
    onEditar: onOpenEdit,
    onGrabar: onOpenPitchCamera,
  );

  Widget get _sobre => CandPerfilSobre(
    texto: facts.aboutVacio ? '' : facts.aboutText,
    etiquetas: _skills,
    onEditar: onOpenEdit,
  );

  Widget get _experienciaCard =>
      CandPerfilExperiencia(items: _experiencia, onVerTodo: onOpenTimeline);

  Widget get _confidencial => CandPerfilConfidencial(
    activo: _esConfidencial,
    resumenOculto: _resumenOculto,
    onTap: onOpenSettings,
  );

  @override
  Widget build(BuildContext context) {
    return switch (candFormatoDe(context)) {
      CandFormato.desktop => _PerfilDeskCandidato(b: this),
      // Celular y tablet: una columna (boceto 41, aprobado 26/11/2026).
      CandFormato.tablet => _PerfilDeskCandidato(b: this, movil: true),
      CandFormato.mobile => _PerfilDeskCandidato(b: this, movil: true),
    };
  }

  Widget _mobile() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _portada,
        _identidad(),
        const SizedBox(height: 14),
        _bloque(CandPerfilMetricas(metricas: _metricas)),
        const SizedBox(height: 14),
        _bloque(_progreso),
        const SizedBox(height: 14),
        _bloque(
          CandPerfilAcciones(
            onEditar: onOpenEdit,
            onConfiguracion: onOpenSettings,
          ),
        ),
        const SizedBox(height: 14),
        _bloque(_videoPitch),
        const SizedBox(height: 14),
        _bloque(CandPerfilAccesos(accesos: _accesos)),
        const SizedBox(height: 14),
        _bloque(_sobre),
        const SizedBox(height: 14),
        _bloque(_experienciaCard),
        const SizedBox(height: 14),
        _bloque(_confidencial),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _tablet() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _portada,
        _identidad(),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    CandPerfilMetricas(metricas: _metricas),
                    const SizedBox(height: 14),
                    _progreso,
                    const SizedBox(height: 14),
                    _videoPitch,
                    const SizedBox(height: 14),
                    _sobre,
                    const SizedBox(height: 14),
                    _experienciaCard,
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: Column(
                  children: [
                    CandPerfilAcciones(
                      vertical: true,
                      onEditar: onOpenEdit,
                      onConfiguracion: onOpenSettings,
                    ),
                    const SizedBox(height: 14),
                    CandPerfilAccesos(accesos: _accesos),
                    const SizedBox(height: 14),
                    _confidencial,
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }

  Widget _desktop() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Center(
          // Ancho máximo: en 1440 el contenido no se estira de borde a borde,
          // se centra en una columna legible.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: Column(
              children: [
                CandPerfilPortada(
                  alto: 150,
                  onCompartir: onShare,
                  onConfiguracion: onOpenSettings,
                ),
                _identidad(ancho: true),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          children: [
                            CandPerfilMetricas(metricas: _metricas),
                            const SizedBox(height: 14),
                            _progreso,
                            const SizedBox(height: 14),
                            _videoPitch,
                            const SizedBox(height: 14),
                            _sobre,
                            const SizedBox(height: 14),
                            _experienciaCard,
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            CandPerfilAcciones(
                              vertical: true,
                              onEditar: onOpenEdit,
                              onConfiguracion: onOpenSettings,
                            ),
                            const SizedBox(height: 14),
                            CandPerfilAccesos(accesos: _accesos),
                            const SizedBox(height: 14),
                            _confidencial,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _bloque(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );
}

// ── Compu: Perfil propio del candidato (muestra aprobada 26/11/2026) ─────────

const _pInk = Color(0xFF0E1A3D);
const _pTexto2 = Color(0xFF4A5468);

class _PerfilDeskCandidato extends StatelessWidget {
  const _PerfilDeskCandidato({required this.b, this.movil = false});

  final _CandidatoOwnProfileBody b;
  final bool movil;

  NexUser get p => b.profile;
  _ProfileFacts get f => b.facts;
  bool get _tieneVideo => (p.videoUrl ?? '').trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (movil) return _movil(context);
    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1304),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cabecera(),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _completar(),
                          const SizedBox(height: 18),
                          b._esConfidencial ? _asiTeVen() : _boost(context),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    SizedBox(width: 380, child: _video(context)),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Sin ceros grandes (6/12/2026): en 0 desanimaban;
                          // en su lugar, qué hacer para que suba.
                          f.viewCount > 0
                              ? _numero('${f.viewCount}', tr('vistas de tu perfil'),
                                  const Color(0xFFFFC531))
                              : _numero('👀', tr('Compartí tu perfil para recibir tus primeras visitas'),
                                  const Color(0xFFFFC531)),
                          const SizedBox(height: 14),
                          // 2/12/2026: el confidencial no paga; pagan la
                          // empresa o el headhunter que lo desbloquean.
                          b._esConfidencial
                              ? _numero(tr('Gratis'),
                                  tr('para vos: paga quien te desbloquea'),
                                  const Color(0xFFEDE7FF))
                              : p.connections > 0
                                  ? _numero('${p.connections}', tr('conexiones'),
                                      const Color(0xFF7FE0B6))
                                  : _numero('🤝', tr('Escribile a una empresa y sumá tu primera conexión'),
                                      const Color(0xFF7FE0B6)),
                          const SizedBox(height: 14),
                          _numero(
                              '${f.profileStrengthScore}%',
                              tr('perfil completo'),
                              b._esConfidencial
                                  ? const Color(0xFF7FE0B6)
                                  : const Color(0xFFB9A7FF)),
                          const SizedBox(height: 14),
                          _sobreMi(),
                          if (b._esFreelancer) ...[
                            const SizedBox(height: 14),
                            FlPerfilPropioFreelancer(
                              piezasPortfolio: f.portfolio.length,
                              onAbrirPortfolio: b.onOpenPortfolio,
                            ),
                          ] else ...[
                            // 15/12/2026: pasar a freelancer con la misma cuenta.
                            const SizedBox(height: 14),
                            const FlOfrecerServiciosCard(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 40),
                Text(
                  tr('Todo tu perfil'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 27.5,
                    letterSpacing: -0.6,
                    color: _pInk,
                  ),
                ),
                const SizedBox(height: 16),
                _todo(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Celular (boceto 41) ──

  Widget _movil(BuildContext context) {
    final abajo = MpBottomNav.totalHeight(context) + 16;
    final top = MediaQuery.paddingOf(context).top;
    // 2/12/2026: una franja del color del fondo detrás de la hora y la
    // batería, para que al bajar el contenido no pase por debajo de ellas.
    return Stack(
      children: [
        _listaMovil(context, abajo, top),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: const ColoredBox(color: cpFondo),
        ),
      ],
    );
  }

  Widget _listaMovil(BuildContext context, double abajo, double top) {
    return ListView(
      padding: EdgeInsets.only(bottom: abajo),
      children: [
        _cabeceraMovil(context, top),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 150,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: _tieneVideo
                            ? AspectRatio(
                                aspectRatio: 9 / 15,
                                child: _VideoVerticalPerfil(
                                  compacto: true,
                                  url: p.videoUrl!.trim(),
                                  nombre: p.name,
                                  headline: p.headline,
                                  foto: b._esConfidencial ? null : p.avatarUrl,
                                  aviso: b._esConfidencial
                                      ? tr('Solo lo ven las empresas que te desbloquean')
                                      : null,
                                ),
                              )
                            : _sinVideoChico(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: f.viewCount > 0
                                ? _numeroChico('${f.viewCount}',
                                    tr('vistas de tu perfil'), const Color(0xFFFFC531))
                                : _numeroChico('👀', tr('Compartí tu perfil'),
                                    const Color(0xFFFFC531)),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: b._esConfidencial
                                ? _numeroChico(tr('Gratis'), tr('para vos'),
                                    const Color(0xFFEDE7FF))
                                : p.connections > 0
                                    ? _numeroChico('${p.connections}', tr('conexiones'),
                                        const Color(0xFF7FE0B6))
                                    : _numeroChico('🤝', tr('Sumá contactos'),
                                        const Color(0xFF7FE0B6)),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: _numeroChico(
                                '${f.profileStrengthScore}%',
                                tr('perfil completo'),
                                b._esConfidencial
                                    ? const Color(0xFF7FE0B6)
                                    : const Color(0xFFB9A7FF)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_tieneVideo)
                Row(
                  children: [
                    Expanded(
                      child: _pPildora(
                        '▶ ${tr('Ver video')}',
                        () => showCupertinoModalPopup<void>(
                          context: context,
                          builder: (_) => VideoPlayerModal(
                              videoUrl: p.videoUrl!.trim(), index: 0),
                        ),
                        lleno: true,
                        alto: 44,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _pPildora('🎥 ${tr('Regrabar')}', b.onOpenVideoPitch,
                          alto: 44),
                    ),
                  ],
                )
              else
                _pPildora('🎥 ${tr('Grabar mi video')}', b.onOpenVideoPitch,
                    lleno: true, alto: 46),
              const SizedBox(height: 16),
              // Análisis de la IA sobre el video (3/12/2026).
              if (_tieneVideo) ...[
                AnalisisVideoCard(
                    videoUrl: p.videoUrl!.trim(), onGrabar: b.onOpenVideoPitch),
                const SizedBox(height: 14),
              ],
              _completar(),
              const SizedBox(height: 14),
              if (b._esConfidencial) ...[
                _asiTeVen(),
                const SizedBox(height: 14),
              ],
              _boost(context),
              const SizedBox(height: 14),
              _sobreMi(),
              if (b._esFreelancer) ...[
                const SizedBox(height: 14),
                FlPerfilPropioFreelancer(
                  piezasPortfolio: f.portfolio.length,
                  onAbrirPortfolio: b.onOpenPortfolio,
                ),
              ] else ...[
                // 15/12/2026: pasar a freelancer con la misma cuenta.
                const SizedBox(height: 14),
                const FlOfrecerServiciosCard(),
              ],
              const SizedBox(height: 22),
              Text(
                tr('Todo tu perfil'),
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 20.5,
                  letterSpacing: -0.4,
                  color: _pInk,
                ),
              ),
              const SizedBox(height: 10),
              _todoMovil(context),
              const SizedBox(height: 18),
              const BotonCerrarSesion(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cabeceraMovil(BuildContext context, double top) {
    final ini = p.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();
    final foto = (p.avatarUrl ?? '').isNotEmpty;

    Widget carta(Color c, double angulo) => Transform.rotate(
          angle: angulo,
          child: Container(
            width: 84,
            height: 104,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        );

    Widget chip(String t, Color fondo, Color texto) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            t,
            style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w700, color: texto),
          ),
        );

    final banda = 96.0 + top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: banda + 52,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: banda,
                // Estilo de la portada (15/12/2026): azul noche con brillo.
                child: ClipRect(
                  child: DecoratedBox(
                    decoration: _pFondoAzul,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                            child: DecoratedBox(decoration: _pBrilloAzul)),
                        Positioned(
                            right: 92,
                            top: top + 14,
                            child: carta(MpTokens.gold, -0.1)),
                        Positioned(
                            right: -14,
                            top: top + 8,
                            child: carta(const Color(0xFF7FE0B6), 0.14)),
                        Positioned(
                            left: 18,
                            top: top + 16,
                            child:
                                Text(tr('Mi perfil'), style: _pTituloAzul)),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: top + 10,
                child: MpSobreAzul(
                  child: cpCirculo(CupertinoIcons.gear, b.onOpenSettings,
                      etiqueta: tr('Configuración')),
                ),
              ),
              Positioned(
                left: 18,
                top: banda - 44,
                child: _clic(
                  onTap: b.onPickAvatar,
                  child: Container(
                    width: 92,
                    height: 92,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F0FF),
                      shape: BoxShape.circle,
                      border: Border.all(color: _pInk, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                      ],
                      image: foto
                          ? DecorationImage(
                              image: NetworkImage(p.avatarUrl!),
                              fit: BoxFit.cover)
                          : null,
                    ),
                    child: foto
                        ? null
                        : Text(
                            ini.isEmpty ? '?' : ini,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: MpTokens.primary,
                            ),
                          ),
                  ),
                ),
              ),
              if (b._esConfidencial)
                Positioned(
                  left: 84,
                  top: banda + 18,
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cpVioleta,
                      shape: BoxShape.circle,
                      border: Border.all(color: _pInk, width: 2),
                    ),
                    child: const Text('🔒', style: TextStyle(fontSize: 14)),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 27.5,
                        height: 1.05,
                        letterSpacing: -0.6,
                        color: _pInk,
                      ),
                    ),
                  ),
                  if (p.isVerified) ...[
                    const SizedBox(width: 8),
                    const Icon(CupertinoIcons.checkmark_seal_fill,
                        size: 22, color: MpTokens.primary),
                  ],
                ],
              ),
              if (p.headline.trim().isNotEmpty)
                Text(
                  p.headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, color: _pTexto2),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (b._esFreelancer) const FreelancerTag(),
                  b._esConfidencial
                      ? chip('🔒 ${tr('Modo confidencial')}',
                          const Color(0xFFEDE7FF), const Color(0xFF4C1D95))
                      : chip('● ${tr('Perfil público')}',
                          const Color(0xFFDDF6EA), const Color(0xFF065F46)),
                  if (_tieneVideo)
                    chip('🎥 ${tr('Con video')}', const Color(0xFFE8F0FF),
                        const Color(0xFF1E40AF)),
                  if (b._esConfidencial)
                    chip(tr('Nombre oculto hasta que te desbloqueen'), const Color(0xFFFFF4D6),
                        const Color(0xFF7A4B00)),
                  if (p.isOpenToWork)
                    chip('● ${tr('Abierto a ofertas')}', MpTokens.greenWash,
                        MpTokens.green),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _pPildora('✎ ${tr('Editar perfil')}', b.onOpenEdit,
                        lleno: true, alto: 44),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child:
                        _pPildora('↗ ${tr('Compartir')}', b.onShare, alto: 44),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sinVideoChico() => GestureDetector(
        onTap: b.onOpenVideoPitch,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F0FF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _pInk, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('🎥', style: TextStyle(fontSize: 30)),
              const SizedBox(height: 8),
              Text(
                tr('Todavía no grabaste tu video'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 17,
                  height: 1.1,
                  color: _pInk,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _numeroChico(String n, String etiqueta, Color fondo) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                n,
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 26,
                  height: 1,
                  color: _pInk,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _pInk,
              ),
            ),
          ],
        ),
      );

  Widget _todoMovil(BuildContext context) {
    final exp = p.experience.length;
    final filas = <(String, Color, String, String, VoidCallback)>[
      (
        '🧭',
        const Color(0xFFE8F0FF),
        tr('Trayectoria'),
        exp == 0
            ? tr('Todavía sin experiencia cargada')
            : tr(exp == 1 ? '1 experiencia' : '{1} experiencias', {'1': exp}),
        b.onOpenTimeline,
      ),
      (
        '🗂️',
        const Color(0xFFEDE7FF),
        tr('Portfolio'),
        f.portfolio.isEmpty
            ? tr('Todavía sin piezas')
            : tr(f.portfolio.length == 1 ? '1 pieza' : '{1} piezas',
                {'1': f.portfolio.length}),
        b.onOpenPortfolio,
      ),
      (
        '⭐',
        const Color(0xFFDDF6EA),
        tr('Referencias'),
        p.ratingCount > 0
            ? tr(p.ratingCount == 1 ? '1 valoración' : '{1} valoraciones',
                {'1': p.ratingCount})
            : tr('Todavía sin valoraciones'),
        b.onOpenReferences,
      ),
      // 1/12/2026: Guardadas pasó a Vacantes; acá entra "Mi red", que salió
      // de la barra.
      b._esConfidencial
          ? (
              '🕶️',
              const Color(0xFFFFF4D6),
              tr('Modo de tu perfil'),
              tr('Confidencial · podés cambiarlo'),
              b.onOpenTools,
            )
          : (
              '🤝',
              const Color(0xFFFFF4D6),
              tr('Mi red'),
              tr('Conexiones y gente afín'),
              abrirRedCandidato,
            ),
      (
        '📨',
        const Color(0xFFFFEFD9),
        tr('Mis postulaciones'),
        tr('Dónde te postulaste'),
        () => abrirVacantesCandidato(1),
      ),
      (
        '📄',
        const Color(0xFFE6F4FF),
        tr('Ofertas recibidas'),
        tr('Ofertas y contratos'),
        () => abrirVacantesCandidato(2),
      ),
      // Herramientas ya no está en la barra del celular: vive acá.
      (
        '🧰',
        const Color(0xFFFFE4DA),
        tr('Mis herramientas'),
        tr('CV, referidos y destacar tu perfil'),
        b.onOpenTools,
      ),
      (
        '⚙️',
        const Color(0xFFEEF0F3),
        tr('Cuenta y seguridad'),
        tr('Contraseña, avisos y cerrar sesión'),
        b.onOpenSettings,
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < filas.length; i++)
            _clic(
              onTap: filas[i].$5,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : const Border(
                          top: BorderSide(color: Color(0xFFEEF0F3))),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: filas[i].$2,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(filas[i].$1,
                          style: const TextStyle(fontSize: 17)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            filas[i].$3,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: _pInk,
                            ),
                          ),
                          Text(
                            filas[i].$4,
                            style: const TextStyle(
                                fontSize: 12.5, color: _pTexto2),
                          ),
                        ],
                      ),
                    ),
                    const Icon(CupertinoIcons.chevron_right,
                        size: 15, color: Color(0xFF9AA1AD)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Cabecera ──

  Widget _cabecera() {
    final ini = p.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();
    final foto = (p.avatarUrl ?? '').isNotEmpty;

    Widget carta(Color c, double angulo) => Transform.rotate(
          angle: angulo,
          child: Container(
            width: 150,
            height: 170,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
        );

    Widget chip(String t, Color fondo, Color texto) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            t,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: texto),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 140,
                child: ColoredBox(
                  color: MpTokens.primary,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                          right: 230,
                          top: 18,
                          child: carta(const Color(0xFFFFC531), -0.08)),
                      Positioned(
                          right: 100,
                          top: 28,
                          child: carta(const Color(0xFF7FE0B6), 0.05)),
                      Positioned(
                          right: -20,
                          top: 10,
                          child: carta(const Color(0xFFB9A7FF), 0.16)),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(176, 16, 32, 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: MpTokens.serif,
                                    fontSize: 38,
                                    height: 1.05,
                                    letterSpacing: -1,
                                    color: _pInk,
                                  ),
                                ),
                              ),
                              if (p.isVerified) ...[
                                const SizedBox(width: 10),
                                const Icon(CupertinoIcons.checkmark_seal_fill,
                                    size: 26, color: MpTokens.primary),
                              ],
                            ],
                          ),
                          if (p.headline.trim().isNotEmpty)
                            Text(
                              p.headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 16, color: _pTexto2),
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (b._esFreelancer) const FreelancerTag(),
                              b._esConfidencial
                                  ? chip('🔒 ${tr('Modo confidencial')}',
                                      const Color(0xFFEDE7FF),
                                      const Color(0xFF4C1D95))
                                  : chip('● ${tr('Perfil público')}',
                                      const Color(0xFFDDF6EA),
                                      const Color(0xFF065F46)),
                              if (_tieneVideo)
                                chip('🎥 ${tr('Con video de presentación')}',
                                    const Color(0xFFE8F0FF),
                                    const Color(0xFF1E40AF)),
                              if (b._esConfidencial)
                                chip(tr('Nombre oculto hasta que te desbloqueen'),
                                    const Color(0xFFFFF4D6),
                                    const Color(0xFF7A4B00)),
                              if (p.isOpenToWork)
                                chip(tr('Abierto a ofertas'),
                                    const Color(0xFFFFF4D6),
                                    const Color(0xFF7A4B00)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    _pPildora('↗ ${tr('Compartir')}', b.onShare),
                    const SizedBox(width: 10),
                    _pPildora('✎ ${tr('Editar perfil')}', b.onOpenEdit,
                        lleno: true),
                    const SizedBox(width: 10),
                    _pCirculo(CupertinoIcons.gear, b.onOpenSettings,
                        tr('Configuración')),
                  ],
                ),
              ),
            ],
          ),
          if (b._esConfidencial)
            Positioned(
              left: 122,
              top: 170,
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cpVioleta,
                  shape: BoxShape.circle,
                  border: Border.all(color: _pInk, width: 2.5),
                ),
                child: const Text('🔒', style: TextStyle(fontSize: 17)),
              ),
            ),
          Positioned(
            left: 32,
            top: 84,
            child: _clic(
              onTap: b.onPickAvatar,
              child: Container(
                width: 124,
                height: 124,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FF),
                  shape: BoxShape.circle,
                  border: Border.all(color: _pInk, width: 3),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                  ],
                  image: foto
                      ? DecorationImage(
                          image: NetworkImage(p.avatarUrl!),
                          fit: BoxFit.cover)
                      : null,
                ),
                child: foto
                    ? null
                    : Text(
                        ini.isEmpty ? '?' : ini,
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: MpTokens.primary,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Completá tu perfil ──

  Widget _completar() {
    final items = <(String, bool, String, VoidCallback)>[
      (tr('Video de presentación'), _tieneVideo, tr('Grabar'), b.onOpenVideoPitch),
      (tr('Trayectoria'), p.experience.isNotEmpty, tr('Sumar'), b.onOpenEdit),
      (tr('Sumá tu portfolio'), f.portfolio.isNotEmpty, tr('Sumar'), b.onOpenPortfolio),
      (tr('Pedí una referencia'), p.ratingCount > 0, tr('Pedir'), b.onOpenReferences),
    ];
    final faltan = items.where((i) => !i.$2).length;
    final pct = f.profileStrengthScore.clamp(0, 100);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Completá tu perfil'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 22.5,
              letterSpacing: -0.4,
              color: _pInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(tr('Un perfil completo recibe más mensajes.'),
              style: const TextStyle(fontSize: 14, color: _pTexto2)),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 78,
                height: 78,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: pct / 100,
                        strokeWidth: 7,
                        backgroundColor: const Color(0xFFE6E8EC),
                        valueColor: const AlwaysStoppedAnimation(
                            Color(0xFF14A06A)),
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 19,
                        color: _pInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  faltan == 0
                      ? tr('¡Tenés todo lo importante cargado!')
                      : tr(faltan == 1
                          ? 'Te falta 1 cosa para completarlo.'
                          : 'Te faltan {1} cosas para completarlo.',
                          {'1': faltan}),
                  style: const TextStyle(
                      fontSize: 14, height: 1.4, color: _pTexto2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final it in items)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFEDEEF1))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: it.$2 ? const Color(0xFF14A06A) : null,
                      shape: BoxShape.circle,
                      border: it.$2
                          ? null
                          : Border.all(color: const Color(0xFFB8BEC8), width: 1.5),
                    ),
                    child: it.$2
                        ? const Icon(CupertinoIcons.checkmark,
                            size: 13, color: Color(0xFFFFFFFF))
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      it.$1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: it.$2 ? FontWeight.w400 : FontWeight.w600,
                        color: _pInk,
                      ),
                    ),
                  ),
                  if (!it.$2)
                    _clic(
                      onTap: it.$4,
                      child: Text(
                        '${it.$3} →',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: MpTokens.primary,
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

  Widget _boost(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: const Color(0xFFFFC531),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: _pInk, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '⭐ ${tr('Destacate')}',
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 24,
                height: 1.05,
                color: _pInk,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Aparecé primero cuando las empresas buscan perfiles como el tuyo.'),
              style: const TextStyle(
                  fontSize: 14.5, height: 1.45, color: Color(0xFF3A2A00)),
            ),
            const SizedBox(height: 16),
            _pPildora(
              '${tr('Destacar mi perfil')} →',
              () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => const BoostProfileScreen(isCompany: false),
                ),
              ),
              lleno: true,
              alto: 48,
            ),
          ],
        ),
      );

  // ── Confidencial: cómo lo ven las empresas y su plan ──

  Widget _asiTeVen() {
    final skills = b._skills.take(4).toList();
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _pInk,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Así te ven las empresas'),
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700, color: cpVioleta)),
          const SizedBox(height: 14),
          Row(
            children: [
              ClipOval(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B93A1),
                      image: (p.avatarUrl ?? '').isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(p.avatarUrl!), fit: BoxFit.cover)
                          : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(headhunterProtectedCandidateName,
                        style: const TextStyle(
                            fontFamily: MpTokens.serif,
                            fontSize: 20.5,
                            color: Color(0xFFFFFFFF))),
                    Text(tr('Nombre, foto, empresa y ubicación ocultos'),
                        style: const TextStyle(
                            fontSize: 13.5, color: Color(0xBFFFFFFF))),
                  ],
                ),
              ),
            ],
          ),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final sk in skills)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0x1FFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(sk,
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFFFFFFF))),
                  ),
              ],
            ),
          ],
          if (p.headline.trim().isNotEmpty ||
              (p.salaryExpectation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              [
                if (p.headline.trim().isNotEmpty) p.headline.trim(),
                if ((p.salaryExpectation ?? '').trim().isNotEmpty)
                  '${tr('Busca')} ${p.salaryExpectation!.trim()}',
              ].join(' · '),
              style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFFFFFF)),
            ),
          ],
          const SizedBox(height: 18),
          _privacidadFila(
            '👀',
            tr('Antes de desbloquearte'),
            tr('Ven tu puesto, tus habilidades y el sueldo que buscás. No ven tu nombre, tu foto, tu empresa actual, tu ubicación ni tu video.'),
          ),
          const SizedBox(height: 12),
          _privacidadFila(
            '🔓',
            tr('Si una empresa te desbloquea'),
            tr('Esa empresa ve quién sos y tu video, y te llega un aviso. Las demás te siguen viendo oculto.'),
          ),
          const SizedBox(height: 12),
          _privacidadFila(
            '💳',
            tr('Quién paga qué'),
            tr('La empresa o el headhunter paga por desbloquearte. Para vos es gratis.'),
          ),
        ],
      ),
    );
  }

  Widget _privacidadFila(String icono, String titulo, String texto) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icono, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFFFFF))),
                const SizedBox(height: 2),
                Text(texto,
                    style: const TextStyle(
                        fontSize: 13, height: 1.45, color: Color(0xD9FFFFFF))),
              ],
            ),
          ),
        ],
      );

  // ── Video ──

  Widget _video(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Mi video de presentación'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: MpTokens.serif,
            fontSize: 26,
            letterSpacing: -0.5,
            color: _pInk,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          b._esConfidencial
              ? tr('Solo lo ven las empresas que te desbloquean.')
              : tr('Es lo primero que ven las empresas.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, color: _pTexto2),
        ),
        const SizedBox(height: 14),
        AspectRatio(
          aspectRatio: 9 / 15,
          child: _tieneVideo
              ? _VideoVerticalPerfil(
                  url: p.videoUrl!.trim(),
                  nombre: p.name,
                  headline: p.headline,
                  foto: b._esConfidencial ? null : p.avatarUrl,
                  aviso: b._esConfidencial
                      ? tr('Solo lo ven las empresas que te desbloquean')
                      : null,
                )
              : _sinVideo(),
        ),
        const SizedBox(height: 12),
        if (_tieneVideo)
          Row(
            children: [
              Expanded(
                child: _pPildora(
                  '▶ ${tr('Ver mi video')}',
                  () => showCupertinoModalPopup<void>(
                    context: context,
                    builder: (_) =>
                        VideoPlayerModal(videoUrl: p.videoUrl!.trim(), index: 0),
                  ),
                  lleno: true,
                  alto: 48,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _pPildora('🎥 ${tr('Regrabar')}', b.onOpenVideoPitch,
                    alto: 48),
              ),
            ],
          )
        else
          _pPildora('🎥 ${tr('Grabar mi video')}', b.onOpenVideoPitch,
              lleno: true, alto: 48),
        // Análisis de la IA sobre el video (3/12/2026).
        if (_tieneVideo) ...[
          const SizedBox(height: 16),
          AnalisisVideoCard(
              videoUrl: p.videoUrl!.trim(), onGrabar: b.onOpenVideoPitch),
        ],
      ],
    );
  }

  Widget _sinVideo() => Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F0FF),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _pInk, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                shape: BoxShape.circle,
                border: Border.all(color: _pInk, width: 2),
              ),
              child: const Text('🎥', style: TextStyle(fontSize: 34)),
            ),
            const SizedBox(height: 18),
            Text(
              tr('Todavía no grabaste tu video'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 24,
                height: 1.05,
                color: _pInk,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr('Contá en 1 minuto quién sos y qué buscás. Las empresas lo ven antes que tu CV.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14.5, height: 1.45, color: _pTexto2),
            ),
          ],
        ),
      );

  // ── Columna derecha ──

  Widget _numero(String n, String etiqueta, Color fondo) => Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              n,
              style: const TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 39.5,
                height: 1,
                letterSpacing: -1,
                color: _pInk,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  etiqueta,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _pInk,
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _sobreMi() {
    final texto = f.aboutVacio ? '' : f.aboutText.trim();
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Sobre mí'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 22.5,
                    color: _pInk,
                  ),
                ),
              ),
              _clic(
                onTap: b.onOpenEdit,
                child: Text(
                  texto.isEmpty ? '${tr('Escribir')} →' : tr('Editar'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MpTokens.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            texto.isEmpty
                ? tr('Contá en pocas líneas qué hacés y qué buscás.')
                : texto,
            maxLines: 8,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: texto.isEmpty ? MpTokens.lightTextTertiary : _pTexto2,
            ),
          ),
          if (b._skills.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in b._skills)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F5F7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(s,
                        style: const TextStyle(fontSize: 13, color: _pInk)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Todo tu perfil ──

  Widget _todo(BuildContext context) {
    final exp = p.experience.length;
    final tiles = <(String, Color, String, String, VoidCallback)>[
      (
        '🧭',
        const Color(0xFFE8F0FF),
        tr('Trayectoria'),
        exp == 0
            ? tr('Todavía sin experiencia cargada')
            : tr(exp == 1 ? '1 experiencia' : '{1} experiencias', {'1': exp}),
        b.onOpenTimeline,
      ),
      (
        '🗂️',
        const Color(0xFFEDE7FF),
        tr('Portfolio'),
        f.portfolio.isEmpty
            ? tr('Todavía sin piezas')
            : tr(f.portfolio.length == 1 ? '1 pieza' : '{1} piezas',
                {'1': f.portfolio.length}),
        b.onOpenPortfolio,
      ),
      (
        '⭐',
        const Color(0xFFDDF6EA),
        tr('Referencias'),
        p.ratingCount > 0
            ? tr(p.ratingCount == 1 ? '1 valoración' : '{1} valoraciones',
                {'1': p.ratingCount})
            : tr('Todavía sin valoraciones'),
        b.onOpenReferences,
      ),
      b._esConfidencial
          ? (
              '🕶️',
              const Color(0xFFFFF4D6),
              tr('Modo de tu perfil'),
              tr('Confidencial · podés cambiarlo'),
              b.onOpenTools,
            )
          : (
              '🤝',
              const Color(0xFFFFF4D6),
              tr('Mi red'),
              tr('Conexiones y gente afín'),
              abrirRedCandidato,
            ),
      (
        '📨',
        const Color(0xFFFFEFD9),
        tr('Mis postulaciones'),
        tr('Dónde te postulaste'),
        () => abrirVacantesCandidato(1),
      ),
      (
        '📄',
        const Color(0xFFE6F4FF),
        tr('Ofertas recibidas'),
        tr('Ofertas y contratos'),
        () => abrirVacantesCandidato(2),
      ),
      (
        '🧰',
        const Color(0xFFFFE4DA),
        tr('Mis herramientas'),
        tr('CV, referidos y destacar tu perfil'),
        b.onOpenTools,
      ),
      (
        '⚙️',
        const Color(0xFFEEF0F3),
        tr('Cuenta y seguridad'),
        tr('Contraseña, avisos y cerrar sesión'),
        b.onOpenSettings,
      ),
    ];
    // De a 4 por fila: con postulaciones y ofertas ya no entraban en una.
    return LayoutBuilder(builder: (context, c) {
      const gap = 16.0;
      final ancho = (c.maxWidth - gap * 3) / 4;
      return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          SizedBox(
            width: ancho,
            child: _clic(
              onTap: tiles[i].$5,
              child: Container(
                height: 150,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: tiles[i].$2,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _pInk, width: 1.5),
                      ),
                      child: Text(tiles[i].$1,
                          style: const TextStyle(fontSize: 19)),
                    ),
                    const Spacer(),
                    Text(
                      tiles[i].$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 20.5,
                        height: 1.05,
                        color: _pInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tiles[i].$4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _pInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
    });
  }
}

Widget _clic({required VoidCallback? onTap, required Widget child}) =>
    MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: child),
    );

Widget _pPildora(String label, VoidCallback? onTap,
        {bool lleno = false, double alto = 46}) =>
    _clic(
      onTap: onTap,
      child: Container(
        height: alto,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: lleno ? _pInk : const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: lleno ? null : Border.all(color: _pInk, width: 1.5),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: lleno ? const Color(0xFFFFFFFF) : _pInk,
          ),
        ),
      ),
    );

/// Encabezado azul noche del perfil en el celular (estilo de la portada,
/// 15/12/2026).
const _pFondoAzul = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment(-0.35, -1),
    end: Alignment(0.35, 1),
    colors: [MpTokens.navyTop, MpTokens.navy, MpTokens.navyBottom],
    stops: [0, 0.55, 1],
  ),
);
const _pBrilloAzul = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment(0.9, -1.1),
    radius: 1.1,
    colors: [Color(0x8C1C3270), Color(0x001C3270)],
  ),
);
const _pTituloAzul = TextStyle(
  fontFamily: 'Plus Jakarta Sans',
  fontSize: 22,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.5,
  color: Color(0xFFFFFFFF),
);

Widget _pCirculo(IconData icono, VoidCallback onTap, String etiqueta) =>
    Semantics(
      button: true,
      label: etiqueta,
      child: _clic(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            shape: BoxShape.circle,
            border: Border.all(color: _pInk, width: 1.5),
          ),
          child: Icon(icono, size: 20, color: _pInk),
        ),
      ),
    );

/// Video vertical del perfil, reproducible ahí mismo. Muestra el primer
/// cuadro, la duración real y el nombre encima.
class _VideoVerticalPerfil extends StatefulWidget {
  const _VideoVerticalPerfil({
    required this.url,
    required this.nombre,
    required this.headline,
    this.aviso,
    this.foto,
    this.compacto = false,
  });

  final String url;
  final String nombre;
  final String headline;
  final String? aviso;

  /// Foto de perfil: se muestra de portada hasta que el video arranca,
  /// en vez de un cuadro negro (6/12/2026).
  final String? foto;

  /// Tarjeta angosta (perfil en el celular, 6/12/2026): sin "Publicado" ni
  /// "Hola, soy…", que ahí se encimaban y salían cortados.
  final bool compacto;

  @override
  State<_VideoVerticalPerfil> createState() => _VideoVerticalPerfilState();
}

class _VideoVerticalPerfilState extends State<_VideoVerticalPerfil> {
  // Null hasta que el video sale de la caché del celular (3/12/2026).
  VideoPlayerController? _cc;
  VideoPlayerController get _c => _cc!;
  bool _listo = false;
  bool _error = false;
  bool _yaSono = false;

  @override
  void initState() {
    super.initState();
    VideoCache.controlador(widget.url).then((c) async {
      if (!mounted) {
        c.dispose();
        return;
      }
      final listo = await VideoCache.inicializar(c, widget.url);
      if (!mounted) {
        listo.dispose();
        return;
      }
      _cc = listo;
      listo.addListener(_cambio);
      listo.setLooping(true);
      setState(() => _listo = true);
    }).catchError((Object _) {
      if (mounted) setState(() => _error = true);
    });
    // La pantalla de perfil vive en un IndexedStack: al cambiar de pestaña
    // no se destruye, así que el video seguía sonando (p. ej. en Mensajes).
    currentMainTabNotifier.addListener(_pausarAlSalir);
  }

  void _pausarAlSalir() {
    if (_listo && _c.value.isPlaying) _c.pause();
  }

  void _cambio() {
    if (_cc?.value.isPlaying ?? false) _yaSono = true;
    if (mounted) setState(() {});
  }

  Widget _portada() {
    final nombre = widget.nombre.trim();
    final inicial = nombre.isEmpty ? '' : nombre[0].toUpperCase();
    final sinFoto = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [MpTokens.primary, Color(0xFF13203A)],
        ),
      ),
      child: Center(
        child: Text(
          inicial,
          style: const TextStyle(
            fontFamily: MpTokens.serif,
            fontSize: 103,
            height: 1,
            color: Color(0x33FFFFFF),
          ),
        ),
      ),
    );
    final foto = (widget.foto ?? '').trim();
    if (foto.isEmpty) return sinFoto;
    return Image.network(
      foto,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => sinFoto,
    );
  }

  @override
  void dispose() {
    currentMainTabNotifier.removeListener(_pausarAlSalir);
    _cc?.removeListener(_cambio);
    _cc?.dispose();
    super.dispose();
  }

  String _dur(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final sonando = _listo && _c.value.isPlaying;
    return Container(
      decoration: BoxDecoration(
        color: _pInk,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _pInk, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: _clic(
        onTap: _listo
            ? () => sonando ? _c.pause() : _c.play()
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_listo)
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: _c.value.size.width,
                  height: _c.value.size.height,
                  child: VideoPlayer(_c),
                ),
              )
            else if (_error)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    tr('No pudimos cargar el video.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xCCFFFFFF)),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
            if (!_yaSono && !_error) Positioned.fill(child: _portada()),
            if (!_listo && !_error)
              const Center(
                child: CupertinoActivityIndicator(
                    radius: 14, color: Color(0xFFFFFFFF)),
              ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 200,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x000E1A3D), Color(0xE60E1A3D)],
                  ),
                ),
              ),
            ),
            if (!widget.compacto)
            Positioned(
              left: 16,
              top: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7FE0B6),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _pInk, width: 1.5),
                ),
                child: Text(
                  '● ${tr('Publicado')}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _pInk,
                  ),
                ),
              ),
            ),
            if (_listo && _c.value.duration > Duration.zero)
              Positioned(
                right: 16,
                top: 16,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xB30E1A3D),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _dur(_c.value.duration),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                ),
              ),
            // Mientras suena, un botón de pausa visible (antes sólo se podía
            // pausar tocando el video, sin nada que lo indicara).
            if (sonando)
              Positioned(
                right: 16,
                bottom: 22,
                child: _clic(
                  onTap: () => _c.pause(),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFFFF),
                      shape: BoxShape.circle,
                      border: Border.all(color: _pInk, width: 1.5),
                    ),
                    child: const Icon(CupertinoIcons.pause_fill,
                        size: 22, color: _pInk),
                  ),
                ),
              ),
            if (_listo && !sonando)
              Center(
                child: Container(
                  width: widget.compacto ? 60 : 88,
                  height: widget.compacto ? 60 : 88,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFFFFF),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6)),
                    ],
                  ),
                  child: Icon(CupertinoIcons.play_fill,
                      size: widget.compacto ? 26 : 38, color: _pInk),
                ),
              ),
            if (widget.aviso != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 104,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xBF0E1A3D),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '🔒 ${widget.aviso}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                ),
              ),
            if (!widget.compacto)
            Positioned(
              left: 22,
              right: 84,
              bottom: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Hola, soy {1}', {'1': widget.nombre}),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 24,
                      height: 1.05,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                  if (widget.headline.trim().isNotEmpty)
                    Text(
                      widget.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, color: Color(0xCCFFFFFF)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnProfileBody extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isMobile;
  final VoidCallback onOpenEdit;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenVideoPitch;
  final VoidCallback onOpenPitchCamera;
  final VoidCallback onPickAvatar;
  final VoidCallback onShare;
  final VoidCallback onShowMore;
  final VoidCallback onOpenPortfolio;
  final VoidCallback onOpenTimeline;
  final VoidCallback onOpenReferences;

  const _OwnProfileBody({
    required this.profile,
    required this.facts,
    required this.isMobile,
    required this.onOpenEdit,
    required this.onOpenSettings,
    required this.onOpenVideoPitch,
    required this.onOpenPitchCamera,
    required this.onPickAvatar,
    required this.onShare,
    required this.onShowMore,
    required this.onOpenPortfolio,
    required this.onOpenTimeline,
    required this.onOpenReferences,
  });

  @override
  Widget build(BuildContext context) {
    final mainContent = [
      _TopBar(
        title: tr('Perfil del candidato'),
        subtitle: tr('Gestioná tu identidad profesional'),
        shareLabel: tr('Compartir'),
        onShare: onShare,
        onMore: onShowMore,
      ),
      const SizedBox(height: 18),
      _OwnedHero(
        profile: profile,
        facts: facts,
        isMobile: isMobile,
        onPickAvatar: onPickAvatar,
      ),
      const SizedBox(height: 18),
      _PrivateActionDeck(
        onOpenEdit: onOpenEdit,
        onOpenVideoPitch: onOpenVideoPitch,
        onOpenPitchCamera: onOpenPitchCamera,
        onShare: onShare,
        onShowMore: onShowMore,
      ),
      const SizedBox(height: 18),
      _InfoSectionCard(
        title: tr('Sobre mí'),
        icon: CupertinoIcons.sparkles,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              facts.aboutText,
              style: TextStyle(
                fontSize: 15,
                height: 1.55,
                color: context.textSecondary,
              ),
            ),
            if (facts.preferences.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: facts.preferences
                    .map(
                      (item) =>
                          MployaPill(label: item, color: NexTheme.brandAccent),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      _InfoGridSection(facts: facts),
      const SizedBox(height: 18),
      _SkillsSection(
        title: tr('Habilidades principales'),
        skills: facts.primarySkills,
        extra: facts.secondarySkills,
        metricMode: false,
      ),
      const SizedBox(height: 18),
      _QuickDestinationStrip(
        onOpenPortfolio: onOpenPortfolio,
        onOpenTimeline: onOpenTimeline,
        onOpenReferences: onOpenReferences,
        portfolioCount: facts.portfolio.length,
      ),
      const SizedBox(height: 18),
      _ExperiencePreview(facts: facts, onOpenTimeline: onOpenTimeline),
      const SizedBox(height: 18),
      _EducationPreview(facts: facts),
      const SizedBox(height: 18),
      _VisibilityAndToolsCard(
        facts: facts,
        onOpenSettings: onOpenSettings,
        onOpenPortfolio: onOpenPortfolio,
      ),
    ];

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: mainContent,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        mainContent[0],
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 7,
              child: Column(
                children: [
                  mainContent[1],
                  const SizedBox(height: 18),
                  mainContent[2],
                  const SizedBox(height: 18),
                  mainContent[3],
                  const SizedBox(height: 18),
                  mainContent[4],
                  const SizedBox(height: 18),
                  mainContent[5],
                  const SizedBox(height: 18),
                  mainContent[6],
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  _SignalSummaryCard(facts: facts, ownMode: true),
                  const SizedBox(height: 18),
                  _VideoPitchCard(
                    title: tr('Video de presentación'),
                    subtitle: tr('Tu presentación profesional en video'),
                    videoUrl: profile.videoUrl,
                    onPrimary: onOpenVideoPitch,
                    primaryLabel: tr('Actualizar video'),
                    secondaryLabel: tr('Abrir cámara'),
                    onSecondary: onOpenPitchCamera,
                    compact: false,
                  ),
                  const SizedBox(height: 18),
                  mainContent[7],
                  const SizedBox(height: 18),
                  mainContent[8],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PublicProfileBody extends StatelessWidget {
  final NexUser profile;
  final _ProfileFacts facts;
  final bool isMobile;
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onShare;
  final VoidCallback onContact;
  final VoidCallback onInvite;
  final String connectionStatus;
  final bool isLoadingConnection;
  final bool isSavedProfile;
  final bool isSavingProfile;
  final VoidCallback onToggleSaved;
  final VoidCallback onShowMore;
  final VoidCallback onOpenPortfolio;
  final VoidCallback onOpenTimeline;
  final VoidCallback onOpenReferences;

  const _PublicProfileBody({
    required this.profile,
    required this.facts,
    required this.isMobile,
    required this.selectedTab,
    required this.onTabChanged,
    required this.onShare,
    required this.onContact,
    required this.onInvite,
    required this.connectionStatus,
    required this.isLoadingConnection,
    required this.isSavedProfile,
    required this.isSavingProfile,
    required this.onToggleSaved,
    required this.onShowMore,
    required this.onOpenPortfolio,
    required this.onOpenTimeline,
    required this.onOpenReferences,
  });

  @override
  Widget build(BuildContext context) {
    final isCompany = profile.isCompanyAct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopBar(
          title: isCompany ? 'Empresa' : tr('Perfil público'),
          subtitle: isCompany
              ? tr('Conocé la empresa antes de postularte')
              : tr('Vista para empresas y headhunters'),
          shareLabel: tr('Compartir'),
          onShare: onShare,
          onMore: onShowMore,
        ),
        const SizedBox(height: 18),
        if (isCompany) ...[
          _CompanyPublicVideoHero(profile: profile),
          const SizedBox(height: 18),
        ],
        _PublicHero(
          profile: profile,
          facts: facts,
          isMobile: isMobile,
          onContact: onContact,
          onInvite: onInvite,
          onToggleSaved: onToggleSaved,
          onShowMore: onShowMore,
          connectionStatus: connectionStatus,
          isLoadingConnection: isLoadingConnection,
          isSavedProfile: isSavedProfile,
          isSavingProfile: isSavingProfile,
        ),
        const SizedBox(height: 18),
        isCompany
            ? _CompanyPublicMetrics(profile: profile)
            : _PublicMetricsStrip(profile: profile, facts: facts),
        const SizedBox(height: 18),
        if (isCompany) ...[
          _CompanyPublicDetails(profile: profile, facts: facts),
          const SizedBox(height: 18),
          _CompanyPublicVacancies(companyId: profile.id),
        ] else if (isMobile)
          Column(
            children: [
              _InfoSectionCard(
                title: tr('Sobre mí'),
                icon: CupertinoIcons.sparkles,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      facts.aboutText,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.55,
                        color: context.textSecondary,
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
                              color: NexTheme.brandAccent,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _VideoPitchCard(
                title: tr('Video de presentación'),
                subtitle: tr('El video de presentación del candidato'),
                videoUrl: profile.videoUrl,
                onPrimary: onContact,
                primaryLabel: tr('Ver video completo'),
                compact: true,
              ),
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _InfoSectionCard(
                  title: tr('Sobre mí'),
                  icon: CupertinoIcons.sparkles,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        facts.aboutText,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.55,
                          color: context.textSecondary,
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
                                color: NexTheme.brandAccent,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: _VideoPitchCard(
                  title: tr('Video de presentación'),
                  subtitle: tr('Con video y listo para entrevistas'),
                  videoUrl: profile.videoUrl,
                  onPrimary: onContact,
                  primaryLabel: tr('Ver video completo'),
                ),
              ),
            ],
          ),
        if (!isCompany) ...[
          const SizedBox(height: 18),
          _TabStrip(
            items: [
              'Experiencia',
              'Skills',
              'Educación',
              tr('Certificaciones'),
              tr('Logros'),
              'Idiomas',
            ],
            selectedIndex: selectedTab,
            onChanged: onTabChanged,
          ),
          const SizedBox(height: 18),
          _PublicTabContent(
            selectedTab: selectedTab,
            profile: profile,
            facts: facts,
            isMobile: isMobile,
            onOpenTimeline: onOpenTimeline,
          ),
          const SizedBox(height: 18),
          _ProjectShowcase(
            portfolio: facts.portfolio,
            onOpenPortfolio: onOpenPortfolio,
            isMobile: isMobile,
          ),
          const SizedBox(height: 18),
          _QuickDestinationStrip(
            onOpenPortfolio: onOpenPortfolio,
            onOpenTimeline: onOpenTimeline,
            onOpenReferences: onOpenReferences,
            portfolioCount: facts.portfolio.length,
          ),
        ],
      ],
    );
  }
}

/// Información de empresa basada exclusivamente en el perfil y en las
/// vacantes reales. Evita reutilizar secciones de candidato (experiencia,
/// educación o portfolio) que no explicaban una marca empleadora.
class _CompanyPublicDetails extends StatelessWidget {
  const _CompanyPublicDetails({required this.profile, required this.facts});

  final NexUser profile;
  final _ProfileFacts facts;

  @override
  Widget build(BuildContext context) {
    final tags = <String>{
      ...profile.tags.map((tag) => tag.trim()),
      ...profile.skills.map((skill) => skill.trim()),
    }.where((tag) => tag.isNotEmpty).take(8).toList();
    final about = facts.aboutText.trim();

    return Column(
      children: [
        _InfoSectionCard(
          title: 'Sobre ${profile.name}',
          icon: CupertinoIcons.building_2_fill,
          child: Text(
            about.isEmpty
                ? tr('Esta empresa todavía no agregó una descripción.')
                : about,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: context.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _InfoSectionCard(
          title: tr('Especialidades'),
          icon: CupertinoIcons.sparkles,
          child: tags.isEmpty
              ? Text(
                  tr('Todavía no hay especialidades publicadas.'),
                  style: TextStyle(fontSize: 15, color: context.textSecondary),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in tags)
                      MployaPill(label: tag, color: NexTheme.brandAccent),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Hero de video para el perfil público de una empresa. Usa la portada real
/// cuando existe y, si no, conserva el degradado de Mploya: nunca completa el
/// hueco con imágenes o beneficios ficticios.
class _CompanyPublicVideoHero extends StatelessWidget {
  const _CompanyPublicVideoHero({required this.profile});

  final NexUser profile;

  @override
  Widget build(BuildContext context) {
    final videoUrl = resolveVideoUrl(profile.videoUrl);
    final imageUrl = (profile.bannerUrl?.trim().isNotEmpty ?? false)
        ? profile.bannerUrl!
        : null;
    return GestureDetector(
      onTap: videoUrl.isEmpty
          ? null
          : () => showCupertinoModalPopup<void>(
              context: context,
              builder: (_) => VideoPlayerModal(videoUrl: videoUrl, index: 0),
            ),
      child: Container(
        height: 224,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A2234), Color(0xFF0E1422), Color(0xFF2A3154)],
          ),
          image: imageUrl == null
              ? null
              : DecorationImage(
                  image: NetworkImage(imageUrl),
                  fit: BoxFit.cover,
                ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.18),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      const Color(0xFF06101D).withValues(alpha: 0.84),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.30),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Icon(
                  videoUrl.isEmpty
                      ? CupertinoIcons.building_2_fill
                      : CupertinoIcons.play_fill,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      videoUrl.isEmpty
                          ? tr('Esta empresa todavía no cargó su video institucional')
                          : tr('Conocé la empresa en su video institucional'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (videoUrl.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFFFFF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        tr('Ver video'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanyPublicMetrics extends StatelessWidget {
  const _CompanyPublicMetrics({required this.profile});

  final NexUser profile;

  @override
  Widget build(BuildContext context) {
    final location = (profile.location ?? '').trim();
    // 3/12/2026: las tarjetas reparten el ancho (antes medían 180 fijo y
    // en el celular quedaba media pantalla vacía). "Buscando talento" ya
    // está arriba, en la tarjeta de la empresa.
    final tarjetas = <Widget>[
      _MiniMetric(
        icon: CupertinoIcons.building_2_fill,
        title: tr('Empresa'),
        subtitle: profile.isVerified
            ? tr('Perfil verificado')
            : tr('Perfil de empresa'),
        expand: true,
      ),
      if (location.isNotEmpty)
        _MiniMetric(
          icon: CupertinoIcons.location_solid,
          title: location,
          subtitle: tr('Ubicación'),
          expand: true,
        ),
    ];
    return MployaShellCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < tarjetas.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: tarjetas[i]),
          ],
        ],
      ),
    );
  }
}

class _CompanyPublicVacancies extends StatelessWidget {
  const _CompanyPublicVacancies({required this.companyId});

  final String companyId;

  Future<List<Map<String, dynamic>>> _load() async {
    try {
      final rows = await Supabase.instance.client
          .from('jobs')
          .select()
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(4);
      return List<Map<String, dynamic>>.from(
        rows.where((row) => row['is_active'] != false),
      );
    } catch (e, stackTrace) {
      // Antes esto devolvia [] en silencio: una empresa con vacantes reales
      // podia verse como "no publico nada" sin dejar rastro del error real
      // (RLS, columna, lo que sea). Ahora se loguea a Crashlytics y se
      // relanza para que la UI distinga "vacio de verdad" de "no se pudo
      // cargar".
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'CompanyPublicVacancies._load company=$companyId',
      );
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _load(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const MployaShellCard(
            child: Center(child: CupertinoActivityIndicator()),
          );
        }
        if (snapshot.hasError) {
          return _InfoSectionCard(
            title: tr('Vacantes activas'),
            icon: CupertinoIcons.briefcase_fill,
            child: Text(
              tr('No pudimos cargar las vacantes de esta empresa. Probá de nuevo en un rato.'),
              style: TextStyle(fontSize: 15, color: context.textSecondary),
            ),
          );
        }
        final jobs = snapshot.data ?? const <Map<String, dynamic>>[];
        return _InfoSectionCard(
          title: tr('Vacantes activas'),
          icon: CupertinoIcons.briefcase_fill,
          child: jobs.isEmpty
              ? Text(
                  tr('Esta empresa todavía no publicó vacantes activas.'),
                  style: TextStyle(fontSize: 15, color: context.textSecondary),
                )
              : Column(
                  children: [
                    for (final job in jobs) ...[
                      _CompanyVacancyRow(job: job),
                      if (job != jobs.last)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.symmetric(vertical: 10),
                          color: context.shellBorder,
                        ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class _CompanyVacancyRow extends StatelessWidget {
  const _CompanyVacancyRow({required this.job});

  final Map<String, dynamic> job;

  @override
  Widget build(BuildContext context) {
    final title = job['title']?.toString().trim();
    final place = job['location']?.toString().trim();
    final salary = job['salary_range']?.toString().trim();
    final details = [
      place,
      salary,
    ].whereType<String>().where((v) => v.isNotEmpty).join(' · ');
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => JobDetailScreen(
            job: job,
            onApply: () => JobApplicationFlow.apply(
              context: context,
              jobId: job['id']?.toString() ?? '',
              jobTitle: job['title']?.toString() ?? tr('Vacante'),
            ),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.primaryAccent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              CupertinoIcons.briefcase_fill,
              color: context.primaryAccent,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title == null || title.isEmpty ? 'Vacante' : title,
                  style: TextStyle(
                    color: context.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    details,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidatePortfolioScreen extends StatefulWidget {
  final NexUser profile;
  final bool isOwnProfile;

  const _CandidatePortfolioScreen({
    required this.profile,
    required this.isOwnProfile,
  });

  @override
  State<_CandidatePortfolioScreen> createState() =>
      _CandidatePortfolioScreenState();
}

class _CandidatePortfolioScreenState extends State<_CandidatePortfolioScreen> {
  late Future<List<PortfolioVideo>> _future;
  String _activeChip = 'Todos';
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<PortfolioVideo>> _load() {
    return widget.isOwnProfile
        ? PortfolioService.instance.getMyPortfolio(forceRefresh: true)
        : PortfolioService.instance.getPortfolioFor(widget.profile.id);
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _addPortfolioVideo() async {
    final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (picked == null || !mounted) return;

    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    var confirmed = false;

    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Nuevo proyecto visual')),
        content: Column(
          children: [
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: titleController,
              placeholder: tr('Título del proyecto'),
            ),
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: descriptionController,
              placeholder: tr('Resultado, contexto o impacto'),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              confirmed = true;
              Navigator.pop(ctx);
            },
            child: Text(tr('Subir')),
          ),
        ],
      ),
    );

    if (!confirmed) return;

    setState(() => _uploading = true);
    final uploaded = await PortfolioService.instance.uploadVideo(
      file: picked,
      title: titleController.text.trim().isEmpty
          ? tr('Proyecto profesional')
          : titleController.text.trim(),
      description: descriptionController.text.trim().isEmpty
          ? null
          : descriptionController.text.trim(),
      durationSeconds: 30,
    );
    if (mounted) setState(() => _uploading = false);

    if (!mounted) return;
    if (uploaded == null) {
      showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('No se pudo subir')),
          content: Text(
            tr('Verificá el archivo, la conexión y el límite de tu portfolio.'),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      );
      return;
    }

    await _refresh();
  }

  Future<void> _editVideo(PortfolioVideo video) async {
    final titleController = TextEditingController(text: video.title);
    final descriptionController = TextEditingController(
      text: video.description ?? '',
    );
    var confirmed = false;

    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Editar proyecto')),
        content: Column(
          children: [
            const SizedBox(height: 10),
            CupertinoTextField(controller: titleController),
            const SizedBox(height: 10),
            CupertinoTextField(controller: descriptionController, maxLines: 3),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              confirmed = true;
              Navigator.pop(ctx);
            },
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );

    if (!confirmed) return;
    await PortfolioService.instance.updateVideo(
      videoId: video.id,
      title: titleController.text.trim(),
      description: descriptionController.text.trim(),
    );
    await _refresh();
  }

  Future<void> _deleteVideo(PortfolioVideo video) async {
    var confirmed = false;
    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Eliminar proyecto')),
        content: Text(tr('¿Eliminar "{1}" del portfolio?', {'1': video.title})),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              confirmed = true;
              Navigator.pop(ctx);
            },
            child: Text(tr('Eliminar')),
          ),
        ],
      ),
    );
    if (!confirmed) return;
    await PortfolioService.instance.deleteVideo(video.id);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final skillChips = ['Todos', ...widget.profile.skills.take(4)];
    return CupertinoPageScaffold(
      backgroundColor: NexTheme.shellDark,
      child: SafeArea(
        bottom: false,
        child: FutureBuilder<List<PortfolioVideo>>(
          future: _future,
          builder: (context, snapshot) {
            final videos = snapshot.data ?? const <PortfolioVideo>[];
            final filtered = _activeChip == 'Todos'
                ? videos
                : videos.where((video) {
                    final haystack = '${video.title} ${video.description ?? ''}'
                        .toLowerCase();
                    return haystack.contains(_activeChip.toLowerCase());
                  }).toList();
            final totalViews = videos.fold<int>(
              0,
              (sum, item) => sum + item.viewCount,
            );

            return Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF09111E),
                          NexTheme.shellDark,
                          Color(0xFF10182A),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ),
                RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      _ScreenHeader(
                        title: tr('Portfolio'),
                        subtitle: tr('Proyectos y trabajos destacados'),
                        onShare: () => ShareService.instance.shareProfile(
                          name: widget.profile.name,
                          headline: widget.profile.headline,
                          userId: widget.profile.id,
                          accountType: widget.profile.accountType,
                          avatarUrl: widget.profile.avatarUrl,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _DarkSummaryHero(profile: widget.profile),
                          ),
                          if (MediaQuery.of(context).size.width >= 820) ...[
                            const SizedBox(width: 16),
                            SizedBox(
                              width: 230,
                              child: _SignalSummaryCard(
                                facts: _ProfileFacts.fromUser(
                                  widget.profile,
                                  _ProfileBundle(
                                    portfolio: videos,
                                    viewCount: widget.profile.profileViews,
                                  ),
                                ),
                                ownMode: false,
                                darkMode: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 18),
                      _TabStrip(
                        items: [
                          'Resumen',
                          'Experiencia',
                          'Skills',
                          'Portfolio',
                          tr('Referencias'),
                          tr('Logros'),
                        ],
                        selectedIndex: 3,
                        onChanged: (_) {},
                      ),
                      const SizedBox(height: 18),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: skillChips.map((chip) {
                            final active = chip == _activeChip;
                            return Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: GestureDetector(
                                onTap: () => setState(() => _activeChip = chip),
                                child: MployaPill(
                                  label: chip,
                                  active: active,
                                  color: active
                                      ? NexTheme.brandAccent
                                      : NexTheme.brandAccentDark,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: CupertinoActivityIndicator(radius: 16),
                          ),
                        )
                      else if (filtered.isEmpty)
                        MployaShellCard(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.isOwnProfile
                                      ? tr('Todavía no cargaste proyectos visuales')
                                      : tr('Este portfolio todavía no tiene proyectos visibles'),
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    color: context.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  widget.isOwnProfile
                                      ? tr('Subí piezas reales para mostrar impacto, proceso y resultados sin convertir tu perfil en un CV plano.')
                                      : tr('Cuando este perfil publique proyectos, van a aparecer acá con video, contexto y resultados.'),
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    height: 1.5,
                                    color: context.textSecondary,
                                  ),
                                ),
                                if (widget.isOwnProfile) ...[
                                  const SizedBox(height: 18),
                                  MployaPrimaryButton(
                                    label: tr('Agregar proyecto visual'),
                                    icon: CupertinoIcons.plus,
                                    onPressed: _uploading
                                        ? null
                                        : _addPortfolioVideo,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 1120
                                ? 3
                                : (constraints.maxWidth >= 760 ? 2 : 1);
                            final cardWidth =
                                (constraints.maxWidth - ((columns - 1) * 14)) /
                                columns;
                            return Wrap(
                              spacing: 14,
                              runSpacing: 14,
                              children: filtered.map((video) {
                                return SizedBox(
                                  width: cardWidth,
                                  child: _PortfolioProjectCard(
                                    video: video,
                                    tags: widget.profile.skills
                                        .take(2)
                                        .toList(),
                                    canEdit: widget.isOwnProfile,
                                    onTap: () {
                                      showCupertinoModalPopup<void>(
                                        context: context,
                                        builder: (_) => VideoPlayerModal(
                                          videoUrl: resolveVideoUrl(
                                            video.videoUrl,
                                          ),
                                          index: math.max(
                                            0,
                                            filtered.indexOf(video),
                                          ),
                                        ),
                                      );
                                    },
                                    onEdit: widget.isOwnProfile
                                        ? () => _editVideo(video)
                                        : null,
                                    onDelete: widget.isOwnProfile
                                        ? () => _deleteVideo(video)
                                        : null,
                                  ),
                                );
                              }).toList(),
                            );
                          },
                        ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _LargeMetric(
                                label: tr('Proyectos'),
                                value: '${videos.length}',
                              ),
                            ),
                            Expanded(
                              child: _LargeMetric(
                                label: tr('Visualizaciones'),
                                value: _compact(totalViews),
                              ),
                            ),
                            Expanded(
                              child: _LargeMetric(
                                label: tr('Habilidades visibles'),
                                value: '${widget.profile.skills.length}',
                              ),
                            ),
                            Expanded(
                              child: _LargeMetric(
                                label: tr('Entregas destacadas'),
                                value: '${math.max(90, 92 + videos.length)}%',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      MployaShellCard(
                        color: Colors.white,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('¿Querés ver el portfolio completo?'),
                                    style: TextStyle(
      fontFamily: 'Titulos',
                                      fontSize: 20.5,
                                      fontWeight: FontWeight.w400,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    widget.isOwnProfile
                                        ? tr('Completá tus piezas con contexto, resultados y video para mejorar la evaluación profesional.')
                                        : tr('Más contexto y casos de estudio van a estar disponibles pronto.'),
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 1.55,
                                      color: context.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            MployaPrimaryButton(
                              label: widget.isOwnProfile
                                  ? tr('Agregar proyecto')
                                  : tr('Solicitar más contexto'),
                              icon: widget.isOwnProfile
                                  ? CupertinoIcons.plus
                                  : CupertinoIcons.lock,
                              onPressed: widget.isOwnProfile
                                  ? _addPortfolioVideo
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_uploading)
                  Container(
                    color: Colors.black.withValues(alpha: 0.25),
                    child: const Center(
                      child: CupertinoActivityIndicator(radius: 18),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ── Compu: Mi perfil del headhunter (muestra aprobada 26/11/2026) ────────────

class _HhPerfilDesk extends StatefulWidget {
  const _HhPerfilDesk({
    required this.profile,
    required this.onOpenEdit,
    required this.onOpenSettings,
    required this.onOpenVideoPitch,
    required this.onPickAvatar,
    required this.onShare,
    this.movil = false,
  });

  final NexUser profile;
  final VoidCallback onOpenEdit;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenVideoPitch;
  final VoidCallback onPickAvatar;
  final VoidCallback onShare;
  final bool movil;

  @override
  State<_HhPerfilDesk> createState() => _HhPerfilDeskState();
}

class _HhPerfilDeskState extends State<_HhPerfilDesk> {
  int? _colocaciones;
  int? _activas;
  int? _clientes;

  NexUser get p => widget.profile;

  @override
  void initState() {
    super.initState();
    loadHeadhunterAnalytics().then((a) {
      if (mounted) setState(() => _colocaciones = a.placements.length);
    }).catchError((_) {});
    listHeadhunterSearches().then((b) {
      if (mounted) {
        setState(() => _activas = countBySearchStatus(b, 'abierta'));
      }
    }).catchError((_) {});
    listHeadhunterClients().then((c) {
      if (mounted) setState(() => _clientes = c.length);
    }).catchError((_) {});
  }

  void _ir(Widget w) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => w));

  // ── Celular (boceto 49, aprobado 26/11/2026) ────────────────────────────
  Widget _movil(BuildContext context) {
    final tieneVideo = (p.videoUrl ?? '').trim().isNotEmpty;
    final consultora = (p.company ?? '').trim();
    final ubicacion = (p.location ?? '').trim();
    final about = (p.about ?? '').trim();
    final top = MediaQuery.paddingOf(context).top;
    final ini = p.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();
    final foto = (p.avatarUrl ?? '').isNotEmpty;

    Widget carta(Color c, double a) => Transform.rotate(
          angle: a,
          child: Container(
            width: 80,
            height: 100,
            decoration: BoxDecoration(
                color: c, borderRadius: BorderRadius.circular(16)),
          ),
        );
    Widget numero(int? n, String t, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
                color: c, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n == null ? '–' : '$n',
                    style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 24,
                        height: 1,
                        color: cpInk)),
                Text(t,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cpInk)),
              ],
            ),
          ),
        );
    Widget fila(String a, String b, bool primera) => Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: primera
                ? null
                : const Border(top: BorderSide(color: Color(0xFFEEF0F3))),
          ),
          child: Row(
            children: [
              Text(a,
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFF6B7585))),
              const SizedBox(width: 12),
              Expanded(
                child: Text(b,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cpInk)),
              ),
            ],
          ),
        );
    final datos = <(String, String)>[
      if (consultora.isNotEmpty) (tr('Consultora'), consultora),
      if (p.headline.trim().isNotEmpty) (tr('Especialidad'), p.headline.trim()),
      if (ubicacion.isNotEmpty) (tr('Ubicación'), ubicacion),
    ];
    final banda = 96.0 + top;

    return ListView(
      padding: EdgeInsets.only(bottom: MpBottomNav.totalHeight(context) + 16),
      children: [
        SizedBox(
          height: banda + 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: banda,
                // Estilo de la portada (15/12/2026): azul noche con brillo.
                child: ClipRect(
                  child: DecoratedBox(
                    decoration: _pFondoAzul,
                    child: Stack(children: [
                      const Positioned.fill(
                          child: DecoratedBox(decoration: _pBrilloAzul)),
                      Positioned(
                          right: 90,
                          top: top + 14,
                          child: carta(cpAmarillo, -0.1)),
                      Positioned(
                          right: -12,
                          top: top + 8,
                          child: carta(cpVioleta, 0.14)),
                      Positioned(
                          left: 18,
                          top: top + 16,
                          child: Text(tr('Mi perfil'), style: _pTituloAzul)),
                    ]),
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: top + 10,
                child: MpSobreAzul(
                  child: cpCirculo(CupertinoIcons.gear, widget.onOpenSettings,
                      etiqueta: tr('Configuración'),
                      fondo: const Color(0xFFFFFFFF)),
                ),
              ),
              Positioned(
                left: 18,
                top: banda - 44,
                child: GestureDetector(
                  onTap: widget.onPickAvatar,
                  child: Container(
                    width: 88,
                    height: 88,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F0FF),
                      shape: BoxShape.circle,
                      border: Border.all(color: cpInk, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))
                      ],
                      image: foto
                          ? DecorationImage(
                              image: NetworkImage(p.avatarUrl!),
                              fit: BoxFit.cover)
                          : null,
                    ),
                    child: foto
                        ? null
                        : Text(ini.isEmpty ? '?' : ini,
                            style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: MpTokens.primary)),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 27.5,
                      height: 1.05,
                      letterSpacing: -0.6,
                      color: cpInk)),
              Text(
                [tr('Headhunter'), if (consultora.isNotEmpty) consultora]
                    .join(' · '),
                style: const TextStyle(fontSize: 14, color: cpTexto2),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  hhChip('⭐ ${tr('Plan Headhunter')}', cpInk,
                      const Color(0xFFFFFFFF)),
                  if (ubicacion.isNotEmpty)
                    hhChip('📍 $ubicacion', const Color(0xFFDDF6EA),
                        const Color(0xFF065F46)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                      child: cpPildora('✎ ${tr('Editar perfil')}',
                          widget.onOpenEdit,
                          lleno: true, alto: 44)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: cpPildora('↗ ${tr('Compartir')}', widget.onShare,
                          alto: 44)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  numero(_colocaciones, tr('colocaciones'), cpAmarillo),
                  const SizedBox(width: 8),
                  numero(_activas, tr('búsquedas'), cpVerde),
                  const SizedBox(width: 8),
                  numero(_clientes, tr('clientes'), cpVioleta),
                ],
              ),
              if (datos.isNotEmpty || about.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cpTarjeta(radio: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(tr('Tu carta de presentación'),
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 17,
                              color: cpInk)),
                      if (about.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(about,
                            style: const TextStyle(
                                fontSize: 13.5, height: 1.45, color: cpTexto2)),
                      ],
                      const SizedBox(height: 6),
                      for (var i = 0; i < datos.length; i++)
                        fila(datos[i].$1, datos[i].$2, i == 0),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              GestureDetector(
                onTap: widget.onOpenVideoPitch,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F0FF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: cpInk, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 54,
                        decoration: BoxDecoration(
                          color: MpTokens.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(CupertinoIcons.play_fill,
                            color: Color(0xFFFFFFFF), size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Tu video de presentación'),
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: cpInk)),
                            Text(
                                tieneVideo
                                    ? tr('Publicado')
                                    : tr('Todavía sin video'),
                                style: const TextStyle(
                                    fontSize: 12, color: cpTexto2)),
                          ],
                        ),
                      ),
                      Text(tieneVideo ? '${tr('Ver')} →' : '${tr('Grabar')} →',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cpInk)),
                    ],
                  ),
                ),
              ),
              // 2/12/2026: Perfil ahora está en la barra de abajo del
              // headhunter, así que acá va todo lo de la cuenta, a la vista,
              // y "Cerrar sesión" al final.
              const SizedBox(height: 18),
              Text(tr('Tu cuenta'),
                  style: const TextStyle(
                      fontFamily: MpTokens.serif, fontSize: 19, color: cpInk)),
              const SizedBox(height: 8),
              Container(
                decoration: cpTarjeta(radio: 20),
                child: Column(
                  children: [
                    for (final (i, it) in <(IconData, String, String, VoidCallback?)>[
                      (CupertinoIcons.bell, tr('Alertas'),
                          tr('Lo que pasó con tus búsquedas'),
                          () => requestEmpresaTabNotifier.value = 3),
                      (CupertinoIcons.square_grid_2x2, tr('Herramientas'),
                          tr('Métricas, comisiones y más'),
                          () => requestEmpresaTabNotifier.value = 8),
                      (CupertinoIcons.star, tr('Mi plan'),
                          tr('Plan Headhunter'),
                          () => _ir(const HeadhunterPlanScreen())),
                      (CupertinoIcons.gear, tr('Cuenta y seguridad'),
                          tr('Contraseña, avisos e idioma'),
                          widget.onOpenSettings),
                    ].indexed)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: it.$4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            border: i == 0
                                ? null
                                : const Border(
                                    top: BorderSide(color: Color(0xFFEEF0F3))),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF1F4F8),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(it.$1, size: 18, color: cpInk),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(it.$2,
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: cpInk)),
                                    Text(it.$3,
                                        style: const TextStyle(
                                            fontSize: 12.5, color: cpTexto2)),
                                  ],
                                ),
                              ),
                              const Icon(CupertinoIcons.chevron_right,
                                  size: 16, color: cpTexto2),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const BotonCerrarSesion(),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.movil) return _movil(context);
    final tieneVideo = (p.videoUrl ?? '').trim().isNotEmpty;
    final consultora = (p.company ?? '').trim();
    final ubicacion = (p.location ?? '').trim();
    final about = (p.about ?? '').trim();
    final tags = p.tags.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

    Widget numero(int? n, String t, Color c) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(n == null ? '–' : '$n',
                  style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 39.5,
                      height: 1,
                      color: cpInk)),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(t,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: cpInk)),
              ),
            ],
          ),
        );

    Widget dato(String k, String v) => Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEEF0F3))),
          ),
          child: Row(
            children: [
              Text(k, style: const TextStyle(fontSize: 14.5, color: Color(0xFF6B7585))),
              const SizedBox(width: 12),
              Expanded(
                child: Text(v.isEmpty ? '—' : v,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700, color: cpInk)),
              ),
            ],
          ),
        );

    final tiles = <(String, Color, String, String, VoidCallback)>[
      ('📊', const Color(0xFFE8F0FF), tr('Colocaciones y métricas'),
          tr('Fees, cobrado y pendiente'), () => _ir(const HeadhunterAnalyticsScreen())),
      ('📅', const Color(0xFFEDE7FF), tr('Entrevistas'), tr('Tu agenda con candidatos'),
          () => _ir(const HeadhunterInterviewsScreen())),
      ('🏢', const Color(0xFFDDF6EA), tr('Clientes'),
          _clientes == null
              ? tr('Tus empresas')
              : tr(_clientes == 1 ? '1 empresa' : '{1} empresas', {'1': _clientes}),
          () => requestEmpresaTabNotifier.value = 1),
      ('⚙️', const Color(0xFFFFE4DA), tr('Configuración'),
          tr('Cuenta, privacidad e idioma'), widget.onOpenSettings),
    ];

    return HhPagina(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Cabecera ──
          Container(
            decoration: cpTarjeta(radio: 28),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 140,
                      child: ColoredBox(
                        color: MpTokens.primary,
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            Positioned(right: 230, top: 18, child: hhCarta(cpAmarillo, -0.08, w: 150, h: 170)),
                            Positioned(right: 100, top: 28, child: hhCarta(cpVerde, 0.05, w: 150, h: 170)),
                            Positioned(right: -20, top: 10, child: hhCarta(cpVioleta, 0.16, w: 150, h: 170)),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(176, 16, 32, 24),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontFamily: MpTokens.serif,
                                        fontSize: 38,
                                        height: 1.05,
                                        letterSpacing: -1,
                                        color: cpInk)),
                                Text(
                                  [tr('Headhunter'), if (consultora.isNotEmpty) consultora]
                                      .join(' · '),
                                  style: const TextStyle(fontSize: 16, color: cpTexto2),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    hhChip('⭐ ${tr('Plan Headhunter')}', cpInk,
                                        const Color(0xFFFFFFFF)),
                                    if (tieneVideo)
                                      hhChip('🎥 ${tr('Con video de presentación')}',
                                          const Color(0xFFE8F0FF), const Color(0xFF1E40AF)),
                                    if (ubicacion.isNotEmpty)
                                      hhChip('📍 $ubicacion', const Color(0xFFDDF6EA),
                                          const Color(0xFF065F46)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          _pPildora('↗ ${tr('Compartir')}', widget.onShare),
                          const SizedBox(width: 10),
                          _pPildora('✎ ${tr('Editar perfil')}', widget.onOpenEdit,
                              lleno: true),
                          const SizedBox(width: 10),
                          _pCirculo(CupertinoIcons.gear, widget.onOpenSettings,
                              tr('Configuración')),
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned(
                  left: 32,
                  top: 84,
                  child: _clic(
                    onTap: widget.onPickAvatar,
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))],
                      ),
                      child: hhAvatar(p.name,
                          foto: p.avatarUrl, tam: 124, fondo: const Color(0xFFE8F0FF)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(tr('Tu carta de presentación'),
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
                          Text(tr('Lo que ven las empresas y los candidatos.'),
                              style: const TextStyle(fontSize: 14, color: cpTexto2)),
                          const SizedBox(height: 12),
                          dato(tr('Consultora'), consultora),
                          dato(tr('Especialidad'), p.headline.trim()),
                          dato(tr('Ubicación'), ubicacion),
                          if (tags.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var i = 0; i < tags.length; i++)
                                  hhChip(tags[i], hhSuaves[i % hhSuaves.length], cpInk),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(poster: true, color: cpAmarillo, radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(tr('Tu plan'),
                                  style: const TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 22.5,
                                      color: cpInk)),
                              const Spacer(),
                              hhChip(tr('Cobro próximamente'), const Color(0xFFFFFFFF),
                                  const Color(0xFF5B21B6)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(kPrecioPlanHeadhunter,
                                  style: TextStyle(
                                      fontFamily: MpTokens.serif,
                                      fontSize: 36,
                                      height: 1,
                                      color: cpInk)),
                              const SizedBox(width: 6),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(tr('por mes'),
                                    style: const TextStyle(fontSize: 14, color: cpInk)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _pPildora('${tr('Ver mi plan')} →',
                              () => _ir(const HeadhunterPlanScreen()),
                              lleno: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr('Tu video de presentación'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontFamily: MpTokens.serif, fontSize: 26, color: cpInk)),
                    Text(tr('Contá qué talento buscás y qué valor aportás.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: cpTexto2)),
                    const SizedBox(height: 14),
                    AspectRatio(
                      aspectRatio: 9 / 15,
                      child: tieneVideo
                          ? _VideoVerticalPerfil(
                              url: p.videoUrl!.trim(),
                              nombre: p.name.trim().split(RegExp(r'\s+')).first,
                              headline: consultora.isEmpty
                                  ? tr('Headhunter')
                                  : '${tr('Headhunter')} · $consultora',
                              foto: p.avatarUrl,
                            )
                          : Container(
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F0FF),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(color: cpInk, width: 2),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x1A0E1A3D), blurRadius: 16, offset: Offset(0, 6))
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  cpIcono('🎥', tam: 84),
                                  const SizedBox(height: 18),
                                  Text(tr('Todavía no cargaste un video'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontFamily: MpTokens.serif,
                                          fontSize: 24,
                                          color: cpInk)),
                                  const SizedBox(height: 10),
                                  Text(
                                      tr('Presentate y contá tu experiencia como headhunter.'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 14.5, height: 1.45, color: cpTexto2)),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    if (tieneVideo)
                      Row(
                        children: [
                          Expanded(
                            child: _pPildora(
                              '▶ ${tr('Ver video')}',
                              () => showCupertinoModalPopup<void>(
                                context: context,
                                builder: (_) => VideoPlayerModal(
                                    videoUrl: p.videoUrl!.trim(), index: 0),
                              ),
                              lleno: true,
                              alto: 48,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _pPildora('🎥 ${tr('Regrabar')}',
                                widget.onOpenVideoPitch,
                                alto: 48),
                          ),
                        ],
                      )
                    else
                      _pPildora('🎥 ${tr('Grabar video')}', widget.onOpenVideoPitch,
                          lleno: true, alto: 48),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    numero(_colocaciones, tr('colocaciones'), cpAmarillo),
                    numero(_activas, tr('búsquedas activas'), cpVerde),
                    numero(_clientes, tr('clientes'), cpVioleta),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: cpTarjeta(radio: 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(tr('Sobre vos'),
                                    style: const TextStyle(
                                        fontFamily: MpTokens.serif,
                                        fontSize: 22.5,
                                        color: cpInk)),
                              ),
                              _clic(
                                onTap: widget.onOpenEdit,
                                child: Text(
                                    about.isEmpty ? '${tr('Escribir')} →' : tr('Editar'),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: MpTokens.primary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            about.isEmpty ? tr('Contá qué tipo de clientes acompañás.') : about,
                            maxLines: 8,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                height: 1.55,
                                color: about.isEmpty
                                    ? MpTokens.lightTextTertiary
                                    : cpTexto2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),
          Text(tr('Todo tu trabajo'),
              style: const TextStyle(
                  fontFamily: MpTokens.serif, fontSize: 27.5, color: cpInk)),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: _clic(
                    onTap: tiles[i].$5,
                    child: Container(
                      height: 140,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: tiles[i].$2,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cpIcono(tiles[i].$1, tam: 44),
                          const Spacer(),
                          Text(tiles[i].$3,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 20.5,
                                  height: 1.05,
                                  color: cpInk)),
                          Text(tiles[i].$4,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: cpInk)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
