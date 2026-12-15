import '../../widgets/empresa/agendar_entrevista_sheet.dart';
import 'package:flutter/cupertino.dart';
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/ds/mp_nav.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../models/models.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../chat_inmail_screen.dart';
import '../../navigation/main_navigation.dart' show requestEmpresaTabNotifier;
import '../../services/application_stage_service.dart';
import '../../widgets/empresa/cambio_etapa_sheet.dart';
import 'empresa_candidato_perfil_screen.dart';
import '../profile_screen.dart';
import 'empresa_pipeline_screen.dart';
import 'empresa_mensajes_data.dart';
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../l10n/tr.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../utils/user_columns.dart';
import '../freelancer/freelancer_perfil_screen.dart';
import '../../widgets/freelancer/freelancer_ui.dart' show esFreelancer;

/// Mensajes de Empresa — lista de conversaciones a pantalla completa.
///
/// DERIVACIÓN CONTROLADA de `mensaes especiales.png` (38. Mensajes), que es de
/// escritorio y tiene tres columnas. En móvil se toma SÓLO la columna de
/// conversaciones y se lleva a pantalla completa; al tocar una, el chat abre
/// también a pantalla completa (`ChatInmailScreen`, la lógica que ya existe).
///
/// Sin conversaciones inventadas: todo sale de `messages` + `users`.
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
class EmpresaMensajesScreen extends StatefulWidget {
  final MensajesData? previewData;

  const EmpresaMensajesScreen({super.key, this.previewData});

  @override
  State<EmpresaMensajesScreen> createState() => _EmpresaMensajesScreenState();
}

class _EmpresaMensajesScreenState extends State<EmpresaMensajesScreen> {
  MensajesData _data = MensajesData.empty;
  bool _loading = true;

  final _buscador = TextEditingController();
  String _query = '';

  /// 0 = Todos · 1 = Sin leer
  int _filtro = 0;

  /// Conversación abierta en el panel derecho (solo escritorio).
  Conversacion? _abierta;
  bool _hayContactos = false;

