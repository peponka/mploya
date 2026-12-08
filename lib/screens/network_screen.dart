import 'package:flutter/cupertino.dart';
import '../utils/user_columns.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/mploya_tokens.dart';
import '../models/models.dart';
import '../services/social_service.dart';
import '../services/error_handler.dart';
import '../widgets/candidato/cand_perfil.dart' show CandMetrica;
import '../widgets/candidato/cand_red.dart';
import '../widgets/candidato/cand_ui.dart';
import 'profile_screen.dart';
import 'messaging_screen.dart';
import 'explore_screen.dart';
import '../l10n/tr.dart';
import 'package:flutter/services.dart' show SystemMouseCursors;
import '../services/my_profile_service.dart';
import 'referral_screen.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// RED — la agenda del propio candidato.
///
/// Composición aprobada de la Tanda 1:
/// `design-reference/Candidato_Tanda1_Final/*/03_red.png`.
///
/// Reemplaza a la pantalla «Matches», que explicaba el producto en vez de
/// mostrar la red: tenía tarjeta de explicación, «Primeros pasos» con badges
/// decorativos y un carrusel de recomendados sin jerarquía. Las tres secciones
/// —Conexiones, Solicitudes y Nexus— son ahora pestañas reales.
///
/// Los datos siguen siendo los mismos y salen de los mismos lugares:
/// `connections` para conexiones y solicitudes, `users` para las fichas y el
/// RPC de recomendados para Nexus.
/// ─────────────────────────────────────────────────────────────────────────────

/// Datos ya resueltos para el render aislado. Mismo patrón que
/// `JobsPreviewData`: si llega, la pantalla NO consulta Supabase.
@immutable
class NetworkPreviewData {
  const NetworkPreviewData({
    this.conexiones = const [],
    this.recomendados = const [],
    this.solicitudes = const [],
    this.personas = const [],
  });

  final List<NexUser> conexiones;
  final List<Map<String, dynamic>> recomendados;

  /// Filas de `connections` con `status = 'pending'`.
  final List<Map<String, dynamic>> solicitudes;

  /// Filas de `users` para resolver el autor de cada solicitud sin consultar.
  final List<Map<String, dynamic>> personas;
}

/// Las tres secciones de la pantalla.
enum _Seccion { conexiones, solicitudes, nexus }

class NetworkScreen extends StatefulWidget {
  /// Sólo lo usan los tests y el generador de capturas. En producción es
  /// `null` y el camino de datos es el real.
  final NetworkPreviewData? previewData;

  const NetworkScreen({super.key, this.previewData});

  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  // `late`: `Supabase.instance.client` LANZA si Supabase no está inicializado,
  // y un inicializador de campo se evalúa al construir el State.
  late final _supabase = Supabase.instance.client;
  String? get _uid => _supabase.auth.currentUser?.id;

  List<Map<String, dynamic>>? _recommended;
  List<NexUser>? _connections;
  bool _loadingConnections = true;

  _Seccion _seccion = _Seccion.conexiones;
  String _busqueda = '';
  final TextEditingController _buscador = TextEditingController();

  /// Persona abierta en el panel de detalle de desktop.
  String? _seleccionada;

  /// Solicitudes que están respondiéndose ahora mismo.
  final Set<String> _respondiendo = {};

  @override
  void initState() {
    super.initState();
    final preview = widget.previewData;
    if (preview != null) {
      // Render aislado: datos ya resueltos, sin tocar la red.
      _connections = preview.conexiones;
      _recommended = preview.recomendados;
      _loadingConnections = false;
      return;
    }
    _loadData();
    _cargarMisSkills();
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  // ── ÚNICOS PUNTOS DE BIFURCACIÓN preview / producción ───────────────────
  // Todo acceso a datos de esta pantalla pasa por acá. Con `previewData == null`
  // el camino es exactamente el productivo.

  /// Solicitudes pendientes. En producción es un stream en vivo; en render
  /// aislado, un stream de un solo valor, sin websocket que cerrar.
  Stream<List<Map<String, dynamic>>> get _solicitudesStream {
    final preview = widget.previewData;
    if (preview != null) return Stream.value(preview.solicitudes);
    return SocialService.instance.pendingRequestsStream;
  }

  /// Ficha mínima de quien envió una solicitud.
  Future<Map<String, dynamic>?> _perfilBreve(String userId) {
    final preview = widget.previewData;
    if (preview != null) {
      return Future.value(
        preview.personas.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['id'] == userId,
          orElse: () => null,
        ),
      );
    }
    return _supabase
        .from('accessible_user_profiles')
        .select('name, avatar_url, headline')
        .eq('id', userId)
        .maybeSingle();
  }

