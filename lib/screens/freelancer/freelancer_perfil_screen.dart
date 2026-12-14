import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;

import '../../l10n/tr.dart';
import '../../models/models.dart';
import '../../services/freelancer_service.dart';
import '../../services/portfolio_service.dart';
import '../../services/share_service.dart';
import '../../theme/mploya_tokens.dart';
import '../../utils/ocultar_contacto.dart';
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/ds/adaptive_sheet.dart';
import '../../widgets/freelancer/abrir_conversacion.dart';
import '../../widgets/freelancer/freelancer_ui.dart';
import '../../widgets/messaging/chat_detail_widgets.dart'
    show FullScreenVideoPlayer;
import '../chat_inmail_screen.dart';
import '../empresa/empresa_candidato_data.dart';

/// Perfil de un freelancer visto por una empresa o un headhunter (pantalla
/// aprobada por Pedro el 14/12/2026).
///
/// Es una pantalla propia porque el perfil de candidato que ve la empresa
/// está congelado. Muestra el video, los servicios con precio, los trabajos
/// anteriores (el portfolio de siempre) y las reseñas (todavía inactivas).
/// Nunca muestra teléfono, mail ni redes: se le escribe por Mploya.
class FreelancerPerfilScreen extends StatefulWidget {
  const FreelancerPerfilScreen({super.key, required this.freelancerId});

  final String freelancerId;

  @override
  State<FreelancerPerfilScreen> createState() => _FreelancerPerfilScreenState();
}

class _FreelancerPerfilScreenState extends State<FreelancerPerfilScreen> {
  CandidatoPerfil? _perfil;
  List<ServicioFreelancer> _servicios = const [];
  List<PortfolioVideo> _trabajos = const [];
  PrecioContactoFreelancer? _precio;
  bool _abierta = false;
  bool _cargando = true;
  bool _guardando = false;
  bool _contactando = false;

