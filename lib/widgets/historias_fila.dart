import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../models/models.dart';
import '../screens/create_story_screen.dart';
import '../screens/story_viewer_screen.dart';
import '../services/story_service.dart';
import '../theme/mploya_tokens.dart';
import '../utils/texto_prolijo.dart';
import 'nex_avatar.dart';

/// Fila de historias (6/12/2026).
///
/// Las historias se podían publicar desde "Crear", pero no se veían en ningún
/// lado. Esta fila las muestra con la regla de siempre: los candidatos ven las
/// de empresas y headhunters; las empresas y headhunters, las de candidatos.
///
/// - El primer círculo es el tuyo: con "+" para publicar, o con anillo si ya
///   tenés una activa (al tocarlo la ves).
/// - Después, una burbuja por cada persona o empresa con historias de las
///   últimas 24 h. Al tocarla se abre el visor en esa persona.
///
/// [sobreVideo] es para ponerla encima del video del feed (texto blanco).
/// Con [ocultarSiVacia], si nadie tiene historias (ni vos) no ocupa lugar.
class HistoriasFila extends StatefulWidget {
  const HistoriasFila({
    super.key,
    this.sobreVideo = false,
    this.ocultarSiVacia = false,
    this.tamano = 58,
    this.padding = EdgeInsets.zero,
    this.alCambiarVisible,
  });

  final bool sobreVideo;
  final bool ocultarSiVacia;
  final double tamano;
  final EdgeInsets padding;

  /// Avisa si la fila se muestra o no (con [ocultarSiVacia]), para que la
  /// pantalla baje lo que quedaría tapado (el botón de sonido, 7/12/2026).
  final ValueChanged<bool>? alCambiarVisible;

  @override
  State<HistoriasFila> createState() => _HistoriasFilaState();
}

class _HistoriasFilaState extends State<HistoriasFila> {
  List<StoryUser> _grupos = const [];
  bool _cargada = false;
  NexUser? _yo;
  StreamSubscription<AuthState>? _sesion;
  Timer? _refresco;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Al abrir la app la sesión a veces no está lista todavía y la fila
    // quedaba vacía para siempre (7/12/2026): se vuelve a cargar cuando la
    // sesión aparece o se renueva, y cada 2 minutos (historias nuevas o
    // vencidas).
    _sesion = Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedOut) {
        _limpiar();
      } else if (e.event == AuthChangeEvent.signedIn ||
          e.event == AuthChangeEvent.initialSession ||
          e.event == AuthChangeEvent.tokenRefreshed ||
          e.event == AuthChangeEvent.userUpdated) {
        _cargar();
      }
    });
    _refresco = Timer.periodic(const Duration(minutes: 2), (_) => _cargar());
  }

  @override
  void dispose() {
    _sesion?.cancel();
    _refresco?.cancel();
    super.dispose();
  }

  // Cuenta de la que son los datos en pantalla. Al entrar con otra cuenta
  // se borran (7/12/2026: seguía mostrando "JP" y no la historia propia).
  String? _uidCargado;

  void _limpiar() {
    _uidCargado = null;
    if (!mounted) return;
    setState(() {
      _grupos = const [];
      _yo = null;
      _cargada = false;
    });
    widget.alCambiarVisible?.call(false);
  }

  Future<void> _cargar() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return _limpiar();
    if (_uidCargado != null && _uidCargado != uid) _limpiar();
    final grupos = await StoryService.instance.getStoryUsers();
    // Si mientras cargaba se cambió de cuenta, esta respuesta no sirve.
    if (!mounted || Supabase.instance.client.auth.currentUser?.id != uid) return;
    final yo = StoryService.instance.yo;
    setState(() {
      _uidCargado = uid;
      _grupos = grupos;
      _cargada = true;
      _yo = (yo != null && yo.id == uid) ? yo : null;
    });
    // Siempre visible una vez cargada, como Instagram: aunque nadie tenga
    // historias queda "Tu historia" para publicar (8/12/2026: en el celular
    // la fila desaparecía cuando vencían las de los demás).
    widget.alCambiarVisible?.call(true);
  }

  Future<void> _abrirVisor(int indice) async {
    await Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => StoryViewerScreen(initialIndex: indice),
      ),
    );
    _cargar();
  }

  Future<void> _crear() async {
    await Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => const CreateStoryScreen(),
      ),
    );
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final mia = _grupos.where((g) => g.isMe).toList();
    final otros = _grupos.where((g) => !g.isMe).toList();
    if (widget.ocultarSiVacia && !_cargada) {
      return const SizedBox.shrink();
    }

    final yo = mia.isNotEmpty ? mia.first.user : _yo;
    final burbujas = <Widget>[
      // Tu historia: tu foto con "+" para publicar; si ya tenés, anillo y al
      // tocarla la ves (el "+" chico sigue sirviendo para sumar otra).
      _Burbuja(
        etiqueta: tr('Tu historia'),
        tamano: widget.tamano,
        sobreVideo: widget.sobreVideo,
        conAnillo: mia.isNotEmpty,
        mas: yo == null,
        avatar: yo != null
            ? NexAvatar(user: yo, size: widget.tamano - 8)
            : null,
        insignia: yo != null ? _crear : null,
        onTap: mia.isNotEmpty ? () => _abrirVisor(0) : _crear,
      ),
      for (var i = 0; i < otros.length; i++)
        _Burbuja(
          etiqueta: _primerNombre(otros[i].user.name),
          tamano: widget.tamano,
          sobreVideo: widget.sobreVideo,
          conAnillo: true,
          vista: otros[i].todasVistas,
          avatar: NexAvatar(user: otros[i].user, size: widget.tamano - 8),
          // El visor recibe la misma lista que esta fila (primero la tuya).
          onTap: () => _abrirVisor(mia.length + i),
        ),
    ];

    return SizedBox(
      height: widget.tamano + 26,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        itemCount: burbujas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => burbujas[i],
      ),
    );
  }

  static String _primerNombre(String nombre) {
    final limpio = prolijo(nombre, cadaPalabra: true);
    if (limpio.length <= 10) return limpio;
    final primero = limpio.split(' ').first;
    return primero.length <= 10 ? primero : '${primero.substring(0, 9)}…';
  }
}

