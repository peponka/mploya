import 'empresa/empresa_entrevistas_screen.dart';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import '../widgets/ds/mp_nav.dart';
import 'package:flutter/material.dart' show Divider;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../theme/mploya_tokens.dart';
import '../models/models.dart';
import '../widgets/nex_avatar.dart';
import '../widgets/profile_section_widgets.dart';
import 'boost_profile_screen.dart';
import 'profile_viewers_screen.dart';
import 'profile_analytics_dashboard_screen.dart';
import 'saved_profiles_screen.dart';
import 'skill_assessment_screen.dart';
import 'interview_prep_screen.dart';
import 'pitch_challenge_screen.dart';
import 'referral_screen.dart';
import 'resume_builder_screen.dart';
import 'ats_dashboard_screen.dart';
import 'onboarding_pitch_screen.dart';
import 'settings_screen.dart';
import 'admin_dashboard_screen.dart';
import '../widgets/web_ui.dart';
import '../services/my_profile_service.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/candidato/cand_ui.dart' show candFormatoDe, CandFormato;
import '../config/features.dart';

/// Pantalla privada del usuario: todas las herramientas que usa él mismo,
/// separadas de su perfil público. Agrupadas por los mismos 4 pilares que la
/// landing (Mostrate / Que te descubran / Preparate y crecé / Conectá) para
/// que app y web hablen el mismo idioma.
class MisHerramientasScreen extends StatelessWidget {
  final NexUser profile;
  final bool isAdmin;
  const MisHerramientasScreen({super.key, required this.profile, this.isAdmin = false});

  bool get _isCompany =>
      profile.accountType == 'empresa' || profile.accountType == 'headhunter';

  static String get _subtitle => tr('Todo lo que usás vos para mostrarte y crecer, en un solo lugar.');
  static String get _subtitleCompany => tr('Todo lo que usás para reclutar y crecer, en un solo lugar.');

  @override
  Widget build(BuildContext context) {
    if (!_isCompany) {
      // Compu: columnas. Celular y tablet: una columna (boceto 41).
      return _HerramientasDesk(
        profile: profile,
        isAdmin: isAdmin,
        movil: candFormatoDe(context) != CandFormato.desktop,
      );
    }
    final wide = isWebWide(context);
    final sections = _isCompany ? _companySections(context) : _candidateSections(context);

    final body = ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(wide ? 0 : 16, wide ? 6 : 12, wide ? 0 : 16, 40),
      children: [
        if (!wide) ...[
          Text(_isCompany ? _subtitleCompany : _subtitle,
              style: TextStyle(fontSize: 14, color: context.textSecondary, height: 1.4)),
          const SizedBox(height: 16),
        ],
        ProfileCompletionBar(profile: profile),
        const SizedBox(height: 8),
        if (wide) WebGrid(children: sections) else ...sections,
        const SizedBox(height: 8),
        _accountSection(context),
      ],
    );

    if (wide) {
      return WebPage(
        title: tr('Mis herramientas'),
        subtitle: _isCompany ? _subtitleCompany : _subtitle,
        child: body,
      );
    }

