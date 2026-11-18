import 'package:flutter/cupertino.dart';

import '../../widgets/ds/mploya_ds.dart';
import '../jobs_screen.dart';
import '../messaging_screen.dart';
import '../saved_profiles_screen.dart';
import 'headhunter_interviews_screen.dart';
import 'headhunter_publish_job_screen.dart';
import 'headhunter_talent_pool_screen.dart';
import '../../l10n/tr.dart';

/// Herramientas de Headhunter.
///
/// Migrada al sistema de diseño (18/8/2026), 10ª y última pantalla de
/// este rediseño — mismo patrón de `headhunter_dashboard_screen.dart`.
///
/// SIN mockup dedicado (accesos directos genéricos, sin composición
/// propia en FINAL_SCREENS). Patrón:
///
///   · Accesos rápidos (2 arriba) → [MpCard] + [MpIconTile] + label,
///     reemplazando el `Container` a mano.
///   · Grupos de herramientas → [MpRowGroup] de [MpListRow] (`leading`:
///     [MpIconTile], `subtitle`, chevron por defecto).
///   · Aviso de alcance ("IA, clientes, evaluaciones y plantillas...")
///     sin cambios de fondo, solo tokenizado.
class HeadhunterToolsScreen extends StatelessWidget {
  const HeadhunterToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: Builder(
        builder: (context) {
          final s = context.mp;
          return CupertinoPageScaffold(
            backgroundColor: s.bg,
            navigationBar: CupertinoNavigationBar(
              middle: Text(tr('Mis herramientas')),
              backgroundColor: s.card,
              border: null,
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space20,
                  MpTokens.screenPadding,
                  MpTokens.space40,
                ),
                children: [
                  Text(tr('Gestioná tu reclutamiento'), style: MpTokens.h1.copyWith(color: s.text)),
                  const SizedBox(height: MpTokens.space4),
                  Text(
                    tr('Accesos directos a las funciones de tu cuenta'),
                    style: MpTokens.body.copyWith(color: s.textSecondary),
                  ),
                  const SizedBox(height: MpTokens.space24),
                  Row(
                    children: [
                      Expanded(
                        child: _quick(
                          context,
                          CupertinoIcons.calendar,
                          tr('Entrevistas'),
                          MpTokens.catOrange,
                          const HeadhunterInterviewsScreen(),
                        ),
                      ),
                      const SizedBox(width: MpTokens.space12),
                      Expanded(
                        child: _quick(
                          context,
                          CupertinoIcons.bookmark_fill,
                          tr('Guardados'),
                          MpTokens.success,
                          const SavedProfilesScreen(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space24),
                  MpSectionHeader(title: tr('Talento y búsquedas')),
                  const SizedBox(height: MpTokens.space12),
                  MpRowGroup(
                    rows: [
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.person_2_fill, color: MpTokens.primary),
                        title: tr('Talent Pool'),
                        subtitle: tr('Talento público disponible'),
                        onTap: () => _push(context, const HeadhunterTalentPoolScreen()),
                      ),
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.briefcase_fill, color: MpTokens.catBlue),
                        title: tr('Mis vacantes'),
                        subtitle: tr('Posiciones publicadas desde tu cuenta'),
                        onTap: () => _push(context, const JobsScreen()),
                      ),
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.add_circled_solid, color: MpTokens.catPurple),
                        title: tr('Publicar vacante'),
                        subtitle: tr('Creá un puesto nuevo'),
                        onTap: () => _push(context, const HeadhunterPublishJobScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space24),
                  MpSectionHeader(title: tr('Comunicación')),
                  const SizedBox(height: MpTokens.space12),
                  MpRowGroup(
                    rows: [
                      MpListRow(
                        leading: const MpIconTile(icon: CupertinoIcons.chat_bubble_2_fill, color: MpTokens.catGreen),
                        title: tr('Mensajes'),
                        subtitle: tr('Conversaciones activas'),
                        onTap: () => _push(context, const MessagingScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: MpTokens.space20),
                  Text(
                    tr('Más herramientas van a estar disponibles pronto.'),
                    textAlign: TextAlign.center,
                    style: MpTokens.caption.copyWith(color: s.textTertiary, height: 1.4),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _quick(BuildContext context, IconData icon, String label, Color color, Widget target) => MpCard(
    onTap: () => _push(context, target),
    padding: const EdgeInsets.all(MpTokens.space12),
    child: SizedBox(
      height: 88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MpIconTile(icon: icon, color: color, size: 36),
          const Spacer(),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MpTokens.bodyStrong.copyWith(color: context.mp.text),
          ),
        ],
      ),
    ),
  );

  void _push(BuildContext context, Widget target) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => target));
  }
}
