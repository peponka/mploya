import 'package:flutter/cupertino.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/ai_match_service.dart';
import '../../services/coach_mark_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import '../../l10n/tr.dart';
import '../../services/primeros_pasos_service.dart';

/// Modalidad de trabajo. Se guarda como tag porque `jobs` no tiene columna
/// propia y es de ahí de donde la lista de vacantes la deduce hoy.
const _modalidades = ['Remoto', 'Híbrido', 'Presencial'];

/// Jornada → `jobs.employment_type` (texto libre, como siempre).
const _jornadas = ['Tiempo completo', 'Medio tiempo', 'Por horas'];

/// Tipo de contrato → `jobs.contract_type` (migración 062). Antes jornada y
/// contrato estaban mezclados en una sola elección.
const _contratos = ['Relación de dependencia', 'Freelance', 'Temporal', 'Pasantía'];

/// Moneda y período del sueldo → `jobs.salary_currency` / `salary_period`.
const _monedas = ['PYG', 'USD', 'ARS', 'BRL'];
const _periodos = {'mes': 'Por mes', 'hora': 'Por hora', 'año': 'Por año'};

/// "2500000" → "2.500.000". Sin decimales: es un sueldo publicado.
String _miles(num v) {
  final t = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (i > 0 && (t.length - i) % 3 == 0) b.write('.');
    b.write(t[i]);
  }
  return b.toString();
}

/// Lee "2.500.000", "2500000" o "2,5" → número. Vacío o inválido → null.
num? _leerMonto(String s) {
  final limpio = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (limpio.isEmpty) return null;
  return num.tryParse(limpio);
}

/// Nivel → `jobs.experience_level` (texto libre).
const _niveles = ['Junior', 'Semi Senior', 'Senior', 'Lead'];

/// Crear / Publicar vacante (Empresa móvil).
///
/// RECONSTRUCCIÓN DIRECTA del flujo de los cinco PNG:
///   · `crear vacante con ia.png` (13) y `publicar vacante3.png` (14) fijan el
///     asistente de CUATRO pasos — Información · Descripción · Requisitos ·
///     Publicar — que es el que se implementa.
///   · `crear vacante.png` (22) aporta el detalle del paso 1: contador en el
///     título, tarjetas de tipo de empleo, píldoras de nivel, chips de
///     habilidades y el panel de Asistente IA.
///   · `publicar vacante.png` (9) aporta el bloque de video, el rango salarial y
///     el interruptor de visibilidad.
///   · `publicar vacante 2.png` (23) aporta la vista previa del paso final y las
///     opciones de publicación.
///
/// LO QUE NO SE DIBUJA, y por qué:
///   · Video de la vacante: `jobs` no tiene columna de video. Un botón "Grabar
///     video" que no guarda nada es un botón muerto.
///   · Créditos y duración de la publicación: no existen en el modelo.
///   · Canales externos (WhatsApp, LinkedIn, Instagram): no hay integración.
///     Se muestran, como en el mockup, pero marcados "Próximamente" y sin
///     interruptor, para que no parezca que se van a publicar.
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ 29/11/2026: jornada separada del contrato y sueldo mín/máx (pedido).  ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
class EmpresaPublicarVacanteScreen extends StatefulWidget {
  /// Fuerza un paso inicial (sólo para los golden tests).
  final int pasoInicial;

  /// Si viene, el formulario EDITA esa vacante en vez de crear una nueva
  /// (29/11/2026). Carga sus datos y guarda con un update.
  final String? editarJobId;

  const EmpresaPublicarVacanteScreen({
    super.key,
    this.pasoInicial = 0,
    this.editarJobId,
  });

  @override
  State<EmpresaPublicarVacanteScreen> createState() =>
      _EmpresaPublicarVacanteScreenState();
}

