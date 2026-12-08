import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import '../widgets/ds/adaptive_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'camera_screen.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../widgets/nex_avatar.dart';
import '../services/my_profile_service.dart';
import '../l10n/tr.dart';
import '../theme/mploya_tokens.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/candidato/cand_ui.dart' show candFormatoDe, CandFormato;

class PostComposerScreen extends StatefulWidget {
  const PostComposerScreen({super.key});

  @override
  State<PostComposerScreen> createState() => _PostComposerScreenState();
}

class _PostComposerScreenState extends State<PostComposerScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _foco = FocusNode();
  String _audience = tr('Público general');
  int _charCount = 0;
  bool _isPublishing = false;
  late final Stream<List<Map<String, dynamic>>> _profileStream;
  static const int _maxChars = 3000;

  @override
  void initState() {
    super.initState();
    _profileStream = Stream.fromFuture(loadMyProfile()).map(
      (profile) => profile == null ? const [] : [profile],
    );
    _controller.addListener(() {
      setState(() => _charCount = _controller.text.length);
    });
  }

  Future<void> _publishPost() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isPublishing) return;
    
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null) return;

    setState(() => _isPublishing = true);

    try {
      await Supabase.instance.client.from('posts').insert({
        'user_id': currentUserId,
        'content': text,
        'audience': _audience,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Error publicando: $e');
      if (mounted) {
        showCupertinoDialog(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(tr('No se pudo enviar')),
            content: Text(e.toString()),
            actions: [
              CupertinoDialogAction(
                child: const Text('OK'),
                onPressed: () => Navigator.pop(ctx),
              )
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (candFormatoDe(context) == CandFormato.desktop) return _desk(context);
    return _movil(context);
  }

  // ── Celular (boceto 46, aprobado 26/11/2026) ────────────────────────────
  Widget _movil(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, snapshot) {
        final user = (snapshot.hasData && snapshot.data!.isNotEmpty)
            ? NexUser.fromJson(snapshot.data!.first)
            : NexUser(id: 'guest', name: tr('Usuario'), headline: '');
        return _movilCuerpo(context, user);
      },
    );
  }

  Widget _movilCuerpo(BuildContext context, NexUser user) {
    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: tr('Cerrar'),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: cpInk, width: 1.5),
                        ),
                        child: const Icon(CupertinoIcons.xmark,
                            size: 16, color: cpInk),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    tr('Nueva publicación'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cpInk,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                    16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 16),
                children: [
                  _deskEditor(user, movil: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Versión anterior de celular (se deja por si hay que volver atrás).
  // ignore: unused_element
  Widget _movilAnterior(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MployaTheme.radiusXXL),
        ),
      ),
      child: Column(
        children: [
          // ── Handle ──
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: context.dividerColor,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: Row(
              children: [
                CupertinoButton(
                  padding: const EdgeInsets.all(10),
                  minimumSize: Size.zero,
                  onPressed: () => Navigator.of(context).pop(),
                  child: Icon(
                    CupertinoIcons.xmark,
                    size: 20,
                    color: context.textPrimary,
                  ),
                ),
                const Spacer(),
                // Clock/schedule button (pendiente implementar programación)
                CupertinoButton(
                  padding: const EdgeInsets.all(10),
                  minimumSize: Size.zero,
                  onPressed: null,
                  child: Icon(
                    CupertinoIcons.clock,
                    size: 22,
                    color: context.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                // Post button
                Opacity(
                  opacity: _charCount > 0 ? 1.0 : 0.5,
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 8),
                    color: MployaTheme.brandAccent,
                    borderRadius:
                        BorderRadius.circular(MployaTheme.radiusPill),
                    minimumSize: Size.zero,
                    onPressed: (_charCount > 0 && !_isPublishing) ? _publishPost : null,
                    child: _isPublishing 
                      ? const CupertinoActivityIndicator(color: CupertinoColors.white, radius: 10)
                      : Text(
                          tr('Publicar'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.white,
                          ),
                        ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
          ),

// ── User + Audience ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _profileStream,
              builder: (context, snapshot) {
                final user = (snapshot.hasData && snapshot.data!.isNotEmpty)
                    ? NexUser.fromJson(snapshot.data!.first)
                    : NexUser(id: 'guest', name: tr('Usuario'), headline: '');
                return Row(
                  children: [
                    NexAvatar(user: user, size: 44),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.textPrimary,
                          ),
                        ),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: () {
                        _showAudiencePicker(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(MployaTheme.radiusPill),
                          
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.globe,
                              size: 13,
                              color: context.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _audience,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: context.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              CupertinoIcons.chevron_down,
                              size: 11,
                              color: context.textTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                  ],
                );
              },
            ),
          ),

          // ── Text Field ──
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: CupertinoTextField(
                controller: _controller,
                placeholder: tr('Grabá tu video o escribí una novedad…'),
                placeholderStyle: TextStyle(
                  fontSize: 18,
                  color: context.textTertiary,
                  fontWeight: FontWeight.w400,
                ),
                style: TextStyle(
                  fontSize: 17,
                  color: context.textPrimary,
                  height: 1.5,
                ),
                padding: EdgeInsets.zero,
                decoration: const BoxDecoration(),
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
              ),
            ),
          ),

          // ── Character Count ──
          if (_charCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '$_charCount / $_maxChars',
                  style: TextStyle(
                    fontSize: 12,
                    color: _charCount > _maxChars
                        ? MployaTheme.danger
                        : context.textTertiary,
                  ),
                ),
              ),
            ),

          // ── Media bar ──
          Container(
            padding: EdgeInsets.only(
              left: 8,
              right: 8,
              top: 8,
              bottom: bottomInset > 0 ? 8 : 16,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: context.dividerColor,
                  width: 0.5,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  _MediaButton(
                    icon: CupertinoIcons.photo,
                    label: tr('Foto'),
                    color: Color(0xFF057642),
                  ),
                  _MediaButton(
                    icon: CupertinoIcons.videocam,
                    label: tr('Video'),
                    color: const Color(0xFFC2185B),
                    onTap: () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(builder: (_) => const CameraScreen()),
                      );
                    },
                  ),
                  _MediaButton(
                    icon: CupertinoIcons.doc,
                    label: tr('Portfolio'),
                    color: MployaTheme.brandAccent,
                  ),
                  _MediaButton(
                    icon: CupertinoIcons.calendar,
                    label: tr('Evento'),
                    color: Color(0xFF1F5ED9),
                  ),
                  _MediaButton(
                    icon: CupertinoIcons.text_quote,
                    label: tr('Artículo'),
                    color: MployaTheme.brandAccent,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  static const _arranques = [
    ('🎉', 'Conseguí un logro', Color(0xFFFFF4D6)),
    ('🛠', 'Terminé un proyecto', Color(0xFFE8F0FF)),
    ('🔎', 'Estoy buscando trabajo', Color(0xFFDDF6EA)),
    ('📚', 'Aprendí algo nuevo', Color(0xFFEDE7FF)),
  ];

  void _usarArranque(String texto) {
    final actual = _controller.text;
    final nuevo = actual.trim().isEmpty ? '$texto: ' : '$actual\n$texto: ';
    _controller.value = TextEditingValue(
      text: nuevo,
      selection: TextSelection.collapsed(offset: nuevo.length),
    );
    _foco.requestFocus();
  }

  Widget _desk(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, snapshot) {
        final user = (snapshot.hasData && snapshot.data!.isNotEmpty)
            ? NexUser.fromJson(snapshot.data!.first)
            : NexUser(id: 'guest', name: tr('Usuario'), headline: '');
        return CandPaginaCompu(
          titulo: tr('Nueva publicación'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cpTitular(
                tr('Contale algo a tu red'),
                bajada: tr('Un logro, un proyecto o qué estás buscando. Lo ven las empresas y tus conexiones.'),
              ),
              const SizedBox(height: 28),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _deskEditor(user)),
                  const SizedBox(width: 28),
                  SizedBox(width: 400, child: _deskVistaPrevia(user)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _deskEditor(NexUser user, {bool movil = false}) {
    final puede = _charCount > 0 && _charCount <= _maxChars && !_isPublishing;
    Widget medio(String emoji, Color fondo, String label, VoidCallback? onTap) =>
        Expanded(
          child: cpClic(
            onTap: onTap,
            child: Container(
              height: movil ? 74 : 96,
              decoration: BoxDecoration(
                color: fondo,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: onTap == null ? 0.5 : 1,
                          child: cpIcono(emoji, tam: movil ? 32 : 42),
                        ),
                        SizedBox(height: movil ? 4 : 8),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: movil ? 11.5 : 14,
                            fontWeight: FontWeight.w700,
                            color: onTap == null ? cpTexto2 : cpInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onTap == null)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFFFF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr('Pronto'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: cpTexto2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );

    return Container(
      padding: EdgeInsets.all(movil ? 16 : 24),
      decoration: cpTarjeta(poster: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              NexAvatar(user: user, size: 52),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: cpInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  cpClic(
                    onTap: () => _showAudiencePicker(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFD5D8DE)),
                      ),
                      child: Text(
                        '🌐 $_audience  ▾',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cpInk,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: movil ? 150 : 170,
            child: CupertinoTextField(
              controller: _controller,
              focusNode: _foco,
              autofocus: true,
              placeholder: tr('¿Qué querés contar hoy?'),
              placeholderStyle: TextStyle(
                fontSize: movil ? 18 : 22,
                color: MpTokens.lightTextTertiary,
              ),
              style: TextStyle(
                  fontSize: movil ? 16 : 19, height: 1.5, color: cpInk),
              padding: EdgeInsets.zero,
              decoration: null,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _arranques)
                cpClic(
                  onTap: () => _usarArranque('${a.$1} ${tr(a.$2)}'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: a.$3,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${a.$1} ${tr(a.$2)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: cpInk,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: const Color(0xFFEDEEF1)),
          const SizedBox(height: 18),
          Row(
            children: [
              medio('🖼️', const Color(0xFFE8F0FF), tr('Foto'), null),
              const SizedBox(width: 10),
              medio('🎥', const Color(0xFFFFE4DA), tr('Video'), () {
                Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const CameraScreen()),
                );
              }),
              const SizedBox(width: 10),
              medio('🗂️', const Color(0xFFEDE7FF), tr('Portfolio'), null),
              const SizedBox(width: 10),
              medio('📅', const Color(0xFFFFF4D6), tr('Evento'), null),
              const SizedBox(width: 10),
              medio('📰', const Color(0xFFDDF6EA), tr('Artículo'), null),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                '$_charCount / $_maxChars',
                style: TextStyle(
                  fontSize: 13,
                  color: _charCount > _maxChars
                      ? MployaTheme.danger
                      : MpTokens.lightTextTertiary,
                ),
              ),
              const Spacer(),
              cpPildora(
                '${tr('Publicar')} →',
                puede ? _publishPost : null,
                lleno: true,
                alto: 50,
                cargando: _isPublishing,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deskVistaPrevia(NexUser user) {
    final texto = _controller.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Así se va a ver'),
          style: const TextStyle(
            fontFamily: MpTokens.serif,
            fontSize: 20.5,
            color: cpInk,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: cpTarjeta(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  NexAvatar(user: user, size: 42),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cpInk,
                          ),
                        ),
                        Text(
                          [
                            if (user.headline.trim().isNotEmpty)
                              user.headline.trim(),
                            tr('ahora'),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: cpTexto2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                texto.isEmpty ? tr('Tu texto aparece acá…') : texto,
                maxLines: 10,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: texto.isEmpty ? MpTokens.lightTextTertiary : cpInk,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final a in [
                    '♡ ${tr('Me gusta')}',
                    '💬 ${tr('Comentar')}',
                    '↗ ${tr('Compartir')}',
                  ]) ...[
                    Text(a,
                        style: const TextStyle(fontSize: 13, color: cpTexto2)),
                    const SizedBox(width: 16),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFDDF6EA),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Contá algo concreto'),
                style: const TextStyle(
                  fontFamily: MpTokens.serif,
                  fontSize: 19,
                  color: cpInk,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('Qué hiciste, con qué y qué resultado tuvo. Lo concreto se entiende mejor que lo general.'),
                style: const TextStyle(
                    fontSize: 14, height: 1.45, color: Color(0xFF14532D)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showAudiencePicker(BuildContext context) {
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(tr('¿Quién puede ver esto?')),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              setState(() => _audience = tr('Público general'));
              Navigator.pop(ctx);
            },
            child: Text(tr('Público general')),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              setState(() => _audience = tr('Solo mis matches'));
              Navigator.pop(ctx);
            },
            child: Text(tr('Solo mis matches')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Cancelar')),
        ),
      ),
    );
  }
}

class _MediaButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _MediaButton({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 8),
        minimumSize: Size.zero,
        onPressed: onTap ?? () {},
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: context.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
