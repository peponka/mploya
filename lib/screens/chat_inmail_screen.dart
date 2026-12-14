import '../widgets/moderation_sheet.dart';
import '../widgets/respuestas_guardadas_sheet.dart';
import '../utils/headhunter_paywall.dart';
import 'package:flutter/cupertino.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/my_profile_service.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import 'videollamada_screen.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../l10n/tr.dart';
import '../services/freelancer_service.dart';
import '../widgets/freelancer/abrir_conversacion.dart';
import '../widgets/freelancer/freelancer_ui.dart' show esFreelancer;
import '../services/headhunter_pipeline_candidates_service.dart'
    show pipelineStageLabel, setPipelineCandidateStage;
import 'headhunter/headhunter_busqueda_detalle_screen.dart';

class ChatInmailScreen extends StatefulWidget {
  final NexUser? targetUser;

  /// Incrustado en la columna central de Mensajes en la compu (26/11/2026):
  /// sin barra de iOS; arriba una franja de color con el nombre y
  /// [headerActions], burbujas y escritura con el estilo de mploya.ai.
  final bool embedded;
  final Color headerColor;
  final List<Widget> headerActions;

  const ChatInmailScreen({
    super.key,
    this.targetUser,
    this.embedded = false,
    this.headerColor = const Color(0xFF3E8EE8),
    this.headerActions = const [],
  });

  @override
  State<ChatInmailScreen> createState() => _ChatInmailScreenState();
}

class _ChatInmailScreenState extends State<ChatInmailScreen> {
  final TextEditingController _msgController = TextEditingController();
  final _supabase = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _messagesStream;

