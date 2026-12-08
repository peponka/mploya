import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/headhunter_clients_service.dart';
import '../../services/headhunter_shortlist_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/headhunter/headhunter_candidate_thumb.dart';
import 'headhunter_shortlist_feedback_screen.dart';
import 'headhunter_talent_pool_screen.dart' show HeadhunterTalentPoolScreen;
import '../../l10n/tr.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Shortlist (Headhunter) — dos modos sobre la misma pantalla.
///
/// **Crear** reconstruye `Headhunter_Crear_Shortlist.png`: checkboxes sobre
/// los candidatos del pipeline de una búsqueda, ordenados por match%.
/// **Ver** reconstruye `_Headhunter_Shortlist_Cliente..png`: detalle de una
/// shortlist ya creada, con acción de marcarla enviada.
///
/// SIN descarga de PDF (no hay generación de PDF en el proyecto — no se
/// simula un botón que no hace nada real). "Enviar recordatorio" SÍ es real:
/// abre WhatsApp o el cliente de mail del propio headhunter (`url_launcher`,
/// ya estaba en el proyecto) con un mensaje pre-armado con datos reales —
/// no manda nada por su cuenta, no hay integración de envío en el proyecto.
class HeadhunterShortlistScreen extends StatefulWidget {
  const HeadhunterShortlistScreen._({
    super.key,
    this.jobId,
    this.clientId,
    this.pipelineCandidates,
    this.shortlistId,
  });

  factory HeadhunterShortlistScreen.crear({
    Key? key,
    required String jobId,
    String? clientId,
    required List<Map<String, dynamic>> pipelineCandidates,
  }) =>
      HeadhunterShortlistScreen._(
        key: key,
        jobId: jobId,
        clientId: clientId,
        pipelineCandidates: pipelineCandidates,
      );

  factory HeadhunterShortlistScreen.ver({Key? key, required String shortlistId}) =>
      HeadhunterShortlistScreen._(key: key, shortlistId: shortlistId);

  final String? jobId;
  final String? clientId;
  final List<Map<String, dynamic>>? pipelineCandidates;
  final String? shortlistId;

  bool get _isCrear => shortlistId == null;

  @override
  State<HeadhunterShortlistScreen> createState() => _HeadhunterShortlistScreenState();
}

class _HeadhunterShortlistScreenState extends State<HeadhunterShortlistScreen> {
  final _selected = <String>{};
  bool _guardando = false;

  bool _loadingVer = true;
  Map<String, dynamic>? _shortlist;
  List<Map<String, dynamic>> _shortlistCandidates = const [];
  String? _jobTitle;
  bool _enviandoRecordatorio = false;

  @override
  void initState() {
    super.initState();
    if (!widget._isCrear) _loadShortlist();
  }

  Future<void> _loadShortlist() async {
    final shortlist = await getShortlist(widget.shortlistId!);
    final candidates = await listShortlistCandidatesWithProfiles(widget.shortlistId!);
    if (shortlist != null) {
      final job = await Supabase.instance.client
          .from('jobs')
          .select('title')
          .eq('id', shortlist['job_id'])
          .maybeSingle();
      _jobTitle = job?['title']?.toString();
    }
    if (!mounted) return;
    setState(() {
      _shortlist = shortlist;
      _shortlistCandidates = candidates;
      _loadingVer = false;
    });
  }

  List<Map<String, dynamic>> get _sortedPipeline {
    final list = List<Map<String, dynamic>>.from(widget.pipelineCandidates ?? const []);
    list.sort((a, b) {
      final sa = (a['match_score'] as num?) ?? -1;
      final sb = (b['match_score'] as num?) ?? -1;
      return sb.compareTo(sa);
    });
    return list;
  }

