import '../services/my_profile_service.dart';
import '../services/sala_video.dart';
import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../screens/videollamada_screen.dart';
import 'ds/adaptive_sheet.dart';
import 'ds/mploya_ds.dart';
import 'empresa/agendar_entrevista_sheet.dart' show avisarPush;

/// Entrevista agendada vista por el candidato (migración 063): confirma,
/// pide otro horario, avisa que no puede ir o entra a la videollamada.
Future<void> mostrarEntrevistaCandidato(
  BuildContext context, {
  required String entrevistaId,
  required String nombreEmpresa,
  required String miNombre,
}) {
  return showCupertinoModalPopup<void>(
    context: context,
    builder: (_) => _EntrevistaSheet(
      entrevistaId: entrevistaId,
      nombreEmpresa: nombreEmpresa,
      miNombre: miNombre,
    ),
  );
}

class _EntrevistaSheet extends StatefulWidget {
  const _EntrevistaSheet({
    required this.entrevistaId,
    required this.nombreEmpresa,
    required this.miNombre,
  });

  final String entrevistaId;
  final String nombreEmpresa;
  final String miNombre;

  @override
  State<_EntrevistaSheet> createState() => _EntrevistaSheetState();
}

class _EntrevistaSheetState extends State<_EntrevistaSheet> {
  final _db = Supabase.instance.client;
  final _nota = TextEditingController();
  Map<String, dynamic>? _fila;
  bool _cargando = true;
  bool _guardando = false;
  String? _error;

