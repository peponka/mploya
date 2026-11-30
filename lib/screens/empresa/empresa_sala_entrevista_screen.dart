import '../../services/sala_video.dart';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/models.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../videollamada_screen.dart';
import '../chat_inmail_screen.dart';
import 'empresa_candidato_perfil_screen.dart';
import 'empresa_entrevistas_data.dart';
import '../../services/my_profile_service.dart';
import '../../widgets/empresa/agendar_entrevista_sheet.dart';
import '../../l10n/tr.dart';

/// Link determinista de la sala de una entrevista.
///
/// Se deriva del id de la entrevista, que las dos partes conocen: así la
/// empresa y el candidato llegan a la MISMA sala sin necesidad de un servicio
/// de reuniones aparte. Es el mismo dominio que ya usa el fallback web de
/// [VideollamadaScreen].
String salaDeEntrevista(String interviewId) => linkDeSala(nuevaSala());

/// Guarda el link de la sala en `scheduled_interviews.meeting_url`.
///
/// Sin esto la sala existiría sólo del lado de la empresa: al persistirlo, el
/// candidato ve el mismo link en su propia agenda.
Future<bool> guardarSala(String interviewId, String url) async {
  try {
    await Supabase.instance.client
        .from('scheduled_interviews')
        .update({'meeting_url': url}).eq('id', interviewId);
    return true;
  } catch (e) {
    debugPrint('sala entrevista · update meeting_url: $e');
    return false;
  }
}

/// Sala de entrevista de la Empresa.
///
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 11/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// DERIVACIÓN CONTROLADA de `entrevistas video.png` (Pantalla de entrevista en
/// curso), con `entrevistas nuevas.png` y `agenda inteligente.png` de apoyo
/// para el encabezado y los estados.
///
/// LO QUE SÍ ES REAL. La videollamada existe en el proyecto y se reutiliza tal
/// cual: [VideollamadaScreen] pide su token a la Edge Function `agora-token` y en
/// web embebe Jitsi. Esta pantalla no reimplementa nada de eso: prepara la
/// entrevista y entra.
///
/// LO QUE SE OMITE, y por qué. El PNG muestra, encima del video: "IA Score en
/// vivo 88", una barra de transcripción en tiempo real, notas privadas
/// colaborativas, grabación y cinco competencias puntuadas sobre 100. Nada de
/// eso existe: no hay transcripción en vivo, ni scoring durante la llamada, ni
/// tabla de notas. Dibujar esos controles sería prometer funciones inexistentes
/// sobre una llamada que sí funciona, que es la peor mezcla posible.
class EmpresaSalaEntrevistaScreen extends StatefulWidget {
  final EntrevistaEmpresa entrevista;

  /// Nombre con el que entra la empresa a la sala.
  final String nombreEmpresa;

  /// Sólo para los golden tests: evita tocar la red al montar.
  final bool previewMode;

  const EmpresaSalaEntrevistaScreen({
    super.key,
    required this.entrevista,
    this.nombreEmpresa = 'Empresa',
    this.previewMode = false,
  });

  @override
  State<EmpresaSalaEntrevistaScreen> createState() =>
      _EmpresaSalaEntrevistaScreenState();
}