  Future<void> _continuar() async {
    if (_selected.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    final chosen = _sortedPipeline.where((c) => _selected.contains(c['id'].toString())).toList();
    try {
      final shortlist = await createShortlist(
        jobId: widget.jobId!,
        clientId: widget.clientId,
        selectedPipelineCandidates: chosen,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(
          builder: (_) => HeadhunterShortlistScreen.ver(shortlistId: shortlist['id'].toString()),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
    }
  }

  Future<void> _marcarEnviada() async {
    final shortlist = await markShortlistSent(widget.shortlistId!);
    if (!mounted) return;
    setState(() => _shortlist = shortlist);
  }

  /// Abre WhatsApp o el mail del propio headhunter con un recordatorio
  /// pre-armado — nunca manda nada por su cuenta: el headhunter revisa y
  /// aprieta enviar en su propia app. `contact_channel` del cliente decide
  /// el canal (whatsapp → wa.me, cualquier otra cosa → mailto).
  Future<void> _enviarRecordatorio() async {
    final clientId = _shortlist?['client_id']?.toString();
    if (clientId == null) {
      _mostrarAviso(tr('Esta shortlist no tiene un cliente vinculado.'));
      return;
    }
    setState(() => _enviandoRecordatorio = true);
    final cliente = await getHeadhunterClient(clientId);
    if (!mounted) return;
    setState(() => _enviandoRecordatorio = false);
    if (cliente == null) {
      _mostrarAviso(tr('No pudimos encontrar los datos de contacto del cliente.'));
      return;
    }

    final puesto = _jobTitle ?? tr('la búsqueda');
    final contacto = (cliente['contact_first_name'] as String?)?.trim() ?? '';
    final mensaje = 'Hola $contacto, te escribo para saber si tuviste chance '
        'de revisar la shortlist de $puesto (${_shortlistCandidates.length} '
        'candidatos) que te enviamos. ¡Quedo atento a tu feedback!';

    final channel = (cliente['contact_channel'] as String?) ?? 'email';
    Uri uri;
    if (channel == 'whatsapp') {
      final phone = (cliente['contact_phone'] as String?)?.replaceAll(RegExp(r'[^0-9+]'), '') ?? '';
      uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(mensaje)}');
    } else {
      final email = (cliente['contact_email'] as String?) ?? '';
      uri = Uri(
        scheme: 'mailto',
        path: email,
        query: 'subject=${Uri.encodeComponent('Shortlist: $puesto')}&body=${Uri.encodeComponent(mensaje)}',
      );
    }

    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _mostrarAviso('No pudimos abrir ${channel == 'whatsapp' ? 'WhatsApp' : 'tu app de mail'}.');
    }
  }

  void _mostrarAviso(String mensaje) {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        content: Text(mensaje),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).size.width >= 1100) {
      return widget._isCrear ? _deskCrear() : _deskVer();
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: SafeArea(
          bottom: false,
          child: widget._isCrear ? _crearBody() : _verBody(),
        ),
      ),
    );
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  Widget _deskHero({required String titulo, required String bajada, required Widget derecha}) =>
      Container(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 28),
        decoration: cpTarjeta(poster: true, color: cpVioleta, radio: 28),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
                right: 140,
                top: -80,
                child: hhCarta(const Color(0x66FFFFFF), 0.24, w: 170, h: 200)),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      hhChip('📋 ${tr('Shortlist')}', cpInk, const Color(0xFFFFFFFF)),
                      const SizedBox(height: 8),
                      Text(titulo,
                          style: const TextStyle(
                              fontFamily: MpTokens.serif,
                              fontSize: 39.5,
                              height: 1,
                              letterSpacing: -1,
                              color: cpInk)),
                      const SizedBox(height: 6),
                      Text(bajada, style: const TextStyle(fontSize: 15, color: cpInk)),
                    ],
                  ),
                ),
                derecha,
              ],
            ),
          ],
        ),
      );

  Widget _deskContador(int n, String t) => Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cpInk, width: 1.5),
        ),
        child: Column(
          children: [
            Text('$n',
                style: const TextStyle(
                    fontFamily: MpTokens.serif, fontSize: 38, height: 1, color: cpInk)),
            Text(t,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: cpInk)),
          ],
        ),
      );

  Widget _deskBarra(List<Widget> hijos) => Container(
        margin: const EdgeInsets.only(top: 24),
        padding: const EdgeInsets.fromLTRB(22, 16, 16, 16),
        decoration: BoxDecoration(
          color: cpInk,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(children: hijos),
      );

  Widget _deskGrilla(List<Widget> tarjetas) => LayoutBuilder(builder: (context, c) {
        const gap = 18.0;
        final w = (c.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final t in tarjetas) SizedBox(width: w, child: t)],
        );
      });

  Widget _deskTarjeta(Map<String, dynamic> c, int i,
      {bool? elegido, VoidCallback? onTap, bool conNota = false}) {
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : tr('Candidato');
    final headline = (profile['headline'] as String?)?.trim() ?? '';
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final match = c['match_score'] as num?;
    final note = (c['note'] as String?)?.trim() ?? '';
    final on = elegido == true;
    return cpClic(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: on ? cpInk : const Color(0xFFE2E5EA), width: on ? 2 : 1),
          boxShadow: on ? const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))] : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                hhAvatar(name, foto: avatar, tam: 56, fondo: hhSuaves[i % hhSuaves.length]),
                const Spacer(),
                if (elegido != null)
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? cpInk : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: cpInk, width: 1.5),
                    ),
                    child: on
                        ? const Icon(CupertinoIcons.checkmark,
                            size: 15, color: Color(0xFFFFFFFF))
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: MpTokens.serif, fontSize: 22.5, color: cpInk)),
            Text(headline.isEmpty ? ' ' : headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, color: Color(0xFF6B7585))),
            if (match != null) ...[
              const SizedBox(height: 10),
              hhChip('✦ ${tr('Match IA')} ${(match * 100).round()}%',
                  const Color(0xFFDDF6EA), const Color(0xFF065F46)),
            ],
            if (conNota) ...[
              if (note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F5F7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text('📝 $note',
                      style: const TextStyle(
                          fontSize: 13.5, height: 1.45, color: cpTexto2)),
                ),
              ],
              const SizedBox(height: 10),
              cpClic(
                onTap: () => _editarNota(c),
                child: Text(note.isEmpty ? tr('+ Agregar nota') : tr('Editar nota'),
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: MpTokens.primary)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _deskCrear() {
    final candidatos = _sortedPipeline;
    return CandPaginaCompu(
      titulo: tr('Crear shortlist'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _deskHero(
            titulo: tr('Crear shortlist'),
            bajada: tr('Seleccioná los mejores candidatos para presentar a tu cliente.'),
            derecha: _deskContador(_selected.length, tr('seleccionados')),
          ),
          const SizedBox(height: 24),
          if (candidatos.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              decoration: cpTarjeta(),
              child: Column(
                children: [
                  cpIcono('👥', tam: 60, fondo: const Color(0xFFEDE7FF)),
                  const SizedBox(height: 14),
                  Text(tr('Sin candidatos en el pipeline'),
                      style: const TextStyle(
                          fontFamily: MpTokens.serif, fontSize: 24, color: cpInk)),
                  const SizedBox(height: 6),
                  Text(tr('Agregá candidatos a esta búsqueda antes de armar una shortlist.'),
                      style: const TextStyle(fontSize: 15, color: cpTexto2)),
                ],
              ),
            )
          else
            _deskGrilla([
              for (var i = 0; i < candidatos.length; i++)
                Builder(builder: (_) {
                  final id = candidatos[i]['id'].toString();
                  final on = _selected.contains(id);
                  return _deskTarjeta(candidatos[i], i,
                      elegido: on,
                      onTap: () => setState(
                          () => on ? _selected.remove(id) : _selected.add(id)));
                }),
            ]),
          _deskBarra([
            Text(
                tr(_selected.length == 1 ? '1 seleccionado' : '{1} seleccionados',
                    {'1': _selected.length}),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFFFFFFF))),
            const Spacer(),
            cpPildora(tr('Cancelar'), () => Navigator.of(context).maybePop(), alto: 46),
            const SizedBox(width: 10),
            cpPildora('${tr('Crear borrador')} →', _selected.isEmpty ? null : _continuar,
                alto: 46, fondo: cpAmarillo, cargando: _guardando),
          ]),
        ],
      ),
    );
  }

  Widget _deskVer() {
    if (_loadingVer) {
      return const CupertinoPageScaffold(
        backgroundColor: cpFondo,
        child: Center(child: CupertinoActivityIndicator(radius: 15)),
      );
    }
    final shortlist = _shortlist;
    if (shortlist == null) {
      return CandPaginaCompu(
        titulo: tr('Shortlist'),
        child: Text(tr('No se encontró la shortlist.'),
            style: const TextStyle(fontSize: 16, color: cpInk)),
      );
    }
    final enviada = (shortlist['status'] as String? ?? 'draft') == 'sent';
    return CandPaginaCompu(
      titulo: tr('Shortlist'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _deskHero(
            titulo: (_jobTitle ?? '').trim().isEmpty ? tr('Shortlist') : _jobTitle!,
            bajada: enviada
                ? tr('Enviada al cliente. Registrá su feedback cuando te responda.')
                : tr('Copiala, mandásela a tu cliente por mail o WhatsApp y después marcala como enviada.'),
            derecha: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                hhChip(enviada ? tr('Enviada') : tr('Borrador'),
                    enviada ? const Color(0xFFDDF6EA) : const Color(0xFFFFFFFF),
                    enviada ? const Color(0xFF065F46) : cpInk),
                const SizedBox(height: 10),
                _deskContador(_shortlistCandidates.length, tr('candidatos')),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _deskGrilla([
            for (var i = 0; i < _shortlistCandidates.length; i++)
              _deskTarjeta(_shortlistCandidates[i], i, conNota: true),
          ]),
          _deskBarra([
            Expanded(
              child: Text(
                enviada
                    ? tr('Registrá el feedback una vez que tengas la respuesta del cliente.')
                    : tr('1. Copiá la shortlist. 2. Mandásela a tu cliente por mail o WhatsApp. 3. Marcala como enviada y registrá su feedback.'),
                style: const TextStyle(fontSize: 14, color: Color(0xBFFFFFFF)),
              ),
            ),
            const SizedBox(width: 12),
            if (enviada) ...[
              cpPildora(tr('Enviar recordatorio'),
                  _enviandoRecordatorio ? null : _enviarRecordatorio,
                  alto: 46, cargando: _enviandoRecordatorio),
              const SizedBox(width: 10),
              cpPildora(
                  '${tr('Ver feedback')} →',
                  () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => HeadhunterShortlistFeedbackScreen(
                              shortlistId: widget.shortlistId!),
                        ),
                      ),
                  alto: 46,
                  fondo: cpAmarillo),
            ] else ...[
              cpPildora('⧉ ${tr('Copiar para el cliente')}', _copiarParaCliente,
                  alto: 46),
              const SizedBox(width: 10),
              cpPildora('${tr('Marcar como enviada')} →', _marcarEnviada,
                  alto: 46, fondo: cpAmarillo),
            ],
          ]),
        ],
      ),
    );
  }

  /// Arma un texto con la shortlist para pegar en un mail o WhatsApp al
  /// cliente (1/12/2026). Mploya todavía no le manda la shortlist al cliente
  /// por su cuenta: así el paso "mandársela" queda claro y concreto.
  /// Usa los datos que ve el headhunter (un confidencial sigue sin nombre).
  Future<void> _copiarParaCliente() async {
    final b = StringBuffer();
    final puesto = (_jobTitle ?? '').trim();
    b.writeln(puesto.isEmpty
        ? tr('Candidatos seleccionados')
        : tr('Candidatos para {1}', {'1': puesto}));
    b.writeln();
    for (var i = 0; i < _shortlistCandidates.length; i++) {
      final c = _shortlistCandidates[i];
      final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
      final nombre = (profile['name'] as String?)?.trim() ?? '';
      final titular = (profile['headline'] as String?)?.trim() ?? '';
      final nota = (c['note'] as String?)?.trim() ?? '';
      b.write('${i + 1}. ${nombre.isEmpty ? tr('Candidato') : nombre}');
      if (titular.isNotEmpty) b.write(' — $titular');
      b.writeln();
      if (nota.isNotEmpty) b.writeln('   $nota');
    }
    await Clipboard.setData(ClipboardData(text: b.toString().trim()));
    if (!mounted) return;
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Shortlist copiada')),
        content: Text(tr('Pegala en un mail o WhatsApp a tu cliente. Cuando se la mandes, marcala como enviada.')),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );
  }

  // ── Crear ───────────────────────────────────────────────────────────────

  Widget _crearBody() {
    final s = context.mp;
    final candidates = _sortedPipeline;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MpTokens.screenPadding, MpTokens.space8, MpTokens.screenPadding, 0,
          ),
          child: MpHeader(
            title: tr('Crear shortlist'),
            subtitle: tr('Seleccioná los mejores candidatos para presentar a tu cliente.'),
            onBack: () => Navigator.of(context).maybePop(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MpTokens.screenPadding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(tr('Seleccionados '), style: MpTokens.caption.copyWith(color: s.textSecondary)),
              Text('${_selected.length}',
                  style: MpTokens.bodyStrong.copyWith(color: s.accent)),
              Text(' / ${candidates.length}',
                  style: MpTokens.caption.copyWith(color: s.textSecondary)),
            ],
          ),
        ),
        const SizedBox(height: MpTokens.space8),
        Expanded(
          child: candidates.isEmpty
              ? MpEmptyState(
                  icon: CupertinoIcons.person_3,
                  title: tr('Sin candidatos en el pipeline'),
                  message: tr('Agregá candidatos a esta búsqueda antes de armar una shortlist.'),
                  actionLabel: tr('Buscar talento'),
                  onAction: () => Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                          builder: (_) => const HeadhunterTalentPoolScreen())),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    MpTokens.screenPadding, 0, MpTokens.screenPadding, MpTokens.space24,
                  ),
                  children: [for (final c in candidates) _selectableRow(c)],
                ),
        ),
        _crearFooter(),
      ],
    );
  }

  Widget _selectableRow(Map<String, dynamic> c) {
    final s = context.mp;
    final id = c['id'].toString();
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : 'Candidato';
    final headline = (profile['headline'] as String?)?.trim();
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final video = (profile['video_url'] as String?)?.trim();
    final matchScore = c['match_score'] as num?;
    final selected = _selected.contains(id);

    return Padding(
      padding: const EdgeInsets.only(bottom: MpTokens.space8),
      child: MpCard(
        onTap: () => setState(() => selected ? _selected.remove(id) : _selected.add(id)),
        highlighted: selected,
        child: Row(
          children: [
            MpCheckbox(value: selected, onChanged: (_) {
              setState(() => selected ? _selected.remove(id) : _selected.add(id));
            }),
            const SizedBox(width: MpTokens.space12),
            HeadhunterCandidateThumb(name: name, avatarUrl: avatar, videoUrl: video, size: 46),
            const SizedBox(width: MpTokens.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, style: MpTokens.title.copyWith(color: s.text, fontSize: 15)),
                  if (headline != null && headline.isNotEmpty)
                    Text(headline, style: MpTokens.caption.copyWith(color: s.textSecondary)),
                ],
              ),
            ),
            if (matchScore != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${(matchScore * 100).round()}%',
                      style: MpTokens.bodyStrong.copyWith(color: MpTokens.successDeep)),
                  Text(tr('Match IA'), style: MpTokens.micro.copyWith(color: s.textTertiary)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _crearFooter() {
    final s = context.mp;
    return Container(
      padding: EdgeInsets.fromLTRB(
        MpTokens.screenPadding, MpTokens.space12, MpTokens.screenPadding,
        MediaQuery.of(context).padding.bottom + MpTokens.space12,
      ),
      decoration: BoxDecoration(color: s.card, border: Border(top: BorderSide(color: s.border))),
      child: Row(
        children: [
          Expanded(
            child: MpButton(
              label: tr('Cancelar'),
              variant: MpButtonVariant.neutral,
              expand: true,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            flex: 2,
            child: MpButton(
              label: tr('Crear borrador'),
              trailingArrow: true,
              expand: true,
              loading: _guardando,
              onPressed: _selected.isEmpty ? null : _continuar,
            ),
          ),
        ],
      ),
    );
  }

  // ── Ver ────────────────────────────────────────────────────────────────

  Widget _verBody() {
    if (_loadingVer) {
      return const Center(child: CupertinoActivityIndicator(radius: 15));
    }
    final s = context.mp;
    final shortlist = _shortlist;
    if (shortlist == null) {
      return Center(child: Text(tr('No se encontró la shortlist.')));
    }
    final status = shortlist['status'] as String? ?? 'draft';
    final isSent = status == 'sent';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MpTokens.screenPadding, MpTokens.space8, MpTokens.screenPadding, 0,
          ),
          child: MpHeader(
            title: tr('Shortlist'),
            subtitle: '${_shortlistCandidates.length} candidatos',
            onBack: () => Navigator.of(context).maybePop(),
            actions: [
              MpStatusBadge(
                label: isSent ? 'Enviada' : 'Borrador',
                status: isSent ? MpStatus.active : MpStatus.neutral,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              MpTokens.screenPadding, MpTokens.space12, MpTokens.screenPadding, MpTokens.space24,
            ),
            children: [
              if (isSent) ...[
                MpBanner(
                  icon: CupertinoIcons.paperplane_fill,
                  title: tr('Enviada al cliente'),
                  message: tr('Registrá el feedback una vez que tengas la respuesta del cliente.'),
                  actionLabel: tr('Ver feedback'),
                  onAction: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                      builder: (_) => HeadhunterShortlistFeedbackScreen(shortlistId: widget.shortlistId!),
                    ),
                  ),
                ),
                const SizedBox(height: MpTokens.space12),
                MpButton(
                  label: tr('Enviar recordatorio'),
                  icon: CupertinoIcons.bell,
                  variant: MpButtonVariant.outline,
                  expand: true,
                  loading: _enviandoRecordatorio,
                  onPressed: _enviandoRecordatorio ? null : _enviarRecordatorio,
                ),
                const SizedBox(height: MpTokens.space16),
              ],
              for (final c in _shortlistCandidates) ...[
                _shortlistCard(c),
                const SizedBox(height: MpTokens.space12),
              ],
            ],
          ),
        ),
        if (!isSent)
          Container(
            padding: EdgeInsets.fromLTRB(
              MpTokens.screenPadding, MpTokens.space12, MpTokens.screenPadding,
              MediaQuery.of(context).padding.bottom + MpTokens.space12,
            ),
            decoration: BoxDecoration(color: s.card, border: Border(top: BorderSide(color: s.border))),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MpButton(
                  label: tr('Copiar para el cliente'),
                  icon: CupertinoIcons.doc_on_doc,
                  variant: MpButtonVariant.neutral,
                  expand: true,
                  onPressed: _copiarParaCliente,
                ),
                const SizedBox(height: MpTokens.space8),
                MpButton(
                  label: tr('Marcar como enviada'),
                  icon: CupertinoIcons.paperplane_fill,
                  expand: true,
                  size: MpButtonSize.large,
                  onPressed: _marcarEnviada,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _shortlistCard(Map<String, dynamic> c) {
    final s = context.mp;
    final profile = (c['profile'] as Map<String, dynamic>?) ?? const {};
    final name = (profile['name'] as String?)?.trim().isNotEmpty == true
        ? profile['name'].toString()
        : 'Candidato';
    final headline = (profile['headline'] as String?)?.trim();
    final avatar = (profile['avatar_url'] as String?)?.trim();
    final video = (profile['video_url'] as String?)?.trim();
    final matchScore = c['match_score'] as num?;
    final note = (c['note'] as String?)?.trim();

    return MpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HeadhunterCandidateThumb(name: name, avatarUrl: avatar, videoUrl: video, size: 48),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name, style: MpTokens.title.copyWith(color: s.text)),
                    if (headline != null && headline.isNotEmpty)
                      Text(headline, style: MpTokens.caption.copyWith(color: s.textSecondary)),
                  ],
                ),
              ),
              if (matchScore != null)
                Text('${(matchScore * 100).round()}%',
                    style: MpTokens.bodyStrong.copyWith(color: MpTokens.successDeep)),
            ],
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: MpTokens.space12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(MpTokens.space12),
              decoration: BoxDecoration(
                color: s.tint(MpTokens.success, alpha: 0.08),
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
              ),
              child: Text(note, style: MpTokens.caption.copyWith(color: MpTokens.successDeep)),
            ),
          ],
          const SizedBox(height: MpTokens.space8),
          GestureDetector(
            onTap: () => _editarNota(c),
            child: Text(
              note == null || note.isEmpty ? tr('+ Agregar nota') : tr('Editar nota'),
              style: MpTokens.label.copyWith(color: s.accent),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editarNota(Map<String, dynamic> c) async {
    final controller = TextEditingController(text: (c['note'] as String?) ?? '');
    final result = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr('Nota del candidato')),
        content: Padding(
          padding: const EdgeInsets.only(top: MpTokens.space8),
          child: CupertinoTextField(controller: controller, maxLines: 3),
        ),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancelar'))),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
    if (result == null) return;
    await setShortlistCandidateNote(c['id'].toString(), result);
    _loadShortlist();
  }
}