    return CupertinoPageScaffold(
      backgroundColor: context.isDark ? NexTheme.darkBg : const Color(0xFFF7F8FA),
      navigationBar: CupertinoNavigationBar(
        middle: Text(tr('Mis herramientas')),
        backgroundColor: context.isDark ? NexTheme.darkBg : CupertinoColors.white,
        border: null,
      ),
      child: SafeArea(child: body),
    );
  }

  // ── Candidato / Confidencial ───────────────────────────────────────────────
  List<Widget> _candidateSections(BuildContext context) => [
        _PillarSection(
          title: tr('Mostrate'),
          subtitle: tr('Tu carta de presentación'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.videocam_fill,
              color: const Color(0xFF185FA5),
              title: tr('Actualizar mi video'),
              subtitle: tr('Grabá o reemplazá tu video de 60 segundos'),
              onTap: () => _push(context, const OnboardingPitchScreen(isCompany: false)),
            ),
            _ToolTile(
              icon: CupertinoIcons.doc_text_fill,
              color: const Color(0xFFD97706),
              title: tr('CV con IA'),
              subtitle: tr('Generá un CV de respaldo automático'),
              onTap: () => _push(context, const ResumeBuilderScreen()),
            ),
          ],
        ),
        _PillarSection(
          title: tr('Que te descubran'),
          subtitle: tr('Aparecé ante más empresas'),
          tiles: [
            if (kPagosActivos)
              _ToolTile(
                icon: CupertinoIcons.rocket_fill,
                color: MployaTheme.brandAccent,
                title: tr('Impulsar mi perfil'),
                subtitle: tr('Multiplicá tu alcance en el feed'),
                onTap: () => _push(context, const BoostProfileScreen(isCompany: false)),
              ),
            _ToolTile(
              icon: CupertinoIcons.eye_fill,
              color: const Color(0xFF0EA5E9),
              title: tr('Quién vio mi perfil'),
              onTap: () => _push(context, const ProfileViewersScreen()),
            ),
            _ToolTile(
              icon: CupertinoIcons.chart_bar_fill,
              color: const Color(0xFF3D84EA),
              title: tr('Estadísticas de mi perfil'),
              onTap: () => _push(context, const ProfileAnalyticsDashboardScreen()),
            ),
            _ToolTile(
              icon: CupertinoIcons.bookmark_fill,
              color: const Color(0xFFEAB308),
              title: tr('Guardados'),
              subtitle: tr('Empresas y ofertas que marcaste'),
              onTap: () => _push(context, const SavedProfilesScreen()),
            ),
          ],
        ),
        _PillarSection(
          title: tr('Preparate y crecé'),
          subtitle: tr('Llegá listo a la entrevista'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.checkmark_seal_fill,
              color: const Color(0xFF059669),
              title: tr('Validá tus habilidades'),
              subtitle: tr('Certificá tus habilidades con IA'),
              onTap: () => _push(context, const SkillAssessmentScreen()),
            ),
            _ToolTile(
              icon: CupertinoIcons.lightbulb_fill,
              color: const Color(0xFF2563EB),
              title: tr('Practicá entrevistas'),
              subtitle: tr('Simulá una entrevista con IA'),
              onTap: () => _push(
                context,
                InterviewPrepScreen(
                  jobTitle: profile.headline,
                  candidateSkills: profile.skills,
                ),
              ),
            ),
            _ToolTile(
              icon: CupertinoIcons.flame_fill,
              color: const Color(0xFF1F5ED9),
              title: tr('Desafío de video'),
              subtitle: tr('Mejorá tu video con desafíos'),
              onTap: () => _push(context, const PitchChallengeScreen()),
            ),
          ],
        ),
        _PillarSection(
          title: tr('Conectá'),
          subtitle: tr('Hacé crecer tu red'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.person_2_fill,
              color: const Color(0xFF14B8A6),
              title: tr('Invitá y sumá contactos'),
              subtitle: tr('Compartí Mploya con tu red'),
              onTap: () => _push(context, const ReferralScreen()),
            ),
          ],
        ),
      ];

  // ── Empresa / Headhunter ───────────────────────────────────────────────────
  List<Widget> _companySections(BuildContext context) => [
        _PillarSection(
          title: tr('Descubrí talento'),
          subtitle: tr('Encontrá a la persona indicada'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.bookmark_fill,
              color: const Color(0xFFEAB308),
              title: tr('Candidatos guardados'),
              subtitle: tr('Perfiles que marcaste para revisar'),
              onTap: () => _push(context, const SavedProfilesScreen()),
            ),
          ],
        ),
        if (kPagosActivos) _PillarSection(
          title: tr('Publicá y atraé'),
          subtitle: tr('Aumentá tu visibilidad'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.rocket_fill,
              color: MployaTheme.brandAccent,
              title: tr('Impulsar mi presencia'),
              subtitle: tr('Que más candidatos te vean'),
              onTap: () => _push(context, const BoostProfileScreen(isCompany: true)),
            ),
          ],
        ),
        _PillarSection(
          title: tr('Gestioná el proceso'),
          subtitle: tr('Seguí a cada candidato'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.briefcase_fill,
              color: const Color(0xFF2563EB),
              title: tr('Tablero de contratación'),
              subtitle: tr('Seguí tus candidatos por etapa'),
              onTap: () => _push(context, const AtsDashboardScreen()),
            ),
            _ToolTile(
              icon: CupertinoIcons.calendar,
              color: const Color(0xFFD97706),
              title: tr('Agenda de entrevistas'),
              onTap: () => _push(context, const EmpresaEntrevistasScreen()),
            ),
          ],
        ),
        _PillarSection(
          title: tr('Datos'),
          subtitle: tr('Medí tus resultados'),
          tiles: [
            _ToolTile(
              icon: CupertinoIcons.chart_bar_fill,
              color: const Color(0xFF3D84EA),
              title: tr('Estadísticas'),
              subtitle: tr('Vistas, engagement y conversión'),
              onTap: () => _push(context, const ProfileAnalyticsDashboardScreen()),
            ),
          ],
        ),
      ];

  Widget _accountSection(BuildContext context) => _PillarSection(
        title: tr('Cuenta'),
        subtitle: tr('Ajustes y sesión'),
        tiles: [
          // "Cambiar experiencia" se quitó el 26/11/2026 (decisión de Pedro):
          // una cuenta, un rol. Cambiaba el tipo de cuenta en la base.
          _ToolTile(
            icon: CupertinoIcons.gear_solid,
            color: const Color(0xFF6B7280),
            title: tr('Configuración'),
            subtitle: tr('Privacidad, notificaciones y más'),
            onTap: () => _push(context, const SettingsScreen()),
          ),
          if (isAdmin)
            _ToolTile(
              icon: CupertinoIcons.shield_lefthalf_fill,
              color: const Color(0xFF6B7280),
              title: tr('Panel de administración'),
              subtitle: tr('Usuarios, ofertas, reportes y métricas'),
              onTap: () => _push(context, const AdminDashboardScreen()),
            ),
        ],
      );

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));
  }
}

