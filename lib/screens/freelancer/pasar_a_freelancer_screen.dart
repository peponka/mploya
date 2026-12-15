import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/tr.dart';
import '../../navigation/main_navigation.dart';
import '../../services/auth_service.dart';
import '../../services/freelancer_service.dart';
import '../../services/my_profile_service.dart';
import '../../services/rol_al_entrar.dart';
import '../../services/storage_service.dart';
import '../../theme/mploya_tokens.dart';
import '../../utils/ocultar_contacto.dart';
import '../../widgets/candidato/cand_pagina.dart';
import '../../widgets/freelancer/freelancer_ui.dart';
import '../../widgets/messaging/chat_detail_widgets.dart'
    show FullScreenVideoPlayer;
import '../micro_pitch_web_stub.dart'
    if (dart.library.html) '../micro_pitch_web_recorder.dart';
import 'freelancer_servicio_screen.dart';

/// Rubros para elegir (1 a 3). Van primero en los tags del perfil, así la
/// búsqueda de empresas lo encuentra por rubro.
const kRubrosFreelancer = [
  'Diseño',
  'Desarrollo',
  'Marketing',
  'Redes sociales',
  'Video y foto',
  'Redacción',
  'Traducción',
  'Contabilidad',
  'Legal',
  'Consultoría',
  'Ventas',
  'Datos',
  'Arquitectura',
  'Educación',
  'Oficios',
];

const kMinQueHace = 40;
const kMaxQueHace = 600;
const kMaxRubros = 3;

/// Lo que la pantalla necesita de afuera. En las pruebas se reemplaza.
class PasoFreelancerApi {
  const PasoFreelancerApi();

  Future<Map<String, dynamic>?> perfil() => loadMyProfile();

  /// Graba con la cámara. Devuelve null si cancela.
  Future<XFile?> grabar(BuildContext context) {
    if (kIsWeb) return WebRecorderHelper.recordVideo(context);
    return ImagePicker().pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(seconds: 60),
      preferredCameraDevice: CameraDevice.front,
    );
  }

  /// Elige un video de la galería o de la compu.
  Future<XFile?> elegir() => ImagePicker().pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 60),
      );

  /// Sube el video y devuelve la dirección, o lanza el error a mostrar.
  Future<String> subir(XFile file) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) throw tr('Tu sesión se cerró. Volvé a entrar.');
    final url = await StorageService.instance.uploadPitchVideo(uid, file);
    if (url == null) {
      throw StorageService.instance.lastError ??
          tr('No pudimos subir el video. Probá de nuevo.');
    }
    return url;
  }

  Future<ErrorPasoAFreelancer?> pasar(DatosPasoAFreelancer d) =>
      FreelancerService.instance.pasarAFreelancer(d);

  Future<void> limpiarVideos(String? activo) =>
      AuthService.instance.limpiarVideosSinUsar(activo);

  Future<void> recordarRol(String rol) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mploya_account_type', rol);
  }

  void verVideo(BuildContext context, String url) => Navigator.of(context).push(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => FullScreenVideoPlayer(videoUrl: url),
        ),
      );

  /// Abre el paso 3 (primer servicio) y devuelve true si se completó.
  Future<bool> abrirServicio(
    BuildContext context,
    Future<String?> Function(ServicioFreelancer) alConfirmar,
  ) async {
    final r = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => FreelancerServicioScreen(
          registro: true,
          alConfirmar: alConfirmar,
          textoConfirmar: tr('Listo, pasarme a freelancer'),
        ),
      ),
    );
    return r == true;
  }

  void entrar(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        CupertinoPageRoute(builder: (_) => const MainNavigation()),
        (_) => false,
      );
}

