import '../../services/sala_video.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/tr.dart';
import '../ds/adaptive_sheet.dart';
import '../ds/mploya_ds.dart';

/// Agendar una entrevista por videollamada desde el pipeline (29/11/2026).
///
/// Guarda una fila en `scheduled_interviews` (migración 062) con fecha, hora,
/// duración y un link de Jitsi propio. La base le avisa al candidato con una
/// notificación (trigger `notify_scheduled_interview`). Si la postulación
/// estaba en Nuevo o Visto, pasa a Entrevista y el cambio queda en el
/// historial con la fecha agendada como nota.
///
/// Devuelve `true` si se agendó.
Future<bool> mostrarAgendarEntrevista(
  BuildContext context, {
  required String candidatoId,
  required String nombreCandidato,
  String? applicationId,
  String? jobId,
  String? estadoActual,
  String? entrevistaId,
  DateTime? inicial,
  int? duracionInicial,
}) async {
  final r = await showCupertinoModalPopup<bool>(
    context: context,
    builder: (_) => _AgendarSheet(
      candidatoId: candidatoId,
      nombreCandidato: nombreCandidato,
      applicationId: applicationId,
      jobId: jobId,
      estadoActual: estadoActual,
      entrevistaId: entrevistaId,
      inicial: inicial,
      duracionInicial: duracionInicial,
    ),
  );
  return r == true;
}

/// Cambiar día u hora de una entrevista ya agendada. Vuelve a quedar
/// pendiente de respuesta y el candidato recibe un aviso (trigger de la 063).
Future<bool> mostrarCambiarHorario(
  BuildContext context, {
  required String entrevistaId,
  required String candidatoId,
  required String nombreCandidato,
  DateTime? actual,
  int? duracion,
}) =>
    mostrarAgendarEntrevista(
      context,
      candidatoId: candidatoId,
      nombreCandidato: nombreCandidato,
      entrevistaId: entrevistaId,
      inicial: actual,
      duracionInicial: duracion,
    );

/// Push al celular, además del aviso en la app. Best-effort.
Future<void> avisarPush(String userId, String titulo, String cuerpo) async {
  try {
    await Supabase.instance.client.functions.invoke('send-fcm', body: {
      'target_user_id': userId,
      'title': titulo,
      'body': cuerpo,
      'data': {'type': 'interview'},
    });
  } catch (e) {
    debugPrint('push entrevista: $e');
  }
}

class _AgendarSheet extends StatefulWidget {
  const _AgendarSheet({
    required this.candidatoId,
    required this.nombreCandidato,
    this.applicationId,
    this.jobId,
    this.estadoActual,
    this.entrevistaId,
    this.inicial,
    this.duracionInicial,
  });

  final String? entrevistaId;
  final DateTime? inicial;
  final int? duracionInicial;
  final String candidatoId;
  final String nombreCandidato;
  final String? applicationId;
  final String? jobId;
  final String? estadoActual;

  @override
  State<_AgendarSheet> createState() => _AgendarSheetState();
}

class _AgendarSheetState extends State<_AgendarSheet> {
  bool get _editando => widget.entrevistaId != null;
  late DateTime _cuando =
      (widget.inicial != null && widget.inicial!.isAfter(DateTime.now()))
          ? widget.inicial!
          : _sugerida();
  late int _duracion = widget.duracionInicial ?? 30;
  final _nota = TextEditingController();
  bool _guardando = false;
  String? _error;

  /// Mañana a las 10:00: un punto de partida razonable.
  static DateTime _sugerida() {
    final m = DateTime.now().add(const Duration(days: 1));
    return DateTime(m.year, m.month, m.day, 10);
  }

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  String _dosDigitos(int n) => n.toString().padLeft(2, '0');