class _EmpresaSalaEntrevistaScreenState
    extends State<EmpresaSalaEntrevistaScreen> {
  late String? _meetingUrl = widget.entrevista.meetingUrl;
  bool _creando = false;
  String? _aviso;

  static const _meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  EntrevistaEmpresa get _e => widget.entrevista;

  bool get _esAgenda => _e.fuente == FuenteEntrevista.agenda;

  String get _cuando {
    final c = _e.cuando;
    if (c == null) return tr('Sin fecha agendada');
    final h = c.hour.toString().padLeft(2, '0');
    final m = c.minute.toString().padLeft(2, '0');
    return '${trDayMonth(c.day, _meses[c.month - 1])} · $h:$m';
  }

  /// Minutos hasta el inicio. Negativo si ya empezó. Null sin fecha.
  int? get _minutosPara {
    final c = _e.cuando;
    if (c == null) return null;
    return c.difference(DateTime.now()).inMinutes;
  }

  String get _estadoLegible => switch (_e.estado.toLowerCase()) {
        'confirmed' => tr('Confirmada'),
        'pending' => tr('Esperando respuesta'),
        'reschedule_requested' => tr('Pidió otro horario'),
        'cancelled' => tr('Cancelada'),
        'completed' => tr('Completada'),
        'in_progress' => tr('En curso'),
        _ => _e.estado,
      };

  MpStatus get _estadoChip => switch (_e.estado.toLowerCase()) {
        'confirmed' => MpStatus.active,
        'reschedule_requested' => MpStatus.paused,
        'completed' => MpStatus.finished,
        'cancelled' => MpStatus.danger,
        'in_progress' => MpStatus.info,
        _ => MpStatus.neutral,
      };

  Future<void> _crearSala() async {
    if (_creando || widget.previewMode) return;
    setState(() {
      _creando = true;
      _aviso = null;
    });

    final url = salaDeEntrevista(_e.id);
    final ok = await guardarSala(_e.id, url);
    if (!mounted) return;

    setState(() {
      _creando = false;
      if (ok) {
        _meetingUrl = url;
        _aviso = tr('Sala creada. El candidato ya la ve en su agenda.');
      } else {
        _aviso = tr('No pudimos guardar la sala. Probá de nuevo en un momento.');
      }
    });
  }

  Future<void> _entrar() async {
    if (widget.previewMode) return;
    // La MISMA sala del link que recibió el candidato. Antes se armaba otra
    // con el id de la entrevista y cada uno entraba a una sala distinta.
    final sala = salaDeLink(_meetingUrl) ?? 'mploya-entrevista-${_e.id}';
    var nombre = widget.nombreEmpresa;
    if (nombre == 'Empresa') {
      try {
        final p = await loadMyProfile();
        final n = (p?['company'] ?? p?['name'] ?? '').toString().trim();
        if (n.isNotEmpty) nombre = n;
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => VideollamadaScreen(
          channelName: sala,
          displayName: nombre,
          otherName: _e.candidato,
          // Solo las salas nuevas (?sala=…) admiten invitados por link.
          linkInvitado: (_meetingUrl ?? '').contains('?sala=') ? _meetingUrl : null,
        ),
      ),
    );
  }

  Future<void> _abrirEnNavegador() async {
    final url = _meetingUrl;
    if (url == null || widget.previewMode) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light, // bocetos de celular: clara
      child: Builder(
        builder: (context) => CupertinoPageScaffold(
          backgroundColor: MpTokens.lightBg,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MpTokens.screenPadding,
                    MpTokens.space8,
                    MpTokens.screenPadding,
                    0,
                  ),
                  child: MpHeader(
                    title: tr('Sala de entrevista'),
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          MpTokens.screenPadding,
                          MpTokens.space16,
                          MpTokens.screenPadding,
                          MpTokens.space24,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate(_cuerpo(context)),
                        ),
                      ),
                    ],
                  ),
                ),
                _barraAcciones(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _cuerpo(BuildContext context) {
    return [
      _fichaCandidato(context),
      const SizedBox(height: MpTokens.space16),
      _cuandoYEstado(context),
      if (_esAgenda && _e.notaCandidato != null) ...[
        const SizedBox(height: MpTokens.space16),
        MpBanner(
          icon: CupertinoIcons.chat_bubble_text,
          color: MpTokens.premium,
          title: _e.estado == 'cancelled'
              ? tr('Mensaje del candidato')
              : tr('El candidato pidió otro horario'),
          message: '"${_e.notaCandidato!}"',
        ),
      ],
      if (_aviso != null) ...[
        const SizedBox(height: MpTokens.space16),
        _bannerAviso(),
      ],
      const SizedBox(height: MpTokens.space16),
      _sala(context),
      const SizedBox(height: MpTokens.space24),
      _antesDeEmpezar(context),
      if (_esAgenda && !_e.cancelada && !widget.previewMode) ...[
        const SizedBox(height: MpTokens.space16),
        _cambiarOCancelar(context),
      ],
    ];
  }

  /// Cambiar día u hora, o cancelar (063). Cada cambio le avisa al candidato.
  Widget _cambiarOCancelar(BuildContext context) {
    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MpListRow(
            leading: const MpIconTile(
              icon: CupertinoIcons.calendar,
              color: MpTokens.premium,
              size: 38,
            ),
            title: tr('Cambiar día u hora'),
            subtitle: tr('Le avisamos y le pedimos que confirme otra vez.'),
            onTap: _e.candidatoId == null
                ? null
                : () async {
                    final ok = await mostrarCambiarHorario(
                      context,
                      entrevistaId: _e.id,
                      candidatoId: _e.candidatoId!,
                      nombreCandidato: _e.candidato,
                      actual: _e.cuando,
                      duracion: _e.duracionMinutos,
                    );
                    if (ok && context.mounted) Navigator.of(context).pop(true);
                  },
          ),
          MpListRow(
            leading: const MpIconTile(
              icon: CupertinoIcons.xmark_circle,
              color: MpTokens.danger,
              size: 38,
            ),
            title: tr('Cancelar entrevista'),
            subtitle: tr('Le avisamos al candidato.'),
            onTap: () => _cancelar(context),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelar(BuildContext context) async {
    final seguro = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('¿Cancelar la entrevista?')),
        content: Text(tr('Le avisamos a {1}.', {'1': _e.candidato})),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('No')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Cancelar entrevista')),
          ),
        ],
      ),
    );
    if (seguro != true) return;
    try {
      await Supabase.instance.client
          .from('scheduled_interviews')
          .update({'status': 'cancelled'}).eq('id', _e.id);
      if (_e.candidatoId != null) {
        avisarPush(_e.candidatoId!, tr('Se canceló tu entrevista'),
            tr('Abrí Mploya para ver el detalle.'));
      }
      if (context.mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('cancelar entrevista: $e');
      if (mounted) {
        setState(() => _aviso = tr('No pudimos cancelar la entrevista. Probá de nuevo.'));
      }
    }
  }

  Widget _fichaCandidato(BuildContext context) {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusXL,
      onTap: _e.candidatoId == null || widget.previewMode
          ? null
          : () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => EmpresaCandidatoPerfilScreen(
                    candidatoId: _e.candidatoId!,
                  ),
                ),
              ),
      child: Row(
        children: [
          MpAvatar(
            name: _e.candidato,
            size: 58,
            image: _e.candidatoAvatar == null
                ? null
                : NetworkImage(_e.candidatoAvatar!),
          ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _e.candidato,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MpTokens.h2.copyWith(color: s.text, fontSize: 18),
                ),
                if (_e.candidatoHeadline != null)
                  Text(
                    _e.candidatoHeadline!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.caption.copyWith(color: s.textSecondary),
                  ),
                if (_e.vacante != null) ...[
                  const SizedBox(height: MpTokens.space8),
                  MpTypeChip(
                    label: _e.vacante!,
                    color: MpTokens.primary,
                    icon: CupertinoIcons.briefcase,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cuandoYEstado(BuildContext context) {
    final s = context.mp;
    final minutos = _minutosPara;

    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MpIconTile(
                icon: CupertinoIcons.calendar,
                color: MpTokens.catBlue,
                size: 42,
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _cuando,
                      style: MpTokens.label.copyWith(color: s.text),
                    ),
                    if (_e.duracionMinutos != null)
                      Text(
                        tr('{1} minutos', {'1': _e.duracionMinutos}),
                        style: MpTokens.micro.copyWith(
                          color: s.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              MpStatusBadge(label: _estadoLegible, status: _estadoChip),
            ],
          ),
          // La cuenta regresiva sale de la hora agendada, no de un temporizador
          // inventado: si no hay fecha, no se muestra.
          if (minutos != null && !_e.cancelada) ...[
            const SizedBox(height: MpTokens.space12),
            Container(height: 1, color: s.border),
            const SizedBox(height: MpTokens.space12),
            Text(
              minutos > 60
                  ? tr('Empieza en {1} h {2} min', {'1': (minutos / 60).floor(), '2': minutos % 60})
                  : minutos > 0
                      ? tr('Empieza en {1} min', {'1': minutos})
                      : minutos > -120
                          ? tr('Ya debería haber empezado')
                          : tr('Esta entrevista ya pasó'),
              style: MpTokens.caption.copyWith(color: s.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bannerAviso() {
    final esError = _aviso!.startsWith('No pudimos');

    return MpBanner(
      icon: esError
          ? CupertinoIcons.exclamationmark_triangle
          : CupertinoIcons.checkmark_circle,
      title: esError ? tr('No se pudo') : tr('Listo'),
      message: _aviso!,
      color: esError ? MpTokens.danger : MpTokens.success,
      onDismiss: () => setState(() => _aviso = null),
    );
  }

  Widget _sala(BuildContext context) {
    final s = context.mp;

    if (!_esAgenda) {
      // Las entrevistas con IA son asíncronas: el candidato graba cuando puede.
      // No hay sala en vivo a la que entrar.
      return MpCard(
        radius: MpTokens.radiusXL,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Entrevista con IA'),
              style: MpTokens.title.copyWith(color: s.text),
            ),
            const SizedBox(height: MpTokens.space4),
            Text(
              tr('Es asíncrona: el candidato graba sus respuestas cuando puede. No hay una sala en vivo para esta entrevista.'),
              style: MpTokens.body.copyWith(
                color: s.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MpIconTile(
                icon: CupertinoIcons.videocam_fill,
                color: _meetingUrl == null
                    ? MpTokens.premium
                    : MpTokens.success,
                size: 42,
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _meetingUrl == null ? tr('Todavía sin sala') : tr('Sala lista'),
                      style: MpTokens.title.copyWith(
                        color: s.text,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      _meetingUrl == null
                          ? tr('Creá la sala y el candidato la va a ver en su agenda.')
                          : tr('Con este link tus compañeros entran a la entrevista sin crear cuenta.'),
                      style: MpTokens.micro.copyWith(color: s.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_meetingUrl != null) ...[
            const SizedBox(height: MpTokens.space12),
            Container(
              padding: const EdgeInsets.all(MpTokens.space12),
              decoration: BoxDecoration(
                color: s.fill,
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _meetingUrl!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.micro.copyWith(color: s.textSecondary),
                    ),
                  ),
                  const SizedBox(width: MpTokens.space8),
                  GestureDetector(
                    onTap: _abrirEnNavegador,
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      CupertinoIcons.arrow_up_right_square,
                      size: 17,
                      color: s.accent,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: MpTokens.space12),
            MpButton(
              label: tr('Crear sala'),
              icon: CupertinoIcons.add_circled,
              variant: MpButtonVariant.outline,
              expand: true,
              loading: _creando,
              onPressed: _crearSala,
            ),
          ],
        ],
      ),
    );
  }

  /// Lo único que se puede afirmar antes de una entrevista: qué hay disponible
  /// del candidato. Nada de puntajes ni predicciones.
  Widget _antesDeEmpezar(BuildContext context) {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Antes de empezar'),
            style: MpTokens.title.copyWith(color: s.text),
          ),
          const SizedBox(height: MpTokens.space12),
          MpListRow(
            leading: const MpIconTile(
              icon: CupertinoIcons.person,
              color: MpTokens.primary,
              size: 38,
            ),
            title: tr('Ver el perfil del candidato'),
            subtitle: tr('Habilidades, experiencia y postulación.'),
            onTap: _e.candidatoId == null || widget.previewMode
                ? null
                : () => Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => EmpresaCandidatoPerfilScreen(
                          candidatoId: _e.candidatoId!,
                        ),
                      ),
                    ),
          ),
          MpListRow(
            leading: const MpIconTile(
              icon: CupertinoIcons.chat_bubble,
              color: MpTokens.catBlue,
              size: 38,
            ),
            title: tr('Escribirle'),
            subtitle: tr('Confirmá o reprogramá por mensaje.'),
            onTap: _e.candidatoId == null || widget.previewMode
                ? null
                : () => Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => ChatInmailScreen(
                          targetUser: NexUser.fromJson({
                            'id': _e.candidatoId,
                            'name': _e.candidato,
                            'headline': _e.candidatoHeadline ?? '',
                            'avatar_url': _e.candidatoAvatar,
                            'tags': const <String>[],
                          }),
                        ),
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  Widget _barraAcciones(BuildContext context) {
    final s = context.mp;
    final puedeEntrar = _esAgenda && !_e.cancelada;

    return Container(
      padding: EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MediaQuery.of(context).padding.bottom + MpTokens.space12,
      ),
      decoration: BoxDecoration(
        color: s.card,
        border: Border(top: BorderSide(color: s.border)),
      ),
      child: puedeEntrar
          ? MpButton(
              label: tr('Entrar a la sala'),
              icon: CupertinoIcons.videocam_fill,
              size: MpButtonSize.large,
              expand: true,
              onPressed: _entrar,
            )
          : Text(
              _e.cancelada
                  ? tr('Esta entrevista está cancelada.')
                  : tr('Esta entrevista no tiene sala en vivo.'),
              textAlign: TextAlign.center,
              style: MpTokens.caption.copyWith(color: s.textSecondary),
            ),
    );
  }
}