  /// null = viendo; 'reschedule_requested' o 'cancelled' = escribiendo nota.
  String? _respondiendo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final f = await _db
          .from('scheduled_interviews')
          .select()
          .eq('id', widget.entrevistaId)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _fila = f;
        _cargando = false;
        if (f == null) _error = tr('No encontramos esta entrevista.');
      });
    } catch (e) {
      debugPrint('entrevista candidato: $e');
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = tr('No pudimos cargar la entrevista.');
      });
    }
  }

  DateTime? get _cuando {
    final f = _fila;
    if (f == null) return null;
    final at = DateTime.tryParse('${f['scheduled_at'] ?? ''}');
    if (at != null) return at.toLocal();
    return DateTime.tryParse('${f['scheduled_date']}T${f['scheduled_time']}');
  }

  String get _estado => (_fila?['status'] ?? 'pending').toString();

  String _fecha(DateTime d) {
    const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
    String dd(int n) => n.toString().padLeft(2, '0');
    return '${tr(dias[d.weekday - 1])} ${dd(d.day)}/${dd(d.month)} · ${dd(d.hour)}:${dd(d.minute)}';
  }

  Future<void> _responder(String estado) async {
    if (_guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final nota = _nota.text.trim();
    try {
      await _db.from('scheduled_interviews').update({
        'status': estado,
        'candidate_note': estado == 'confirmed' || nota.isEmpty ? null : nota,
      }).eq('id', widget.entrevistaId);
      final empresa = _fila?['company_id']?.toString();
      if (empresa != null) {
        avisarPush(
          empresa,
          switch (estado) {
            'confirmed' => tr('{1} confirmó la entrevista', {'1': widget.miNombre}),
            'reschedule_requested' => tr('{1} pidió otro horario', {'1': widget.miNombre}),
            _ => tr('{1} canceló la entrevista', {'1': widget.miNombre}),
          },
          nota.isEmpty ? tr('Abrí Mploya para ver el detalle.') : nota,
        );
      }
      _respondiendo = null;
      _nota.clear();
      await _cargar();
    } catch (e) {
      debugPrint('entrevista candidato · responder: $e');
      if (mounted) setState(() => _error = tr('No pudimos guardar tu respuesta. Probá de nuevo.'));
    }
    if (mounted) setState(() => _guardando = false);
  }

  Future<void> _entrar() async {
    final url = _fila?['meeting_url']?.toString() ?? '';
    final sala = salaDeLink(url) ?? '';
    if (sala.isEmpty) return;
    // Si el nombre todavía no estaba cargado, se busca acá: si no, en la
    // llamada aparecía "Candidato" en vez del nombre real.
    var nombre = widget.miNombre;
    if (nombre.isEmpty || nombre == tr('Candidato')) {
      try {
        final p = await loadMyProfile();
        final n = (p?['name'] ?? '').toString().trim();
        if (n.isNotEmpty) nombre = n;
      } catch (_) {}
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(
      CupertinoPageRoute(
        builder: (_) => VideollamadaScreen(
          channelName: sala,
          displayName: nombre,
          otherName: widget.nombreEmpresa,
        ),
      ),
    );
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
                  child: _cargando
                      ? const Padding(
                          padding: EdgeInsets.all(MpTokens.space24),
                          child: Center(child: CupertinoActivityIndicator()),
                        )
                      : _contenido(s),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _contenido(MpSurfaceStyle s) {
    final f = _fila;
    final cuando = _cuando;
    final notaEmpresa = (f?['notes'] ?? '').toString().trim();
    final cancelada = _estado == 'cancelled';

    final (String estadoTexto, Color estadoColor) = switch (_estado) {
      'confirmed' => (tr('Confirmaste esta entrevista'), MpTokens.successDeep),
      'reschedule_requested' => (tr('Pediste otro horario. Esperá la respuesta de la empresa.'), const Color(0xFFB45309)),
      'cancelled' => (tr('Esta entrevista está cancelada'), MpTokens.danger),
      _ => (tr('Falta que confirmes'), MpTokens.primary),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tr('Entrevista con {1}', {'1': widget.nombreEmpresa}),
          style: MpTokens.h2.copyWith(color: s.text),
        ),
        if (f != null) ...[
          const SizedBox(height: MpTokens.space8),
          if (cuando != null)
            Text(
              _fecha(cuando),
              style: MpTokens.title.copyWith(color: s.text, fontSize: 17),
            ),
          Text(
            tr('Videollamada de {1} minutos dentro de Mploya.',
                {'1': '${f['duration_minutes'] ?? 30}'}),
            style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
          ),
          if (notaEmpresa.isNotEmpty) ...[
            const SizedBox(height: MpTokens.space12),
            Container(
              padding: const EdgeInsets.all(MpTokens.space12),
              decoration: BoxDecoration(
                color: s.fill,
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: Text('"$notaEmpresa"',
                  style: MpTokens.body.copyWith(color: s.text, fontSize: 14)),
            ),
          ],
          const SizedBox(height: MpTokens.space12),
          Text(
            estadoTexto,
            style: MpTokens.label.copyWith(color: estadoColor, fontWeight: FontWeight.w700),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: MpTokens.space8),
          Text(_error!, style: MpTokens.caption.copyWith(color: MpTokens.danger)),
        ],
        const SizedBox(height: MpTokens.space16),
        if (f != null && !cancelada) ...[
          if (_respondiendo != null) ...[
            MpFieldLabel(_respondiendo == 'reschedule_requested'
                ? tr('¿Qué días y horarios te quedan bien?')
                : tr('¿Querés dejarle un mensaje?')),
            const SizedBox(height: MpTokens.space8),
            MpTextField(
              controller: _nota,
              placeholder: _respondiendo == 'reschedule_requested'
                  ? tr('Ej: martes o miércoles después de las 15')
                  : tr('Opcional'),
              maxLines: 3,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: MpTokens.space12),
            MpButton(
              label: _respondiendo == 'reschedule_requested'
                  ? tr('Enviar pedido')
                  : tr('Avisar que no puedo ir'),
              expand: true,
              loading: _guardando,
              onPressed: _respondiendo == 'reschedule_requested' &&
                      _nota.text.trim().isEmpty
                  ? null
                  : () => _responder(_respondiendo!),
            ),
            const SizedBox(height: MpTokens.space8),
            MpButton(
              label: tr('Volver'),
              expand: true,
              variant: MpButtonVariant.ghost,
              onPressed: () => setState(() => _respondiendo = null),
            ),
          ] else ...[
            if (_estado != 'confirmed')
              MpButton(
                label: tr('Confirmar'),
                icon: CupertinoIcons.checkmark_alt,
                expand: true,
                loading: _guardando,
                onPressed: () => _responder('confirmed'),
              )
            else
              MpButton(
                label: tr('Entrar a la videollamada'),
                icon: CupertinoIcons.videocam_fill,
                expand: true,
                onPressed: _entrar,
              ),
            const SizedBox(height: MpTokens.space8),
            Row(
              children: [
                Expanded(
                  child: MpButton(
                    label: tr('Pedir otro horario'),
                    variant: MpButtonVariant.outline,
                    expand: true,
                    onPressed: () => setState(() => _respondiendo = 'reschedule_requested'),
                  ),
                ),
                const SizedBox(width: MpTokens.space8),
                Expanded(
                  child: MpButton(
                    label: tr('No puedo ir'),
                    variant: MpButtonVariant.outline,
                    expand: true,
                    onPressed: () => setState(() => _respondiendo = 'cancelled'),
                  ),
                ),
              ],
            ),
            if (_estado != 'confirmed') ...[
              const SizedBox(height: MpTokens.space8),
              MpButton(
                label: tr('Entrar a la videollamada'),
                variant: MpButtonVariant.ghost,
                expand: true,
                onPressed: _entrar,
              ),
            ],
          ],
        ],
        const SizedBox(height: MpTokens.space8),
        MpButton(
          label: tr('Cerrar'),
          expand: true,
          variant: MpButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