  /// Ficha completa para las sugerencias de Nexus.
  Future<Map<String, dynamic>?> _perfilCompleto(String userId) {
    final preview = widget.previewData;
    if (preview != null) {
      return Future.value(
        preview.personas.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['id'] == userId,
          orElse: () => null,
        ),
      );
    }
    return _supabase
        .from('accessible_user_profiles')
        .select(kUserColumns)
        .eq('id', userId)
        .maybeSingle();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadRecommended(), _loadConnections()]);
  }

  Future<void> _loadRecommended() async {
    final results = await SocialService.instance.getRecommendedUsers(limit: 20);
    if (mounted) setState(() => _recommended = results);
  }

  Future<void> _loadConnections() async {
    setState(() => _loadingConnections = true);
    try {
      final uid = _uid;
      if (uid == null) {
        if (mounted) {
          setState(() {
            _connections = [];
            _loadingConnections = false;
          });
        }
        return;
      }

      final rows = await _supabase
          .from('connections')
          .select('requester_id, addressee_id')
          .or('requester_id.eq.$uid,addressee_id.eq.$uid')
          .eq('status', 'accepted');

      final otherIds = rows
          .map<String>((r) {
            final req = r['requester_id']?.toString() ?? '';
            final add = r['addressee_id']?.toString() ?? '';
            return req == uid ? add : req;
          })
          .where((id) => id.isNotEmpty)
          .toList();

      if (otherIds.isEmpty) {
        if (mounted) {
          setState(() {
            _connections = [];
            _loadingConnections = false;
          });
        }
        return;
      }

      final users =
          await _supabase.from('accessible_user_profiles').select(kUserColumns).inFilter('id', otherIds);
      if (mounted) {
        setState(() {
          _connections = users.map((r) => NexUser.fromJson(r)).toList();
          _loadingConnections = false;
        });
      }
    } catch (e) {
      debugPrint('❌ _loadConnections: $e');
      if (mounted) {
        setState(() {
          _connections = [];
          _loadingConnections = false;
        });
      }
    }
  }

  /// Acepta o ignora una solicitud. Es la misma llamada que hacía la pantalla
  /// anterior; sólo cambió quién la dispara.
  Future<void> _responder(String requesterId, String accion) async {
    if (widget.previewData != null) return;
    setState(() => _respondiendo.add(requesterId));
    await MployaErrorHandler.instance.wrapAsync(
      context,
      () => SocialService.instance.respondConnection(requesterId, accion),
      successMessage:
          accion == 'accept' ? tr('Conexión aceptada ✅') : 'Solicitud ignorada',
      errorMessage: tr('No se pudo procesar'),
    );
    if (!mounted) return;
    setState(() => _respondiendo.remove(requesterId));
    await _loadConnections();
  }

  // ── Traducción a lo que dibujan los componentes ─────────────────────────

  CandPersonaVista _deUsuario(NexUser u) => CandPersonaVista(
        id: u.id,
        nombre: u.name,
        titulo: u.headline,
        ciudad: (u.location ?? '').trim(),
        avatarUrl: u.avatarUrl,
        verificado: u.isVerified,
        etiquetas: u.skills.where((s) => s.trim().isNotEmpty).take(6).toList(),
      );

  CandPersonaVista _deFila(String id, Map<String, dynamic>? fila) =>
      CandPersonaVista(
        id: id,
        nombre: fila?['name']?.toString() ?? tr('Usuario'),
        titulo: fila?['headline']?.toString() ?? '',
        ciudad: fila?['city']?.toString() ?? fila?['location']?.toString() ?? '',
        avatarUrl: fila?['avatar_url']?.toString(),
        verificado: fila?['is_verified'] == true,
      );

  List<NexUser> get _conexionesFiltradas {
    final todas = _connections ?? const <NexUser>[];
    if (_busqueda.trim().isEmpty) return todas;
    final q = _busqueda.trim().toLowerCase();
    return todas
        .where((u) =>
            u.name.toLowerCase().contains(q) ||
            u.headline.toLowerCase().contains(q))
        .toList();
  }

  // ── Acciones ────────────────────────────────────────────────────────────

  void _abrirPerfil(NexUser u) => Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => ProfileScreen(user: u)),
      );

  void _abrirChat(NexUser u) => Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => ChatDetailScreen(otherUser: u)),
      );

  void _abrirExplorar() => Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => const ExploreScreen()),
      );

  // ── Construcción ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: MpTokens.lightBg,
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _solicitudesStream,
        builder: (context, snap) {
          final pendientes = snap.data ?? const <Map<String, dynamic>>[];
          return switch (candFormatoDe(context)) {
            CandFormato.desktop => _redDesk(pendientes),
            CandFormato.tablet => _ancho(pendientes, padding: 24, columnas: 2),
            CandFormato.mobile => _ancho(pendientes, padding: 20, columnas: 1),
          };
        },
      ),
    );
  }

  String _subtitulo(int pendientes) {
    final n = _connections?.length ?? 0;
    final conexiones = '$n ${tr(n == 1 ? 'conexión' : 'conexiones')}';
    if (pendientes == 0) return conexiones;
    return '$conexiones · $pendientes '
        '${tr(pendientes == 1 ? 'solicitud' : 'solicitudes')}';
  }

  List<Widget> _chipsSeccion(int pendientes) {
    final n = _connections?.length ?? 0;
    Widget chip(String texto, _Seccion s) => CandChip(
          texto,
          activo: _seccion == s,
          onTap: () => setState(() => _seccion = s),
        );
    return [
      chip(tr('Conexiones · {1}', {'1': n}), _Seccion.conexiones),
      chip(tr('Solicitudes · {1}', {'1': pendientes}), _Seccion.solicitudes),
      chip(tr('Sugerencias'), _Seccion.nexus),
    ];
  }

  /// Mobile y tablet: una columna con el selector arriba.
  Widget _ancho(
    List<Map<String, dynamic>> pendientes, {
    required double padding,
    required int columnas,
  }) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(height: candTopInset(context)),
        CandEncabezado(
          titulo: tr('Red'),
          subtitulo: _subtitulo(pendientes.length),
          padding: EdgeInsets.fromLTRB(padding, 12, padding, 12),
          acciones: [
            CandAccion(
              icono: CupertinoIcons.person_badge_plus,
              onTap: _abrirExplorar,
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 0, padding, 12),
          child: CandBuscador(
            controller: _buscador,
            placeholder: tr('Buscar en tu red'),
            onChanged: (v) => setState(() => _busqueda = v),
          ),
        ),
        CandFilaChips(padding: padding, children: _chipsSeccion(pendientes.length)),
        const SizedBox(height: 14),
        ..._contenido(pendientes, padding: padding, columnas: columnas),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── Compu: Red del candidato (muestra aprobada 26/11/2026) ───────────────

  static const _rInk = Color(0xFF0B1220);
  static const _rColores = [
    Color(0xFF7FE0B6),
    Color(0xFFB9A7FF),
    Color(0xFFFFC93C),
    Color(0xFF3E8EE8),
    Color(0xFFF26B3A),
  ];
  static const _rSuaves = [
    Color(0xFFDDF6EA),
    Color(0xFFEDE7FF),
    Color(0xFFFFF4D6),
    Color(0xFFE8F0FF),
  ];

  /// Mis habilidades, para explicar por qué Nexus sugiere a alguien.
  Set<String> _misSkills = {};
  final Set<String> _solicitadas = {};
  final Map<String, Future<Map<String, dynamic>?>> _perfilesCache = {};
  bool _verTodasSugerencias = false;
  bool _seccionElegida = false;

  Future<void> _cargarMisSkills() async {
    if (widget.previewData != null) return;
    try {
      final yo = await loadMyProfile(client: _supabase);
      final raw = yo?['skills'];
      if (raw is List && mounted) {
        setState(() => _misSkills = raw
            .map((e) => e.toString().trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet());
      }
    } catch (_) {}
  }

  /// Motivo real de la sugerencia: habilidades en común, ciudad o puesto.
  String _porQue(NexUser u) {
    final comunes = u.skills
        .where((s) => _misSkills.contains(s.trim().toLowerCase()))
        .take(2)
        .toList();
    if (comunes.isNotEmpty) {
      return tr('Comparten habilidades: {1}.', {'1': comunes.join(', ')});
    }
    final ciudad = (u.location ?? '').trim();
    if (ciudad.isNotEmpty) return tr('Está en {1}.', {'1': ciudad});
    if (u.headline.trim().isNotEmpty) {
      return tr('Trabaja como {1}.', {'1': u.headline.trim()});
    }
    return tr('Mploya cree que les puede servir conocerse.');
  }

  String _rubro(NexUser u) {
    if (u.skills.isNotEmpty) return u.skills.first;
    if (u.headline.trim().isNotEmpty) return u.headline.trim();
    return tr('Tu rubro');
  }

  Future<void> _conectar(NexUser u) async {
    if (widget.previewData != null) return;
    setState(() => _solicitadas.add(u.id));
    final r = await SocialService.instance.sendConnectionRequest(u.id);
    if (!mounted) return;
    if (r['error'] != null) {
      setState(() => _solicitadas.remove(u.id));
      showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('No se pudo enviar')),
          content: Text(tr('Probá de nuevo en un rato.')),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      );
    }
  }

  void _abrirInvitar() => Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => const ReferralScreen()),
      );

  Widget _redDesk(List<Map<String, dynamic>> pendientes) {
    final conexiones = _connections ?? const <NexUser>[];
    // Sin conexiones arranca en Sugerencias, así la pantalla no queda vacía.
    if (!_seccionElegida && !_loadingConnections && conexiones.isEmpty &&
        _seccion == _Seccion.conexiones) {
      _seccion = _Seccion.nexus;
    }
    final sugeridos = _recommended;
    final q = _busqueda.trim().toLowerCase();
    bool coincide(NexUser u) =>
        q.isEmpty ||
        u.name.toLowerCase().contains(q) ||
        u.headline.toLowerCase().contains(q);

    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1304),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 26, 32, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _rHero(),
                const SizedBox(height: 28),
                Row(
                  children: [
                    _rSegmento(pendientes.length, sugeridos?.length ?? 0,
                        conexiones.length),
                    const Spacer(),
                    SizedBox(
                      width: 340,
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFFFF),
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
                                placeholder:
                                    tr('Buscar personas por nombre o puesto…'),
                                placeholderStyle: const TextStyle(
                                  fontSize: 14,
                                  color: MpTokens.lightTextTertiary,
                                ),
                                style: const TextStyle(
                                    fontSize: 14, color: _rInk),
                                decoration: null,
                                padding: EdgeInsets.zero,
                                onChanged: (v) => setState(() => _busqueda = v),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: switch (_seccion) {
                        _Seccion.nexus => _rSugerencias(
                            (sugeridos ?? const [])
                                .map(NexUser.fromJson)
                                .where(coincide)
                                .toList(),
                            cargando: sugeridos == null,
                          ),
                        _Seccion.conexiones => _rConexiones(
                            conexiones.where(coincide).toList()),
                        _Seccion.solicitudes => _rSolicitudes(pendientes),
                      },
                    ),
                    const SizedBox(width: 24),
                    SizedBox(
                      width: 340,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _rCajaConexiones(conexiones),
                          const SizedBox(height: 16),
                          _rCajaSolicitudes(pendientes),
                          const SizedBox(height: 16),
                          _rInvitar(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rHero() {
    Widget paso(String n, Color c, String t, String d) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _rInk, width: 1.5),
            boxShadow: const [
              BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: _rInk, width: 1.5),
                ),
                child: Text(
                  n,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 17,
                    color: _rInk,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t,
                        style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: _rInk)),
                    Text(d,
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF3B4556))),
                  ],
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 24),
      decoration: BoxDecoration(
        color: MpTokens.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Tu red profesional'),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 41.5,
                      height: 1,
                      letterSpacing: -1,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr('Conectá con gente de tu rubro. Te recomiendan, te avisan de trabajos y las empresas ven que te conocen. Cuanto más grande tu red, más te encuentran.'),
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.5,
                      color: Color(0xE6FFFFFF),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      _rPildora('${tr('Descubrir gente')} →', () {
                        _seccionElegida = true;
                        setState(() => _seccion = _Seccion.nexus);
                      }, blanca: true, alto: 48),
                      const SizedBox(width: 10),
                      _rPildora(tr('Invitar contactos'), _abrirInvitar,
                          contorno: true, alto: 48),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 34),
          SizedBox(
            width: 420,
            child: Column(
              children: [
                paso('1', const Color(0xFFFFC93C), tr('Descubrí gente afín'),
                    tr('Mploya te sugiere personas de tu rubro')),
                paso('2', const Color(0xFF7FE0B6), tr('Mandá una solicitud'),
                    tr('Cuando la aceptan, quedan conectados')),
                paso('3', const Color(0xFFB9A7FF), tr('Conversá y recomendate'),
                    tr('Te pasan oportunidades y te recomiendan')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rSegmento(int solicitudes, int sugerencias, int conexiones) {
    Widget op(String label, int n, _Seccion s) {
      final on = _seccion == s;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () {
            _seccionElegida = true;
            setState(() => _seccion = s);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: on ? _rInk : null,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: label),
                TextSpan(
                  text: '  $n',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: on
                        ? const Color(0xA6FFFFFF)
                        : MpTokens.lightTextTertiary,
                  ),
                ),
              ]),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: on ? const Color(0xFFFFFFFF) : const Color(0xFF3B4556),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: MpTokens.lightBorderStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          op('✨ ${tr('Sugerencias')}', sugerencias, _Seccion.nexus),
          op(tr('Conexiones'), conexiones, _Seccion.conexiones),
          op(tr('Solicitudes'), solicitudes, _Seccion.solicitudes),
        ],
      ),
    );
  }

  Widget _rPildora(String label, VoidCallback? onTap,
      {bool lleno = false,
      bool blanca = false,
      bool contorno = false,
      double alto = 42,
      bool expandir = false}) {
    final Color fondo = blanca
        ? const Color(0xFFFFFFFF)
        : lleno
            ? _rInk
            : contorno
                ? const Color(0x00000000)
                : const Color(0xFFFFFFFF);
    final Color texto =
        lleno ? const Color(0xFFFFFFFF) : (contorno ? const Color(0xFFFFFFFF) : _rInk);
    return MouseRegion(
      cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: alto,
          width: expandir ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onTap == null ? const Color(0xFFF4F5F7) : fondo,
            borderRadius: BorderRadius.circular(999),
            border: contorno
                ? Border.all(color: const Color(0xB3FFFFFF), width: 1.5)
                : (!lleno && !blanca && onTap != null)
                    ? Border.all(color: _rInk, width: 1.5)
                    : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: onTap == null ? MpTokens.lightTextSecondary : texto,
            ),
          ),
        ),
      ),
    );
  }

  Widget _rAvatar(NexUser u, double size, Color fondo) {
    final foto = (u.avatarUrl ?? '').isNotEmpty;
    final ini = u.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        shape: BoxShape.circle,
        border: Border.all(color: _rInk, width: size > 50 ? 3 : 2),
        image: foto
            ? DecorationImage(image: NetworkImage(u.avatarUrl!), fit: BoxFit.cover)
            : null,
      ),
      child: foto
          ? null
          : Text(
              ini.isEmpty ? '?' : ini,
              style: TextStyle(
                fontSize: size * 0.33,
                fontWeight: FontWeight.w700,
                color: _rInk,
              ),
            ),
    );
  }

  Widget _rTarjeta(NexUser u, int i, {required List<Widget> botones, String? chip, String? motivo}) {
    final color = _rColores[i % _rColores.length];
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _rInk, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 144,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 110,
                  child: ColoredBox(
                    color: color,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          right: -14,
                          top: -12,
                          child: Transform.rotate(
                            angle: 0.24,
                            child: Container(
                              width: 80,
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0x4DFFFFFF),
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        if (chip != null)
                          Positioned(
                            left: 14,
                            top: 14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xEBFFFFFF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                chip,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _rInk,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: _rAvatar(u, 66, _rSuaves[i % _rSuaves.length]),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  u.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 24,
                    height: 1,
                    letterSpacing: -0.5,
                    color: _rInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  u.headline.trim().isEmpty ? ' ' : u.headline.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, color: MpTokens.lightTextSecondary),
                ),
                if (motivo != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F5F7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '✨ $motivo',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Color(0xFF3B4556),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (var k = 0; k < botones.length; k++) ...[
                      if (k > 0) const SizedBox(width: 8),
                      Expanded(child: botones[k]),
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

  Widget _rGrilla(List<Widget> tarjetas) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 18.0;
        final cols = c.maxWidth >= 840 ? 3 : 2;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final t in tarjetas) SizedBox(width: w, child: t)],
        );
      },
    );
  }

  Widget _rSugerencias(List<NexUser> personas, {required bool cargando}) {
    if (cargando) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (personas.isEmpty) {
      return CandVacio(
        icono: CupertinoIcons.sparkles,
        titulo: tr('Mploya todavía no tiene sugerencias'),
        detalle: tr('Completá tu perfil y tus habilidades para que te sugiera gente afín.'),
      );
    }
    final visibles =
        _verTodasSugerencias ? personas : personas.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _rInk,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(CupertinoIcons.bolt_fill,
                  size: 22, color: Color(0xFFFFC93C)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(personas.length == 1
                        ? 'Mploya encontró 1 persona afín'
                        : 'Mploya encontró {1} personas afines',
                        {'1': personas.length}),
                    style: const TextStyle(
                      fontFamily: MpTokens.serif,
                      fontSize: 26,
                      height: 1.05,
                      letterSpacing: -0.5,
                      color: _rInk,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tr('Las elegimos con tu perfil, tus habilidades y tu rubro.'),
                    style: const TextStyle(
                        fontSize: 14.5, color: Color(0xFF3B4556)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _rGrilla([
          for (var i = 0; i < visibles.length; i++)
            _rTarjeta(
              visibles[i],
              i,
              chip: '${tr('Afín')} · ${_rubro(visibles[i])}',
              motivo: _porQue(visibles[i]),
              botones: [
                _solicitadas.contains(visibles[i].id)
                    ? _rPildora('✓ ${tr('Enviada')}', null)
                    : _rPildora('+ ${tr('Conectar')}',
                        () => _conectar(visibles[i]),
                        lleno: true),
                _rPildora(tr('Ver perfil'), () => _abrirPerfil(visibles[i])),
              ],
            ),
        ]),
        if (!_verTodasSugerencias && personas.length > 6) ...[
          const SizedBox(height: 18),
          Center(
            child: _rPildora(
              '${tr('Ver las {1} sugerencias', {'1': personas.length})} →',
              () => setState(() => _verTodasSugerencias = true),
              alto: 46,
            ),
          ),
        ],
      ],
    );
  }

  Widget _rConexiones(List<NexUser> conexiones) {
    if (_loadingConnections) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (conexiones.isEmpty) {
      return CandVacio(
        icono: CupertinoIcons.person_2,
        titulo: tr('Todavía no tenés conexiones'),
        detalle: tr('Conectá con alguien de Sugerencias y aparece acá.'),
        accion: tr('Ver sugerencias'),
        onAccion: () {
          _seccionElegida = true;
          setState(() => _seccion = _Seccion.nexus);
        },
      );
    }
    return _rGrilla([
      for (var i = 0; i < conexiones.length; i++)
        _rTarjeta(
          conexiones[i],
          i,
          botones: [
            _rPildora(tr('Mensaje'), () => _abrirChat(conexiones[i]),
                lleno: true),
            _rPildora(tr('Ver perfil'), () => _abrirPerfil(conexiones[i])),
          ],
        ),
    ]);
  }

  Widget _rSolicitudes(List<Map<String, dynamic>> pendientes) {
    if (pendientes.isEmpty) {
      return CandVacio(
        icono: CupertinoIcons.person_badge_plus,
        titulo: tr('No tenés solicitudes'),
        detalle: tr('Cuando alguien quiera conectar con vos, va a aparecer acá.'),
      );
    }
    return _rGrilla([
      for (var i = 0; i < pendientes.length; i++)
        Builder(builder: (context) {
          final id = pendientes[i]['requester_id']?.toString() ?? '';
          return FutureBuilder<Map<String, dynamic>?>(
            future: _perfilesCache.putIfAbsent(id, () => _perfilBreve(id)),
            builder: (context, snap) {
              final u = NexUser.fromJson({
                'id': id,
                'name': snap.data?['name'] ?? tr('Usuario'),
                'headline': snap.data?['headline'] ?? '',
                'avatar_url': snap.data?['avatar_url'],
              });
              final ocupado = _respondiendo.contains(id);
              return _rTarjeta(
                u,
                i,
                chip: tr('Quiere conectar'),
                botones: [
                  _rPildora(tr('Aceptar'),
                      ocupado ? null : () => _responder(id, 'accept'),
                      lleno: true),
                  _rPildora(tr('Ignorar'),
                      ocupado ? null : () => _responder(id, 'reject')),
                ],
              );
            },
          );
        }),
    ]);
  }

  Widget _rCaja({required String titulo, required String sub, required Widget hijo}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MpTokens.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 20.5,
              letterSpacing: -0.4,
              color: _rInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(sub,
              style: const TextStyle(fontSize: 13.5, color: Color(0xFF3B4556))),
          const SizedBox(height: 14),
          hijo,
        ],
      ),
    );
  }

  Widget _rVacioChico(String emoji, String t, String d) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F5F7),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t,
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _rInk)),
                  Text(d,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF6B7585))),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _rFilaChica(NexUser u, int i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            _rAvatar(u, 38, _rSuaves[i % _rSuaves.length]),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(u.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _rInk)),
                  Text(u.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF6B7585))),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _rCajaConexiones(List<NexUser> conexiones) {
    return _rCaja(
      titulo: tr('Tus conexiones'),
      sub: tr(conexiones.length == 1 ? '1 persona' : '{1} personas',
          {'1': conexiones.length}),
      hijo: conexiones.isEmpty
          ? _rVacioChico('👋', tr('Todavía no tenés conexiones'),
              tr('Conectá con alguien de Sugerencias y aparece acá.'))
          : Column(
              children: [
                for (var i = 0; i < conexiones.take(3).length; i++)
                  _rFilaChica(conexiones[i], i),
                if (conexiones.length > 3)
                  _rPildora(tr('Ver todas'), () {
                    _seccionElegida = true;
                    setState(() => _seccion = _Seccion.conexiones);
                  }, expandir: true),
              ],
            ),
    );
  }

  Widget _rCajaSolicitudes(List<Map<String, dynamic>> pendientes) {
    return _rCaja(
      titulo: tr('Solicitudes'),
      sub: tr('Las que te mandan para conectar'),
      hijo: pendientes.isEmpty
          ? _rVacioChico('📩', tr('No tenés solicitudes nuevas'),
              tr('Te avisamos cuando alguien quiera conectar.'))
          : _rPildora(
              tr(pendientes.length == 1
                  ? 'Ver 1 solicitud'
                  : 'Ver {1} solicitudes', {'1': pendientes.length}),
              () {
                _seccionElegida = true;
                setState(() => _seccion = _Seccion.solicitudes);
              },
              lleno: true,
              expandir: true,
            ),
    );
  }

  Widget _rInvitar() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFC93C),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _rInk, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Traé a tu gente'),
            style: const TextStyle(
              fontFamily: MpTokens.serif,
              fontSize: 22.5,
              height: 1.05,
              color: _rInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Invitá a compañeros y amigos. Con tu red completa te recomiendan más.'),
            style: const TextStyle(
                fontSize: 14, height: 1.45, color: Color(0xFF3A2A00)),
          ),
          const SizedBox(height: 14),
          _rPildora('${tr('Invitar contactos')} →', _abrirInvitar,
              lleno: true, alto: 46, expandir: true),
        ],
      ),
    );
  }

  Widget _desktop(List<Map<String, dynamic>> pendientes) {
    final conexiones = _conexionesFiltradas;
    final NexUser? elegida = _elegida(conexiones);

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(28, 26, 14, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: CandTituloDesktop(
                      'Red',
                      subtitulo: _subtitulo(pendientes.length),
                    ),
                  ),
                  CandBoton(
                    'Invitar contactos',
                    icono: CupertinoIcons.person_badge_plus,
                    secundario: true,
                    onTap: _abrirExplorar,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              CandBuscador(
                controller: _buscador,
                placeholder: tr('Buscar en tu red'),
                onChanged: (v) => setState(() => _busqueda = v),
              ),
              const SizedBox(height: 14),
              CandFilaChips(padding: 0, children: _chipsSeccion(pendientes.length)),
              const SizedBox(height: 18),
              ..._contenido(pendientes, padding: 0, columnas: 2),
            ],
          ),
        ),
        CandDetallePersona(
          persona: elegida == null ? null : _deUsuario(elegida),
          metricas: elegida == null ? const [] : _metricasDe(elegida),
          onMensaje: elegida == null ? null : () => _abrirChat(elegida),
          onVerPerfil: elegida == null ? null : () => _abrirPerfil(elegida),
        ),
      ],
    );
  }

  /// La conexión abierta en el panel de detalle: la elegida, o la primera de la
  /// lista para que el panel no arranque vacío.
  NexUser? _elegida(List<NexUser> conexiones) {
    for (final u in conexiones) {
      if (u.id == _seleccionada) return u;
    }
    return conexiones.isEmpty ? null : conexiones.first;
  }

  /// Métricas de la ficha: sólo lo que la fila de `users` trae de verdad.
  List<CandMetrica> _metricasDe(NexUser u) => [
        CandMetrica('${u.connections}', 'Conexiones'),
        CandMetrica('${u.skills.length}', 'Skills'),
        if (u.matchPercentage > 0)
          CandMetrica('${u.matchPercentage.round()}%', 'Afinidad')
        else
          CandMetrica(u.isVerified ? tr('Sí') : tr('No'), 'Verificado'),
      ];

  // ── Secciones ───────────────────────────────────────────────────────────

  List<Widget> _contenido(
    List<Map<String, dynamic>> pendientes, {
    required double padding,
    required int columnas,
  }) {
    return switch (_seccion) {
      _Seccion.solicitudes => _seccionSolicitudes(pendientes, padding, columnas),
      _Seccion.nexus => _seccionNexus(padding, columnas),
      _Seccion.conexiones => [
          if (pendientes.isNotEmpty) ...[
            ..._seccionSolicitudes(pendientes, padding, columnas, resumida: true),
            const SizedBox(height: 6),
          ],
          _bannerNexus(padding),
          Padding(
            padding: EdgeInsets.fromLTRB(padding, 18, padding, 10),
            child: const CandTitulo('Tus conexiones'),
          ),
          ..._grillaConexiones(padding, columnas),
        ],
    };
  }

  List<Widget> _seccionSolicitudes(
    List<Map<String, dynamic>> pendientes,
    double padding,
    int columnas, {
    bool resumida = false,
  }) {
    if (pendientes.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: CandVacio(
            icono: CupertinoIcons.person_badge_plus,
            titulo: tr('No tenés solicitudes'),
            detalle: tr('Cuando alguien quiera conectar con vos, va a aparecer acá.'),
          ),
        ),
      ];
    }

    final visibles = resumida ? pendientes.take(2).toList() : pendientes;

    Widget tarjeta(Map<String, dynamic> req) {
      final requesterId = req['requester_id']?.toString() ?? '';
      return FutureBuilder<Map<String, dynamic>?>(
        future: _perfilBreve(requesterId),
        builder: (context, snap) => CandTarjetaSolicitud(
          persona: _deFila(requesterId, snap.data),
          cargando: _respondiendo.contains(requesterId),
          onAceptar: () => _responder(requesterId, 'accept'),
          onIgnorar: () => _responder(requesterId, 'reject'),
        ),
      );
    }

    return [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Row(
          children: [
            const CandTitulo('Solicitudes'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: MpTokens.danger,
                borderRadius: BorderRadius.circular(MpTokens.radiusPill),
              ),
              child: Text(
                '${pendientes.length}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: CupertinoColors.white,
                ),
              ),
            ),
            const Spacer(),
            if (resumida && pendientes.length > 2)
              GestureDetector(
                onTap: () => setState(() => _seccion = _Seccion.solicitudes),
                behavior: HitTestBehavior.opaque,
                child: Text(
                  'Ver todas (${pendientes.length})',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: MpTokens.primary,
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      ..._enGrilla(
        visibles.map(tarjeta).toList(),
        padding: padding,
        columnas: columnas,
      ),
    ];
  }

  Widget _bannerNexus(double padding) {
    final sugeridos = _recommended ?? const <Map<String, dynamic>>[];
    if (sugeridos.isEmpty) return const SizedBox.shrink();

    final ids = sugeridos
        .take(3)
        .map((r) => r['user_id']?.toString() ?? r['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();

    return FutureBuilder<List<Map<String, dynamic>?>>(
      future: Future.wait(ids.map(_perfilBreve)),
      builder: (context, snap) {
        final avatares = <CandPersonaVista>[];
        final filas = snap.data;
        if (filas != null) {
          for (var i = 0; i < ids.length && i < filas.length; i++) {
            avatares.add(_deFila(ids[i], filas[i]));
          }
        }
        return CandBannerNexus(
          padding: padding,
          titulo: tr(sugeridos.length == 1
                  ? 'Mploya encontró 1 persona afín'
                  : 'Mploya encontró {1} personas afines',
              {'1': sugeridos.length}),
          detalle:
              tr('Sugerencias calculadas sobre tu perfil, tus habilidades y tu red actual.'),
          avatares: avatares,
          onVer: () => setState(() => _seccion = _Seccion.nexus),
        );
      },
    );
  }

  List<Widget> _grillaConexiones(double padding, int columnas) {
    if (_loadingConnections) {
      return [
        const CandCargandoLista(
          cantidad: 3,
          padding: EdgeInsets.symmetric(horizontal: 20),
        ),
      ];
    }

    final conexiones = _conexionesFiltradas;
    if (conexiones.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: CandVacio(
            icono: CupertinoIcons.person_2,
            titulo: _busqueda.trim().isEmpty
                ? tr('Todavía no tenés conexiones')
                : tr('Nadie coincide con esa búsqueda'),
            detalle: _busqueda.trim().isEmpty
                ? tr('Cuando alguien acepte tu solicitud, va a aparecer acá.')
                : tr('Probá con otro nombre o con el puesto que buscás.'),
            accion: _busqueda.trim().isEmpty ? tr('Descubrir gente') : null,
            onAccion: _abrirExplorar,
          ),
        ),
      ];
    }

    return _enGrilla(
      [
        for (final u in conexiones)
          CandTarjetaPersona(
            persona: _deUsuario(u),
            seleccionada: _seleccionada == u.id,
            onTap: () {
              if (candFormatoDe(context) == CandFormato.desktop) {
                setState(() => _seleccionada = u.id);
              } else {
                _abrirPerfil(u);
              }
            },
            onMensaje: () => _abrirChat(u),
          ),
      ],
      padding: padding,
      columnas: columnas,
    );
  }

  List<Widget> _seccionNexus(double padding, int columnas) {
    final sugeridos = _recommended;

    if (sugeridos == null) {
      return [
        const CandCargandoLista(
          cantidad: 3,
          padding: EdgeInsets.symmetric(horizontal: 20),
        ),
      ];
    }

    if (sugeridos.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: CandVacio(
            icono: CupertinoIcons.bolt_fill,
            titulo: tr('Mploya todavía no tiene sugerencias'),
            detalle:
                tr('Completá tus habilidades y tu experiencia para que pueda encontrar gente afín.'),
            accion: tr('Explorar'),
            onAccion: _abrirExplorar,
          ),
        ),
      ];
    }

    Widget tarjeta(Map<String, dynamic> r) {
      final id = r['user_id']?.toString() ?? r['id']?.toString() ?? '';
      return FutureBuilder<Map<String, dynamic>?>(
        future: _perfilCompleto(id),
        builder: (context, snap) {
          final fila = snap.data;
          if (fila == null) {
            return const CandTarjeta(
              padding: EdgeInsets.all(13),
              child: Row(
                children: [
                  CandSkeleton(ancho: 46, alto: 46, radio: 23),
                  SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CandSkeleton(ancho: 120, alto: 14),
                        SizedBox(height: 7),
                        CandSkeleton(ancho: 80, alto: 12),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          final u = NexUser.fromJson(fila);
          return CandTarjetaPersona(
            persona: _deUsuario(u),
            seleccionada: _seleccionada == u.id,
            onTap: () {
              if (candFormatoDe(context) == CandFormato.desktop) {
                setState(() => _seleccionada = u.id);
              } else {
                _abrirPerfil(u);
              }
            },
            onMensaje: () => _abrirChat(u),
          );
        },
      );
    }

    return [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: CandTitulo(tr('Sugerencias para vos')),
      ),
      const SizedBox(height: 10),
      ..._enGrilla(
        sugeridos.map(tarjeta).toList(),
        padding: padding,
        columnas: columnas,
      ),
    ];
  }

  /// Coloca las tarjetas en una o dos columnas según el formato.
  List<Widget> _enGrilla(
    List<Widget> tarjetas, {
    required double padding,
    required int columnas,
  }) {
    if (tarjetas.isEmpty) return const [];

    if (columnas == 1) {
      return [
        for (final t in tarjetas)
          Padding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, 10),
            child: t,
          ),
      ];
    }

    return [
      for (var i = 0; i < tarjetas.length; i += 2)
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 0, padding, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: tarjetas[i]),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < tarjetas.length
                    ? tarjetas[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
    ];
  }
}