  @override
  void initState() {
    super.initState();
    final myId = _supabase.auth.currentUser?.id;
    final otherId = widget.targetUser?.id;

    if (myId != null && otherId != null) {
      _messagesStream = _supabase
          .from('messages')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: true)
          .map((rows) => rows.where((row) => 
               (row['sender_id'] == myId && row['receiver_id'] == otherId) ||
               (row['sender_id'] == otherId && row['receiver_id'] == myId)
          ).toList());
    } else {
      _messagesStream = Stream.value([]);
    }
    _cargarBusquedaOrigen();
    _cargarContextoFreelancer();
  }

  // ── Freelancer (14/12/2026) ───────────────────────────────────────────────
  // Si uno de los dos es freelancer: arriba, el servicio del que hablan (si
  // la empresa abrió la conversación desde uno) y el aviso de que los
  // teléfonos, mails y redes se ocultan. La primera vez que una empresa o un
  // headhunter le escribe, pasa por el aviso de créditos.

  bool _conFreelancer = false;
  ServicioFreelancer? _servicioCharla;

  Future<void> _cargarContextoFreelancer() async {
    final otro = widget.targetUser;
    if (otro == null) return;
    var con = esFreelancer(otro.accountType);
    if (!con) {
      try {
        final yo = perfilPropioEnMemoria(client: _supabase) ??
            await loadMyProfile(client: _supabase);
        con = esFreelancer(yo?['account_type']?.toString());
      } catch (_) {}
    }
    if (!con || !mounted) return;
    setState(() => _conFreelancer = true);
    final s = await FreelancerService.instance.servicioDeConversacion(otro.id);
    if (mounted && s != null) setState(() => _servicioCharla = s);
  }

  /// Antes de mandar algo: el aviso de créditos si el otro es freelancer; si
  /// no, el aviso de plan del headhunter de siempre.
  Future<bool> _puedeEscribir() async {
    final otro = widget.targetUser;
    if (otro != null && esFreelancer(otro.accountType)) {
      return puedeEscribirleAFreelancer(
        context,
        otroId: otro.id,
        otroTipo: otro.accountType,
        otroNombre: otro.name,
      );
    }
    return puedeContactarComoHeadhunter(context);
  }

  /// El perfil que abrió este chat puede no traer el tipo de cuenta. Si la
  /// base rechazó el mensaje, se averigua si el otro es freelancer.
  Future<bool> _otroEsFreelancerEnLaBase() async {
    final id = widget.targetUser?.id;
    if (id == null) return false;
    try {
      final r = await _supabase
          .from('accessible_user_profiles')
          .select('account_type')
          .eq('id', id)
          .maybeSingle();
      return esFreelancer(r?['account_type']?.toString());
    } catch (_) {
      return false;
    }
  }

  Widget _franjaFreelancer() {
    if (!_conFreelancer) return const SizedBox.shrink();
    final s = _servicioCharla;
    return ColoredBox(
      color: const Color(0xFFFBFBF9),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s != null) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _ink, width: 1.5),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Hablan sobre').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: Color(0xFF3B4556),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${s.titulo} · ${s.plazoTexto}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      tr('desde {1}', {'1': s.precioTexto}),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E5EA)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDF7EC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _ink, width: 1.5),
                    ),
                    child: const Icon(CupertinoIcons.checkmark_shield,
                        size: 16, color: _ink),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('Ocultamos teléfonos, mails y redes. Si arreglan y pagan por Mploya, después pueden dejarse una reseña.'),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: Color(0xFF3B4556),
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

  // ── Búsqueda de origen (headhunter, 1/12/2026) ────────────────────────────
  // Si el headhunter le escribe a alguien que tiene en una de sus búsquedas,
  // arriba del chat se ve para qué búsqueda es, en qué etapa está y un atajo
  // para volver al tablero. Al mandarle el primer mensaje, si estaba en
  // "Descubiertos" pasa solo a "Contactados".

  Map<String, dynamic>? _origen;

  Future<void> _cargarBusquedaOrigen() async {
    final myId = _supabase.auth.currentUser?.id;
    final otherId = widget.targetUser?.id;
    if (myId == null || otherId == null) return;
    try {
      final filas = List<Map<String, dynamic>>.from(await _supabase
          .from('headhunter_pipeline_candidates')
          .select('id, stage, job_id, jobs(id, title, client_id, search_status, location, created_at)')
          .eq('headhunter_id', myId)
          .eq('candidate_id', otherId)
          .order('stage_changed_at', ascending: false)
          .limit(1) as List);
      if (!mounted || filas.isEmpty) return;
      setState(() => _origen = filas.first);
    } catch (e) {
      // No es headhunter o no hay búsqueda: el chat sigue igual.
      debugPrint('chat · búsqueda de origen: $e');
    }
  }

  Future<void> _marcarContactadoSiHaceFalta() async {
    final o = _origen;
    if (o == null || o['stage'] != 'descubierto') return;
    try {
      await setPipelineCandidateStage(o['id'].toString(), 'contactado');
      if (mounted) {
        setState(() => _origen = {...o, 'stage': 'contactado'});
      }
    } catch (e) {
      debugPrint('chat · pasar a contactado: $e');
    }
  }

  Widget _franjaOrigen() {
    final o = _origen;
    if (o == null) return const SizedBox.shrink();
    final job = (o['jobs'] as Map?)?.cast<String, dynamic>() ?? const {};
    final titulo = (job['title'] ?? '').toString().trim();
    final etapa = pipelineStageLabel(o['stage']?.toString() ?? '');
    final aviso = o['stage'] == 'descubierto'
        ? tr('Al mandarle tu primer mensaje pasa a Contactados.')
        : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
      decoration: const BoxDecoration(
        color: Color(0xFFFFF4D6),
        border: Border(bottom: BorderSide(color: Color(0x1A0B1220))),
      ),
      child: Row(
        children: [
          const Text('🔎', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Para tu búsqueda: {1} · {2}', {
                    '1': titulo.isEmpty ? tr('Búsqueda') : titulo,
                    '2': etapa,
                  }),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0B1220)),
                ),
                if (aviso != null)
                  Text(aviso,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF5A6070))),
              ],
            ),
          ),
          if (job['id'] != null)
            GestureDetector(
              onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
                builder: (_) => HeadhunterBusquedaDetalleScreen(job: job),
              )),
              child: Text('${tr('Ver búsqueda')} →',
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0B1220))),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  void _startVideoCall(BuildContext context) async {
    if (!await _puedeEscribir()) return;
    final myId = _supabase.auth.currentUser?.id;
    final otherId = widget.targetUser?.id;
    if (myId == null || otherId == null) return;

    final channelName = '${[myId, otherId]..sort()}'.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').substring(0, 32);

    String myName = tr('Usuario');
    try {
      final row = await loadMyProfile(client: _supabase);
      myName = row?['name']?.toString() ?? _supabase.auth.currentUser?.userMetadata?['full_name']?.toString() ?? tr('Usuario');
    } catch (e, stackTrace) {
      FirebaseCrashlytics.instance.recordError(
        e,
        stackTrace,
        reason: 'chat_inmail_screen: cargar nombre propio',
        fatal: false,
      );
    }

    try {
      await _supabase.from('messages').insert({
        'sender_id': myId,
        'receiver_id': otherId,
        'text': '📹 CALL:$channelName\n$myName te está llamando.',
        'is_read': false,
      });
    } catch (e) {
      debugPrint('Call message insert error: $e');
    }

    // El push de la llamada lo manda el servidor al guardarse el mensaje 📹 CALL.

    if (!context.mounted) return;
    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => VideollamadaScreen(
          channelName: channelName,
          displayName: myName,
          otherName: widget.targetUser?.name ?? tr('Talento'),
        ),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    if (!await _puedeEscribir()) return;
    if (!mounted) return;

    final myId = _supabase.auth.currentUser?.id;
    final otherId = widget.targetUser?.id;
    if (myId == null || otherId == null) return;

    _msgController.clear();
    FocusScope.of(context).unfocus();

    final fila = {
      'sender_id': myId,
      'receiver_id': otherId,
      'content': text,
      'text': text,
      'type': 'text',
      'is_read': false,
    };
    try {
      await _supabase.from('messages').insert(fila);
      await _marcarContactadoSiHaceFalta();
    } catch (e) {
      debugPrint('Error sending message: $e');
      // Freelancer sin conversación abierta: la base frena el mensaje. Se
      // muestra el aviso de créditos y, si la abre, se manda de nuevo.
      final otro = widget.targetUser;
      if (otro == null ||
          esFreelancer(otro.accountType) ||
          !await _otroEsFreelancerEnLaBase() ||
          !mounted) {
        if (mounted && _msgController.text.isEmpty) {
          _msgController.text = text;
        }
        return;
      }
      final ok = await puedeEscribirleAFreelancer(
        context,
        otroId: otro.id,
        otroTipo: 'freelancer',
        otroNombre: otro.name,
      );
      if (!ok) {
        if (mounted && _msgController.text.isEmpty) {
          _msgController.text = text;
        }
        return;
      }
      try {
        await _supabase.from('messages').insert(fila);
        if (mounted) setState(() => _conFreelancer = true);
      } catch (e2) {
        debugPrint('Error sending message (reintento): $e2');
        if (mounted && _msgController.text.isEmpty) {
          _msgController.text = text;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) return _buildEmbedded();
    // Celular (boceto 48/70): misma conversación que la compu, a pantalla
    // completa y con botón de volver.
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFFBFBF9),
      child: _buildEmbedded(movil: true),
    );
  }

  // Versión anterior de celular (se deja por si hay que volver atrás).
  // ignore: unused_element
  Widget _movilAnterior(BuildContext context) {
    final authorName = widget.targetUser?.name ?? tr('Talento confidencial');
    final myId = _supabase.auth.currentUser?.id;
    
    return CupertinoPageScaffold(
      backgroundColor: context.bgColor,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: context.bgColor,
        middle: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(authorName, style: TextStyle(color: context.textPrimary)),
            Text(tr('Respuesta garantizada al 85%'), style: TextStyle(color: MployaTheme.brandAccent, fontSize: 10, fontWeight: FontWeight.bold)),
          ],
        ),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => _startVideoCall(context),
          child: const Icon(CupertinoIcons.video_camera_solid, color: MployaTheme.brandAccent, size: 26),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _messagesStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CupertinoActivityIndicator());
                  }
                  final msgs = snapshot.data ?? [];
                  
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: msgs.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 24),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: MployaTheme.brandAccent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(tr('Estás usando un Mensaje Premium.\nEl candidato recibirá una notificación prioritaria.'), textAlign: TextAlign.center, style: TextStyle(color: MployaTheme.brandAccent, fontSize: 12)),
                          ),
                        );
                      }
                      final m = msgs[index - 1];
                      final isMe = m['sender_id'] == myId;
                      return _buildMessageBubble(m, isMe: isMe);
                    },
                  );
                },
              ),
            ),
            _buildComposer(),
          ],
        ),
      ),
    );
  }


  // ── Versión incrustada (compu) ─────────────────────────────────────────────

  static const _ink = Color(0xFF0B1220);

  static String _iniciales(String nombre) {
    final p = nombre.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p[0][0] + p[1][0]).toUpperCase();
  }

  static const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  String _fechaCorta(DateTime d) => '${d.day} ${tr(_meses[d.month - 1])}';

  Widget _buildEmbedded({bool movil = false}) {
    final user = widget.targetUser;
    final name = user?.name ?? tr('Talento confidencial');
    final headline = (user?.headline ?? '').trim();
    final avatar = user?.avatarUrl;
    final hasPhoto = avatar != null && avatar.isNotEmpty;
    final myId = _supabase.auth.currentUser?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Franja de color con nombre y acciones.
        Container(
          color: widget.headerColor,
          padding: movil
              ? EdgeInsets.fromLTRB(
                  14, MediaQuery.paddingOf(context).top + 10, 14, 14)
              : const EdgeInsets.fromLTRB(22, 18, 18, 18),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: 180,
                top: -30,
                child: Transform.rotate(
                  angle: -0.21,
                  child: Container(
                    width: 90,
                    height: 110,
                    decoration: BoxDecoration(
                      color: const Color(0x38FFFFFF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  if (movil) ...[
                    _whiteRound(
                      icon: CupertinoIcons.chevron_back,
                      label: tr('Volver'),
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Container(
                    width: movil ? 42 : 52,
                    height: movil ? 42 : 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink, width: 2),
                      image: hasPhoto
                          ? DecorationImage(image: NetworkImage(avatar!), fit: BoxFit.cover)
                          : null,
                    ),
                    child: hasPhoto
                        ? null
                        : Text(
                            _iniciales(name),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Titulos',
                            fontSize: movil ? 21 : 30,
                            height: 1,
                            letterSpacing: -0.5,
                            color: _ink,
                          ),
                        ),
                        if (headline.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ...widget.headerActions,
                  const SizedBox(width: 8),
                  _whiteRound(
                    icon: CupertinoIcons.video_camera,
                    label: tr('Videollamada'),
                    onTap: () => _startVideoCall(context),
                  ),
                  if (widget.targetUser != null) ...[
                  const SizedBox(width: 8),
                  _whiteRound(
                    icon: CupertinoIcons.ellipsis,
                    label: tr('Denunciar o bloquear'),
                    onTap: () => showModerationSheet(
                      context,
                      userId: widget.targetUser!.id,
                      displayName: name,
                      contentType: 'perfil',
                      onBlocked: () {
                        if (mounted) Navigator.of(context).maybePop();
                      },
                    ),
                  ),
                  ],
                ],
              ),
            ],
          ),
        ),
        _franjaOrigen(),
        _franjaFreelancer(),
        Expanded(
          child: ColoredBox(
            color: const Color(0xFFFBFBF9),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messagesStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                final msgs = snapshot.data ?? [];
                final items = <Widget>[];
                String? lastDay;
                for (final m in msgs) {
                  final d = DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal();
                  if (d != null) {
                    final key = '${d.year}-${d.month}-${d.day}';
                    if (key != lastDay) {
                      lastDay = key;
                      items.add(_dayChip(_fechaCorta(d)));
                    }
                  }
                  final isMe = m['sender_id'] == myId;
                  final text = m['text']?.toString() ?? m['content']?.toString() ?? '';
                  if (text.startsWith('📹 CALL:')) {
                    items.add(_buildMessageBubble(m, isMe: isMe));
                  } else {
                    items.add(_bubble(text, isMe: isMe, when: d, name: name));
                  }
                }
                return ListView(
                  padding: movil
                      ? const EdgeInsets.fromLTRB(16, 16, 16, 12)
                      : const EdgeInsets.fromLTRB(28, 24, 28, 16),
                  children: [
                    ...items,
                    // Solo cuando del otro lado hay un candidato: el
                    // recordatorio habla de responderle a él.
                    if (!_otroEsEmpleador) ...[
                      const SizedBox(height: 12),
                      Center(child: _hint()),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(
              movil ? 12 : 18,
              movil ? 10 : 14,
              movil ? 12 : 18,
              (movil ? 10 : 14) + (movil ? MediaQuery.paddingOf(context).bottom : 0)),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E5EA))),
          ),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: tr('Respuestas guardadas'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _usarRespuestaGuardada,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFD6DAE1)),
                      ),
                      child: const Icon(CupertinoIcons.text_bubble, size: 19, color: _ink),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CupertinoTextField(
                  controller: _msgController,
                  placeholder: tr('Escribile a {1}…', {'1': name.split(' ').first}),
                  onSubmitted: (_) => _sendMessage(),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  style: const TextStyle(fontSize: 15, color: _ink),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFD6DAE1)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: tr('Enviar'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _sendMessage,
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
                      child: const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 19),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _whiteRound({required IconData icon, required String label, required VoidCallback onTap}) {
    return Semantics(
      button: true,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: _ink),
          ),
        ),
      ),
    );
  }

  Widget _dayChip(String label) => Center(
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFE2E5EA)),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF6B7585)),
          ),
        ),
      );

  Widget _bubble(String text, {required bool isMe, DateTime? when, required String name}) {
    final hh = when == null
        ? ''
        : '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: isMe ? _ink : Colors.white,
            border: isMe ? null : Border.all(color: const Color(0xFFE2E5EA)),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(isMe ? 20 : 6),
              bottomRight: Radius.circular(isMe ? 6 : 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, style: TextStyle(fontSize: 15, height: 1.4, color: isMe ? Colors.white : _ink)),
              if (hh.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  isMe ? hh : '$name · $hh',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isMe ? const Color(0xB3FFFFFF) : const Color(0xFF6B7585),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _usarRespuestaGuardada() async {
    final texto = await elegirRespuestaGuardada(context);
    if (texto == null || !mounted) return;
    final actual = _msgController.text.trim();
    final nuevo = actual.isEmpty ? texto : '$actual\n$texto';
    _msgController.value = TextEditingValue(
      text: nuevo,
      selection: TextSelection.collapsed(offset: nuevo.length),
    );
  }

  bool get _otroEsEmpleador {
    final t = (widget.targetUser?.accountType ?? '').toLowerCase();
    return t == 'empresa' || t == 'headhunter';
  }

  // Recordatorio compacto (29/11/2026): antes era una tarjeta grande
  // arriba de la conversación.
  Widget _hint() => Container(
        constraints: const BoxConstraints(maxWidth: 460),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          color: const Color(0xFFDDF6EA),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('⏱', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                tr('Respondé en 48 horas: así el candidato sigue con ganas.'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E3A2E),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildMessageBubble(Map<String, dynamic> m, {required bool isMe}) {
    final text = m['text']?.toString() ?? m['content']?.toString() ?? '';
    final isCallMsg = text.startsWith('📹 CALL:');

    if (isCallMsg) {
      final channelName = text.split('\n').first.replaceFirst('📹 CALL:', '').trim();
      final callerName = text.contains('\n') ? text.split('\n').last.replaceAll(' te está llamando.', '').trim() : '';
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isMe ? MployaTheme.brandAccent : CupertinoColors.systemGrey6.resolveFrom(context),
            borderRadius: BorderRadius.circular(16).copyWith(
              bottomRight: isMe ? const Radius.circular(0) : null,
              bottomLeft: !isMe ? const Radius.circular(0) : null,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.video_camera_solid, size: 20, color: isMe ? Colors.white : const Color(0xFF34C759)),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Videollamada'), style: TextStyle(color: isMe ? Colors.white : context.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
                  if (callerName.isNotEmpty)
                    Text(callerName, style: TextStyle(color: isMe ? Colors.white70 : context.textSecondary, fontSize: 12)),
                ]),
              ]),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () {
                  final myId = _supabase.auth.currentUser?.id;
                  if (myId == null) return;
                  final myName = _supabase.auth.currentUser?.userMetadata?['full_name']?.toString() ?? tr('Usuario');
                  Navigator.push(context, CupertinoPageRoute(
                    builder: (_) => VideollamadaScreen(channelName: channelName, displayName: myName, otherName: widget.targetUser?.name ?? tr('Llamada')),
                  ));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFF34C759), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.video_camera_solid, size: 16, color: Colors.white),
                    SizedBox(width: 6),
                    Text(tr('Unirse'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                  ]),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isMe ? MployaTheme.brandAccent : CupertinoColors.systemGrey6.resolveFrom(context),
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomRight: isMe ? const Radius.circular(0) : null,
            bottomLeft: !isMe ? const Radius.circular(0) : null,
          ),
        ),
        child: Text(text, style: TextStyle(color: isMe ? Colors.white : context.textPrimary, fontSize: 15)),
      ),
    );
  }

  Widget _buildComposer() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardColor,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -2))],
      ),
      child: Row(
        children: [
          Expanded(
            child: CupertinoTextField(
              controller: _msgController,
              placeholder: tr('Escribí tu mensaje…'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: CupertinoColors.systemGrey6.resolveFrom(context),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
          const SizedBox(width: 8),
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MployaTheme.brandAccent,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: MployaTheme.brandAccent.withValues(alpha: 0.3), blurRadius: 8)],
              ),
              child: const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 20),
            ),
          )
        ],
      ),
    );
  }
}
