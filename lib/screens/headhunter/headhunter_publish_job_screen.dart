import '../../services/primeros_pasos_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/ai_match_service.dart';
import '../../services/headhunter_clients_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import '../../l10n/tr.dart';
import '../../widgets/headhunter/hh_desk_ui.dart';

/// Publicar vacante de Headhunter.
///
/// Migrada al sistema de diseño (18/8/2026), 7ª pantalla — mismo patrón de
/// `headhunter_dashboard_screen.dart`.
///
/// NO es un wizard de varios pasos (a diferencia de lo que sugiere el
/// nombre del mockup "publicar vacante 2/3"): es un único `ListView` con
/// 3 tarjetas (IA / campos / preferencias), igual que
/// `empresa_publicar_vacante_screen.dart` en estructura. Ese sibling SÍ
/// es un wizard de 4 pasos con `MpStepper` — no se copió esa estructura
/// acá porque cambiaría el flujo real (esto sería un cambio funcional,
/// fuera de alcance de un rediseño visual). Patrón:
///
///   · Aviso de éxito/error → [MpBanner] (reemplaza el `Container` tinte
///     a mano). `title` es genérico ("Listo"/"Revisá esto"); el texto
///     real que verifican los tests va en `message`, sin cambios.
///   · Campos               → [MpFieldLabel] + [MpTextField].
///   · Jornada/Experiencia  → SIN cambio de widget: siguen siendo pills en
///     `Wrap` a mano (tokenizadas). No hay equivalente en `ds/` para
///     "elegí una opción entre N" fuera de listas con contador
///     ([MpSegmentedFilter], que no encaja: esto no es un filtro).
///   · CTA inferior          → [MpButton] (`variant: primary, expand: true,
///     loading: _publishing`) — el parámetro `loading` ya resuelve el
///     spinner que antes se armaba a mano.
///
/// El botón "Publicar" de la barra de navegación queda como
/// `CupertinoButton` simple, sin cambios: no tenía ningún color
/// hardcodeado que migrar, y es el patrón nativo correcto para una acción
/// de `trailing` en una `CupertinoNavigationBar`.
typedef HeadhunterPublishOverride =
    Future<String?> Function(Map<String, dynamic> values);


/// Avisa a Panel y Búsquedas que hay una búsqueda nueva, para que se
/// recarguen sin tener que refrescar la página.
final ValueNotifier<int> busquedasHeadhunterCambiaron = ValueNotifier<int>(0);

class HeadhunterPublishJobScreen extends StatefulWidget {
  const HeadhunterPublishJobScreen({
    super.key,
    this.publishOverride,
    this.initialValues = const {},
  });

  final HeadhunterPublishOverride? publishOverride;
  final Map<String, dynamic> initialValues;

  @override
  State<HeadhunterPublishJobScreen> createState() =>
      _HeadhunterPublishJobScreenState();
}

