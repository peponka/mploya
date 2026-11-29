import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import 'ds/adaptive_sheet.dart';
import 'ds/mploya_ds.dart';

/// Respuestas guardadas para los mensajes (`saved_replies`, migración 062).
/// Cada persona ve solo las suyas. Devuelve el texto elegido, o null.
Future<String?> elegirRespuestaGuardada(BuildContext context) {
  return showCupertinoModalPopup<String>(
    context: context,
    builder: (_) => const _RespuestasSheet(),
  );
}

/// Ejemplos que se ofrecen cuando todavía no hay ninguna guardada. Se agregan
/// solo si la persona toca "Agregar": no se guarda nada por su cuenta.
const _ejemplos = [
  (
    'Invitar a entrevista',
    'Hola, gracias por tu interés. Nos gustaría conocerte en una videollamada corta. ¿Qué día y horario te queda cómodo esta semana?'
  ),
  (
    'Pedir más información',
    'Hola, vimos tu perfil y nos interesa. ¿Podrías contarnos tu disponibilidad y tu expectativa salarial?'
  ),
  (
    'No seguimos',
    'Hola, gracias por tu tiempo. En esta oportunidad decidimos avanzar con otros perfiles. Te deseamos mucha suerte en la búsqueda.'
  ),
];

class _Respuesta {
  final String id;
  final String titulo;
  final String texto;
  const _Respuesta(this.id, this.titulo, this.texto);
}

class _RespuestasSheet extends StatefulWidget {
  const _RespuestasSheet();

  @override
  State<_RespuestasSheet> createState() => _RespuestasSheetState();
}

class _RespuestasSheetState extends State<_RespuestasSheet> {
  final _db = Supabase.instance.client;
  final _titulo = TextEditingController();
  final _texto = TextEditingController();
  List<_Respuesta> _lista = const [];
  bool _cargando = true;
  bool _creando = false;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _titulo.dispose();
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final filas = await _db
          .from('saved_replies')
          .select('id, title, body')
          .eq('owner_id', uid)
          .order('created_at');
      if (!mounted) return;
      setState(() {
        _lista = [
          for (final f in filas as List)
            _Respuesta(f['id'].toString(), f['title'].toString(), f['body'].toString()),
        ];
        _cargando = false;
      });
    } catch (e) {
      debugPrint('respuestas guardadas: $e');
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = tr('No pudimos cargar tus respuestas guardadas.');
      });
    }
  }

  Future<void> _guardar(String titulo, String texto) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null || titulo.trim().isEmpty || texto.trim().isEmpty) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await _db.from('saved_replies').insert({
        'owner_id': uid,
        'title': titulo.trim(),
        'body': texto.trim(),
      });
      _titulo.clear();
      _texto.clear();
      _creando = false;
      await _cargar();
    } catch (e) {
      debugPrint('respuestas guardadas · guardar: $e');
      if (mounted) setState(() => _error = tr('No pudimos guardar la respuesta.'));
    }
    if (mounted) setState(() => _guardando = false);
  }

  /// Ejemplos que todavía no están entre las guardadas (por nombre).
  List<(String, String)> get _ejemplosPendientes {
    final ya = {for (final r in _lista) r.titulo.trim().toLowerCase()};
    return [
      for (final e in _ejemplos)
        if (!ya.contains(tr(e.$1).toLowerCase())) (tr(e.$1), tr(e.$2)),
    ];
  }

  Future<void> _borrar(_Respuesta r) async {
    try {
      await _db.from('saved_replies').delete().eq('id', r.id);
      if (!mounted) return;
      setState(() => _lista = _lista.where((x) => x.id != r.id).toList());
    } catch (e) {
      debugPrint('respuestas guardadas · borrar: $e');
    }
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
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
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
                      Text(tr('Respuestas guardadas'),
                          style: MpTokens.h2.copyWith(color: s.text)),
                      const SizedBox(height: MpTokens.space4),
                      Text(
                        tr('Tocá una para ponerla en el mensaje. La podés editar antes de enviar.'),
                        style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
                      ),
                      const SizedBox(height: MpTokens.space16),
                      if (_cargando)
                        const Center(child: CupertinoActivityIndicator())
                      else ...[
                        for (final r in _lista) _fila(s, r),
                        if (!_creando && _ejemplosPendientes.isNotEmpty) ...[
                          if (_lista.isNotEmpty) const SizedBox(height: MpTokens.space8),
                          Text(
                            _lista.isEmpty
                                ? tr('Todavía no guardaste ninguna. Podés empezar con estos ejemplos:')
                                : tr('Más ejemplos para agregar:'),
                            style: MpTokens.caption.copyWith(color: s.textSecondary),
                          ),
                          const SizedBox(height: MpTokens.space8),
                          for (final e in _ejemplosPendientes) _ejemplo(s, e.$1, e.$2),
                        ],
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: MpTokens.space8),
                        Text(_error!,
                            style: MpTokens.caption.copyWith(color: MpTokens.danger)),
                      ],
                      const SizedBox(height: MpTokens.space12),
                      if (_creando) ...[
                        MpFieldLabel(tr('Nombre')),
                        const SizedBox(height: MpTokens.space8),
                        MpTextField(
                          controller: _titulo,
                          placeholder: tr('Ej: Invitar a entrevista'),
                          counter: '${_titulo.text.characters.length}/60',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: MpTokens.space12),
                        MpFieldLabel(tr('Texto')),
                        const SizedBox(height: MpTokens.space8),
                        MpTextField(
                          controller: _texto,
                          placeholder: tr('Lo que querés mandar'),
                          maxLines: 4,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: MpTokens.space12),
                        MpButton(
                          label: _guardando ? tr('Guardando…') : tr('Guardar respuesta'),
                          expand: true,
                          onPressed: _guardando ||
                                  _titulo.text.trim().isEmpty ||
                                  _texto.text.trim().isEmpty ||
                                  _titulo.text.characters.length > 60
                              ? null
                              : () => _guardar(_titulo.text, _texto.text),
                        ),
                      ] else
                        MpButton(
                          label: tr('Nueva respuesta'),
                          expand: true,
                          variant: MpButtonVariant.outline,
                          onPressed: () => setState(() => _creando = true),
                        ),
                      const SizedBox(height: MpTokens.space8),
                      MpButton(
                        label: tr('Cerrar'),
                        expand: true,
                        variant: MpButtonVariant.ghost,
                        onPressed: () => Navigator.of(context).pop(),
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

  Widget _fila(MpSurfaceStyle s, _Respuesta r) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MpTokens.space8),
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(r.texto),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(
            color: s.card,
            borderRadius: BorderRadius.circular(MpTokens.radiusMD),
            border: Border.all(color: s.borderStrong),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.titulo,
                        style: MpTokens.label.copyWith(
                            color: s.text, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      r.texto,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.caption.copyWith(color: s.textSecondary),
                    ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: tr('Borrar respuesta'),
                child: GestureDetector(
                  onTap: () => _borrar(r),
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(CupertinoIcons.trash, size: 16, color: Color(0xFF8A93A3)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ejemplo(MpSurfaceStyle s, String titulo, String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MpTokens.space8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: s.fill,
          borderRadius: BorderRadius.circular(MpTokens.radiusMD),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: MpTokens.label
                          .copyWith(color: s.text, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(texto,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: MpTokens.caption.copyWith(color: s.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            MpButton(
              label: tr('Agregar'),
              variant: MpButtonVariant.outline,
              onPressed: _guardando ? null : () => _guardar(titulo, texto),
            ),
          ],
        ),
      ),
    );
  }
}