// ── Sección de pilar ──────────────────────────────────────────────────────────
class _PillarSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> tiles;
  const _PillarSection({required this.title, required this.subtitle, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.textPrimary, letterSpacing: -0.3),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 13, color: context.textTertiary)),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: context.isDark ? NexTheme.darkSurface : CupertinoColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.isDark ? const Color(0xFF222222) : const Color(0xFFEDEFF2)),
          ),
          child: Column(
            children: [
              for (int i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1)
                  Divider(height: 0.5, thickness: 0.5, indent: 60, color: context.dividerColor),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Fila de herramienta ───────────────────────────────────────────────────────
class _ToolTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  const _ToolTile({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: context.textPrimary),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12.5, color: context.textTertiary),
                    ),
                  ],
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right, size: 15, color: context.textTertiary),
          ],
        ),
      ),
    );
  }
}

// ── Modo Confidencial: card con avatar difuminado + switch Normal/Confidential,
// para que el candidato active/desactive su propio perfil oculto. Vive en la
// pantalla principal de Perfil (no en un submenú) para que sea tan visible
// como en el mockup de referencia. ──
class ConfidentialModeCard extends StatefulWidget {
  final NexUser profile;
  const ConfidentialModeCard({super.key, required this.profile});

  @override
  State<ConfidentialModeCard> createState() => ConfidentialModeCardState();
}

class ConfidentialModeCardState extends State<ConfidentialModeCard> {
  late bool _isConfidential =
      widget.profile.accountType == 'confidencial' || widget.profile.accountType == 'stealth';
  bool _loading = false;