class _EmpresaPublicarVacanteScreenState
    extends State<EmpresaPublicarVacanteScreen> {
  final _titulo = TextEditingController();
  final _ubicacion = TextEditingController();
  final _salarioMin = TextEditingController();
  final _salarioMax = TextEditingController();
  String _moneda = 'PYG';
  String _periodo = 'mes';
  final _descripcion = TextEditingController();
  final _horario = TextEditingController();
  final _extras = TextEditingController();
  final _nuevaHabilidad = TextEditingController();
  final _notasIa = TextEditingController();

  String? _modalidad;
  String? _jornada;
  String? _contrato;
  String? _nivel;
  final _habilidades = <String>[];
  bool _confidencial = false;

  bool get _editando => widget.editarJobId != null;
  bool _cargandoEdicion = false;
  String? _errorCarga;

  /// Fila original, para no pisar con vacío lo que el formulario no sabe
  /// mostrar (por ejemplo un nivel o una jornada escritos de otra forma).
  Map<String, dynamic> _original = const {};

  /// Texto de sueldo anterior cuando no se pudo pasar a mín/máx.
  String? _sueldoAnterior;

  late int _paso = widget.pasoInicial;
  bool _generandoIa = false;
  bool _publicando = false;
  String? _errorIa;
  String? _errorPublicar;

  static List<MpStep> get _pasos => [
    MpStep(tr('Información'), icon: CupertinoIcons.briefcase),
    MpStep(tr('Descripción'), icon: CupertinoIcons.doc_text),
    MpStep(tr('Requisitos'), icon: CupertinoIcons.checkmark_seal),
    MpStep(tr('Publicar'), icon: CupertinoIcons.paperplane),
  ];

  @override
  void initState() {
    super.initState();
    if (_editando) {
      _cargarParaEditar();
      return;
    }
    // Intro de 3 pasos, una sola vez por empresa — inspirada en JobToday
    // pero con el flujo real de Mploya (video, no texto). Se muestra
    // ANTES de que la empresa toque el wizard, así entiende qué viene
    // después de publicar y no se pierde entre "Descubrí candidatos" y
    // "Pipeline" cuando llegue ahí.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (await CoachMarkService.shouldShowPublicarIntro()) {
        if (!mounted) return;
        await CoachMarkService.markPublicarIntroShown();
        if (!mounted) return;
        await Navigator.of(context).push(
          CupertinoPageRoute(
            fullscreenDialog: true,
            builder: (_) => const _PublicarVacanteIntro(),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _titulo.dispose();
    _ubicacion.dispose();
    _salarioMin.dispose();
    _salarioMax.dispose();
    _descripcion.dispose();
    _horario.dispose();
    _extras.dispose();
    _nuevaHabilidad.dispose();
    _notasIa.dispose();
    super.dispose();
  }

  bool get _tituloListo => _titulo.text.trim().isNotEmpty;

  bool get _puedeAvanzar =>
      _paso == 0 ? _tituloListo && !_sueldoInvertido : true;

  void _avanzar() {
    if (!_puedeAvanzar) return;
    if (_paso < _pasos.length - 1) {
      FocusScope.of(context).unfocus();
      setState(() => _paso++);
    }
  }

  void _retroceder() {
    if (_paso == 0) {
      Navigator.of(context).maybePop();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _paso--);
  }

  void _agregarHabilidad([String? valor]) {
    final texto = (valor ?? _nuevaHabilidad.text).replaceAll('#', '').trim();
    if (texto.isEmpty) return;
    if (_habilidades.any((h) => h.toLowerCase() == texto.toLowerCase())) {
      _nuevaHabilidad.clear();
      return;
    }
    setState(() {
      _habilidades.add(texto);
      _nuevaHabilidad.clear();
    });
  }

  // ── IA ──────────────────────────────────────────────────────────────────────

  /// Redacción real: Edge Function `generate-job-posting` (Gemini). Si falla, se
  /// dice que falló — no se rellena con texto de muestra.
  Future<void> _generarConIa() async {
    if (!_tituloListo || _generandoIa) return;
    setState(() {
      _generandoIa = true;
      _errorIa = null;
    });

    final res = await AIMatchService.instance.generateJobPosting(
      _titulo.text.trim(),
      notes: _notasIa.text.trim().isEmpty ? null : _notasIa.text.trim(),
    );

    if (!mounted) return;
    if (res == null) {
      setState(() {
        _generandoIa = false;
        _errorIa = tr('No pudimos generar la descripción. Probá de nuevo en un momento o escribila vos.');
      });
      return;
    }

    final desc = (res['description'] ?? '').toString().trim();
    final reqs = (res['requirements'] as List?)
            ?.map((e) => '• $e')
            .join('\n') ??
        '';
    final salario = (res['salary_range'] ?? '').toString().trim();
    final tags = (res['tags'] as List?) ?? const [];

    setState(() {
      _generandoIa = false;
      if (desc.isNotEmpty || reqs.isNotEmpty) {
        _descripcion.text = [
          if (desc.isNotEmpty) desc,
          if (reqs.isNotEmpty) 'Requisitos:\n$reqs',
        ].join('\n\n');
      }
      // El sueldo ahora es mínimo/máximo con moneda: un texto sugerido por
      // la IA no se puede leer con seguridad, así que no se autocompleta.
      if (salario.isNotEmpty) debugPrint('IA sugirió sueldo: $salario');
      for (final t in tags) {
        final valor = t.toString().replaceAll('#', '').trim();
        if (valor.isEmpty) continue;
        if (_habilidades.any((h) => h.toLowerCase() == valor.toLowerCase())) {
          continue;
        }
        _habilidades.add(valor);
      }
    });
  }

  // ── Publicar ────────────────────────────────────────────────────────────────

  List<String> get _tags => [
        ..._habilidades,
        if (_modalidad != null) _modalidad!,
      ];

  /// Mapea valores viejos de `employment_type` a la jornada nueva, y los que
  /// en realidad eran tipo de contrato al contrato nuevo.
  static const _jornadaVieja = {
    'Completa': 'Tiempo completo',
    'Tiempo completo': 'Tiempo completo',
    'Parcial': 'Medio tiempo',
    'Medio tiempo': 'Medio tiempo',
    'Por horas': 'Por horas',
  };
  static const _contratoViejo = {'Prácticas': 'Pasantía', 'Contrato': 'Temporal'};

  Future<void> _cargarParaEditar() async {
    setState(() {
      _cargandoEdicion = true;
      _errorCarga = null;
    });
    try {
      final fila = await Supabase.instance.client
          .from('jobs')
          .select()
          .eq('id', widget.editarJobId!)
          .single();
      if (!mounted) return;
      _original = Map<String, dynamic>.from(fila);
      String t(String k) => (fila[k] ?? '').toString().trim();

      _titulo.text = t('title');
      _ubicacion.text = t('location');
      _descripcion.text = t('description');
      _horario.text = t('schedule');
      _extras.text = t('extras');
      _confidencial = t('type') == 'Stealth';

      final tags = (fila['tags'] is List)
          ? (fila['tags'] as List).map((e) => e.toString()).toList()
          : <String>[];
      _modalidad = tags.firstWhere(_modalidades.contains, orElse: () => '');
      if (_modalidad!.isEmpty) _modalidad = null;
      _habilidades
        ..clear()
        ..addAll(tags.where((x) => !_modalidades.contains(x)));

      final empleo = t('employment_type');
      _jornada = _jornadaVieja[empleo];
      final contrato = t('contract_type');
      _contrato = _contratos.contains(contrato)
          ? contrato
          : _contratoViejo[empleo];
      final nivel = t('experience_level');
      _nivel = _niveles.contains(nivel) ? nivel : null;

      // Sueldo: si ya tiene mín/máx, se usan. Si no, se intenta leer del
      // texto viejo; lo que no se pueda leer se muestra para que lo pasen.
      final minimo = fila['salary_min'];
      final maximo = fila['salary_max'];
      if (minimo != null || maximo != null) {
        if (minimo != null) _salarioMin.text = _miles(num.parse('$minimo'));
        if (maximo != null) _salarioMax.text = _miles(num.parse('$maximo'));
        _moneda = _monedas.contains(t('salary_currency')) ? t('salary_currency') : _moneda;
        _periodo = _periodos.containsKey(t('salary_period')) ? t('salary_period') : _periodo;
      } else if (t('salary_range').isNotEmpty) {
        final leido = _leerSueldoViejo(t('salary_range'));
        if (leido != null) {
          if (leido.$1 != null) _salarioMin.text = _miles(leido.$1!);
          if (leido.$2 != null) _salarioMax.text = _miles(leido.$2!);
          if (leido.$3 != null) _moneda = leido.$3!;
          _periodo = leido.$4;
        }
        _sueldoAnterior = t('salary_range');
      }

      setState(() => _cargandoEdicion = false);
    } catch (e) {
      debugPrint('editar vacante · cargar: $e');
      if (!mounted) return;
      setState(() {
        _cargandoEdicion = false;
        _errorCarga = tr('No pudimos abrir la vacante para editarla.');
      });
    }
  }

  /// Lee un sueldo escrito a mano ("USD 1.500 - 2.800 mensuales"). Devuelve
  /// (mínimo, máximo, moneda, período) o null si no encuentra números.
  static (num?, num?, String?, String)? _leerSueldoViejo(String texto) {
    final t = texto.toUpperCase();
    String? moneda;
    if (t.contains('USD') || t.contains('US\$') || t.contains('DÓLAR') || t.contains('DOLAR')) {
      moneda = 'USD';
    } else if (t.contains('PYG') || t.contains('GS') || t.contains('₲') || t.contains('GUARAN')) {
      moneda = 'PYG';
    } else if (t.contains('ARS') || t.contains('PESOS')) {
      moneda = 'ARS';
    } else if (t.contains('BRL') || t.contains('R\$') || t.contains('REAIS')) {
      moneda = 'BRL';
    }
    final periodo = t.contains('HORA')
        ? 'hora'
        : (t.contains('AÑO') || t.contains('ANUAL') ? 'año' : 'mes');
    final numeros = RegExp(r'\d[\d.,]*')
        .allMatches(texto)
        .map((m) => num.tryParse(m.group(0)!.replaceAll(RegExp(r'[.,]'), '')))
        .whereType<num>()
        .where((n) => n > 0)
        .toList();
    if (numeros.isEmpty) return null;
    final a = numeros.first;
    final b = numeros.length > 1 ? numeros[1] : null;
    if (b != null && b < a) return (b, a, moneda, periodo);
    return (a, b, moneda, periodo);
  }

  Future<void> _guardarEdicion() async {
    if (!_tituloListo || _publicando || _sueldoInvertido) return;
    setState(() {
      _publicando = true;
      _errorPublicar = null;
    });
    String? nn(String s) => s.trim().isEmpty ? null : s.trim();
    final minimo = _leerMonto(_salarioMin.text);
    final maximo = _leerMonto(_salarioMax.text);
    final haySueldo = minimo != null || maximo != null;
    final o = _original;

    final cambios = <String, dynamic>{
      'title': _titulo.text.trim(),
      'location': nn(_ubicacion.text),
      'description': nn(_descripcion.text),
      'schedule': nn(_horario.text),
      'extras': nn(_extras.text),
      'tags': _tags,
      'type': _confidencial ? 'Stealth' : (o['type'] == 'Stealth' ? 'Público' : o['type']),
      // Lo que el formulario no supo mostrar se conserva tal cual.
      'employment_type': _jornada ?? o['employment_type'],
      'experience_level': _nivel ?? o['experience_level'],
      'contract_type': _contrato ?? o['contract_type'],
      if (_modalidad != null) 'is_remote': _modalidad == 'Remoto',
      if (haySueldo) ...{
        'salary_min': minimo,
        'salary_max': maximo,
        'salary_currency': _moneda,
        'salary_period': _periodo,
        'salary_range': _salarioTexto,
      } else if (_sueldoAnterior == null) ...{
        // Borraron el sueldo a propósito.
        'salary_min': null,
        'salary_max': null,
        'salary_currency': null,
        'salary_period': null,
        'salary_range': null,
      },
    };

    try {
      await Supabase.instance.client
          .from('jobs')
          .update(cambios)
          .eq('id', widget.editarJobId!);
      // La descripción o las habilidades pueden haber cambiado: se vuelve a
      // calcular el match (best-effort, igual que al publicar).
      AIMatchService.instance.generateJobEmbedding(widget.editarJobId!);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('editar vacante · guardar: $e');
      if (!mounted) return;
      setState(() {
        _publicando = false;
        _errorPublicar = tr('No pudimos guardar los cambios. Revisá tu conexión y volvé a intentar.');
      });
    }
  }

  Future<void> _publicar() async {
    if (!_tituloListo || _publicando || _sueldoInvertido) return;
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;

    setState(() {
      _publicando = true;
      _errorPublicar = null;
    });

    try {
      double? lat, lng;
      try {
        if (await Geolocator.isLocationServiceEnabled()) {
          final permiso = await Geolocator.checkPermission();
          if (permiso == LocationPermission.whileInUse ||
              permiso == LocationPermission.always) {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings:
                  const LocationSettings(accuracy: LocationAccuracy.medium),
            );
            lat = pos.latitude;
            lng = pos.longitude;
          }
        }
      } catch (_) {
        // Sin GPS la vacante se publica igual, sólo que sin punto en el mapa.
      }

      String? nn(String s) => s.trim().isEmpty ? null : s.trim();

      final jobId = await client.rpc('create_job_with_postgis', params: {
        'p_title': _titulo.text.trim(),
        'p_salary': _salarioTexto ?? '',
        'p_tags': _tags,
        'p_is_stealth': _confidencial,
        'p_lat': lat,
        'p_lng': lng,
        'p_description': nn(_descripcion.text),
        'p_employment_type': _jornada,
        'p_schedule': nn(_horario.text),
        'p_experience_level': _nivel,
        'p_extras': nn(_extras.text),
      });

      // `create_job_with_postgis` no recibe ni la ubicación escrita ni la
      // modalidad, así que se completan después. Best-effort: si falla, la
      // vacante ya existe.
      //
      // `is_remote` se escribe SÓLO si el usuario eligió modalidad. Sin
      // elección no se toca: la columna queda en su valor por defecto y la
      // vacante simplemente no declara modalidad, que es la verdad.
      final ubicacion = nn(_ubicacion.text);
      final minimo = _leerMonto(_salarioMin.text);
      final maximo = _leerMonto(_salarioMax.text);
      final haySueldo = minimo != null || maximo != null;
      final cambios = <String, dynamic>{
        if (ubicacion != null) 'location': ubicacion,
        if (_modalidad != null) 'is_remote': _modalidad == 'Remoto',
        if (_contrato != null) 'contract_type': _contrato,
        if (haySueldo) ...{
          'salary_min': minimo,
          'salary_max': maximo,
          'salary_currency': _moneda,
          'salary_period': _periodo,
        },
      };
      if (jobId is String && cambios.isNotEmpty) {
        try {
          await client.from('jobs').update(cambios).eq('id', jobId);
        } catch (e, stackTrace) {
          FirebaseCrashlytics.instance.recordError(
            e,
            stackTrace,
            reason: 'empresa_publicar_vacante_screen: actualizar job',
            fatal: false,
          );
        }
      }

      // Vectorizar para el matching (best-effort, igual que en el alta previa).
      if (jobId is String) {
        AIMatchService.instance.generateJobEmbedding(jobId);
      }

      // Primera vacante de la cuenta: confeti (3/12/2026).
      if (await PrimerosPasosService.instance.esPrimeraVacante()) {
        festejar(Hito.primeraVacante);
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _publicando = false;
        _errorPublicar = tr('No pudimos publicar la vacante. Revisá tu conexión y volvé a intentar.');
      });
    }
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_editando && (_cargandoEdicion || _errorCarga != null)) {
      return MpSurface(
        style: MpSurfaceStyle.light,
        child: CupertinoPageScaffold(
          backgroundColor: MpTokens.lightBg,
          child: SafeArea(
            child: _errorCarga == null
                ? const Center(child: CupertinoActivityIndicator(radius: 15))
                : MpEmptyState(
                    icon: CupertinoIcons.exclamationmark_triangle,
                    title: _errorCarga!,
                    message: tr('Revisá tu conexión y volvé a intentar.'),
                    actionLabel: tr('Reintentar'),
                    onAction: _cargarParaEditar,
                  ),
          ),
        ),
      );
    }
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.screenPadding,
                  MpTokens.space8,
                  MpTokens.screenPadding,
                  0,
                ),
                child: MpHeader(
                  title: _editando ? tr('Editar vacante') : tr('Publicar vacante'),
                  subtitle: _editando
                      ? tr('Los cambios se ven apenas guardás.')
                      : tr('Publicá una posición y recibí candidatos.'),
                  onBack: _retroceder,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MpTokens.space8,
                  MpTokens.space16,
                  MpTokens.space8,
                  MpTokens.space8,
                ),
                child: MpStepper(
                  steps: _pasos,
                  currentIndex: _paso,
                  // Sólo se puede volver a un paso ya visitado: saltar adelante
                  // sin título dejaría el asistente en un estado imposible.
                  onStepTap: (i) {
                    if (i <= _paso || _tituloListo) {
                      FocusScope.of(context).unfocus();
                      setState(() => _paso = i);
                    }
                  },
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        MpTokens.screenPadding,
                        MpTokens.space12,
                        MpTokens.screenPadding,
                        MpTokens.space24 +
                            MediaQuery.of(context).viewInsets.bottom,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate(_pasoActual()),
                      ),
                    ),
                  ],
                ),
              ),
              _barraAcciones(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _pasoActual() => switch (_paso) {
        0 => _pasoInformacion(),
        1 => _pasoDescripcion(),
        2 => _pasoRequisitos(),
        _ => _pasoPublicar(),
      };

  // ── Paso 1 · Información ───────────────────────────────────────────────────

  List<Widget> _pasoInformacion() {
    final s = context.mp;

    return [
      Text(tr('Información básica'), style: MpTokens.h2.copyWith(color: s.text)),
      const SizedBox(height: MpTokens.space16),
      MpFieldLabel(tr('Título del puesto')),
      MpTextField(
        controller: _titulo,
        placeholder: tr('Ej: Product Manager Senior'),
        counter: '${_titulo.text.characters.length}/80',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: MpTokens.space16),
      MpFieldLabel(tr('Ubicación')),
      MpTextField(
        controller: _ubicacion,
        placeholder: tr('Ej: Buenos Aires, Argentina'),
        icon: CupertinoIcons.placemark,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: MpTokens.space16),
      MpFieldLabel(tr('Modalidad')),
      _pildoras(_modalidades, _modalidad, (v) => setState(() => _modalidad = v)),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Jornada')),
      _pildoras(_jornadas, _jornada, (v) => setState(() => _jornada = v)),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Tipo de contrato')),
      _tarjetasContrato(),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Nivel de experiencia')),
      _pildoras(_niveles, _nivel, (v) => setState(() => _nivel = v)),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Salario'), helper: tr('Opcional')),
      _campoSueldo(),
      const SizedBox(height: MpTokens.space16),
      MpFieldLabel(tr('Horario'), helper: tr('Opcional')),
      MpTextField(
        controller: _horario,
        placeholder: tr('Ej: Lun a Vie, 9 a 18'),
        icon: CupertinoIcons.time,
      ),
    ];
  }

  /// Texto del sueldo tal como lo ve el candidato. Se guarda también en
  /// `salary_range` para que todas las pantallas que ya lo muestran sigan
  /// funcionando igual. Null si no se cargó ningún monto.
  String? get _salarioTexto {
    final minimo = _leerMonto(_salarioMin.text);
    final maximo = _leerMonto(_salarioMax.text);
    if (minimo == null && maximo == null) return null;
    final periodo = switch (_periodo) {
      'hora' => tr('por hora'),
      'año' => tr('por año'),
      _ => tr('por mes'),
    };
    final String monto;
    if (minimo != null && maximo != null && minimo != maximo) {
      monto = '${_miles(minimo)} – ${_miles(maximo)}';
    } else if (minimo != null && maximo == null) {
      monto = tr('desde {1}', {'1': _miles(minimo)});
    } else if (minimo == null && maximo != null) {
      monto = tr('hasta {1}', {'1': _miles(maximo!)});
    } else {
      monto = _miles(minimo!);
    }
    return '$_moneda $monto $periodo';
  }

  bool get _sueldoInvertido {
    final minimo = _leerMonto(_salarioMin.text);
    final maximo = _leerMonto(_salarioMax.text);
    return minimo != null && maximo != null && minimo > maximo;
  }

  Widget _campoSueldo() {
    final s = context.mp;
    void formatear(TextEditingController c) {
      final v = _leerMonto(c.text);
      final nuevo = v == null ? '' : _miles(v);
      if (nuevo != c.text) {
        c.value = TextEditingValue(
          text: nuevo,
          selection: TextSelection.collapsed(offset: nuevo.length),
        );
      }
      setState(() {});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: MpTextField(
                controller: _salarioMin,
                placeholder: tr('Mínimo'),
                keyboardType: TextInputType.number,
                onChanged: (_) => formatear(_salarioMin),
              ),
            ),
            const SizedBox(width: MpTokens.space8),
            Expanded(
              child: MpTextField(
                controller: _salarioMax,
                placeholder: tr('Máximo'),
                keyboardType: TextInputType.number,
                onChanged: (_) => formatear(_salarioMax),
              ),
            ),
          ],
        ),
        const SizedBox(height: MpTokens.space8),
        _pildoras(_monedas, _moneda, (v) => setState(() => _moneda = v)),
        const SizedBox(height: MpTokens.space8),
        _pildoras(
          _periodos.values.toList(),
          _periodos[_periodo],
          (v) => setState(() => _periodo =
              _periodos.entries.firstWhere((e) => e.value == v).key),
        ),
        if (_sueldoAnterior != null) ...[
          const SizedBox(height: MpTokens.space8),
          Text(
            tr('Antes decía: "{1}". Revisá que los montos estén bien.', {'1': _sueldoAnterior!}),
            style: MpTokens.caption.copyWith(color: const Color(0xFFB45309)),
          ),
        ],
        if (_sueldoInvertido) ...[
          const SizedBox(height: MpTokens.space8),
          Text(
            tr('El mínimo es mayor que el máximo.'),
            style: MpTokens.caption.copyWith(color: MpTokens.danger),
          ),
        ] else if (_salarioTexto != null) ...[
          const SizedBox(height: MpTokens.space8),
          Text(
            tr('Lo van a ver así: {1}', {'1': _salarioTexto!}),
            style: MpTokens.caption.copyWith(color: s.textSecondary),
          ),
        ],
      ],
    );
  }

  Widget _pildoras(
    List<String> opciones,
    String? valor,
    ValueChanged<String> onPick,
  ) {
    final s = context.mp;

    return Wrap(
      spacing: MpTokens.space8,
      runSpacing: MpTokens.space8,
      children: [
        for (final o in opciones)
          GestureDetector(
            onTap: () => onPick(o),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(
                horizontal: MpTokens.space16,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: o == valor ? s.tint(s.accent, alpha: 0.10) : s.card,
                borderRadius: BorderRadius.circular(MpTokens.radiusMD),
                border: Border.all(
                  color: o == valor ? s.accent : s.borderStrong,
                  width: o == valor ? 1.5 : 1,
                ),
              ),
              child: Text(
                tr(o),
                style: MpTokens.label.copyWith(
                  color: o == valor ? s.accent : s.textSecondary,
                  fontWeight: o == valor ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// El mockup pone las cuatro opciones en una sola fila, pero ahí la maqueta
  /// es más ancha: a 393pt reales "Tiempo completo" se parte en tres líneas.
  /// Se conserva la tarjeta de opción del sistema y se acomoda en 2×2, que es
  /// lo que deja el texto legible en todos los tamaños de la tanda.
  Widget _tarjetasContrato() {
    const iconos = [
      CupertinoIcons.briefcase,
      CupertinoIcons.doc_plaintext,
      CupertinoIcons.clock,
      CupertinoIcons.book,
    ];

    Widget fila(int desde) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = desde; i < desde + 2; i++) ...[
            if (i > desde) const SizedBox(width: MpTokens.space8),
            Expanded(
              child: MpOptionCard(
                icon: iconos[i],
                label: tr(_contratos[i]),
                selected: _contrato == _contratos[i],
                onTap: () => setState(() => _contrato = _contratos[i]),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      children: [
        IntrinsicHeight(child: fila(0)),
        const SizedBox(height: MpTokens.space8),
        IntrinsicHeight(child: fila(2)),
      ],
    );
  }

  // ── Paso 2 · Descripción ───────────────────────────────────────────────────

  List<Widget> _pasoDescripcion() {
    final s = context.mp;

    return [
      Text(
        tr('Descripción de la vacante'),
        style: MpTokens.h2.copyWith(color: s.text),
      ),
      const SizedBox(height: MpTokens.space4),
      Text(
        tr('Es lo que va a leer el candidato, y también lo que usa el match para encontrar perfiles parecidos.'),
        style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
      ),
      const SizedBox(height: MpTokens.space16),
      _asistenteIa(),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Descripción del puesto')),
      MpTextField(
        controller: _descripcion,
        placeholder: tr('Qué va a hacer la persona, con qué equipo, qué se espera…'),
        maxLines: 8,
        counter: '${_descripcion.text.characters.length}/2000',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: MpTokens.space16),
      MpFieldLabel(
        tr('Beneficios y extras'),
        helper: tr('Opcional. Prepaga, home office, capacitación…'),
      ),
      MpTextField(
        controller: _extras,
        placeholder: tr('Ej: Prepaga familiar, 15 días libres extra'),
        maxLines: 3,
      ),
    ];
  }

  Widget _asistenteIa() {
    final s = context.mp;

    return MpAiCard(
      title: tr('Asistente de IA'),
      tag: 'BETA',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tituloListo
                ? tr('Contanos qué necesitás y la IA redacta la descripción a partir del título "{1}". Después la podés editar.', {'1': _titulo.text.trim()})
                : tr('Volvé al paso 1 y cargá el título del puesto: la IA lo necesita para redactar.'),
            style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 13.5),
          ),
          const SizedBox(height: MpTokens.space12),
          MpTextField(
            controller: _notasIa,
            placeholder: tr('Ej: para liderar el desarrollo de nuestra app mobile'),
            maxLines: 2,
            enabled: _tituloListo,
          ),
          if (_errorIa != null) ...[
            const SizedBox(height: MpTokens.space8),
            Text(
              _errorIa!,
              style: MpTokens.caption.copyWith(color: MpTokens.danger),
            ),
          ],
          const SizedBox(height: MpTokens.space12),
          MpButton(
            label: _generandoIa ? tr('Generando…') : tr('Generar descripción con IA'),
            icon: CupertinoIcons.sparkles,
            variant: MpButtonVariant.outline,
            expand: true,
            loading: _generandoIa,
            onPressed: _tituloListo ? _generarConIa : null,
          ),
        ],
      ),
    );
  }

  // ── Paso 3 · Requisitos ────────────────────────────────────────────────────

  List<Widget> _pasoRequisitos() {
    final s = context.mp;

    return [
      Text(tr('Requisitos'), style: MpTokens.h2.copyWith(color: s.text)),
      const SizedBox(height: MpTokens.space4),
      Text(
        tr('Las habilidades que cargues son con las que el match compara los perfiles. Sin habilidades, el match usa sólo el texto.'),
        style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
      ),
      const SizedBox(height: MpTokens.space20),
      MpFieldLabel(tr('Habilidades principales')),
      MpTextField(
        controller: _nuevaHabilidad,
        placeholder: tr('Escribí una habilidad y agregala'),
        icon: CupertinoIcons.tag,
        trailingIcon: CupertinoIcons.add_circled_solid,
        onTrailingTap: _agregarHabilidad,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: MpTokens.space12),
      if (_habilidades.isEmpty)
        Text(
          tr('Todavía no agregaste habilidades.'),
          style: MpTokens.caption.copyWith(color: s.textTertiary),
        )
      else
        Wrap(
          spacing: MpTokens.space8,
          runSpacing: MpTokens.space8,
          children: [
            for (final h in _habilidades)
              MpTagChip(
                label: h,
                onRemove: () => setState(() => _habilidades.remove(h)),
              ),
          ],
        ),
      const SizedBox(height: MpTokens.space24),
      MpCard(
        child: Row(
          children: [
            const MpIconTile(
              icon: CupertinoIcons.lock_fill,
              color: MpTokens.catIndigo,
              size: 42,
            ),
            const SizedBox(width: MpTokens.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr('Vacante confidencial'),
                    style: MpTokens.title.copyWith(color: s.text, fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('No se muestra el nombre de tu empresa en el feed.'),
                    style: MpTokens.caption.copyWith(color: s.textSecondary),
                  ),
                ],
              ),
            ),
            CupertinoSwitch(
              value: _confidencial,
              activeTrackColor: s.accent,
              onChanged: (v) => setState(() => _confidencial = v),
            ),
          ],
        ),
      ),
    ];
  }

  // ── Paso 4 · Publicar ──────────────────────────────────────────────────────

  List<Widget> _pasoPublicar() {
    final s = context.mp;

    return [
      Text(
        tr('Vista previa de tu vacante'),
        style: MpTokens.h2.copyWith(color: s.text),
      ),
      const SizedBox(height: MpTokens.space4),
      Text(
        tr('Así la va a ver la comunidad de candidatos.'),
        style: MpTokens.body.copyWith(color: s.textSecondary, fontSize: 14),
      ),
      const SizedBox(height: MpTokens.space16),
      _vistaPrevia(),
      const SizedBox(height: MpTokens.space16),
      _canales(),
      if (_errorPublicar != null) ...[
        const SizedBox(height: MpTokens.space16),
        MpBanner(
          icon: CupertinoIcons.exclamationmark_triangle,
          title: tr('No se pudo publicar'),
          message: _errorPublicar!,
          color: MpTokens.danger,
        ),
      ],
    ];
  }

  Widget _vistaPrevia() {
    final s = context.mp;
    final titulo = _titulo.text.trim();
    final descripcion = _descripcion.text.trim();

    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MpIconTile(
                icon: _confidencial
                    ? CupertinoIcons.lock_fill
                    : CupertinoIcons.briefcase_fill,
                color: _confidencial ? MpTokens.catIndigo : MpTokens.primary,
                size: 48,
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo.isEmpty ? tr('Título de la vacante') : titulo,
                      style: MpTokens.title.copyWith(
                        color: titulo.isEmpty ? s.textTertiary : s.text,
                      ),
                    ),
                    const SizedBox(height: MpTokens.space4),
                    Text(
                      [
                        if (_ubicacion.text.trim().isNotEmpty)
                          _ubicacion.text.trim(),
                        if (_modalidad != null) _modalidad!,
                        if (_jornada != null) tr(_jornada!),
                        if (_contrato != null) tr(_contrato!),
                        if (_nivel != null) _nivel!,
                      ].join('  ·  '),
                      style: MpTokens.caption.copyWith(color: s.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (descripcion.isNotEmpty) ...[
            const SizedBox(height: MpTokens.space12),
            Text(
              descripcion,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: MpTokens.body.copyWith(
                color: s.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
          if (_habilidades.isNotEmpty) ...[
            const SizedBox(height: MpTokens.space12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final h in _habilidades.take(6)) MpTagChip(label: h),
              ],
            ),
          ],
          if (_salarioTexto != null) ...[
            const SizedBox(height: MpTokens.space12),
            Text(
              _salarioTexto!,
              style: MpTokens.title.copyWith(
                color: MpTokens.successDeep,
                fontSize: 15,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _canales() {
    final s = context.mp;

    return MpCard(
      radius: MpTokens.radiusXL,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Dónde se publica'),
            style: MpTokens.title.copyWith(color: s.text),
          ),
          const SizedBox(height: MpTokens.space12),
          Row(
            children: [
              const MpIconTile(
                icon: CupertinoIcons.checkmark_seal_fill,
                color: MpTokens.primary,
                size: 38,
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Mploya',
                      style: MpTokens.label.copyWith(color: s.text),
                    ),
                    Text(
                      _confidencial
                          ? tr('Feed y buscador, sin el nombre de tu empresa.')
                          : tr('Feed de candidatos, buscador y mapa.'),
                      style: MpTokens.micro.copyWith(color: s.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: MpTokens.space16),
          Container(height: 1, color: s.border),
          const SizedBox(height: MpTokens.space12),
          Text(
            tr('Publicación en canales externos'),
            style: MpTokens.micro.copyWith(color: s.textTertiary),
          ),
          const SizedBox(height: MpTokens.space8),
          Wrap(
            spacing: MpTokens.space8,
            runSpacing: MpTokens.space8,
            children: [
              for (final canal in ['WhatsApp', 'LinkedIn', 'Instagram'])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: s.fill,
                    borderRadius: BorderRadius.circular(MpTokens.radiusXS),
                  ),
                  child: Text(
                    tr('{1} · Próximamente', {'1': canal}),
                    style: MpTokens.micro.copyWith(
                      color: s.textTertiary,
                      fontSize: 10.5,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Barra de acciones ──────────────────────────────────────────────────────

  Widget _barraAcciones() {
    final s = context.mp;
    final ultimo = _paso == _pasos.length - 1;

    return Container(
      padding: EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space12,
        MpTokens.screenPadding,
        MediaQuery.of(context).padding.bottom + MpTokens.space12,
      ),
      decoration: BoxDecoration(
        color: s.card,
        border: Border(top: BorderSide(color: s.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: MpButton(
              label: _paso == 0 ? tr('Cancelar') : tr('Volver'),
              variant: MpButtonVariant.neutral,
              expand: true,
              onPressed: _retroceder,
            ),
          ),
          const SizedBox(width: MpTokens.space8),
          Expanded(
            flex: 2,
            child: ultimo
                ? MpButton(
                    label: _editando ? tr('Guardar cambios') : tr('Publicar vacante'),
                    icon: _editando
                        ? CupertinoIcons.checkmark_alt
                        : CupertinoIcons.paperplane_fill,
                    expand: true,
                    loading: _publicando,
                    onPressed: _tituloListo
                        ? (_editando ? _guardarEdicion : _publicar)
                        : null,
                  )
                : MpButton(
                    label: tr('Continuar'),
                    trailingArrow: true,
                    expand: true,
                    onPressed: _puedeAvanzar ? _avanzar : null,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Intro de 3 pasos antes del wizard de Publicar vacante — una sola vez por
/// empresa (`CoachMarkService.shouldShowPublicarIntro`).
///
/// Inspirada en la pantalla "Cómo contratar con Job Today" (JobToday, capturas
/// que mandó Pedro el 10/9/2026), pero NO es una traducción literal: los 3
/// pasos de Job Today son "publicá tu oferta · revisá perfiles y chateá ·
/// invitá a los mejores", que asume un flujo de texto/CV. Acá los 3 pasos son
/// los reales de Mploya, donde el video es el centro: grabar la vacante,
/// descubrir candidatos deslizando su video en el feed, e invitar a
/// entrevista desde el Pipeline. Un solo acento violeta, sin colores
/// decorativos por ítem — mismo criterio que el resto de la auditoría.
class _PublicarVacanteIntro extends StatelessWidget {
  const _PublicarVacanteIntro();

  static List<(IconData, String, String)> get _pasos => [
    (
      CupertinoIcons.video_camera_solid,
      tr('Grabá tu vacante en video'),
      tr('Contá el puesto en cámara (o dejá que la IA te arme el texto). Un video se nota más humano que un anuncio de texto y filtra mejor.'),
    ),
    (
      CupertinoIcons.play_rectangle_fill,
      tr('Descubrí candidatos en el feed'),
      tr('Deslizá videos de talento uno a la vez, igual que en el feed de Inicio. Nada de listas de CVs para leer.'),
    ),
    (
      CupertinoIcons.person_3_fill,
      tr('Invitá a entrevista desde Candidatos'),
      tr('Cuando alguien te interesa, avanzá su postulación y coordiná la entrevista ahí mismo.'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.mp;

    return MpSurface(
      style: MpSurfaceStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: MpTokens.lightBg,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              MpTokens.screenPadding,
              MpTokens.space12,
              MpTokens.screenPadding,
              MpTokens.space16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: MpIconButton(
                    icon: CupertinoIcons.xmark,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                const SizedBox(height: MpTokens.space16),
                Text(
                  tr('Así se publica en Mploya'),
                  style: MpTokens.h1.copyWith(color: s.text, fontSize: 26),
                ),
                const SizedBox(height: MpTokens.space24),
                Expanded(
                  child: ListView.separated(
                    itemCount: _pasos.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: MpTokens.space20),
                    itemBuilder: (_, i) {
                      final (icon, titulo, texto) = _pasos[i];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MpIconTile(
                            icon: icon,
                            color: MpTokens.primary,
                            size: 44,
                            circular: true,
                          ),
                          const SizedBox(width: MpTokens.space12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titulo,
                                  style: MpTokens.h2.copyWith(
                                    color: s.text,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: MpTokens.space4),
                                Text(
                                  texto,
                                  style: MpTokens.body.copyWith(
                                    color: s.textSecondary,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                MpButton(
                  label: tr('Empezar'),
                  expand: true,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