/// Texto que ve la persona para cada error de la base.
String textoErrorPasoAFreelancer(ErrorPasoAFreelancer e) {
  switch (e) {
    case ErrorPasoAFreelancer.sinSesion:
      return tr('Tu sesión se cerró. Volvé a entrar y probá de nuevo.');
    case ErrorPasoAFreelancer.yaEsFreelancer:
      return tr('Tu cuenta ya es de freelancer.');
    case ErrorPasoAFreelancer.rolNoPermitido:
      return tr('Las cuentas de empresa y de headhunter no pueden pasar a freelancer.');
    case ErrorPasoAFreelancer.faltaVideoNuevo:
      return tr('Grabá un video nuevo contando qué hacés. El de candidato no sirve.');
    case ErrorPasoAFreelancer.video:
      return tr('No pudimos usar ese video. Grabalo o subilo de nuevo.');
    case ErrorPasoAFreelancer.queHace:
      return tr('Revisá qué hacés: tu especialidad, la descripción y tu rubro.');
    case ErrorPasoAFreelancer.ciudad:
      return tr('Poné tu ciudad.');
    case ErrorPasoAFreelancer.servicio:
      return tr('Revisá el servicio: nombre, precio y días de entrega.');
    case ErrorPasoAFreelancer.sinFuncion:
      return tr('Esto todavía no está activo. Probá más tarde.');
    case ErrorPasoAFreelancer.otro:
      return tr('No pudimos pasarte a freelancer. Probá de nuevo.');
  }
}

/// Un candidato o confidencial pasa a freelancer con su mismo mail y su misma
/// cuenta (15/12/2026, aprobado por Pedro).
///
/// Pasos: qué cambia → 1 qué hacés → 2 video nuevo (obligatorio, el de
/// candidato no sirve) → 3 primer servicio → listo. El rol cambia recién al
/// confirmar el paso 3, todo junto en la base (migración 085). Si deja a la
/// mitad sigue como estaba, y el video que subió se borra.
class PasarAFreelancerScreen extends StatefulWidget {
  const PasarAFreelancerScreen({super.key, this.api = const PasoFreelancerApi()});

  final PasoFreelancerApi api;

  @override
  State<PasarAFreelancerScreen> createState() => _PasarAFreelancerScreenState();
}

enum _Paso { intro, queHace, video, listo }

class _PasarAFreelancerScreenState extends State<PasarAFreelancerScreen> {
  _Paso _paso = _Paso.intro;
  bool _cargando = true;
  bool _confidencial = false;
  String? _videoAnterior;
  List<String> _tagsAnteriores = const [];
  String? _rolCuenta;

  final _especialidad = TextEditingController();
  final _queHace = TextEditingController();
  final _ciudad = TextEditingController();
  final List<String> _rubros = [];

  String? _video;
  bool _subiendo = false;
  String? _error;
  bool _termino = false;

  PasoFreelancerApi get _api => widget.api;

  @override
  void initState() {
    super.initState();
    for (final c in [_especialidad, _queHace, _ciudad]) {
      c.addListener(() => setState(() {}));
    }
    _cargar();
  }

  Future<void> _cargar() async {
    Map<String, dynamic>? p;
    try {
      p = await _api.perfil();
    } catch (e) {
      debugPrint('pasar a freelancer · perfil: $e');
    }
    if (!mounted) return;
    setState(() {
      _rolCuenta = p?['account_type']?.toString();
      _confidencial = normalizarRol(_rolCuenta) == 'confidencial';
      _videoAnterior = p?['video_url']?.toString();
      final tags = p?['tags'];
      _tagsAnteriores =
          tags is List ? tags.map((t) => t.toString()).toList() : const [];
      _especialidad.text = (p?['headline'] ?? '').toString().trim();
      _ciudad.text = (p?['city'] ?? '').toString().trim();
      for (final t in _tagsAnteriores) {
        final r = kRubrosFreelancer.where(
            (k) => k.toLowerCase() == t.trim().toLowerCase());
        if (r.isNotEmpty && _rubros.length < kMaxRubros && !_rubros.contains(r.first)) {
          _rubros.add(r.first);
        }
      }
      _cargando = false;
    });
  }

  @override
  void dispose() {
    // Dejó a mitad de camino: el video que subió no quedó en el perfil.
    if (!_termino && _video != null) {
      _api.limpiarVideos(_videoAnterior);
    }
    _especialidad.dispose();
    _queHace.dispose();
    _ciudad.dispose();
    super.dispose();
  }

  // ── Validación ──────────────────────────────────────────────────────────

