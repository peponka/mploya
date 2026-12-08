import 'primeros_pasos_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import '../config/features.dart';
import '../screens/boost_profile_screen.dart';
import '../screens/camera_screen.dart';
import '../widgets/candidato/cand_pagina.dart';
import '../widgets/candidato/cand_postular_dialog.dart';
import 'ghost_apply_service.dart';
import 'my_profile_service.dart';

/// Sube cada vez que una postulación queda registrada: el Inicio lo escucha
/// para refrescar "Mis postulaciones".
final ValueNotifier<int> postulacionesCambiaron = ValueNotifier<int>(0);

/// Flujo único de postulación del candidato (28/11/2026). Lo usan Vacantes y
/// el feed de videos, así las dos puertas se comportan igual: mismo diálogo
/// de video, modo anónimo para confidenciales, cámara si hace falta y los
/// mismos avisos de error.
///
/// Devuelve `true` si la postulación quedó registrada (o ya lo estaba).
Future<bool> postularseAVacante(
  BuildContext context, {
  required String jobId,
  required String jobTitle,
  String? empresa,
}) async {
  final supabase = Supabase.instance.client;
  final uid = supabase.auth.currentUser?.id;
  if (uid == null) {
    _aviso(context, tr('Iniciá sesión'),
        tr('Necesitás iniciar sesión para postularte a esta vacante.'));
    return false;
  }

  Map<String, dynamic>? perfil;
  try {
    perfil = await loadMyProfile(client: supabase);
  } catch (e) {
    debugPrint('postulación · perfil: $e');
    if (context.mounted) {
      _aviso(context, tr('No pudimos continuar'),
          tr('No pudimos leer tu perfil. Revisá tu conexión y probá de nuevo.'));
    }
    return false;
  }

  final tieneVideo = (perfil?['video_url']?.toString() ?? '').isNotEmpty;
  final tipo = perfil?['account_type'];
  final esConfidencial = tipo == 'confidencial' || tipo == 'stealth';

  if (!context.mounted) return false;
  final eleccion = await mostrarEleccionPostulacion(
    context,
    puesto: jobTitle,
    empresa: empresa,
    tieneVideo: tieneVideo,
    esConfidencial: esConfidencial,
  );
  if (eleccion == null || !context.mounted) return false;

  // Confidencial en anónimo: va a ghost_applications, nunca a
  // job_applications (ahí la empresa vería quién es).
  if (esConfidencial && eleccion.anonimo && !eleccion.videoNuevo) {
    final error = await GhostApplyService.instance.ghostApply(
      jobId: jobId,
      jobTitle: jobTitle,
    );
    if (context.mounted) {
      _aviso(
        context,
        error == null ? tr('👻 Postulación anónima enviada') : tr('Aviso'),
        error ??
            tr('Tu perfil anónimo fue enviado a la empresa. Solo van a ver tu identidad si la desbloquean.'),
      );
    }
    if (error == null) postulacionesCambiaron.value++;
    return error == null;
  }

  if (eleccion.videoNuevo || !tieneVideo) {
    final grabado = await Navigator.push(
      context,
      CupertinoPageRoute(builder: (_) => const CameraScreen()),
    );
    if (grabado != true || !context.mounted) return false;
  }

  // Solo (job_id, candidate_id): la migración 029 permite insertar únicamente
  // esas columnas. El aviso a la empresa lo arma el trigger del servidor.
  try {
    await supabase.from('job_applications').insert({
      'job_id': jobId,
      'candidate_id': uid,
    });
    postulacionesCambiaron.value++;
    // Primera postulación de la cuenta: confeti en vez del aviso (3/12/2026).
    if (await PrimerosPasosService.instance.esPrimeraPostulacion()) {
      festejar(Hito.primeraPostulacion);
      return true;
    }
    if (context.mounted) _avisoEnviada(context, jobTitle);
    return true;
  } on PostgrestException catch (e) {
    if (!context.mounted) return e.code == '23505';
    if (e.code == '23505') {
      _aviso(context, tr('Ya te postulaste'),
          tr('Ya te postulaste a esta vacante.'));
      return true;
    }
    debugPrint('postulación · insert: ${e.code} ${e.message}');
    _aviso(context, tr('No pudimos enviar tu postulación'),
        tr('Algo salió mal al enviarla. Probá de nuevo en un momento.'));
    return false;
  } catch (e) {
    debugPrint('postulación · insert: $e');
    if (context.mounted) {
      _aviso(context, tr('No pudimos enviar tu postulación'),
          tr('Algo salió mal al enviarla. Probá de nuevo en un momento.'));
    }
    return false;
  }
}

/// Postulación enviada (8/12/2026): es el momento justo para ofrecer
/// Destacate, cuando la persona ya está buscando activamente. Antes era un
/// botón amarillo fijo arriba del feed, lo primero que veía alguien nuevo.
void _avisoEnviada(BuildContext context, String jobTitle) {
  // Sin cobros activos no se ofrece algo que no se puede comprar.
  if (!kPagosActivos) {
    _aviso(
      context,
      tr('¡Postulación enviada!'),
      tr('Tu perfil fue enviado para "{1}". La empresa va a recibir tu video.',
          {'1': jobTitle}),
    );
    return;
  }
  showCupertinoDialog<void>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(tr('¡Postulación enviada!')),
      content: Text(
        '${tr('Tu perfil fue enviado para "{1}". La empresa va a recibir tu video.', {'1': jobTitle})}\n\n'
        '${tr('¿Querés que te vean primero? Con Destacate salís arriba ante las empresas durante 7 días.')}',
      ),
      actions: [
        CupertinoDialogAction(
          child: Text(tr('Ahora no')),
          onPressed: () => Navigator.pop(ctx),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          child: Text(tr('Destacarme')),
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.of(context).push(CupertinoPageRoute(
              builder: (_) => const BoostProfileScreen(isCompany: false),
            ));
          },
        ),
      ],
    ),
  );
}