  // El switch cambia el modo al instante usando el nombre/titular que ya tiene
  // el perfil — no hace falta repetir un formulario, esa pantalla ("Tráiler
  // Confidencial") es el onboarding para cuentas NUEVAS tipo Candidato
  // Confidencial, no algo que un usuario existente deba volver a llenar.
  Future<void> _toggle(bool value) async {
    setState(() => _loading = true);
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        await setMyCandidatePrivacy(value);
      }
      if (mounted) setState(() => _isConfidential = value);
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'mis_herramientas_screen: setMyCandidatePrivacy',
        fatal: false,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hairline = context.dividerColor.withValues(alpha: 0.3);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: context.isDark ? NexTheme.darkCard : CupertinoColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline, width: 0.5),
        boxShadow: [
          BoxShadow(color: CupertinoColors.black.withValues(alpha: 0.07), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipOval(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: NexAvatar(user: widget.profile, size: 64),
            ),
          ),
          const SizedBox(height: 10),
          Text(widget.profile.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.textPrimary)),
          const SizedBox(height: 2),
          Text(
            widget.profile.headline.isNotEmpty ? widget.profile.headline : tr('Tu perfil'),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: context.textTertiary),
          ),
          const SizedBox(height: 14),
          Divider(height: 0.5, thickness: 0.5, color: hairline),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 30, height: 30,
                decoration: BoxDecoration(color: MployaTheme.brandAccent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                child: const Icon(CupertinoIcons.eye_slash_fill, color: MployaTheme.brandAccent, size: 15),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('Perfil confidencial (modo oculto)'),
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: context.textPrimary)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Toggle "Normal | Confidential" con labels a los costados, como el mockup.
          Center(
            child: _loading
                ? const CupertinoActivityIndicator(radius: 10)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('Normal'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: !_isConfidential ? FontWeight.w800 : FontWeight.w500,
                            color: !_isConfidential ? context.textPrimary : context.textTertiary,
                          )),
                      const SizedBox(width: 12),
                      CupertinoSwitch(value: _isConfidential, activeTrackColor: MployaTheme.brandAccent, onChanged: _toggle),
                      const SizedBox(width: 12),
                      Text(tr('Confidencial'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _isConfidential ? FontWeight.w800 : FontWeight.w500,
                            color: _isConfidential ? MployaTheme.brandAccent : context.textTertiary,
                          )),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          Divider(height: 0.5, thickness: 0.5, color: hairline),
          const SizedBox(height: 14),
          // Preview de qué se oculta: empresa/cargo actual tapado, para que se
          // entienda de un vistazo el efecto del modo confidencial.
          Row(
            children: [
              Text(tr('Empresa actual'), style: TextStyle(fontSize: 12, color: context.textTertiary)),
              const Spacer(),
              _isConfidential
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                        child: Text(
                          widget.profile.company?.isNotEmpty == true ? widget.profile.company! : 'Empresa S.A.',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.textPrimary),
                        ),
                      ),
                    )
                  : Text(
                      widget.profile.company?.isNotEmpty == true ? widget.profile.company! : '—',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.textPrimary),
                    ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _isConfidential
                ? tr('Tu identidad está oculta. Solo las empresas que te desbloqueen pueden verla.')
                : tr('Activá el modo oculto para aparecer solo ante empresas verificadas, sin revelar tu identidad.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.textTertiary, height: 1.4),
          ),
        ],
      ),
    );
  }
}

// ── Compu del candidato (muestra aprobada 26/11/2026) ────────────────────────

class _Herramienta {
  const _Herramienta(this.emoji, this.titulo, this.detalle, this.onTap,
      {this.ia = false});
  final String emoji;
  final String titulo;
  final String detalle;
  final VoidCallback onTap;
  final bool ia;
}

class _Grupo {
  const _Grupo(this.titulo, this.bajada, this.fondo, this.tinta, this.items);
  final String titulo;
  final String bajada;
  final Color fondo;
  final Color tinta;
  final List<_Herramienta> items;
}

class _HerramientasDesk extends StatefulWidget {
  const _HerramientasDesk({
    required this.profile,
    required this.isAdmin,
    this.movil = false,
  });
  final NexUser profile;
  final bool isAdmin;
  final bool movil;

  @override
  State<_HerramientasDesk> createState() => _HerramientasDeskState();
}