class _HeadhunterPublishJobScreenState
    extends State<HeadhunterPublishJobScreen> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _salary;
  late final TextEditingController _schedule;
  late final TextEditingController _extras;
  late final TextEditingController _tags;
  String? _employmentType;
  String? _experienceLevel;
  bool _confidential = false;
  // Cliente para el que es la búsqueda (opcional). Antes no se podía
  // elegir y la búsqueda nunca quedaba ligada a "Mis clientes".
  List<Map<String, dynamic>> _clientes = const [];
  String? _clienteId;
  bool _publishing = false;
  bool _generating = false;
  String? _message;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _clienteId = widget.initialValues['client_id']?.toString();
    if (widget.publishOverride == null) {
      listHeadhunterClients().then((c) {
        if (mounted) setState(() => _clientes = c);
      }).catchError((Object e) {
        debugPrint('publicar búsqueda · clientes: $e');
      });
    }
    final values = widget.initialValues;
    _title = TextEditingController(text: values['title']?.toString() ?? '');
    _description = TextEditingController(
      text: values['description']?.toString() ?? '',
    );
    _salary = TextEditingController(
      text: values['salary_range']?.toString() ?? '',
    );
    _schedule = TextEditingController(
      text: values['schedule']?.toString() ?? '',
    );
    _extras = TextEditingController(text: values['extras']?.toString() ?? '');
    _tags = TextEditingController(
      text: (values['required_tags'] as List? ?? const []).join(', '),
    );
    _employmentType = values['employment_type']?.toString();
    _experienceLevel = values['experience_level']?.toString();
    _confidential = values['is_stealth'] == true;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _salary.dispose();
    _schedule.dispose();
    _extras.dispose();
    _tags.dispose();
    super.dispose();
  }

  List<String> get _tagList => _tags.text
      .split(',')
      .map((tag) => tag.trim().replaceAll('#', ''))
      .where((tag) => tag.isNotEmpty)
      .toList();

  Map<String, dynamic> get _values => {
    'p_title': _title.text.trim(),
    'p_salary': _salary.text.trim(),
    'p_tags': _tagList,
    'p_is_stealth': _confidential,
    'p_lat': null,
    'p_lng': null,
    'p_description': _nullable(_description.text),
    'p_employment_type': _employmentType,
    'p_schedule': _nullable(_schedule.text),
    'p_experience_level': _experienceLevel,
    'p_extras': _nullable(_extras.text),
  };

  String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _generate() async {
    final title = _title.text.trim();
    if (title.isEmpty || _generating) {
      setState(() {
        _success = false;
        _message = tr('Ingresá primero el título del puesto.');
      });
      return;
    }
    setState(() {
      _generating = true;
      _message = null;
    });
    final result = await AIMatchService.instance.generateJobPosting(title);
    if (!mounted) return;
    if (result == null) {
      setState(() {
        _generating = false;
        _success = false;
        _message =
            tr('No se pudo generar el contenido. Podés completar el formulario manualmente.');
      });
      return;
    }
    final requirements = (result['requirements'] as List? ?? const [])
        .map((item) => '• $item')
        .join('\n');
    setState(() {
      final description = result['description']?.toString().trim() ?? '';
      _description.text = [
        if (description.isNotEmpty) description,
        if (requirements.isNotEmpty) 'Requisitos:\n$requirements',
      ].join('\n\n');
      final salary = result['salary_range']?.toString().trim() ?? '';
      if (salary.isNotEmpty) _salary.text = salary;
      final tags = (result['tags'] as List? ?? const [])
          .map((tag) => tag.toString().replaceAll('#', ''))
          .join(', ');
      if (tags.isNotEmpty) _tags.text = tags;
      _generating = false;
      _success = true;
      _message = tr('Contenido generado. Revisalo antes de publicar.');
    });
  }

  Future<void> _publish() async {
    if (_publishing) return;
    if (_title.text.trim().isEmpty) {
      setState(() {
        _success = false;
        _message = tr('El título del puesto es obligatorio.');
      });
      return;
    }
    setState(() {
      _publishing = true;
      _message = null;
    });
    try {
      String? jobId;
      if (widget.publishOverride != null) {
        jobId = await widget.publishOverride!(_values);
      } else {
        final client = Supabase.instance.client;
        if (client.auth.currentUser == null) {
          throw StateError('La sesión no está disponible.');
        }
        final result = await client.rpc(
          'create_job_with_postgis',
          params: _values,
        );
        jobId = result?.toString();
      }
      if (jobId == null || jobId.isEmpty) {
        throw StateError('La vacante no devolvió un identificador.');
      }
      if (widget.publishOverride == null) {
        AIMatchService.instance.generateJobEmbedding(jobId);
        if (_clienteId != null) {
          try {
            await Supabase.instance.client
                .from('jobs')
                .update({'client_id': _clienteId})
                .eq('id', jobId);
          } catch (e) {
            debugPrint('publicar búsqueda · vincular cliente: $e');
          }
        }
      }
      busquedasHeadhunterCambiaron.value++;
      // Primera búsqueda de la cuenta: confeti (3/12/2026).
      if (widget.publishOverride == null &&
          await PrimerosPasosService.instance.esPrimeraVacante()) {
        festejar(Hito.primeraBusqueda);
      }
      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _publishing = false;
          _success = true;
          _message = tr('Vacante publicada.');
        });
      }
    } catch (error) {
      debugPrint('Headhunter publish job: $error');
      if (!mounted) return;
      setState(() {
        _publishing = false;
        _success = false;
        _message =
            tr('No se pudo publicar la vacante. Tus datos siguen en el formulario.');
      });
    }
  }

  // ── Compu (muestra aprobada 26/11/2026) ─────────────────────────────────

  Widget _campo(String label, TextEditingController c, String placeholder,
          {int maxLines = 1, String? ayuda}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: label),
              if (ayuda != null)
                TextSpan(
                  text: '  $ayuda',
                  style: const TextStyle(
                      fontWeight: FontWeight.w500, color: Color(0xFF8A93A3)),
                ),
            ]),
            style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w700, color: cpInk),
          ),
          const SizedBox(height: 6),
          CupertinoTextField(
            controller: c,
            placeholder: placeholder,
            maxLines: maxLines,
            minLines: maxLines > 1 ? maxLines : null,
            onChanged: (_) => setState(() {}),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            style: const TextStyle(fontSize: 15, height: 1.45, color: cpInk),
            placeholderStyle:
                const TextStyle(fontSize: 15, color: Color(0xFF8A93A3)),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD6DAE1)),
            ),
          ),
        ],
      );

  Widget _pildorasDesk(String label, List<String> valores, String? elegido,
          ValueChanged<String> onElegir) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text(label,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700, color: cpInk)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in valores)
                cpClic(
                  onTap: () => onElegir(v),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                    decoration: BoxDecoration(
                      color: elegido == v ? cpInk : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: elegido == v ? cpInk : const Color(0xFFD6DAE1)),
                    ),
                    child: Text(tr(v),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: elegido == v
                                ? const Color(0xFFFFFFFF)
                                : cpInk)),
                  ),
                ),
            ],
          ),
        ],
      );

  Widget _desk(BuildContext context) {
    final titulo = _title.text.trim();
    final desc = _description.text.trim();
    final etiquetas = [
      if (_employmentType != null) tr(_employmentType!),
      if (_salary.text.trim().isNotEmpty) _salary.text.trim(),
      ..._tagList.take(3),
    ];

    return CandPaginaCompu(
      titulo: tr('Publicar búsqueda'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cpTitular(
            tr('Publicá una búsqueda'),
            bajada: tr('Escribí el puesto y dejá que la IA arme el resto. Revisás todo antes de publicar.'),
          ),
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(26),
                  decoration: cpTarjeta(poster: true, radio: 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_message != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _success
                                ? const Color(0xFFDDF6EA)
                                : const Color(0xFFFFE4DA),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            '${_success ? '✓' : '⚠️'} ${_message!}',
                            style: const TextStyle(fontSize: 14, color: cpInk),
                          ),
                        ),
                      _campo(tr('Título del puesto *'), _title,
                          tr('Ej: Flutter Developer')),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE7FF),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            cpIcono('✨', tam: 42),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Completar con IA'),
                                      style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: cpInk)),
                                  Text(
                                      tr('La IA completa los campos y podés editar todo antes de guardar.'),
                                      style: const TextStyle(
                                          fontSize: 13, color: Color(0xFF4C1D95))),
                                ],
                              ),
                            ),
                            cpPildora('✨ ${tr('Completar')}',
                                _generating ? null : _generate,
                                lleno: true, alto: 42, cargando: _generating),
                          ],
                        ),
                      ),
                      _campo(tr('Descripción'), _description,
                          tr('Responsabilidades y requisitos del puesto'),
                          maxLines: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: _campo(tr('Rango salarial'), _salary,
                                  tr('Ej: USD 1.500 – 2.000 por mes'),
                                  ayuda: tr('(opcional)'))),
                          const SizedBox(width: 14),
                          Expanded(
                              child: _campo(tr('Horario'), _schedule,
                                  tr('Ej: Lunes a viernes, 8 a 17 h'),
                                  ayuda: tr('(opcional)'))),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: _campo('Skills', _tags, tr('Separadas por coma'))),
                          const SizedBox(width: 14),
                          Expanded(
                              child: _campo(tr('Extras'), _extras,
                                  tr('Ej: Seguro médico, bono anual'),
                                  ayuda: tr('(opcional)'))),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _pildorasDesk(
                                tr('Jornada'),
                                const ['Completa', 'Parcial', 'Por horas'],
                                _employmentType,
                                (v) => setState(() => _employmentType = v)),
                          ),
                          Expanded(
                            child: _pildorasDesk(
                                tr('Experiencia'),
                                const ['Sin experiencia', 'Se valora', 'Imprescindible'],
                                _experienceLevel,
                                (v) => setState(() => _experienceLevel = v)),
                          ),
                        ],
                      ),
                      if (_clientes.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _etiquetaCliente(),
                        const SizedBox(height: 8),
                        _selectorCliente(),
                      ],
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F5F7),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const Text('🕶️', style: TextStyle(fontSize: 22)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Vacante confidencial'),
                                      style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: cpInk)),
                                  Text(tr('Oculta quién publica la vacante.'),
                                      style: const TextStyle(
                                          fontSize: 13, color: Color(0xFF6B7585))),
                                ],
                              ),
                            ),
                            CupertinoSwitch(
                              value: _confidential,
                              onChanged: (v) => setState(() => _confidential = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                                tr('La búsqueda queda asociada a tu cuenta Headhunter.'),
                                style: const TextStyle(
                                    fontSize: 13, color: Color(0xFF6B7585))),
                          ),
                          cpPildora(tr('Cancelar'),
                              () => Navigator.of(context).maybePop()),
                          const SizedBox(width: 10),
                          cpPildora('${tr('Publicar búsqueda')} →',
                              _publishing ? null : _publish,
                              lleno: true, alto: 50, cargando: _publishing),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 28),
              SizedBox(
                width: 400,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr('Así la ven los candidatos'),
                        style: const TextStyle(
                            fontFamily: MpTokens.serif, fontSize: 20.5, color: cpInk)),
                    const SizedBox(height: 12),
                    Container(
                      decoration: cpTarjeta(radio: 22),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            color: cpVerde,
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _confidential
                                        ? cpIcono('🕶️', tam: 44)
                                        : hhLogo(tr('Headhunter'), tam: 44),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            _confidential
                                                ? tr('Empresa confidencial')
                                                : tr('Tu cuenta Headhunter'),
                                            style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: cpInk)),
                                        Text(tr('Publicada hoy'),
                                            style: const TextStyle(
                                                fontSize: 12.5, color: cpInk)),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  titulo.isEmpty ? tr('Título del puesto') : titulo,
                                  style: TextStyle(
                                    fontFamily: MpTokens.serif,
                                    fontSize: 27.5,
                                    height: 1,
                                    color: titulo.isEmpty
                                        ? const Color(0x800B1220)
                                        : cpInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (etiquetas.isNotEmpty)
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (var i = 0; i < etiquetas.length; i++)
                                        hhChip(etiquetas[i],
                                            hhSuaves[i % hhSuaves.length], cpInk),
                                    ],
                                  ),
                                const SizedBox(height: 12),
                                Text(
                                  desc.isEmpty
                                      ? tr('La descripción aparece acá…')
                                      : desc,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 14,
                                      height: 1.5,
                                      color: desc.isEmpty
                                          ? const Color(0xFF8A93A3)
                                          : cpTexto2),
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  height: 42,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: cpInk,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text('🎥 ${tr('Postularme con mi video')}',
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFFFFFFF))),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF4D6),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('Revisá esto'),
                              style: const TextStyle(
                                  fontFamily: MpTokens.serif,
                                  fontSize: 19,
                                  color: cpInk)),
                          const SizedBox(height: 6),
                          Text(
                              tr('Si la IA completó la descripción, leela antes de publicar. Los candidatos se postulan con su video.'),
                              style: const TextStyle(
                                  fontSize: 14, height: 1.5, color: Color(0xFF3A2A00))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _etiquetaCliente() => Text(
        tr('¿Para qué cliente es? (opcional)'),
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0B1220),
        ),
      );

  Widget _selectorCliente() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          cpFiltro(tr('Sin cliente'), _clienteId == null,
              () => setState(() => _clienteId = null)),
          for (final c in _clientes)
            cpFiltro(
              c['company_name']?.toString() ?? tr('Cliente'),
              _clienteId == c['id']?.toString(),
              () => setState(() => _clienteId = c['id']?.toString()),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).size.width >= 1100) return _desk(context);
    return MpSurface(
      style: MpSurfaceStyle.light,
      child: Builder(
        builder: (context) {
          final s = context.mp;
          return CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cpBarraInterna(context, tr('Publicar vacante'), acciones: [CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _publishing ? null : _publish,
                child: _publishing
                    ? const CupertinoActivityIndicator(radius: 8)
                    : Text(tr('Publicar')),
              )]), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: SafeArea(child: _content(context))))]),);
        },
      ),
    );
  }

  Widget _content(BuildContext context) {
    final s = context.mp;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        MpTokens.screenPadding,
        MpTokens.space20,
        MpTokens.screenPadding,
        MpTokens.space40,
      ),
      children: [
        Text(tr('Creá una vacante'), style: MpTokens.h1.copyWith(color: s.text, fontSize: 26)),
        const SizedBox(height: MpTokens.space4),
        Text(
          tr('La vacante quedará asociada a tu cuenta Headhunter.'),
          style: MpTokens.body.copyWith(color: s.textSecondary),
        ),
        if (_message != null) ...[
          const SizedBox(height: MpTokens.space16),
          MpBanner(
            icon: _success ? CupertinoIcons.checkmark_circle : CupertinoIcons.exclamationmark_circle,
            title: _success ? tr('Listo') : tr('Revisá esto'),
            message: _message!,
            color: _success ? MpTokens.success : MpTokens.danger,
          ),
        ],
        const SizedBox(height: MpTokens.space16),
        MpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MpFieldLabel(tr('Título del puesto *')),
              MpTextField(controller: _title, placeholder: tr('Ej: Flutter Developer')),
              const SizedBox(height: MpTokens.space12),
              MpButton(
                label: tr('Completar con IA'),
                icon: CupertinoIcons.sparkles,
                variant: MpButtonVariant.primary,
                expand: true,
                loading: _generating,
                onPressed: _generating ? null : _generate,
              ),
              const SizedBox(height: MpTokens.space8),
              Text(
                tr('La IA completa los campos y podés editar todo antes de guardar.'),
                style: MpTokens.micro.copyWith(color: s.textTertiary),
              ),
            ],
          ),
        ),
        const SizedBox(height: MpTokens.space12),
        MpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MpFieldLabel(tr('Descripción')),
              MpTextField(
                controller: _description,
                placeholder: tr('Responsabilidades y requisitos del puesto'),
                maxLines: 5,
              ),
              const SizedBox(height: MpTokens.space12),
              MpFieldLabel(tr('Rango salarial')),
              MpTextField(controller: _salary, placeholder: tr('Opcional')),
              const SizedBox(height: MpTokens.space12),
              MpFieldLabel(tr('Horario')),
              MpTextField(controller: _schedule, placeholder: tr('Opcional')),
              const SizedBox(height: MpTokens.space12),
              const MpFieldLabel('Skills'),
              MpTextField(controller: _tags, placeholder: tr('Separadas por coma')),
              const SizedBox(height: MpTokens.space12),
              MpFieldLabel(tr('Extras')),
              MpTextField(controller: _extras, placeholder: tr('Opcional'), maxLines: 2),
              if (_clientes.isNotEmpty) ...[
                const SizedBox(height: MpTokens.space12),
                _etiquetaCliente(),
                const SizedBox(height: 8),
                _selectorCliente(),
              ],
            ],
          ),
        ),
        const SizedBox(height: MpTokens.space12),
        MpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _picker(
                s,
                tr('Jornada'),
                const ['Completa', 'Parcial', 'Por horas'],
                _employmentType,
                (value) => setState(() => _employmentType = value),
              ),
              const SizedBox(height: MpTokens.space16),
              _picker(
                s,
                'Experiencia',
                const ['Sin experiencia', 'Se valora', 'Imprescindible'],
                _experienceLevel,
                (value) => setState(() => _experienceLevel = value),
              ),
              const SizedBox(height: MpTokens.space16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Vacante confidencial'),
                          style: TextStyle(color: s.text, fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: MpTokens.space2),
                        Text(
                          tr('Oculta quién publica la vacante.'),
                          style: MpTokens.micro.copyWith(color: s.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  CupertinoSwitch(
                    value: _confidential,
                    onChanged: (value) => setState(() => _confidential = value),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: MpTokens.space20),
        MpButton(
          label: tr('Publicar vacante'),
          variant: MpButtonVariant.primary,
          expand: true,
          size: MpButtonSize.large,
          loading: _publishing,
          onPressed: _publishing ? null : _publish,
        ),
        const SizedBox(height: MpTokens.space8),
        Text(
          tr('No se crean clientes, mandatos, promociones ni canales externos.'),
          textAlign: TextAlign.center,
          style: MpTokens.micro.copyWith(color: s.textTertiary),
        ),
      ],
    );
  }

  Widget _picker(
    MpSurfaceStyle s,
    String label,
    List<String> values,
    String? selected,
    ValueChanged<String> onSelected,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: s.text, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: MpTokens.space8),
        Wrap(
          spacing: MpTokens.space8,
          runSpacing: MpTokens.space8,
          children: [
            for (final value in values)
              GestureDetector(
                onTap: () => onSelected(value),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected == value ? MpTokens.primary : s.fill,
                    borderRadius: BorderRadius.circular(MpTokens.radiusPill),
                  ),
                  child: Text(
                    value,
                    style: TextStyle(
                      color: selected == value ? const Color(0xFFFFFFFF) : s.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