class _Burbuja extends StatelessWidget {
  const _Burbuja({
    required this.etiqueta,
    required this.tamano,
    required this.sobreVideo,
    required this.conAnillo,
    required this.onTap,
    this.avatar,
    this.mas = false,
    this.vista = false,
    this.insignia,
  });

  final String etiqueta;
  final double tamano;
  final bool sobreVideo;
  final bool conAnillo;
  final bool mas;
  final Widget? avatar;
  final VoidCallback onTap;

  /// Ya vio todas: anillo gris en vez del de color (como Instagram).
  final bool vista;

  /// "+" chico abajo a la derecha (en "Tu historia"): publicar otra.
  final VoidCallback? insignia;

  @override
  Widget build(BuildContext context) {
    final colorTexto = sobreVideo ? Colors.white : MpTokens.lightText;
    return Semantics(
      button: true,
      label: mas ? tr('Publicar una historia') : etiqueta,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: tamano + 18,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: tamano,
                    height: tamano,
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: conAnillo && !vista
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFFFC93C), MpTokens.primary],
                            )
                          : null,
                      border: conAnillo && !vista
                          ? null
                          : Border.all(
                              color: sobreVideo
                                  ? const Color(0x99FFFFFF)
                                  : const Color(0xFFD5DAE3),
                              width: 1.5,
                            ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: sobreVideo
                            ? const Color(0x33000000)
                            : const Color(0xFFF2F4F8),
                        border: conAnillo
                            ? Border.all(
                                color: sobreVideo
                                    ? const Color(0xFF0B1220)
                                    : Colors.white,
                                width: 2,
                              )
                            : null,
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      // IgnorePointer (6/12/2026): el avatar abre el perfil al
                      // tocarlo y se comía el toque de la historia.
                      child: mas
                          ? Icon(
                              CupertinoIcons.add,
                              size: tamano * 0.38,
                              color: sobreVideo ? Colors.white : MpTokens.primary,
                            )
                          : IgnorePointer(child: avatar),
                    ),
                  ),
                  if (insignia != null)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: GestureDetector(
                        onTap: insignia,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: MpTokens.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: sobreVideo ? const Color(0xFF0B1220) : Colors.white,
                                width: 2),
                          ),
                          child: const Icon(CupertinoIcons.add,
                              size: 13, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                etiqueta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: tamano >= 60 ? 12.5 : 11.5,
                  fontWeight: FontWeight.w600,
                  color: colorTexto,
                  shadows: sobreVideo
                      ? const [Shadow(color: Color(0x99000000), blurRadius: 6)]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