class _HerramientasDeskState extends State<_HerramientasDesk> {
  final _buscador = TextEditingController();
  String _q = '';
  late bool _confidencial = widget.profile.accountType == 'confidencial' ||
      widget.profile.accountType == 'stealth';
  bool _cambiandoModo = false;

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  void _ir(Widget w) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => w));

  Future<void> _modo(bool confidencial) async {
    if (confidencial == _confidencial || _cambiandoModo) return;
    setState(() => _cambiandoModo = true);
    try {
      await setMyCandidatePrivacy(confidencial);
      if (mounted) setState(() => _confidencial = confidencial);
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st,
          reason: 'mis_herramientas_screen: modo compu', fatal: false);
    } finally {
      if (mounted) setState(() => _cambiandoModo = false);
    }
  }

  List<_Grupo> get _grupos {
    final p = widget.profile;
    return [
      _Grupo(tr('Mostrate'), tr('Tu carta de presentación'),
          const Color(0xFFFFF4D6), const Color(0xFF7A4B00), [
        _Herramienta('🎥', tr('Actualizar mi video'),
            tr('Grabá o reemplazá tu video de 1 minuto'),
            () => _ir(const OnboardingPitchScreen(isCompany: false))),
        _Herramienta('📄', tr('CV con IA'), tr('Un CV de respaldo automático'),
            () => _ir(const ResumeBuilderScreen()),
            ia: true),
      ]),
      _Grupo(tr('Que te descubran'), tr('Aparecé ante más empresas'),
          const Color(0xFFE8F0FF), MpTokens.primary, [
        _Herramienta('🚀', tr('Impulsar mi perfil'),
            tr('Aparecé primero en el feed'),
            () => _ir(const BoostProfileScreen(isCompany: false))),
        _Herramienta('👀', tr('Quién vio mi perfil'),
            tr('Empresas que te miraron'),
            () => _ir(const ProfileViewersScreen())),
        _Herramienta('📊', tr('Estadísticas'), tr('Vistas y alcance de tu perfil'),
            () => _ir(const ProfileAnalyticsDashboardScreen())),
        _Herramienta('🔖', tr('Guardados'),
            tr('Empresas y ofertas que marcaste'),
            () => _ir(const SavedProfilesScreen())),
      ]),
      _Grupo(tr('Preparate y crecé'), tr('Llegá listo a la entrevista'),
          const Color(0xFFDDF6EA), const Color(0xFF0F7A4F), [
        _Herramienta('✅', tr('Validá tus habilidades'),
            tr('Certificalas con IA'), () => _ir(const SkillAssessmentScreen()),
            ia: true),
        _Herramienta('🎤', tr('Practicá entrevistas'),
            tr('Simulá una entrevista con IA'),
            () => _ir(InterviewPrepScreen(
                  jobTitle: p.headline,
                  candidateSkills: p.skills,
                )),
            ia: true),
        _Herramienta('🏆', tr('Desafío de video'),
            tr('Mejorá tu video con desafíos'),
            () => _ir(const PitchChallengeScreen())),
      ]),
      _Grupo(tr('Conectá'), tr('Hacé crecer tu red'), const Color(0xFFEDE7FF),
          const Color(0xFF5B21B6), [
        _Herramienta('🤝', tr('Invitá y sumá contactos'),
            tr('Compartí Mploya con tu red'), () => _ir(const ReferralScreen())),
      ]),
    ];
  }

  static String _plano(String s) {
    const de = 'áéíóúüñ';
    const a = 'aeiouun';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = de.indexOf(ch);
      b.write(i >= 0 ? a[i] : ch);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final q = _plano(_q.trim());
    final grupos = _grupos
        .map((g) => _Grupo(
              g.titulo,
              g.bajada,
              g.fondo,
              g.tinta,
              q.isEmpty
                  ? g.items
                  : g.items
                      .where((h) =>
                          _plano('${h.titulo} ${h.detalle} ${g.titulo}')
                              .contains(q))
                      .toList(),
            ))
        .where((g) => g.items.isNotEmpty)
        .toList();

    if (widget.movil) return _movil(grupos);

    return CandPaginaCompu(
      titulo: tr('Mis herramientas'),
      anchoMax: 1304,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hero(),
          const SizedBox(height: 20),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 7, child: _tarjetaModo()),
                const SizedBox(width: 20),
                Expanded(flex: 4, child: _tarjetaBoost()),
              ],
            ),
          ),
          const SizedBox(height: 36),
          Text(
            q.isEmpty ? tr('Por lo que necesitás') : tr('Lo que encontramos'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 32,
              letterSpacing: -0.6,
              color: cpInk,
            ),
          ),
          const SizedBox(height: 16),
          if (grupos.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: cpTarjeta(),
              child: Text(
                tr('No encontramos herramientas con "{1}". Probá con otra palabra.',
                    {'1': _q.trim()}),
                style: const TextStyle(fontSize: 15, color: cpTexto2),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < grupos.length; i++) ...[
                  if (i > 0) const SizedBox(width: 18),
                  Expanded(child: _grupo(grupos[i])),
                ],
                for (var i = grupos.length; i < 4; i++) ...[
                  const SizedBox(width: 18),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          const SizedBox(height: 28),
          _cuenta(),
        ],
      ),
    );
  }

  // ── Celular (boceto 41, aprobado 26/11/2026) ──────────────────────────

  Widget _movil(List<_Grupo> grupos) {
    final abajo = MpBottomNav.totalHeight(context) + 16;
    return CupertinoPageScaffold(
      backgroundColor: MpTokens.lightBg,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            18, MediaQuery.paddingOf(context).top + 8, 18, abajo),
        children: [
          Text(
            tr('Herramientas'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 34,
              height: 1.05,
              letterSpacing: -0.6,
              color: cpInk,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: cpInk, width: 1.5),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.search,
                    size: 16, color: MpTokens.lightTextTertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoTextField(
                    controller: _buscador,
                    placeholder: tr('¿Qué querés hacer?'),
                    placeholderStyle: const TextStyle(
                        fontSize: 14.5, color: MpTokens.lightTextTertiary),
                    style: const TextStyle(fontSize: 14.5, color: cpInk),
                    decoration: null,
                    padding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                if (_q.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _buscador.clear();
                      setState(() => _q = '');
                    },
                    child: const Icon(CupertinoIcons.clear_circled_solid,
                        size: 18, color: MpTokens.lightTextTertiary),
                  ),
              ],
            ),
          ),
          if (_q.trim().isEmpty) ...[
            const SizedBox(height: 14),
            _modoMovil(),
            const SizedBox(height: 14),
            _boostMovil(),
          ],
          const SizedBox(height: 14),
          if (grupos.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: cpTarjeta(),
              child: Text(
                tr('No encontramos herramientas con "{1}". Probá con otra palabra.',
                    {'1': _q.trim()}),
                style: const TextStyle(fontSize: 14, color: cpTexto2),
              ),
            )
          else
            for (final g in grupos)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _grupo(g),
              ),
          const SizedBox(height: 4),
          _cuentaMovil(),
        ],
      ),
    );
  }

  Widget _modoMovil() {
    Widget seg(String t, bool valor) {
      final on = _confidencial == valor;
      return Expanded(
        child: GestureDetector(
          onTap: _cambiandoModo ? null : () => _modo(valor),
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? cpInk : null,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              t,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: on ? const Color(0xFFFFFFFF) : cpTexto2,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cpTarjeta(poster: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              cpIcono('🕶️', fondo: const Color(0xFFEDE7FF), tam: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Modo de tu perfil'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: cpInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _confidencial
                          ? tr('Tu identidad queda oculta para las empresas.')
                          : tr('Las empresas ven tu nombre y foto.'),
                      style: const TextStyle(
                          fontSize: 12.5, height: 1.35, color: cpTexto2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _cambiandoModo
              ? const SizedBox(
                  height: 46, child: Center(child: CupertinoActivityIndicator()))
              : Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F5F7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      seg(tr('Normal'), false),
                      seg(tr('Confidencial'), true),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _boostMovil() => GestureDetector(
        onTap: () => _ir(const BoostProfileScreen(isCompany: false)),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: cpTarjeta(poster: true, color: cpAmarillo),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🚀 ${tr('Boost tu perfil')}',
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 22,
                        color: cpInk,
                      ),
                    ),
                    Text(
                      tr('Aparecé primero ante las empresas.'),
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF3A2A00)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              cpPildora('${tr('Ver')} →',
                  () => _ir(const BoostProfileScreen(isCompany: false)),
                  lleno: true, alto: 38),
            ],
          ),
        ),
      );

  Widget _cuentaMovil() => GestureDetector(
        onTap: () => _ir(const SettingsScreen()),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: cpTarjeta(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text('⚙️', style: TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Configuración'),
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                        Text(
                          tr('Privacidad, notificaciones, idioma y cerrar sesión'),
                          style: const TextStyle(fontSize: 12.5, color: cpTexto2),
                        ),
                      ],
                    ),
                  ),
                  const Icon(CupertinoIcons.chevron_right,
                      size: 15, color: Color(0xFF9AA1AD)),
                ],
              ),
              if (widget.isAdmin) ...[
                const SizedBox(height: 12),
                cpPildora(tr('Panel de administración'),
                    () => _ir(const AdminDashboardScreen()),
                    alto: 40),
              ],
            ],
          ),
        ),
      );

  Widget _hero() {
    Widget carta(Color c, String emoji, double angulo) => Transform.rotate(
          angle: angulo,
          child: Container(
            width: 150,
            height: 200,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 46)),
          ),
        );

    return Container(
      height: 226,
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
              right: 170, top: 22, child: carta(cpAmarillo, '🎥', -0.12)),
          Positioned(right: 30, top: 40, child: carta(cpVerde, '✨', 0.08)),
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 34, 40, 34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Mis herramientas'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 48,
                    height: 1,
                    letterSpacing: -1,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr('Todo lo que usás para mostrarte y crecer, en un solo lugar.'),
                  style: const TextStyle(
                      fontSize: 17, color: Color(0xE6FFFFFF)),
                ),
                const Spacer(),
                Container(
                  width: 700,
                  height: 56,
                  padding: const EdgeInsets.fromLTRB(20, 0, 6, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: cpInk, width: 1.5),
                    boxShadow: const [
                      BoxShadow(color: Color(0xFF0A3A9A), offset: Offset(0, 5)),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.search,
                          size: 18, color: MpTokens.lightTextTertiary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _buscador,
                          placeholder: tr('¿Qué querés hacer? Ej.: "practicar una entrevista"'),
                          placeholderStyle: const TextStyle(
                              fontSize: 16, color: MpTokens.lightTextTertiary),
                          style: const TextStyle(fontSize: 16, color: cpInk),
                          decoration: null,
                          padding: EdgeInsets.zero,
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                      if (_q.isNotEmpty)
                        cpClic(
                          onTap: () {
                            _buscador.clear();
                            setState(() => _q = '');
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: cpInk,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(CupertinoIcons.xmark,
                                size: 16, color: Color(0xFFFFFFFF)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaModo() {
    Widget seg(String t, bool valor) {
      final on = _confidencial == valor;
      return cpClic(
        onTap: _cambiandoModo ? null : () => _modo(valor),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: on ? cpInk : null,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            t,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: on ? const Color(0xFFFFFFFF) : cpTexto2,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: cpTarjeta(poster: true),
      child: Row(
        children: [
          cpIcono('🕶️', fondo: const Color(0xFFEDE7FF), tam: 56),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  tr('Modo de tu perfil'),
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 26,
                    color: cpInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _confidencial
                      ? tr('Confidencial: tu identidad queda oculta y solo te ven las empresas que te desbloquean.')
                      : tr('Normal: las empresas ven tu nombre y tu foto. Pasá a Confidencial si hoy trabajás en otro lado.'),
                  style: const TextStyle(
                      fontSize: 14, height: 1.45, color: cpTexto2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          _cambiandoModo
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: CupertinoActivityIndicator(),
                )
              : Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F5F7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      seg(tr('Normal'), false),
                      seg(tr('Confidencial'), true),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _tarjetaBoost() => Container(
        padding: const EdgeInsets.all(22),
        decoration: cpTarjeta(poster: true, color: cpAmarillo),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '🚀 ${tr('Boost tu perfil')}',
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 26,
                      color: cpInk,
                    ),
                  ),
                  Text(
                    tr('Aparecé primero ante las empresas.'),
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF3A2A00)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            cpPildora('${tr('Ver Boost')} →',
                () => _ir(const BoostProfileScreen(isCompany: false)),
                lleno: true),
          ],
        ),
      );

  Widget _grupo(_Grupo g) => Container(
        decoration: cpTarjeta(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: g.fondo,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.titulo,
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 26,
                      color: cpInk,
                    ),
                  ),
                  Text(
                    g.bajada,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: g.tinta,
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < g.items.length; i++)
              cpClic(
                onTap: g.items[i].onTap,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : const Border(
                            top: BorderSide(color: Color(0xFFEDEEF1))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: g.fondo,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(g.items[i].emoji,
                            style: const TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    g.items[i].titulo,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: cpInk,
                                    ),
                                  ),
                                ),
                                if (g.items[i].ia) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: cpInk,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'IA',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFFFFFFF),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              g.items[i].detalle,
                              style: const TextStyle(
                                  fontSize: 13, color: cpTexto2),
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

  Widget _cuenta() => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 16, 16),
        decoration: cpTarjeta(),
        child: Row(
          children: [
            Text(
              '⚙️ ${tr('Cuenta')}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cpInk,
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Text(
                tr('Privacidad, notificaciones, idioma y cerrar sesión'),
                style: const TextStyle(fontSize: 14, color: cpTexto2),
              ),
            ),
            if (widget.isAdmin) ...[
              cpPildora(tr('Panel de administración'),
                  () => _ir(const AdminDashboardScreen()),
                  alto: 44),
              const SizedBox(width: 10),
            ],
            cpPildora('${tr('Configuración')} →',
                () => _ir(const SettingsScreen()),
                alto: 44),
          ],
        ),
      );
}
