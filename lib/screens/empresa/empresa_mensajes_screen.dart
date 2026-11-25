import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;

import '../../models/models.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../widgets/ds/mp_desk.dart';
import '../chat_inmail_screen.dart';
import 'empresa_mensajes_data.dart';
import '../../widgets/empresa/empresa_header_actions.dart';
import '../../l10n/tr.dart';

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

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData!;
      _loading = false;
      return;
    }
    _load();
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
      return MpSurface(style: MpSurfaceStyle.light, child: _dosPaneles());
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: SafeArea(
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

  // ── Escritorio: lista + conversación (rediseño 24/11/2026) ──────────────────

  Widget _dosPaneles() {
    final d = MpDesk.of(context);
    final visibles = _visibles;
    final abierta = _abierta;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        0,
        MpTokens.screenPadding,
        MpTokens.space16,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 360,
            decoration: BoxDecoration(
              color: d.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: d.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: MpTextField(
                    controller: _buscador,
                    placeholder: tr('Buscar conversación…'),
                    icon: CupertinoIcons.search,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: MpSegmentedFilter(
                    options: [
                      MpFilterOption(tr('Todos'),
                          count: _data.conversaciones.length),
                      MpFilterOption(tr('Sin leer'),
                          count: _data.totalSinLeer),
                    ],
                    selectedIndex: _filtro,
                    onChanged: (i) => setState(() => _filtro = i),
                  ),
                ),
                Container(height: 1, color: d.border),
                Expanded(
                  child: visibles.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _data.conversaciones.isEmpty
                                  ? tr('Todavía no tenés conversaciones')
                                  : tr('Sin resultados'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13.5, color: d.text2),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(6),
                          itemCount: visibles.length,
                          itemBuilder: (context, i) =>
                              _filaEscritorio(visibles[i]),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: d.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: d.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: abierta == null
                  ? _sinConversacion()
                  : ChatInmailScreen(
                      key: ValueKey(abierta.otroId),
                      targetUser: NexUser(
                        id: abierta.otroId,
                        name: abierta.nombre,
                        headline: abierta.headline,
                        avatarUrl: abierta.avatar,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sinConversacion() {
    final d = MpDesk.of(context);
    return Center(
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
            tr('Elegí una conversación'),
            style: TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 26,
              letterSpacing: -0.4,
              color: d.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Tus mensajes con candidatos aparecen acá.'),
            style: TextStyle(fontSize: 13.5, color: d.text2),
          ),
        ],
      ),
    );
  }

  Widget _filaEscritorio(Conversacion c) {
    final d = MpDesk.of(context);
    final activa = _abierta?.otroId == c.otroId;
    final noLeido = c.sinLeer > 0;
    final nombre = c.confidencial ? tr('Candidato confidencial') : c.nombre;
    return _FilaHover(
      selected: activa,
      onTap: () {
        setState(() => _abierta = c);
        // Al abrirla se marcan leídos: se refresca el contador al rato.
        if (noLeido) {
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) _load(silencioso: true);
          });
        }
      },
      child: Row(
        children: [
          c.confidencial
              ? Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF1EBFE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    CupertinoIcons.lock_fill,
                    size: 17,
                    color: Color(0xFF7C3AED),
                  ),
                )
              : MpInitialsAvatar(name: c.nombre, size: 42, imageUrl: c.avatar),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              noLeido ? FontWeight.w700 : FontWeight.w600,
                          color: d.text,
                        ),
                      ),
                    ),
                    Text(
                      c.hora,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: noLeido ? d.accent : d.text3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.ultimoMensaje,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: noLeido ? d.text : d.text2,
                          fontWeight:
                              noLeido ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (noLeido) ...[
                      const SizedBox(width: 8),
                      Container(
                        constraints: const BoxConstraints(minWidth: 18),
                        height: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: d.accent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          '${c.sinLeer}',
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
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

  Widget _encabezado() {
    final s = context.mp;
    final sinLeer = _data.totalSinLeer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Mensajes'), style: MpTokens.h1.copyWith(color: s.text)),
                const SizedBox(height: MpTokens.space4),
                Text(
                  sinLeer > 0
                      ? tr('{1} sin leer', {'1': sinLeer})
                      : tr('Comunicate con el talento y avanzá en el proceso.'),
                  style: MpTokens.body.copyWith(
                    color: sinLeer > 0 ? MpTokens.primary : s.textSecondary,
                    fontSize: 14,
                    fontWeight:
                        sinLeer > 0 ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          // Campanita + "Tu empresa" (navegación nueva, nov 2026). El
          // refresco manual se hace deslizando hacia abajo o desde el panel.
          const SizedBox(width: MpTokens.space8),
          const EmpresaHeaderActions(),
        ],
      ),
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
          MpSegmentedFilter(
            options: [
              MpFilterOption(tr('Todos'), count: _data.conversaciones.length),
              MpFilterOption(tr('Sin leer'), count: _data.totalSinLeer),
            ],
            selectedIndex: _filtro,
            onChanged: (i) => setState(() => _filtro = i),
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
          padding: const EdgeInsets.fromLTRB(
            MpTokens.screenPadding,
            0,
            MpTokens.screenPadding,
            MpTokens.space20,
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

class _FilaHover extends StatefulWidget {
  const _FilaHover({
    required this.child,
    required this.onTap,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool selected;

  @override
  State<_FilaHover> createState() => _FilaHoverState();
}

class _FilaHoverState extends State<_FilaHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = MpDesk.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? const Color(0xFFFFF4D6)
                : (_hover ? d.hover : const Color(0x00000000)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
