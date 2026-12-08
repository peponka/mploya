import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/company_verification_service.dart';
import '../../widgets/ds/mploya_ds.dart';
import 'empresa_verificacion_data.dart';
import '../../l10n/tr.dart';

/// Verificación de la Empresa.
///
/// ╔═══════════════════════════════════════════════════════════════════════╗
/// ║ CONGELADA el 12/8/2026 — diseño Y comportamiento aprobados.           ║
/// ║ No modificar salvo bug funcional o responsive concreto y demostrable. ║
/// ╚═══════════════════════════════════════════════════════════════════════╝
///
/// ESTRUCTURA tomada de `veriifcacion de perfil.png`, con una aclaración
/// importante: ese PNG es de **escritorio y del rol candidato** (identidad,
/// experiencia, educación, referencias, portfolio, insignias, vista previa
/// pública). Nada de eso existe para Empresa. Lo que se reutiliza es la FORMA
/// —estado arriba, progreso por niveles, historial abajo— llevada a móvil y al
/// modelo real de esta app.
///
/// DATOS REALES: la tabla `company_verifications` y sus tres niveles —`basic`,
/// `verified`, `trusted`— con sus estados `pending` / `approved` / `rejected`.
/// Se muestran las filas que existen, con su fecha y su `review_note`.
///
/// OMITIDO, y por qué:
///
/// · **Subida de documentos.** `requestVerification()` espera `document_urls`,
///   pero no hay un bucket para documentos: los únicos son `videos`, `avatars`
///   y `thumbnails`. Subir un PDF a `videos` sería un hack, así que el nivel
///   `verified` se muestra pero no se puede solicitar desde acá todavía.
///
/// · **Progreso hacia `trusted`.** El servicio lo otorga contando
///   `job_applications.status = 'hired'`, pero esa columna sólo admite
///   `pending · viewed · accepted · rejected`: **'hired' no puede existir**, así
///   que el contador siempre daría 0. Dibujar "0 de 5 contrataciones" sería
///   prometer una meta inalcanzable. Se muestra el nivel como informativo.
///
/// · Las insignias por documento, la vista previa pública y los beneficios con
///   números ("3.2x más visibilidad") del PNG: son del candidato, o métricas
///   que nadie mide.
class EmpresaVerificacionScreen extends StatefulWidget {
  /// Datos ya resueltos, para los golden tests.
  final VerificacionData? previewData;

  const EmpresaVerificacionScreen({super.key, this.previewData});

  @override
  State<EmpresaVerificacionScreen> createState() =>
      _EmpresaVerificacionScreenState();
}

class _EmpresaVerificacionScreenState extends State<EmpresaVerificacionScreen> {
  VerificacionData _data = VerificacionData.vacia;
  bool _loading = true;
  bool _verificando = false;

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

  Future<void> _load() async {
    if (widget.previewData != null) return;
    if (!mounted) return;
    setState(() => _loading = true);
    final d = await loadVerificacion();
    if (!mounted) return;
    setState(() {
      _data = d;
      _loading = false;
    });
  }