  String? _errorQueHace() {
    final e = _especialidad.text.trim();
    if (e.length < 3) return tr('Poné tu especialidad, por ejemplo «Diseñadora de marcas».');
    if (e.length > 80) return tr('La especialidad puede tener hasta 80 letras.');
    final q = _queHace.text.trim();
    if (q.length < kMinQueHace) {
      return tr('Contá qué hacés y para quién, con al menos {1} letras.',
          {'1': kMinQueHace});
    }
    if (q.length > kMaxQueHace) {
      return tr('Lo que hacés puede tener hasta {1} letras.', {'1': kMaxQueHace});
    }
    if (_rubros.isEmpty) return tr('Elegí al menos un rubro.');
    if (_ciudad.text.trim().isEmpty) return tr('Poné tu ciudad.');
    return null;
  }

  /// Rubros primero, después las habilidades que ya tenía (sin repetir).
  List<String> _tagsFinales() {
    final vistos = <String>{};
    final out = <String>[];
    for (final t in [..._rubros, ..._tagsAnteriores]) {
      final k = t.trim().toLowerCase();
      if (k.isEmpty || t.trim().length > 80 || !vistos.add(k)) continue;
      out.add(t.trim());
      if (out.length == 100) break;
    }
    return out;
  }

  void _irA(_Paso p) => setState(() {
        _paso = p;
        _error = null;
      });

  void _seguirDeQueHace() {
    final e = _errorQueHace();
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    _irA(_Paso.video);
  }

  // ── Video ───────────────────────────────────────────────────────────────

  Future<void> _tomarVideo({required bool grabar}) async {
    if (_subiendo) return;
    XFile? f;
    try {
      f = grabar ? await _api.grabar(context) : await _api.elegir();
    } catch (e) {
      debugPrint('pasar a freelancer · cámara: $e');
      if (mounted) {
        setState(() => _error = grabar
            ? tr('No pudimos abrir la cámara. Revisá el permiso o subí un video.')
            : tr('No pudimos abrir el video.'));
      }
      return;
    }
    if (f == null || !mounted) return;
    setState(() {
      _subiendo = true;
      _error = null;
    });
    try {
      final url = await _api.subir(f);
      if (!mounted) return;
      setState(() {
        _video = url;
        _subiendo = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subiendo = false;
        _error = e is String ? e : tr('No pudimos subir el video. Probá de nuevo.');
      });
    }
  }

  // ── Paso 3 y confirmación ───────────────────────────────────────────────

  Future<void> _abrirServicio() async {
    if (_video == null) {
      setState(() => _error = tr('Grabá o subí tu video para seguir.'));
      return;
    }
    final ok = await _api.abrirServicio(context, _confirmar);
    if (!mounted || !ok) return;
    _irA(_Paso.listo);
  }