  NexUser? get _u => _perfil?.usuario;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final fs = FreelancerService.instance;
    final perfil = await loadCandidatoPerfil(widget.freelancerId);
    List<ServicioFreelancer> servicios = const [];
    List<PortfolioVideo> trabajos = const [];
    PrecioContactoFreelancer? precio;
    var abierta = false;
    await Future.wait<void>([
      fs.servicios(widget.freelancerId).then((v) => servicios = v).catchError(
          (Object e) {
        debugPrint('perfil freelancer · servicios: $e');
        return const <ServicioFreelancer>[];
      }),
      PortfolioService.instance
          .getPortfolioFor(widget.freelancerId)
          .then((v) => trabajos = v),
      fs.precioContacto().then((v) => precio = v).catchError((Object e) {
        debugPrint('perfil freelancer · precio: $e');
        return const PrecioContactoFreelancer();
      }),
      fs
          .conversacionAbierta(widget.freelancerId)
          .then((v) => abierta = v)
          .catchError((Object _) => false),
    ]);
    if (!mounted) return;
    setState(() {
      _perfil = perfil;
      _servicios = servicios.where((s) => s.activo).toList();
      _trabajos = trabajos;
      _precio = precio;
      _abierta = abierta;
      _cargando = false;
    });
  }

  String get _primerNombre {
    final n = (_u?.name ?? '').trim();
    if (n.isEmpty) return tr('este freelancer');
    return n.split(RegExp(r'\s+')).first;
  }

  Future<void> _contactar({ServicioFreelancer? servicio}) async {
    final u = _u;
    if (u == null || _contactando) return;
    setState(() => _contactando = true);
    final ok = await puedeEscribirleAFreelancer(
      context,
      otroId: u.id,
      otroTipo: u.accountType,
      otroNombre: _primerNombre,
      servicioId: servicio?.id,
    );
    if (!mounted) return;
    setState(() {
      _contactando = false;
      if (ok) _abierta = true;
    });
    if (!ok) return;
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => ChatInmailScreen(targetUser: u)),
    );
  }

  Future<void> _toggleGuardado() async {
    final p = _perfil;
    if (p == null || _guardando) return;
    setState(() => _guardando = true);
    final r = await toggleCandidatoGuardado(p.usuario.id, !p.guardado);
    if (!mounted) return;
    setState(() {
      _guardando = false;
      if (r != null) {
        _perfil = CandidatoPerfil(usuario: p.usuario, guardado: r);
      }
    });
  }

  Future<void> _compartir() async {
    final u = _u;
    if (u == null) return;
    await ShareService.instance.shareProfile(
      name: u.name,
      headline: u.headline,
      userId: u.id,
      accountType: u.accountType,
      avatarUrl: u.avatarUrl,
    );
  }

  void _verVideo(String url) => Navigator.of(context, rootNavigator: true).push(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => FullScreenVideoPlayer(videoUrl: url),
        ),
      );

  void _verServicio(ServicioFreelancer s) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => _ServicioDetalle(
        servicio: s,
        onContactar: () {
          Navigator.of(ctx).pop();
          _contactar(servicio: s);
        },
        textoBoton: _textoContacto(),
      ),
    );
  }

  String _textoContacto() =>
      tr('Contactar a {1}', {'1': _primerNombre});

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: _cargando
          ? const Center(child: CupertinoActivityIndicator(radius: 14))
          : _u == null
              ? _noEncontrado()
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: CustomScrollView(
                            slivers: [
                              CupertinoSliverRefreshControl(onRefresh: _cargar),
                              SliverToBoxAdapter(child: _hero()),
                              SliverToBoxAdapter(child: _datos()),
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 20, 20, 24),
                                sliver: SliverList(
                                  delegate: SliverChildListDelegate([
                                    _seccionServicios(),
                                    if (_trabajos.isNotEmpty) ...[
                                      const SizedBox(height: 18),
                                      _seccionTrabajos(),
                                    ],
                                    const SizedBox(height: 18),
                                    const FlResenasProximamente(propio: false),
                                  ]),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _barra(),
                  ],
                ),
    );
  }

  Widget _noEncontrado() => SafeArea(
        child: Column(
          children: [
            cpBarraInterna(context, ''),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('No pudimos abrir el perfil'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: cpInk),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('Puede haber cerrado su cuenta, o hubo un problema de conexión.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: cpTexto2),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: 200,
                        child: cpPildora(tr('Reintentar'), _cargar, lleno: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _botonRedondo(IconData i, String etiqueta, VoidCallback onTap) =>
      Semantics(
        button: true,
        label: etiqueta,
        child: cpClic(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0x8C0B1220),
              shape: BoxShape.circle,
            ),
            child: Icon(i, size: 19, color: const Color(0xFFFFFFFF)),
          ),
        ),
      );

  Widget _hero() {
    final u = _u!;
    final video = (u.videoUrl ?? '').trim();
    final foto = (u.avatarUrl ?? '').trim();
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: 330 + top,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: cpInk),
          if (foto.isNotEmpty)
            Image.network(
              foto,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.4),
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x59040D1C),
                  Color(0x00040D1C),
                  Color(0x00040D1C),
                  Color(0xB3040D1C),
                ],
                stops: [0, 0.3, 0.6, 1],
              ),
            ),
          ),
          Positioned(
            top: top + 14,
            left: 16,
            right: 16,
            child: Row(
              children: [
                if (Navigator.of(context).canPop())
                  _botonRedondo(CupertinoIcons.chevron_back, tr('Volver'),
                      () => Navigator.of(context).maybePop()),
                const Spacer(),
                _botonRedondo(CupertinoIcons.share, tr('Compartir perfil'),
                    _compartir),
              ],
            ),
          ),
          if (video.isNotEmpty)
            Positioned(
              left: 16,
              bottom: 52,
              child: cpClic(
                onTap: () => _verVideo(video),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(CupertinoIcons.play_fill,
                          size: 15, color: cpInk),
                      const SizedBox(width: 7),
                      Text(
                        tr('Ver presentación'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: cpInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _datos() {
    final u = _u!;
    final foto = (u.avatarUrl ?? '').trim();
    final titular = ocultarContacto(u.headline.trim());
    final lugar = (u.location ?? '').trim();
    return Transform.translate(
      offset: const Offset(0, -30),
      child: Container(
        decoration: const BoxDecoration(
          color: cpFondo,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Transform.translate(
              offset: const Offset(0, -38),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: flVioletaClaro,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: cpFondo, width: 3),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x2E0B1220),
                        blurRadius: 14,
                        offset: Offset(0, 4)),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: foto.isNotEmpty
                    ? Image.network(foto,
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _iniciales(u))
                    : _iniciales(u),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    u.name,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: cpInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const FreelancerTag(),
                      if (titular.isNotEmpty)
                        Text(
                          titular,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: cpTexto2,
                          ),
                        ),
                    ],
                  ),
                  if (lugar.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(CupertinoIcons.location,
                            size: 15, color: cpTexto2),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            lugar,
                            style: const TextStyle(
                                fontSize: 13.5, color: cpTexto2),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  const FlAvisoContactoOculto(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _iniciales(NexUser u) => Text(
        u.initials,
        style: const TextStyle(
          fontFamily: MpTokens.serif,
          fontSize: 26,
          color: cpInk,
        ),
      );

  Widget _seccionServicios() => FlSeccion(
        titulo: tr('Servicios'),
        accion: _servicios.isEmpty
            ? null
            : Text(
                _servicios.length == 1
                    ? tr('1 servicio')
                    : tr('{1} servicios', {'1': _servicios.length}),
                style: const TextStyle(fontSize: 13, color: cpTexto2),
              ),
        child: FlServiciosLista(
          servicios: _servicios,
          onTap: _verServicio,
          vacio: tr('Todavía no publicó servicios. Igual podés escribirle.'),
        ),
      );

  Widget _seccionTrabajos() => FlSeccion(
        titulo: tr('Trabajos anteriores'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          children: [
            for (final t in _trabajos.take(6)) ...[
              cpClic(
                onTap: () => _verVideo(t.videoUrl),
                child: Row(
                  children: [
                    Container(
                      width: 92,
                      height: 64,
                      decoration: BoxDecoration(
                        color: cpInk,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(CupertinoIcons.play_fill,
                          color: Color(0xFFFFFFFF), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ocultarContacto(t.title),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: cpInk,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${t.createdAt.year}',
                            style:
                                const TextStyle(fontSize: 12.5, color: cpTexto2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (t != _trabajos.take(6).last) const SizedBox(height: 12),
            ],
          ],
        ),
      );

  Widget _barra() {
    final p = _perfil!;
    final precio = _precio;
    final muestraCreditos =
        !_abierta && precio != null && precio.cobrando && (precio.creditos ?? 0) > 0;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFFFFFF),
        border: Border(top: BorderSide(color: flBorde)),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 608),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: p.guardado ? tr('Quitar de guardados') : tr('Me interesa'),
                child: cpClic(
                  onTap: _toggleGuardado,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cpInk, width: 1.5),
                    ),
                    child: Icon(
                      p.guardado
                          ? CupertinoIcons.heart_fill
                          : CupertinoIcons.heart,
                      size: 22,
                      color: cpInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: cpClic(
                  onTap: _contactando ? null : () => _contactar(),
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      color: cpAmarillo,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cpInk, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: _contactando
                        ? const CupertinoActivityIndicator(color: cpInk)
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _abierta
                                      ? tr('Escribirle a {1}',
                                          {'1': _primerNombre})
                                      : _textoContacto(),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: cpInk,
                                  ),
                                ),
                              ),
                              if (muestraCreditos) ...[
                                const SizedBox(width: 10),
                                Container(
                                  height: 26,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 9),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: cpInk,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    precio.creditos == 1
                                        ? tr('1 crédito')
                                        : tr('{1} créditos',
                                            {'1': precio.creditos}),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detalle de un servicio: qué incluye, precio y plazo.
class _ServicioDetalle extends StatelessWidget {
  const _ServicioDetalle({
    required this.servicio,
    required this.onContactar,
    required this.textoBoton,
  });

  final ServicioFreelancer servicio;
  final VoidCallback onContactar;
  final String textoBoton;

  @override
  Widget build(BuildContext context) {
    final s = servicio;
    final desc = ocultarContacto((s.descripcion ?? '').trim());
    return Container(
      decoration: const BoxDecoration(
        color: cpFondo,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6DAE1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              ocultarContacto(s.titulo),
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: cpInk,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _dato(tr('Precio desde'), s.precioTexto),
                const SizedBox(width: 10),
                _dato(tr('Entrega en'), s.plazoTexto),
              ],
            ),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                tr('Qué incluye'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cpTexto2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                desc,
                style: const TextStyle(
                    fontSize: 14.5, height: 1.5, color: cpInk),
              ),
            ],
            const SizedBox(height: 20),
            cpPildora(textoBoton, onContactar, lleno: true, alto: 52),
          ],
        ),
      ),
    );
  }

  Widget _dato(String etiqueta, String valor) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: flBorde),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(etiqueta,
                  style: const TextStyle(fontSize: 12, color: cpTexto2)),
              const SizedBox(height: 3),
              Text(
                valor,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: cpInk,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Abre el perfil que corresponde: el de freelancer si [accountType] lo es,
/// si no, [otro] (el perfil de siempre).
Route<void> rutaPerfilTalento({
  required String id,
  required String? accountType,
  required WidgetBuilder otro,
}) =>
    CupertinoPageRoute<void>(
      builder: esFreelancer(accountType)
          ? (_) => FreelancerPerfilScreen(freelancerId: id)
          : otro,
    );