void _aviso(BuildContext context, String titulo, String mensaje) {
  showCupertinoDialog<void>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        CupertinoDialogAction(
          child: const Text('OK'),
          onPressed: () => Navigator.pop(ctx),
        ),
      ],
    ),
  );
}

// ── Búsquedas abiertas de quien publica el video ────────────────────────────

/// Una búsqueda abierta, lo justo para elegir a cuál postularse.
class BusquedaAbierta {
  const BusquedaAbierta({
    required this.id,
    required this.titulo,
    this.modalidad = '',
    this.ubicacion = '',
    this.salario = '',
  });

  final String id;
  final String titulo;
  final String modalidad;
  final String ubicacion;
  final String salario;

  /// "Remoto · Asunción · USD 1.500" con lo que haya (sueldo vacío = A convenir).
  String get detalle => [
        if (modalidad.isNotEmpty) modalidad,
        // Hay búsquedas con "Remoto" escrito como lugar: no se repite.
        if (ubicacion.isNotEmpty &&
            ubicacion.toLowerCase() != modalidad.toLowerCase())
          ubicacion,
        salario.isNotEmpty ? salario : tr('A convenir'),
      ].join(' · ');
}

final Map<String, Future<List<BusquedaAbierta>>> _cacheBusquedas = {};

/// Búsquedas abiertas (activas, "abierta" o "en proceso") de una empresa o
/// headhunter. Se cachea por autor durante la sesión: el feed pasa muchas
/// veces por el mismo autor.
Future<List<BusquedaAbierta>> busquedasAbiertasDe(String autorId) {
  return _cacheBusquedas[autorId] ??= () async {
    try {
      final filas = await Supabase.instance.client
          .from('jobs')
          .select('id, title, modality, is_remote, location, salary_range')
          .eq('company_id', autorId)
          .eq('is_active', true)
          .inFilter('search_status', ['abierta', 'en_proceso'])
          .order('created_at', ascending: false)
          .limit(20);
      return [
        for (final j in filas as List)
          BusquedaAbierta(
            id: j['id'].toString(),
            titulo: (j['title']?.toString().trim().isNotEmpty ?? false)
                ? j['title'].toString().trim()
                : tr('Vacante'),
            modalidad: _modalidad(j['modality']?.toString(), j['is_remote']),
            ubicacion: j['is_remote'] == true
                ? ''
                : (j['location']?.toString().trim() ?? ''),
            salario: j['salary_range']?.toString().trim() ?? '',
          ),
      ];
    } catch (e) {
      debugPrint('busquedasAbiertasDe: $e');
      _cacheBusquedas.remove(autorId);
      return const <BusquedaAbierta>[];
    }
  }();
}

String _modalidad(String? m, dynamic remoto) {
  switch ((m ?? '').trim().toLowerCase()) {
    case 'remote':
    case 'remoto':
      return tr('Remoto');
    case 'hybrid':
    case 'hibrido':
    case 'híbrido':
      return tr('Híbrido');
    case 'onsite':
    case 'on_site':
    case 'presencial':
      return tr('Presencial');
  }
  return remoto == true ? tr('Remoto') : '';
}

/// Botón "Postularme" del feed: con una sola búsqueda abierta va directo al
/// flujo de postulación; con varias, primero deja elegir.
Future<void> postularseDesdeFeed(
  BuildContext context, {
  required String autorNombre,
  required List<BusquedaAbierta> busquedas,
}) async {
  if (busquedas.isEmpty) return;
  BusquedaAbierta? elegida = busquedas.length == 1 ? busquedas.first : null;
  elegida ??= await showCupertinoModalPopup<BusquedaAbierta>(
    context: context,
    builder: (ctx) => _ElegirBusqueda(
      autorNombre: autorNombre,
      busquedas: busquedas,
    ),
  );
  if (elegida == null || !context.mounted) return;
  await postularseAVacante(
    context,
    jobId: elegida.id,
    jobTitle: elegida.titulo,
    empresa: autorNombre,
  );
}

class _ElegirBusqueda extends StatelessWidget {
  const _ElegirBusqueda({required this.autorNombre, required this.busquedas});

  final String autorNombre;
  final List<BusquedaAbierta> busquedas;

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height;
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: alto * 0.8),
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFFFFFFFF),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: DefaultTextStyle(
              style: const TextStyle(
                color: cpInk,
                fontSize: 15,
                decoration: TextDecoration.none,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 10),
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9DBE1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 4),
                    child: Text(
                      tr('¿A qué búsqueda te postulás?'),
                      style: const TextStyle(
                        fontFamily: 'Titulos',
                        fontSize: 20.5,
                        height: 1.15,
                        color: cpInk,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                    child: Text(
                      tr('{1} tiene {2} búsquedas abiertas.',
                          {'1': autorNombre, '2': busquedas.length}),
                      style: const TextStyle(color: cpTexto2, fontSize: 14),
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: busquedas.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final b = busquedas[i];
                        final detalle = b.detalle;
                        return Container(
                          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                          decoration: cpTarjeta(radio: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      b.titulo,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: cpInk,
                                      ),
                                    ),
                                    if (detalle.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        detalle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: cpTexto2,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              cpPildora(
                                tr('Postularme'),
                                () => Navigator.pop(context, b),
                                lleno: true,
                                alto: 40,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