  String get _fechaLegible {
    const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
    final d = _cuando;
    return '${tr(dias[d.weekday - 1])} ${_dosDigitos(d.day)}/${_dosDigitos(d.month)} · '
        '${_dosDigitos(d.hour)}:${_dosDigitos(d.minute)}';
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    if (_cuando.isBefore(DateTime.now())) {
      setState(() => _error = tr('Elegí una fecha y hora que todavía no pasó.'));
      return;
    }

    setState(() {
      _guardando = true;
      _error = null;
    });

    final d = _cuando;
    final fecha = '${d.year}-${_dosDigitos(d.month)}-${_dosDigitos(d.day)}';
    final hora = '${_dosDigitos(d.hour)}:${_dosDigitos(d.minute)}:00';
    // Sala propia de Mploya (30/11/2026), con nombre al azar: el mismo link
    // sirve para invitar compañeros de la empresa.
    final sala = nuevaSala();
    final nota = _nota.text.trim();

    try {
      if (_editando) {
        await client.from('scheduled_interviews').update({
          'scheduled_date': fecha,
          'scheduled_time': hora,
          'scheduled_at': d.toUtc().toIso8601String(),
          'duration_minutes': _duracion,
          'status': 'pending',
          if (nota.isNotEmpty) 'notes': nota,
        }).eq('id', widget.entrevistaId!);
      } else {
        await client.from('scheduled_interviews').insert({
          'company_id': uid,
          'candidate_id': widget.candidatoId,
          if (widget.applicationId != null) 'application_id': widget.applicationId,
          if (widget.jobId != null) 'job_id': widget.jobId,
          'scheduled_date': fecha,
          'scheduled_time': hora,
          // Momento exacto (con zona horaria): lo usa el recordatorio.
          'scheduled_at': d.toUtc().toIso8601String(),
          'duration_minutes': _duracion,
          'meeting_url': linkDeSala(sala),
          // Queda esperando que el candidato confirme (063).
          'status': 'pending',
          if (nota.isNotEmpty) 'notes': nota,
        });
      }
      avisarPush(
        widget.candidatoId,
        _editando
            ? tr('Cambió el horario de tu entrevista')
            : tr('Te invitaron a una entrevista'),
        tr('Videollamada el {1}. Abrí Mploya para confirmar.', {'1': _fechaLegible}),
      );
    } catch (e) {
      debugPrint('agendar entrevista: $e');
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = tr('No pudimos agendar la entrevista. Probá de nuevo.');
      });
      return;
    }

    // Si todavía estaba en Nuevo o Visto, pasa a Entrevista. Best-effort: la
    // entrevista ya quedó agendada aunque esto falle.
    final estado = widget.estadoActual;
    if (!_editando &&
        widget.applicationId != null &&
        (estado == 'pending' || estado == 'viewed')) {
      try {
        await client.rpc('update_application_status', params: {
          'p_application_id': widget.applicationId,
          'p_status': 'interviewing',
          'p_notes': 'Entrevista agendada: $_fechaLegible',
        });
      } catch (e) {
        debugPrint('agendar entrevista · mover etapa: $e');
      }
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.of(context).size.width;
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancho > 640 ? 560 : ancho),
        child: MpSurface(
          style: MpSurfaceStyle.light,
          child: Builder(builder: (context) {
            final s = context.mp;
            return Container(
              decoration: BoxDecoration(
                color: s.bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(MpTokens.radiusXL),
                ),
              ),
              padding: EdgeInsets.only(
                left: MpTokens.screenPadding,
                right: MpTokens.screenPadding,
                top: MpTokens.space16,
                bottom: MediaQuery.of(context).viewInsets.bottom + MpTokens.space24,
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: s.fill,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: MpTokens.space16),
                      Text(
                        _editando
                            ? tr('Cambiar horario con {1}', {'1': widget.nombreCandidato})
                            : tr('Entrevista con {1}', {'1': widget.nombreCandidato}),
                        style: MpTokens.h2.copyWith(color: s.text),
                      ),
                      const SizedBox(height: MpTokens.space4),
                      Text(
                        _editando
                            ? tr('Le avisamos el nuevo horario y le pedimos que confirme otra vez.')
                            : tr('Es por videollamada dentro de Mploya. Le avisamos con la fecha y el link para entrar.'),
                        style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
                      ),
                      const SizedBox(height: MpTokens.space16),
                      MpFieldLabel(tr('Día y hora')),
                      const SizedBox(height: MpTokens.space8),
                      Container(
                        height: 180,
                        decoration: BoxDecoration(
                          color: s.card,
                          borderRadius: BorderRadius.circular(MpTokens.radiusMD),
                          border: Border.all(color: s.borderStrong),
                        ),
                        child: CupertinoDatePicker(
                          mode: CupertinoDatePickerMode.dateAndTime,
                          initialDateTime: _cuando,
                          minimumDate: DateTime.now()
                              .subtract(const Duration(minutes: 1)),
                          maximumDate: DateTime.now().add(const Duration(days: 120)),
                          minuteInterval: 15,
                          use24hFormat: true,
                          onDateTimeChanged: (v) => setState(() => _cuando = v),
                        ),
                      ),
                      const SizedBox(height: MpTokens.space8),
                      Text(
                        _fechaLegible,
                        style: MpTokens.label.copyWith(color: s.text, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: MpTokens.space16),
                      MpFieldLabel(tr('Duración')),
                      const SizedBox(height: MpTokens.space8),
                      Wrap(
                        spacing: MpTokens.space8,
                        children: [
                          for (final m in const [30, 45, 60])
                            GestureDetector(
                              onTap: () => setState(() => _duracion = m),
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: MpTokens.space16, vertical: 10),
                                decoration: BoxDecoration(
                                  color: m == _duracion
                                      ? s.tint(s.accent, alpha: 0.10)
                                      : s.card,
                                  borderRadius: BorderRadius.circular(MpTokens.radiusMD),
                                  border: Border.all(
                                    color: m == _duracion ? s.accent : s.borderStrong,
                                    width: m == _duracion ? 1.5 : 1,
                                  ),
                                ),
                                child: Text(
                                  tr('{1} min', {'1': '$m'}),
                                  style: MpTokens.label.copyWith(
                                    color: m == _duracion ? s.accent : s.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: MpTokens.space16),
                      MpFieldLabel(tr('Mensaje para el candidato'), helper: tr('Opcional')),
                      const SizedBox(height: MpTokens.space8),
                      MpTextField(
                        controller: _nota,
                        placeholder: tr('Ej: vamos a charlar sobre tu experiencia con Flutter'),
                        maxLines: 2,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: MpTokens.space12),
                        Text(
                          _error!,
                          style: MpTokens.caption.copyWith(color: MpTokens.danger),
                        ),
                      ],
                      const SizedBox(height: MpTokens.space20),
                      MpButton(
                        label: _guardando
                            ? tr('Guardando…')
                            : (_editando ? tr('Guardar nuevo horario') : tr('Agendar entrevista')),
                        expand: true,
                        onPressed: _guardando ? null : _guardar,
                      ),
                      const SizedBox(height: MpTokens.space8),
                      MpButton(
                        label: tr('Cancelar'),
                        expand: true,
                        variant: MpButtonVariant.ghost,
                        onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
