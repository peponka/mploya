import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../widgets/ds/mploya_ds.dart';
import 'videollamada_screen.dart';

/// Entrada de un invitado a la videollamada de una entrevista (30/11/2026).
///
/// Llega desde `https://app.mploya.ai/?sala=<sala>`: un compañero de la
/// empresa al que le pasaron el link. No necesita cuenta: escribe su nombre y
/// entra. Antes se confirma con `sala_invitado_info` (064) que la entrevista
/// existe, no está cancelada y no terminó.
class InvitadoSalaScreen extends StatefulWidget {
  const InvitadoSalaScreen({super.key, required this.sala});

  final String sala;

  @override
  State<InvitadoSalaScreen> createState() => _InvitadoSalaScreenState();
}

class _InvitadoSalaScreenState extends State<InvitadoSalaScreen> {
  final _nombre = TextEditingController();
  bool _cargando = true;
  bool _vigente = false;
  String? _motivo;
  String _empresa = '';
  DateTime? _cuando;

  @override
  void initState() {
    super.initState();
    _verificar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _verificar() async {
    setState(() => _cargando = true);
    try {
      final filas = await Supabase.instance.client
          .rpc('sala_invitado_info', params: {'p_sala': widget.sala}) as List<dynamic>;
      final f = filas.isEmpty ? null : Map<String, dynamic>.from(filas.first as Map);
      if (!mounted) return;
      setState(() {
        _vigente = f?['vigente'] == true;
        _motivo = f?['motivo']?.toString() ?? (f == null ? 'invalida' : null);
        _empresa = (f?['empresa'] ?? '').toString();
        _cuando = DateTime.tryParse('${f?['cuando'] ?? ''}')?.toLocal();
        _cargando = false;
      });
    } catch (e) {
      debugPrint('invitado sala: $e');
      if (!mounted) return;
      setState(() {
        _vigente = false;
        _motivo = 'red';
        _cargando = false;
      });
    }
  }

  void _entrar() {
    final n = _nombre.text.trim();
    if (n.isEmpty) return;
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => VideollamadaScreen(
          channelName: widget.sala,
          displayName: n,
          otherName: _empresa.isEmpty ? tr('la entrevista') : _empresa,
        ),
      ),
    );
  }

  String _fecha(DateTime d) {
    String dd(int n) => n.toString().padLeft(2, '0');
    return '${dd(d.day)}/${dd(d.month)} · ${dd(d.hour)}:${dd(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: Builder(builder: (context) {
        final s = context.mp;
        return CupertinoPageScaffold(
          backgroundColor: s.bg,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: s.card,
                      borderRadius: BorderRadius.circular(MpTokens.radiusXL),
                      border: Border.all(color: s.borderStrong),
                    ),
                    child: _cargando
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CupertinoActivityIndicator(radius: 14)),
                          )
                        : _vigente
                            ? _formulario(s)
                            : _noDisponible(s),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _marca(MpSurfaceStyle s) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: s.accent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Text('m',
              style: TextStyle(
                  color: Color(0xFFFFFFFF), fontWeight: FontWeight.w800, fontSize: 17)),
        ),
        const SizedBox(width: 8),
        Text('mploya',
            style: MpTokens.title.copyWith(color: s.text, fontSize: 18)),
      ],
    );
  }

  Widget _formulario(MpSurfaceStyle s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _marca(s),
        const SizedBox(height: 22),
        Text(
          tr('Entrevista con {1}', {'1': _empresa}),
          style: MpTokens.h2.copyWith(color: s.text),
        ),
        if (_cuando != null) ...[
          const SizedBox(height: 4),
          Text(_fecha(_cuando!),
              style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14)),
        ],
        const SizedBox(height: 14),
        Text(
          tr('Te invitaron a sumarte a esta videollamada. No hace falta crear una cuenta: escribí tu nombre como querés que te vean.'),
          style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 18),
        MpFieldLabel(tr('Tu nombre')),
        const SizedBox(height: 8),
        MpTextField(
          controller: _nombre,
          placeholder: tr('Ej: Laura, de Recursos Humanos'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 18),
        MpButton(
          label: tr('Entrar a la videollamada'),
          icon: CupertinoIcons.videocam_fill,
          expand: true,
          onPressed: _nombre.text.trim().isEmpty ? null : _entrar,
        ),
        const SizedBox(height: 10),
        Text(
          tr('El navegador te va a pedir permiso para usar la cámara y el micrófono.'),
          textAlign: TextAlign.center,
          style: MpTokens.caption.copyWith(color: s.textTertiary),
        ),
      ],
    );
  }

  Widget _noDisponible(MpSurfaceStyle s) {
    final (titulo, detalle) = switch (_motivo) {
      'cancelada' => (
          tr('Esta entrevista se canceló'),
          tr('El link ya no funciona. Si creés que es un error, pedile uno nuevo a quien te lo mandó.'),
        ),
      'terminada' => (
          tr('Esta entrevista ya terminó'),
          tr('El link dejó de funcionar. Si necesitás entrar, pedile uno nuevo a quien te lo mandó.'),
        ),
      'red' => (
          tr('No pudimos revisar el link'),
          tr('Revisá tu conexión a internet y volvé a intentar.'),
        ),
      _ => (
          tr('Este link no es válido'),
          tr('Revisá que esté completo o pedile uno nuevo a quien te lo mandó.'),
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _marca(s),
        const SizedBox(height: 22),
        Text(titulo, style: MpTokens.h2.copyWith(color: s.text)),
        const SizedBox(height: 8),
        Text(detalle,
            style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14, height: 1.45)),
        if (_motivo == 'red') ...[
          const SizedBox(height: 18),
          MpButton(label: tr('Reintentar'), expand: true, onPressed: _verificar),
        ],
      ],
    );
  }
}