  /// Lo llama el paso 3 al tocar "Listo, pasarme a freelancer".
  Future<String?> _confirmar(ServicioFreelancer s) async {
    final video = _video;
    if (video == null) return tr('Falta tu video.');
    final error = await _api.pasar(DatosPasoAFreelancer(
      especialidad: _especialidad.text,
      queHace: _queHace.text,
      rubros: _tagsFinales(),
      ciudad: _ciudad.text,
      videoUrl: video,
      servicio: s,
    ));
    if (error != null) return textoErrorPasoAFreelancer(error);
    _termino = true;
    await _api.recordarRol('freelancer');
    // El video de candidato ya no se usa.
    _api.limpiarVideos(video);
    if (mounted) {
      // Cierra el paso 3 y muestra "Ya sos freelancer".
      final nav = Navigator.of(context);
      Future.microtask(() => nav.pop(true));
    }
    return null;
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final volver = switch (_paso) {
      _Paso.intro => () => Navigator.of(context).maybePop(),
      _Paso.queHace => () => _irA(_Paso.intro),
      _Paso.video => () => _irA(_Paso.queHace),
      _Paso.listo => () => _api.entrar(context),
    };
    return PopScope(
      canPop: _paso == _Paso.intro && !_subiendo,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_subiendo) volver();
      },
      child: CupertinoPageScaffold(
        backgroundColor: cpFondo,
        child: Column(
          children: [
            cpBarraInterna(
              context,
              _paso == _Paso.listo ? '' : tr('Pasar a freelancer'),
              onVolver: _subiendo ? () {} : volver,
            ),
            Expanded(
              child: _cargando
                  ? const Center(child: CupertinoActivityIndicator())
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ListView(
                          key: ValueKey(_paso),
                          padding: EdgeInsets.fromLTRB(20, 8, 20,
                              24 + MediaQuery.paddingOf(context).bottom),
                          children: switch (_paso) {
                            _Paso.intro => _intro(),
                            _Paso.queHace => _formQueHace(),
                            _Paso.video => _pasoVideo(),
                            _Paso.listo => _listo(),
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barraPasos(int actual) => Row(
        children: [
          for (var i = 1; i <= 3; i++) ...[
            Expanded(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: i <= actual ? cpInk : const Color(0xFFD6DAE1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          const SizedBox(width: 4),
          Text(
            tr('{1} de {2}', {'1': actual, '2': 3}),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: cpInk,
            ),
          ),
        ],
      );

  Widget _errorTexto() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            _error!,
            style: const TextStyle(fontSize: 13.5, color: Color(0xFFB42318)),
          ),
        );

  // Intro ─────────────────────────────────────────────────────────────────

  List<Widget> _intro() {
    final pasos = [
      ('1', cpAmarillo, tr('Contás qué hacés'),
          tr('Tu especialidad, tu rubro y para quién trabajás.')),
      ('2', cpVerde, tr('Grabás un video nuevo'),
          tr('Un minuto contando qué hacés. El de candidato no sirve para esto.')),
      ('3', cpVioleta, tr('Cargás tu primer servicio'),
          tr('Qué vendés, desde cuánto y en cuántos días lo entregás.')),
    ];
    return [
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: cpIcono('🧑‍💻', fondo: flVioletaClaro, tam: 52),
      ),
      const SizedBox(height: 16),
      cpTitular(
        tr('Ofrecé tus servicios como freelancer'),
        bajada: tr('Seguís con tu mismo mail y tu misma cuenta. Tus mensajes, contactos y postulaciones quedan como están.'),
        tamano: 32,
      ),
      const SizedBox(height: 22),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        decoration: cpTarjeta(radio: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Son 3 pasos'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cpTexto2,
              ),
            ),
            const SizedBox(height: 12),
            for (final p in pasos)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.$2,
                        shape: BoxShape.circle,
                        border: Border.all(color: cpInk, width: 1.5),
                      ),
                      child: Text(
                        p.$1,
                        style: const TextStyle(
                          fontFamily: MpTokens.serif,
                          fontSize: 16,
                          color: cpInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.$3,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: cpInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.$4,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: cpTexto2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      FlAvisoContactoOculto(
        texto: tr('Las empresas ven tus servicios y te escriben por Mploya. Tu teléfono, tu mail y tus redes no se muestran.'),
      ),
      if (_confidencial) ...[
        const SizedBox(height: 10),
        _aviso(
          '⚠️',
          tr('Tu perfil deja de ser confidencial: las empresas te van a ver con tu nombre y tu video, sin desbloquearte.'),
        ),
      ],
      const SizedBox(height: 10),
      _aviso('↩️', tr('Hasta que termines el paso 3 seguís como estás. Si lo dejás a la mitad, no cambia nada.')),
      const SizedBox(height: 24),
      cpPildora(tr('Empezar'), () => _irA(_Paso.queHace), lleno: true, alto: 52),
      const SizedBox(height: 10),
      cpPildora(tr('Ahora no'), () => Navigator.of(context).maybePop(), alto: 52),
    ];
  }

  Widget _aviso(String emoji, String texto) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: emoji == '⚠️' ? MpTokens.goldWash : const Color(0xFFF1F4F8),
          borderRadius: BorderRadius.circular(14),
          border: emoji == '⚠️' ? Border.all(color: MpTokens.goldLine) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                texto,
                style: const TextStyle(fontSize: 13, height: 1.4, color: cpInk),
              ),
            ),
          ],
        ),
      );

  // Paso 1: qué hacés ─────────────────────────────────────────────────────