  /// Postulación de cada candidato (para etapa y vacante en la compu).
  Map<String, CandidatoPipeline> _postulaciones = const {};

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData!;
      _loading = false;
      return;
    }
    _load();
    _contactosParaEscribir().then((c) {
      if (mounted && c.isNotEmpty) setState(() => _hayContactos = true);
    });
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  /// [silencioso]: refresca contadores sin tapar la pantalla con el
  /// indicador de carga (al abrir una conversación en escritorio).
  Future<void> _load({bool silencioso = false}) async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    if (!silencioso) setState(() => _loading = true);
    final data = await loadEmpresaConversaciones();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
    // La etapa puede haber cambiado en Candidatos mientras esta pestaña
    // seguía abierta: se vuelve a leer en cada refresco.
    _loadPostulaciones();
  }

  List<Conversacion> get _visibles {
    var lista = _data.conversaciones;
    if (_filtro == 1) {
      lista = lista.where((c) => c.sinLeer > 0).toList();
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      lista = lista
          .where((c) =>
              c.nombre.toLowerCase().contains(q) ||
              c.ultimoMensaje.toLowerCase().contains(q))
          .toList();
    }
    return lista;
  }

  /// Personas a las que se les puede escribir aunque todavía no haya
  /// conversación: perfiles guardados y conexiones aceptadas. Sin relleno: si
  /// no hay ninguna, la hoja lo dice y lleva a buscar gente.
  Future<List<Map<String, dynamic>>> _contactosParaEscribir() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return const [];
    final ids = <String>{};
    try {
      final guardados = await client
          .from('saved_profiles')
          .select('saved_user_id')
          .eq('user_id', uid);
      for (final r in guardados) {
        final id = r['saved_user_id']?.toString();
        if (id != null && id.isNotEmpty) ids.add(id);
      }
    } catch (e) {
      debugPrint('mensajes · saved_profiles: $e');
    }
    try {
      final conexiones = await client
          .from('connections')
          .select('requester_id, addressee_id, status')
          .or('requester_id.eq.$uid,addressee_id.eq.$uid')
          .eq('status', 'accepted');
      for (final r in conexiones) {
        final a = r['requester_id']?.toString() ?? '';
        final b = r['addressee_id']?.toString() ?? '';
        final otro = a == uid ? b : a;
        if (otro.isNotEmpty) ids.add(otro);
      }
    } catch (e) {
      debugPrint('mensajes · connections: $e');
    }
    ids.remove(uid);
    if (ids.isEmpty) return const [];
    try {
      return List<Map<String, dynamic>>.from(
        await client
            .from('accessible_user_profiles')
            .select(kUserColumns)
            .inFilter('id', ids.toList()),
      );
    } catch (e) {
      debugPrint('mensajes · perfiles: $e');
      return const [];
    }
  }

  Future<void> _nuevoMensaje() async {
    final elegido = await showCupertinoDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _HojaNuevoMensaje(cargar: _contactosParaEscribir),
    );
    if (elegido == null || !mounted) return;
    final c = Conversacion(
      otroId: elegido['id'].toString(),
      nombre: elegido['name']?.toString() ?? '',
      headline: elegido['headline']?.toString() ?? '',
      avatar: (elegido['avatar_url']?.toString().isNotEmpty ?? false)
          ? elegido['avatar_url'].toString()
          : null,
      confidencial:
          empresaMensajeEsConfidencial(elegido['account_type']?.toString()),
      tipo: (elegido['account_type']?.toString() ?? '').toLowerCase(),
      ultimoMensaje: '',
    );
    if (MpShellScope.isDesktop(context)) {
      setState(() => _abierta = c);
    } else {
      await _abrirChat(c);
    }
  }

  Future<void> _abrirChat(Conversacion c) async {
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ChatInmailScreen(
          targetUser: NexUser(
            id: c.otroId,
            name: c.nombre,
            headline: c.headline,
            avatarUrl: c.avatar,
          ),
        ),
      ),
    );
    // Al volver puede haber cambiado el estado de lectura.
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (MpShellScope.isDesktop(context) && !_loading) {
      return MpSurface(style: MpSurfaceStyle.light, child: _tresColumnas());
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
        top: false,
        bottom: false,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : Column(
                children: [
                  if (!MpShellScope.isDesktop(context)) ...[
                    _encabezado(),
                    const SizedBox(height: MpTokens.space12),
                  ],
                  _buscadorYFiltros(),
                  const SizedBox(height: MpTokens.space12),
                  Expanded(child: _lista()),
                ],
              ),
      ),
    );
  }

  // ── Escritorio: tres columnas (muestra aprobada 26/11/2026) ───────────────

  static const Map<EtapaPipeline, Color> _colorEtapa = {
    EtapaPipeline.nuevos: Color(0xFF3E8EE8),
    EtapaPipeline.vistos: Color(0xFF62CDE8),
    EtapaPipeline.entrevista: Color(0xFFFFC531),
    EtapaPipeline.oferta: Color(0xFFB9A7FF),
    EtapaPipeline.contratados: Color(0xFF7FE0B6),
    EtapaPipeline.descartados: Color(0xFFF59B8F),
  };

  static const _avatarFondos = [
    Color(0xFFDDF6EA),
    Color(0xFFEDE7FF),
    Color(0xFFFFF4D6),
    Color(0xFFE8F0FF),
  ];

  static String _iniciales(String nombre) {
    final p =
        nombre.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p[0][0] + p[1][0]).toUpperCase();
  }

  CandidatoPipeline? _postulacion(String userId) => _postulaciones[userId];

  Future<void> _loadPostulaciones() async {
    if (widget.previewData != null) return;
    try {
      final p = await loadEmpresaPipeline();
      if (!mounted) return;
      final m = <String, CandidatoPipeline>{};
      for (final c in p.candidatos) {
        m.putIfAbsent(c.usuario.id, () => c);
      }
      setState(() => _postulaciones = m);
    } catch (_) {}
  }

  Widget _tresColumnas() {
    final visibles = _visibles;
    final abierta = _abierta ?? (visibles.isNotEmpty ? visibles.first : null);
    final sinLeer = _data.totalSinLeer;
    final post = abierta == null ? null : _postulacion(abierta.otroId);
    final color = post == null
        ? const Color(0xFF3E8EE8)
        : _colorEtapa[post.etapa]!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        MpTokens.space16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Spacer(),
              if (sinLeer > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC531),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: MpTokens.ink, width: 1.5),
                    boxShadow: MpTokens.hardShadow(y: 4),
                  ),
                  child: Text(
                    tr(sinLeer == 1
                        ? '1 mensaje sin leer'
                        : '{1} mensajes sin leer', {'1': sinLeer}),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: MpTokens.ink,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 320, child: _columnaLista(visibles, abierta)),
                const SizedBox(width: 20),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: MpTokens.lightCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: MpTokens.lightBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: abierta == null
                        ? _sinConversacion()
                        : ChatInmailScreen(
                            key: ValueKey(abierta.otroId),
                            embedded: true,
                            headerColor: color,
                            targetUser: NexUser(
                              id: abierta.otroId,
                              name: abierta.confidencial
                                  ? tr('Candidato confidencial')
                                  : abierta.nombre,
                              headline: abierta.headline,
                              avatarUrl:
                                  abierta.confidencial ? null : abierta.avatar,
                            ),
                            headerActions: [
                              MpButton(
                                label: tr('Agendar entrevista'),
                                icon: CupertinoIcons.calendar,
                                variant: MpButtonVariant.outline,
                                size: MpButtonSize.small,
                                onPressed: () async {
                                  final nombre = abierta.confidencial
                                      ? tr('Candidato confidencial')
                                      : abierta.nombre;
                                  final post = _postulaciones[abierta.otroId];
                                  final ok = await mostrarAgendarEntrevista(
                                    context,
                                    candidatoId: abierta.otroId,
                                    nombreCandidato: nombre,
                                    applicationId: post?.applicationId,
                                    jobId: post?.jobId,
                                    estadoActual: post?.etapa.status,
                                  );
                                  if (!ok || !context.mounted) return;
                                  _load(silencioso: true);
                                  showCupertinoDialog<void>(
                                    context: context,
                                    builder: (ctx) => CupertinoAlertDialog(
                                      title: Text(tr('Entrevista agendada')),
                                      content: Text(tr(
                                          'Le avisamos a {1} con la fecha y el link de la videollamada. La ves en Entrevistas.',
                                          {'1': nombre})),
                                      actions: [
                                        CupertinoDialogAction(
                                          isDefaultAction: true,
                                          onPressed: () => Navigator.pop(ctx),
                                          child: Text(tr('Entendido')),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                  ),
                ),
                if (abierta != null) ...[
                  const SizedBox(width: 20),
                  SizedBox(
                    width: 280,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: _fichaDesk(abierta, post, color),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _columnaLista(List<Conversacion> visibles, Conversacion? abierta) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Atajo sólo si hay a quién escribirle sin buscar su video
          // (perfiles guardados o conexiones). Si no, la lista vacía de la
          // hoja confundía.
          if (_hayContactos) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: MpButton(
                label: tr('Nuevo mensaje'),
                icon: CupertinoIcons.square_pencil,
                size: MpButtonSize.small,
                variant: MpButtonVariant.outline,
                onPressed: _nuevoMensaje,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: MpTokens.lightBorderStrong),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.search,
                    size: 17, color: MpTokens.lightTextTertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoTextField(
                    controller: _buscador,
                    placeholder: tr('Buscar conversación…'),
                    placeholderStyle: const TextStyle(
                      fontSize: 14,
                      color: MpTokens.lightTextTertiary,
                    ),
                    style: const TextStyle(fontSize: 14, color: MpTokens.ink),
                    decoration: null,
                    padding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: MpSegmentedFilter(
              options: [
                MpFilterOption(tr('Todos'), count: _data.conversaciones.length),
                MpFilterOption(tr('Sin leer'), count: _data.totalSinLeer),
              ],
              selectedIndex: _filtro,
              onChanged: (i) => setState(() => _filtro = i),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 6),
              children: [
                if (visibles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      _data.conversaciones.isEmpty
                          ? tr('Todavía no tenés conversaciones')
                          : tr('Sin resultados'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: MpTokens.lightTextSecondary,
                      ),
                    ),
                  ),
                for (var i = 0; i < visibles.length; i++)
                  _conversacionDesk(
                    visibles[i],
                    sel: abierta?.otroId == visibles[i].otroId,
                    fondo: _avatarFondos[i % _avatarFondos.length],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _conversacionDesk(Conversacion c,
      {required bool sel, required Color fondo}) {
    final nombre = c.confidencial ? tr('Candidato confidencial') : c.nombre;
    final noLeido = c.sinLeer > 0;
    final post = _postulacion(c.otroId);
    final foto = !c.confidencial && (c.avatar?.isNotEmpty ?? false);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          setState(() => _abierta = c);
          if (noLeido) {
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted) _load(silencioso: true);
            });
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFFFF4D6) : null,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: sel ? MpTokens.ink : const Color(0x00000000),
              width: 1.5,
            ),
            boxShadow: sel ? MpTokens.hardShadow(y: 4) : const [],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.confidencial ? const Color(0xFFEDE7FF) : fondo,
                  shape: BoxShape.circle,
                  border: Border.all(color: MpTokens.ink, width: 2),
                  image: foto
                      ? DecorationImage(
                          image: NetworkImage(c.avatar!),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: foto
                    ? null
                    : c.confidencial
                        ? const Icon(CupertinoIcons.lock_fill,
                            size: 17, color: MpTokens.ink)
                        : Text(
                            _iniciales(nombre),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: MpTokens.ink,
                            ),
                          ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            noLeido ? FontWeight.w700 : FontWeight.w600,
                        color: MpTokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.ultimoMensaje,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: noLeido
                            ? MpTokens.ink
                            : MpTokens.lightTextSecondary,
                        fontWeight:
                            noLeido ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    if (post != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: _colorEtapa[post.etapa],
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          post.etapa.etiqueta,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: MpTokens.ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    c.hora,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7585),
                    ),
                  ),
                  if (noLeido) ...[
                    const SizedBox(height: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: MpTokens.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${c.sinLeer}',
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ficha a la derecha: etapa, vacante y la próxima acción.
  Widget _fichaDesk(Conversacion c, CandidatoPipeline? post, Color color) {
    final nombre = c.confidencial ? tr('Candidato confidencial') : c.nombre;
    final foto = !c.confidencial && (c.avatar?.isNotEmpty ?? false);
    Widget fila(String k, Widget v) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEEF0F3))),
          ),
          child: Row(
            children: [
              Text(
                k,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF6B7585),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Align(alignment: Alignment.centerRight, child: v)),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: MpTokens.lightCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MpTokens.ink, width: 1.5),
        boxShadow: MpTokens.hardShadow(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 164,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 130,
                  child: ColoredBox(
                    color: color,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          right: 40,
                          top: 14,
                          child: Transform.rotate(
                            angle: -0.21,
                            child: Container(
                              width: 90,
                              height: 110,
                              decoration: BoxDecoration(
                                color: const Color(0x40FFFFFF),
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        if (post == null && (c.esEmpresa || c.esHeadhunter))
                          Positioned(
                            left: 16,
                            top: 14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xEBFFFFFF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                c.esEmpresa ? tr('Empresa') : tr('Headhunter'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: MpTokens.ink,
                                ),
                              ),
                            ),
                          ),
                        if (post != null)
                          Positioned(
                            left: 16,
                            top: 14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xEBFFFFFF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '● ${post.etapa.etiqueta}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: MpTokens.ink,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 0,
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDF6EA),
                      shape: BoxShape.circle,
                      border: Border.all(color: MpTokens.ink, width: 3),
                      image: foto
                          ? DecorationImage(
                              image: NetworkImage(c.avatar!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: foto
                        ? null
                        : Text(
                            _iniciales(nombre),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: MpTokens.ink,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 24,
                    height: 1.05,
                    letterSpacing: -0.5,
                    color: MpTokens.ink,
                  ),
                ),
                if (c.headline.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    c.headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: MpTokens.lightTextSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (post != null) ...[
                  fila(
                    tr('Vacante'),
                    Text(
                      post.vacante ?? '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: MpTokens.ink,
                      ),
                    ),
                  ),
                  fila(
                    tr('Etapa'),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        post.etapa.etiqueta,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: MpTokens.ink,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                // Empresa o headhunter: su perfil público, no la ficha de
                // candidato (que mostraba vacante/etapa vacías).
                MpButton(
                  label: c.esEmpresa
                      ? tr('Ver empresa')
                      : tr('Ver perfil completo'),
                  expand: true,
                  onPressed: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                      builder: (_) => c.esEmpresa || c.esHeadhunter
                          ? ProfileScreen(
                              user: NexUser(
                                id: c.otroId,
                                name: c.nombre,
                                headline: c.headline,
                                avatarUrl: c.avatar,
                                accountType: c.tipo,
                              ),
                            )
                          : esFreelancer(c.tipo)
                              ? FreelancerPerfilScreen(freelancerId: c.otroId)
                              : EmpresaCandidatoPerfilScreen(
                                  candidatoId: c.otroId),
                    ),
                  ),
                ),
                if (post != null &&
                    post.etapa != EtapaPipeline.contratados &&
                    post.etapa != EtapaPipeline.descartados) ...[
                  const SizedBox(height: 10),
                  MpButton(
                    label: tr('Mover de etapa'),
                    variant: MpButtonVariant.outline,
                    trailingArrow: true,
                    expand: true,
                    onPressed: () => _moverEtapa(post, nombre),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _moverEtapa(CandidatoPipeline c, String nombre) async {
    final eleccion = await mostrarCambioEtapa(
      context,
      nombreCandidato: nombre,
      estadoActual: c.etapa.status,
    );
    if (eleccion == null || !mounted) return;
    try {
      await setApplicationStage(
        applicationId: c.applicationId,
        status: eleccion.status,
        reason: eleccion.reason,
        notes: eleccion.notes,
      );
    } on StageChangeException catch (e) {
      if (!mounted) return;
      await showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('No se pudo mover')),
          content: Text(e.mensaje),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      );
      return;
    }
    await _loadPostulaciones();
  }

  Widget _sinConversacion() {
    final d = MpDesk.of(context);
    // 27/11/2026: antes repetía tres veces lo mismo ("Nuevo mensaje" arriba,
    // "Empezá una conversación" y otro "Nuevo mensaje" acá, estirado a todo
    // el ancho). Ahora un solo mensaje claro y una sola acción.
    final vacia = _data.conversaciones.isEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF4D6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                CupertinoIcons.chat_bubble_2_fill,
                size: 28,
                color: d.accent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              vacia
                  ? tr('Todavía no hablaste con nadie')
                  : tr('Elegí una conversación'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: MpTokens.serif,
                fontSize: 22.5,
                letterSpacing: -0.4,
                color: d.text,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                vacia
                    ? tr('Para escribirle a alguien, abrí su video o su perfil y tocá Mensaje.')
                    : tr('Tocá una conversación de la lista para leerla y responder.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.45, color: d.text2),
              ),
            ),
            if (vacia) ...[
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MpButton(
                    label: tr('Ver videos'),
                    icon: CupertinoIcons.play_rectangle,
                    onPressed: () => requestEmpresaTabNotifier.value = 0,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _encabezado() {
    // Celular (boceto 48): título serif y las acciones de empresa.
    return cpCabeceraMovil(
      context,
      tr('Mensajes'),
      acciones: const [EmpresaHeaderActions()],
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    );
  }

  Widget _buscadorYFiltros() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: MpTokens.screenPadding,
      ),
      child: Column(
        children: [
          MpTextField(
            controller: _buscador,
            placeholder: tr('Buscar conversación…'),
            icon: CupertinoIcons.search,
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: MpTokens.space12),
          Row(
            children: [
              cpFiltro('${tr('Todos')} ${_data.conversaciones.length}',
                  _filtro == 0, () => setState(() => _filtro = 0)),
              const SizedBox(width: 8),
              cpFiltro('${tr('Sin leer')} ${_data.totalSinLeer}', _filtro == 1,
                  () => setState(() => _filtro = 1)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lista() {
    final visibles = _visibles;

    if (visibles.isEmpty) {
      return SingleChildScrollView(
        child: MpEmptyState(
          icon: _data.error
              ? CupertinoIcons.exclamationmark_triangle
              : CupertinoIcons.chat_bubble_2,
          title: _data.error
              ? tr('No pudimos cargar tus mensajes')
              : (_data.conversaciones.isEmpty
                  ? tr('Todavía no tenés conversaciones')
                  : tr('Sin resultados')),
          message: _data.error
              ? tr('Revisá tu conexión y volvé a intentar.')
              : (_data.conversaciones.isEmpty
                  ? tr('Cuando escribas a un candidato desde el feed, la conversación aparece acá.')
                  : tr('Probá con otra búsqueda o cambiá el filtro.')),
          actionLabel: _data.error ? tr('Reintentar') : null,
          onAction: _data.error ? _load : null,
        ),
      );
    }

    // Deslizar hacia abajo actualiza (reemplaza al botón de refresco, que
    // dejó su lugar a la campanita y "Tu empresa").
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: _load),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            MpTokens.screenPadding,
            0,
            MpTokens.screenPadding,
            MpBottomNav.totalHeight(context) + 16,
          ),
          sliver: SliverList.separated(
            itemCount: visibles.length,
            separatorBuilder: (_, __) =>
                const SizedBox(height: MpTokens.space8),
            itemBuilder: (context, i) => _fila(visibles[i]),
          ),
        ),
      ],
    );
  }

  Widget _fila(Conversacion c) {
    final s = context.mp;
    final noLeido = c.sinLeer > 0;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.all(MpTokens.space12),
      onTap: () => _abrirChat(c),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Mismo criterio que Pipeline/Feed: un candidato confidencial no
          // muestra su nombre ni su foto real en la lista, aunque el chat que
          // se abre al tocar sigue usando el dato real (`_abrirChat`).
          c.confidencial
              ? const MpIconTile(
                  icon: CupertinoIcons.lock_fill,
                  color: MpTokens.catIndigo,
                  size: 46,
                )
              : MpAvatar(
                  name: c.nombre,
                  size: 46,
                  image: (c.avatar?.isNotEmpty ?? false)
                      ? NetworkImage(c.avatar!)
                      : null,
                ),
          const SizedBox(width: MpTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.confidencial ? tr('Candidato confidencial') : c.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.title.copyWith(
                          color: s.text,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: MpTokens.space8),
                    Text(
                      c.hora,
                      style: MpTokens.micro.copyWith(
                        color: noLeido ? MpTokens.primary : s.textTertiary,
                        fontWeight:
                            noLeido ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (!c.confidencial && c.headline.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    c.headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MpTokens.micro.copyWith(
                      color: MpTokens.primary,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (c.ultimoEsMio) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 4),
                        child: Icon(
                          CupertinoIcons.reply,
                          size: 12,
                          color: s.textTertiary,
                        ),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        c.ultimoMensaje,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: MpTokens.caption.copyWith(
                          color: noLeido ? s.text : s.textSecondary,
                          fontSize: 13,
                          fontWeight:
                              noLeido ? FontWeight.w600 : FontWeight.w400,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (noLeido) ...[
                      const SizedBox(width: MpTokens.space8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        constraints: const BoxConstraints(minWidth: 20),
                        decoration: BoxDecoration(
                          color: MpTokens.primary,
                          borderRadius:
                              BorderRadius.circular(MpTokens.radiusPill),
                        ),
                        child: Text(
                          '${c.sinLeer}',
                          textAlign: TextAlign.center,
                          style: MpTokens.micro.copyWith(
                            color: const Color(0xFFFFFFFF),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Hoja para elegir a quién escribirle: perfiles guardados y conexiones.
class _HojaNuevoMensaje extends StatefulWidget {
  const _HojaNuevoMensaje({required this.cargar});

  final Future<List<Map<String, dynamic>>> Function() cargar;

  @override
  State<_HojaNuevoMensaje> createState() => _HojaNuevoMensajeState();
}

class _HojaNuevoMensajeState extends State<_HojaNuevoMensaje> {
  List<Map<String, dynamic>>? _gente;
  String _q = '';

  @override
  void initState() {
    super.initState();
    widget.cargar().then((g) {
      if (mounted) setState(() => _gente = g);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gente = (_gente ?? const <Map<String, dynamic>>[])
        .where((u) =>
            _q.isEmpty ||
            (u['name']?.toString().toLowerCase() ?? '').contains(_q) ||
            (u['headline']?.toString().toLowerCase() ?? '').contains(_q))
        .toList();
    final alto = MediaQuery.sizeOf(context).height;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: alto * 0.8),
        child: Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F6FA),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: MpTokens.ink, width: 1.5),
            boxShadow: MpTokens.hardShadow(y: 6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Nuevo mensaje'),
                      style: const TextStyle(
                        fontFamily: MpTokens.serif,
                        fontSize: 24,
                        color: MpTokens.ink,
                      ),
                    ),
                  ),
                  cpCirculo(CupertinoIcons.xmark,
                      () => Navigator.of(context).pop(), tam: 38),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                tr('Elegí a quién escribirle: tus perfiles guardados y tus conexiones.'),
                style: const TextStyle(
                    fontSize: 13.5, color: MpTokens.lightTextSecondary),
              ),
              const SizedBox(height: 14),
              CupertinoSearchTextField(
                placeholder: tr('Buscar por nombre'),
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: _gente == null
                    ? const Padding(
                        padding: EdgeInsets.all(30),
                        child: CupertinoActivityIndicator(),
                      )
                    : gente.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  (_gente!.isEmpty)
                                      ? tr('Todavía no guardaste perfiles ni tenés conexiones.')
                                      : tr('Sin resultados'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 14, color: MpTokens.ink),
                                ),
                                if (_gente!.isEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    tr('Guardá a alguien desde Inicio o Talento, o tocá Mensaje en su video.'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        color: MpTokens.lightTextSecondary),
                                  ),
                                  const SizedBox(height: 14),
                                  MpButton(
                                    label: tr('Ir a Inicio'),
                                    size: MpButtonSize.small,
                                    trailingArrow: true,
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      requestEmpresaTabNotifier.value = 0;
                                    },
                                  ),
                                ],
                              ],
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: gente.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final u = gente[i];
                              final conf = empresaMensajeEsConfidencial(
                                  u['account_type']?.toString());
                              final nombre = conf
                                  ? tr('Candidato confidencial')
                                  : (u['name']?.toString() ?? '');
                              final foto = conf
                                  ? null
                                  : u['avatar_url']?.toString();
                              return GestureDetector(
                                onTap: () => Navigator.of(context).pop(u),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFFFF),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: MpTokens.lightBorder),
                                    ),
                                    child: Row(
                                      children: [
                                        MpInitialsAvatar(
                                          name: nombre,
                                          size: 40,
                                          imageUrl: (foto?.isNotEmpty ?? false)
                                              ? foto
                                              : null,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(nombre,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: MpTokens.ink)),
                                              if ((u['headline']
                                                          ?.toString() ??
                                                      '')
                                                  .isNotEmpty)
                                                Text(
                                                  u['headline'].toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontSize: 12.5,
                                                      color: MpTokens
                                                          .lightTextSecondary),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const Icon(CupertinoIcons.chevron_right,
                                            size: 15,
                                            color:
                                                MpTokens.lightTextTertiary),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