  Future<void> _verificarEmail() async {
    if (_verificando || widget.previewData != null) return;
    setState(() => _verificando = true);
    final r = await verificarEmailCorporativo();
    if (!mounted) return;
    setState(() => _verificando = false);

    final (titulo, mensaje) = switch (r) {
      ResultadoAutoVerificacion.verificada => (
          tr('Email verificado'),
          tr('Tu dominio corporativo quedó verificado.'),
        ),
      ResultadoAutoVerificacion.dominioPublico => (
          tr('No pudimos verificarlo'),
          tr('Tu cuenta usa un dominio de correo público ({1}). La verificación automática necesita el dominio propio de la empresa.', {'1': _data.dominioEmail ?? "gmail, hotmail y similares"}),
        ),
      ResultadoAutoVerificacion.noDisponible => (
          tr('Verificación pendiente'),
          tr('La solicitud de verificación estará disponible próximamente.'),
        ),
      ResultadoAutoVerificacion.error => (
          tr('No pudimos verificarlo'),
          tr('Probá de nuevo en un momento.'),
        ),
    };

    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Entendido')),
          ),
        ],
      ),
    );

    if (r == ResultadoAutoVerificacion.verificada) await _load();
  }

  bool _enviandoDocs = false;

  /// Documentación legal (080): la empresa elige 1 a 5 archivos (PDF o foto),
  /// se suben a su carpeta privada y se pide la revisión. Status siempre
  /// "pending": lo aprueba un moderador desde el panel de administración.
  Future<void> _enviarDocumentacion() async {
    if (_enviandoDocs || widget.previewData != null) return;
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (res == null || res.files.isEmpty || !mounted) return;
    final archivos = res.files.take(5).toList();
    if (archivos.any((f) => (f.size) > 10 * 1024 * 1024)) {
      await _aviso(tr('Archivo muy pesado'), tr('Cada archivo puede pesar hasta 10 MB.'));
      return;
    }
    setState(() => _enviandoDocs = true);
    try {
      final rutas = <String>[];
      final ts = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < archivos.length; i++) {
        final f = archivos[i];
        final bytes = f.bytes;
        if (bytes == null) continue;
        final ext = (f.extension ?? 'pdf').toLowerCase();
        final mime = ext == 'pdf'
            ? 'application/pdf'
            : (ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg'));
        final ruta = '$uid/${ts}_$i.$ext';
        await db.storage.from('verificaciones').uploadBinary(
              ruta,
              bytes,
              fileOptions: FileOptions(contentType: mime, upsert: false),
            );
        rutas.add(ruta);
      }
      if (rutas.isEmpty) throw Exception('sin archivos');
      await db.rpc('request_company_verification', params: {'p_docs': rutas, 'p_notes': ''});
      if (!mounted) return;
      setState(() => _enviandoDocs = false);
      await _aviso(tr('Documentación enviada'),
          tr('La revisamos en 1 a 2 días hábiles. Te avisamos en la app cuando esté lista.'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviandoDocs = false);
      final msg = e is PostgrestException && e.message.trim().isNotEmpty
          ? e.message
          : tr('No pudimos enviar la documentación. Probá de nuevo en un momento.');
      await _aviso(tr('No se pudo enviar'), msg);
    }
  }

  Future<void> _aviso(String titulo, String mensaje) {
    return showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(ctx), child: Text(tr('Entendido'))),
        ],
      ),
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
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
                  title: tr('Verificación'),
                  subtitle: tr('Genera confianza con los candidatos.'),
                  onBack: () => Navigator.of(context).maybePop(),
                  actions: [
                    MpIconButton(
                      icon: CupertinoIcons.refresh,
                      onPressed: _load,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CupertinoActivityIndicator(radius: 15))
                    : CustomScrollView(
                        slivers: [
                          CupertinoSliverRefreshControl(onRefresh: _load),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(
                              MpTokens.screenPadding,
                              MpTokens.space16,
                              MpTokens.screenPadding,
                              MpTokens.space32,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildListDelegate(_cuerpo()),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _cuerpo() {
    if (_data.error) {
      return [
        MpEmptyState(
          icon: CupertinoIcons.exclamationmark_triangle,
          title: tr('No pudimos leer tu verificación'),
          message: tr('Revisá tu conexión y volvé a intentar.'),
          actionLabel: tr('Reintentar'),
          onAction: _load,
        ),
      ];
    }

    return [
      _estadoActual(),
      const SizedBox(height: MpTokens.space24),
      MpSectionHeader(
        title: tr('Niveles'),
        subtitle: tr('Cada uno se otorga por su propio criterio.'),
      ),
      const SizedBox(height: MpTokens.space12),
      _niveles(),
      const SizedBox(height: MpTokens.space24),
      ..._historial(),
    ];
  }

  // ── Estado actual ──
  Widget _estadoActual() {
    final nivel = _data.nivel;
    final verificada = nivel != VerificationLevel.none;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MpTokens.space20),
      decoration: BoxDecoration(
        color: verificada ? const Color(0xFF7FE0B6) : MpTokens.lightFill,
        borderRadius: BorderRadius.circular(MpTokens.radiusXL),
        border: verificada
            ? null
            : Border.all(color: MpTokens.lightBorderStrong),
      ),
      child: Column(
        children: [
          Icon(
            verificada
                ? CupertinoIcons.checkmark_seal_fill
                : CupertinoIcons.checkmark_seal,
            size: 44,
            color: verificada ? MpTokens.ink : MpTokens.lightTextTertiary,
          ),
          const SizedBox(height: MpTokens.space12),
          Text(
            verificada
                ? CompanyVerificationService.levelLabel(nivel)
                : tr('Sin verificar'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Titulos',
              fontSize: 22.5,
              fontWeight: FontWeight.w700,
              color: verificada ? MpTokens.ink : MpTokens.lightText,
            ),
          ),
          const SizedBox(height: MpTokens.space4),
          Text(
            verificada
                ? tr('Los candidatos ven este estado en tu perfil.')
                : tr('Todavía no completaste ningún nivel de verificación.'),
            textAlign: TextAlign.center,
            style: MpTokens.caption.copyWith(
              color: verificada ? MpTokens.ink : MpTokens.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Los tres niveles reales ──
  Widget _niveles() {
    return Column(
      children: [
        _fichaNivel(
          nivel: VerificationLevel.basic,
          icono: CupertinoIcons.mail,
          titulo: tr('Email corporativo'),
          criterio: tr('Tu cuenta usa el dominio propio de la empresa, no un correo público.'),
          accion: _data.tieneAprobado(VerificationLevel.basic)
              ? null
              : MpButton(
                  label: tr('Verificar mi email'),
                  icon: CupertinoIcons.checkmark_shield,
                  size: MpButtonSize.small,
                  loading: _verificando,
                  onPressed: _verificarEmail,
                ),
        ),
        const SizedBox(height: MpTokens.space8),
        _fichaNivel(
          nivel: VerificationLevel.verified,
          icono: CupertinoIcons.doc_text,
          titulo: tr('Documentación legal'),
          criterio: tr('Un moderador revisa la documentación de la empresa.'),
          nota: _data.tieneAprobado(VerificationLevel.verified) || _data.pendienteDe(VerificationLevel.verified) != null
              ? null
              : tr('Subí el RUC, la constancia de inscripción o el contrato social, en PDF o foto. Lo revisamos en 1 a 2 días hábiles.'),
          accion: _data.tieneAprobado(VerificationLevel.verified) || _data.pendienteDe(VerificationLevel.verified) != null
              ? null
              : MpButton(
                  label: _data.rechazoDe(VerificationLevel.verified) != null
                      ? tr('Volver a enviar')
                      : tr('Enviar documentación'),
                  icon: CupertinoIcons.doc_on_doc,
                  size: MpButtonSize.small,
                  loading: _enviandoDocs,
                  onPressed: _enviarDocumentacion,
                ),
        ),
        const SizedBox(height: MpTokens.space8),
        _fichaNivel(
          nivel: VerificationLevel.trusted,
          icono: CupertinoIcons.rosette,
          titulo: tr('Empresa de confianza'),
          criterio: tr('Se otorga por historial de contrataciones en la plataforma.'),
          nota: tr('Informativo: por ahora se asigna manualmente.'),
        ),
      ],
    );
  }

  Widget _fichaNivel({
    required VerificationLevel nivel,
    required IconData icono,
    required String titulo,
    required String criterio,
    String? nota,
    Widget? accion,
  }) {
    final s = context.mp;
    final aprobado = _data.tieneAprobado(nivel);
    final pendiente = _data.pendienteDe(nivel);
    final rechazo = _data.rechazoDe(nivel);

    final badge = aprobado
        ? MpStatusBadge(label: tr('Obtenido'), status: MpStatus.active)
        : pendiente != null
            ? MpStatusBadge(label: tr('En revisión'), status: MpStatus.paused)
            : rechazo != null
                ? MpStatusBadge(
                    label: tr('Rechazado'), status: MpStatus.danger)
                : null;

    return MpCard(
      radius: MpTokens.radiusLG,
      padding: const EdgeInsets.all(MpTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: aprobado
                      ? MpTokens.success.withValues(alpha: 0.12)
                      : MpTokens.lightFill,
                  borderRadius: BorderRadius.circular(MpTokens.radiusSM),
                ),
                child: Icon(
                  icono,
                  size: 19,
                  color: aprobado ? MpTokens.success : s.textTertiary,
                ),
              ),
              const SizedBox(width: MpTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titulo,
                      style:
                          MpTokens.title.copyWith(color: s.text, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      criterio,
                      style: MpTokens.micro.copyWith(color: s.textSecondary),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: MpTokens.space8),
                badge,
              ],
            ],
          ),
          if (nota != null) ...[
            const SizedBox(height: MpTokens.space8),
            Text(
              nota,
              style: MpTokens.micro.copyWith(color: s.textTertiary),
            ),
          ],
          if (accion != null) ...[
            const SizedBox(height: MpTokens.space12),
            Align(alignment: Alignment.centerLeft, child: accion),
          ],
        ],
      ),
    );
  }

  // ── Historial real ──
  List<Widget> _historial() {
    final s = context.mp;

    if (_data.historial.isEmpty) {
      return [
        MpCard(
          padding: const EdgeInsets.symmetric(vertical: MpTokens.space24),
          child: MpEmptyState(
            icon: CupertinoIcons.time,
            title: tr('Sin movimientos'),
            message: tr('Cuando se registre una verificación vas a ver acá su fecha y el comentario de quien la revisó.'),
          ),
        ),
      ];
    }

    return [
      MpSectionHeader(title: tr('Historial')),
      const SizedBox(height: MpTokens.space12),
      MpRowGroup(
        rows: [
          for (final v in _data.historial)
            MpListRow(
              leading: Icon(
                v.aprobada
                    ? CupertinoIcons.checkmark_circle_fill
                    : v.rechazada
                        ? CupertinoIcons.xmark_circle_fill
                        : CupertinoIcons.clock_fill,
                size: 22,
                color: v.aprobada
                    ? MpTokens.success
                    : v.rechazada
                        ? MpTokens.danger
                        : MpTokens.premium,
              ),
              title: CompanyVerificationService.levelLabel(v.nivel),
              subtitle: v.notaDeRevision,
              titleMaxLines: 2,
              trailingText: _fecha(v.cuando),
              showChevron: false,
            ),
        ],
      ),
      const SizedBox(height: MpTokens.space8),
      Text(
        tr('Cada fila es un registro real de la revisión.'),
        style: MpTokens.micro.copyWith(color: s.textTertiary),
      ),
    ];
  }

  static const _meses = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];

  String _fecha(DateTime? d) {
    if (d == null) return '';
    return '${d.day} ${tr(_meses[d.month - 1])}';
  }
}