  List<Widget> _formQueHace() {
    final largo = _queHace.text.trim().length;
    final hayContacto = tieneDatosDeContacto(_especialidad.text) ||
        tieneDatosDeContacto(_queHace.text);
    return [
      _barraPasos(1),
      const SizedBox(height: 16),
      cpTitular(
        tr('Contá qué hacés'),
        bajada: tr('Es lo primero que leen las empresas antes de escribirte.'),
        tamano: 30,
      ),
      const SizedBox(height: 20),
      _etiqueta(tr('Tu especialidad')),
      _campo(
        _especialidad,
        placeholder: tr('Ej.: Diseñadora de marcas y apps'),
        max: 80,
        fuerte: true,
      ),
      const SizedBox(height: 16),
      _etiqueta(tr('Qué hacés y para quién')),
      _campo(
        _queHace,
        placeholder: tr('Ej.: Diseño logos, redes y pantallas de apps para pymes y emprendimientos. Entrego los archivos listos para imprimir o programar.'),
        max: kMaxQueHace,
        lineas: 5,
        contador: false,
      ),
      const SizedBox(height: 6),
      Text(
        largo < kMinQueHace
            ? tr('{1} de {2} letras como mínimo', {'1': largo, '2': kMinQueHace})
            : tr('{1} de {2}', {'1': largo, '2': kMaxQueHace}),
        style: TextStyle(
          fontSize: 12.5,
          color: largo < kMinQueHace ? cpTexto2 : const Color(0xFF1E7B4F),
          fontWeight: FontWeight.w600,
        ),
      ),
      if (hayContacto) ...[
        const SizedBox(height: 10),
        FlAvisoContactoOculto(
          texto: tr('Los teléfonos, mails y redes se ocultan al guardar. Las empresas te escriben por Mploya.'),
        ),
      ],
      const SizedBox(height: 18),
      _etiqueta(tr('Tu rubro (hasta 3)')),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in kRubrosFreelancer)
            // IntrinsicWidth: en un Wrap la píldora tomaría todo el ancho.
            IntrinsicWidth(
              child: cpFiltro(
              tr(r),
              _rubros.contains(r),
              () => setState(() {
                if (_rubros.contains(r)) {
                  _rubros.remove(r);
                } else if (_rubros.length < kMaxRubros) {
                  _rubros.add(r);
                  _error = null;
                } else {
                  _error = tr('Podés elegir hasta 3 rubros.');
                }
              }),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      _etiqueta(tr('Ciudad')),
      _campo(_ciudad, placeholder: tr('Ej.: Asunción'), max: 120),
      _errorTexto(),
      const SizedBox(height: 22),
      cpPildora(tr('Seguir'), _seguirDeQueHace, lleno: true, alto: 52),
    ];
  }

  Widget _etiqueta(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: cpInk,
          ),
        ),
      );

  Widget _campo(
    TextEditingController c, {
    required String placeholder,
    required int max,
    int lineas = 1,
    bool fuerte = false,
    bool contador = true,
  }) =>
      CupertinoTextField(
        controller: c,
        placeholder: placeholder,
        maxLength: max,
        maxLines: lineas,
        minLines: lineas,
        textCapitalization: TextCapitalization.sentences,
        padding: EdgeInsets.symmetric(
            horizontal: 14, vertical: lineas > 1 ? 12 : 15),
        style: TextStyle(
          fontSize: lineas > 1 ? 14.5 : 15,
          fontWeight: fuerte ? FontWeight.w500 : FontWeight.w400,
          color: cpInk,
          height: 1.45,
        ),
        placeholderStyle:
            const TextStyle(fontSize: 14.5, color: Color(0xFF7A8494), height: 1.45),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: fuerte ? cpInk : const Color(0xFFD6DAE1),
            width: fuerte ? 1.5 : 1,
          ),
        ),
      );

  // Paso 2: video nuevo ───────────────────────────────────────────────────

  List<Widget> _pasoVideo() {
    final guia = [
      ('1', cpAmarillo, tr('Quién sos'), tr('Tu nombre y tu especialidad.'), '0 – 15 s'),
      ('2', cpVerde, tr('Qué hacés'),
          tr('Un trabajo que hiciste y qué resultado tuvo.'), '15 – 40 s'),
      ('3', cpVioleta, tr('Qué ofrecés y para quién'),
          tr('Tus servicios y qué clientes buscás.'), '40 – 60 s'),
    ];
    final video = _video;
    return [
      _barraPasos(2),
      const SizedBox(height: 16),
      cpTitular(
        tr('Grabá tu video de freelancer'),
        bajada: tr('Un minuto contando qué hacés. Reemplaza a tu video de candidato.'),
        tamano: 30,
      ),
      const SizedBox(height: 18),
      for (final g in guia)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: cpTarjeta(radio: 16),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: g.$2,
                  shape: BoxShape.circle,
                  border: Border.all(color: cpInk, width: 1.5),
                ),
                child: Text(
                  g.$1,
                  style: const TextStyle(
                    fontFamily: MpTokens.serif,
                    fontSize: 15,
                    color: cpInk,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.$3,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: cpInk,
                      ),
                    ),
                    Text(
                      g.$4,
                      style: const TextStyle(fontSize: 13, color: cpTexto2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                g.$5,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: cpTexto2,
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 14),
      if (_subiendo)
        Container(
          height: 120,
          alignment: Alignment.center,
          decoration: cpTarjeta(radio: 18, poster: true),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CupertinoActivityIndicator(radius: 13),
              const SizedBox(height: 10),
              Text(
                tr('Subiendo tu video…'),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: cpInk,
                ),
              ),
            ],
          ),
        )
      else if (video != null)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cpTarjeta(radio: 18, poster: true),
          child: Row(
            children: [
              cpIcono('✅', fondo: const Color(0xFFDDF6EA), tam: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Video listo'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: cpInk,
                      ),
                    ),
                    Text(
                      tr('Se publica cuando termines el paso 3.'),
                      style: const TextStyle(fontSize: 13, color: cpTexto2),
                    ),
                  ],
                ),
              ),
              cpPildora(tr('Ver'), () => _api.verVideo(context, video), alto: 38),
            ],
          ),
        )
      else ...[
        // Uno abajo del otro: lado a lado, "Elegir de la galería" no entra
        // en un celular angosto.
        cpPildora(
          tr('Grabar ahora'),
          () => _tomarVideo(grabar: true),
          lleno: true,
          alto: 52,
        ),
        const SizedBox(height: 10),
        cpPildora(
          kIsWeb ? tr('Subir de la compu') : tr('Elegir de la galería'),
          () => _tomarVideo(grabar: false),
          alto: 52,
        ),
      ],
      _errorTexto(),
      if (video != null && !_subiendo) ...[
        const SizedBox(height: 22),
        cpPildora(tr('Seguir'), _abrirServicio, lleno: true, alto: 52),
        const SizedBox(height: 10),
        cpPildora(tr('Grabar otro'), () => _tomarVideo(grabar: true), alto: 48),
        if (!kIsWeb) ...[
          const SizedBox(height: 4),
          cpClic(
            onTap: () => _tomarVideo(grabar: false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                tr('Elegir otro de la galería'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: cpTexto2,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ],
      ],
    ];
  }

  // Listo ─────────────────────────────────────────────────────────────────

  List<Widget> _listo() => [
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: cpIcono('🎉', fondo: cpAmarillo, tam: 60),
        ),
        const SizedBox(height: 18),
        const Align(alignment: Alignment.centerLeft, child: FreelancerTag()),
        const SizedBox(height: 10),
        cpTitular(tr('Ya sos freelancer'), tamano: 36),
        const SizedBox(height: 10),
        Text(
          tr('Las empresas ya ven tu video y tu servicio, y te escriben por Mploya.'),
          style: const TextStyle(fontSize: 16, height: 1.45, color: cpTexto2),
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: cpTarjeta(radio: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cpIcono('🗂️', fondo: flVioletaClaro, tam: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Sumá tus trabajos anteriores'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: cpInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tr('En tu Perfil, en «Trabajos anteriores», subí videos de lo que hiciste. Es lo que más convence. Ahí también podés sumar más servicios.'),
                      style: const TextStyle(
                          fontSize: 13.5, height: 1.4, color: cpTexto2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        cpPildora(tr('Entrar como freelancer'), () => _api.entrar(context),
            lleno: true, alto: 52),
      ];
}
