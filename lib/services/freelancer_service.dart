import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FreelancerService — servicios del freelancer y contacto con créditos.
//
// Migración 083 (14/12/2026):
//   - freelancer_services: hasta 10 por persona. Sólo el dueño escribe.
//   - freelancer_contact_price(): créditos para abrir una conversación y si
//     los cobros están activos. El número lo define Pedro en la base.
//   - open_freelancer_conversation(): empresa o headhunter abre la charla.
//     Con cobros apagados se abre sin descontar y queda anotada.
// ─────────────────────────────────────────────────────────────────────────────

const kMaxServiciosFreelancer = 10;

class ServicioFreelancer {
  final String id;
  final String freelancerId;
  final String titulo;
  final String? descripcion;
  final double precioDesdeUsd;
  final int diasEntrega;
  final int orden;
  final bool activo;

  const ServicioFreelancer({
    required this.id,
    required this.freelancerId,
    required this.titulo,
    this.descripcion,
    required this.precioDesdeUsd,
    required this.diasEntrega,
    this.orden = 0,
    this.activo = true,
  });

  factory ServicioFreelancer.fromJson(Map<String, dynamic> j) {
    return ServicioFreelancer(
      id: j['id']?.toString() ?? '',
      freelancerId: j['freelancer_id']?.toString() ?? '',
      titulo: j['title']?.toString() ?? '',
      descripcion: (j['description']?.toString().trim().isEmpty ?? true)
          ? null
          : j['description'].toString(),
      precioDesdeUsd: _aDouble(j['price_from_usd']),
      diasEntrega: (j['delivery_days'] as num?)?.toInt() ?? 1,
      orden: (j['sort'] as num?)?.toInt() ?? 0,
      activo: j['active'] != false,
    );
  }

  /// Lo que se manda al crear o editar. El dueño lo pone la base (RLS).
  Map<String, dynamic> toWrite() => {
    'title': titulo.trim(),
    'description': (descripcion?.trim().isEmpty ?? true)
        ? null
        : descripcion!.trim(),
    'price_from_usd': precioDesdeUsd,
    'delivery_days': diasEntrega,
    'sort': orden,
    'active': activo,
  };

  /// "US$450" o "US$1.250" (sin decimales si es redondo).
  String get precioTexto => formatoUsd(precioDesdeUsd);

  /// "15 días" o "1 día".
  String get plazoTexto => diasEntrega == 1 ? '1 día' : '$diasEntrega días';
}

/// `numeric` llega como número o como texto según el cliente.
double _aDouble(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

/// US$ con punto de miles, como se escribe en Paraguay y Argentina.
String formatoUsd(double valor) {
  final entero = valor.truncate();
  final centavos = ((valor - entero) * 100).round();
  final digitos = entero.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) b.write('.');
    b.write(digitos[i]);
  }
  final base = 'US\$${entero < 0 ? '-' : ''}$b';
  return centavos == 0 ? base : '$base,${centavos.toString().padLeft(2, '0')}';
}

/// Precio de contacto que devuelve la base.
class PrecioContactoFreelancer {
  /// Créditos para abrir una conversación. Null si no está configurado.
  final int? creditos;

  /// Si se descuentan de verdad. Mientras sea false se abre gratis.
  final bool cobrando;

  const PrecioContactoFreelancer({this.creditos, this.cobrando = false});

  factory PrecioContactoFreelancer.fromJson(Map<String, dynamic>? j) {
    return PrecioContactoFreelancer(
      creditos: (j?['credit_cost'] as num?)?.toInt(),
      cobrando: j?['charging'] == true,
    );
  }
}

enum ResultadoContacto {
  abierta,
  yaAbierta,
  sinCreditos,
  noPermitido,
  noDisponible,
  error,
}

class AperturaConversacion {
  final ResultadoContacto resultado;
  final bool cobrada;
  final int? creditos;
  final int? saldo;

  const AperturaConversacion(
    this.resultado, {
    this.cobrada = false,
    this.creditos,
    this.saldo,
  });

  bool get puedeEscribir =>
      resultado == ResultadoContacto.abierta ||
      resultado == ResultadoContacto.yaAbierta;

  /// Lee la respuesta de open_freelancer_conversation.
  factory AperturaConversacion.fromJson(Map<String, dynamic>? j) {
    final status = j?['status']?.toString();
    final error = j?['error']?.toString();
    final creditos = (j?['credit_cost'] as num?)?.toInt();
    if (status == 'opened') {
      return AperturaConversacion(
        ResultadoContacto.abierta,
        cobrada: j?['charged'] == true,
        creditos: creditos,
        saldo: (j?['remaining_balance'] as num?)?.toInt(),
      );
    }
    if (status == 'already_open') {
      return const AperturaConversacion(ResultadoContacto.yaAbierta);
    }
    switch (error) {
      case 'insufficient_funds':
        return AperturaConversacion(
          ResultadoContacto.sinCreditos,
          creditos: creditos,
          saldo: (j?['balance'] as num?)?.toInt(),
        );
      case 'not_allowed':
      case 'not_authenticated':
        return const AperturaConversacion(ResultadoContacto.noPermitido);
      case 'freelancer_unavailable':
        return const AperturaConversacion(ResultadoContacto.noDisponible);
      default:
        return const AperturaConversacion(ResultadoContacto.error);
    }
  }
}

/// Lo que manda "Pasar a freelancer" (migración 085, become_freelancer).
class DatosPasoAFreelancer {
  final String especialidad;
  final String queHace;
  final List<String> rubros;
  final String ciudad;
  final String videoUrl;
  final ServicioFreelancer servicio;

  const DatosPasoAFreelancer({
    required this.especialidad,
    required this.queHace,
    required this.rubros,
    required this.ciudad,
    required this.videoUrl,
    required this.servicio,
  });

  Map<String, dynamic> toParams() => {
        'p_headline': especialidad.trim(),
        'p_about': queHace.trim(),
        'p_tags': rubros.map((r) => r.trim()).where((r) => r.isNotEmpty).toList(),
        'p_city': ciudad.trim(),
        'p_video_url': videoUrl,
        'p_service_title': servicio.titulo.trim(),
        'p_service_description': (servicio.descripcion?.trim().isEmpty ?? true)
            ? null
            : servicio.descripcion!.trim(),
        'p_service_price': servicio.precioDesdeUsd,
        'p_service_days': servicio.diasEntrega,
      };
}

/// Por qué no se pudo pasar a freelancer.
enum ErrorPasoAFreelancer {
  sinSesion,
  yaEsFreelancer,
  rolNoPermitido,
  faltaVideoNuevo,
  video,
  queHace,
  ciudad,
  servicio,
  sinFuncion,
  otro,
}

/// Lee el mensaje de la base (085) y devuelve el motivo.
ErrorPasoAFreelancer errorPasoAFreelancer(Object e) {
  final m = e.toString().toLowerCase();
  if (m.contains('could not find the function') ||
      m.contains('pgrst202') ||
      (m.contains('become_freelancer') && m.contains('does not exist'))) {
    return ErrorPasoAFreelancer.sinFuncion;
  }
  if (m.contains('sesion no disponible')) return ErrorPasoAFreelancer.sinSesion;
  if (m.contains('ya es freelancer')) return ErrorPasoAFreelancer.yaEsFreelancer;
  if (m.contains('rol no permitido')) return ErrorPasoAFreelancer.rolNoPermitido;
  if (m.contains('falta el video nuevo')) {
    return ErrorPasoAFreelancer.faltaVideoNuevo;
  }
  if (m.contains('video invalido')) return ErrorPasoAFreelancer.video;
  if (m.contains('especialidad invalida') ||
      m.contains('descripcion invalida') ||
      m.contains('rubros invalidos')) {
    return ErrorPasoAFreelancer.queHace;
  }
  if (m.contains('ciudad requerida')) return ErrorPasoAFreelancer.ciudad;
  if (m.contains('servicio invalido')) return ErrorPasoAFreelancer.servicio;
  return ErrorPasoAFreelancer.otro;
}

class FreelancerService {
  FreelancerService._();
  static final instance = FreelancerService._();

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  /// Servicios activos de un freelancer (o todos, si es el propio).
  Future<List<ServicioFreelancer>> servicios(String freelancerId) async {
    try {
      final rows = await _db
          .from('freelancer_services')
          .select()
          .eq('freelancer_id', freelancerId)
          .order('sort')
          .order('created_at');
      return (rows as List)
          .map((r) => ServicioFreelancer.fromJson(Map<String, dynamic>.from(r)))
          .where((s) => s.activo || freelancerId == _uid)
          .toList();
    } catch (e) {
      debugPrint('FreelancerService.servicios: $e');
      return const [];
    }
  }

  Future<List<ServicioFreelancer>> misServicios() async {
    final uid = _uid;
    if (uid == null) return const [];
    return servicios(uid);
  }

  /// Crea o actualiza. Devuelve el servicio guardado (con los textos como
  /// quedaron en la base) o lanza el error.
  Future<ServicioFreelancer> guardar(ServicioFreelancer s) async {
    final uid = _uid;
    if (uid == null) throw StateError('Sin sesión');
    final datos = s.toWrite();
    final Map<String, dynamic> row;
    if (s.id.isEmpty) {
      row = await _db
          .from('freelancer_services')
          .insert({...datos, 'freelancer_id': uid})
          .select()
          .single();
    } else {
      row = await _db
          .from('freelancer_services')
          .update(datos)
          .eq('id', s.id)
          .eq('freelancer_id', uid)
          .select()
          .single();
    }
    return ServicioFreelancer.fromJson(row);
  }

  Future<void> borrar(String servicioId) async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .from('freelancer_services')
        .delete()
        .eq('id', servicioId)
        .eq('freelancer_id', uid);
  }

  /// Pasa la cuenta actual de candidato o confidencial a freelancer, con el
  /// video nuevo, qué hace y su primer servicio, todo junto (085). Si algo
  /// falla no cambia nada. Devuelve null si salió bien.
  Future<ErrorPasoAFreelancer?> pasarAFreelancer(DatosPasoAFreelancer d) async {
    if (_uid == null) return ErrorPasoAFreelancer.sinSesion;
    try {
      await _db.rpc('become_freelancer', params: d.toParams());
      return null;
    } catch (e) {
      debugPrint('FreelancerService.pasarAFreelancer: $e');
      return errorPasoAFreelancer(e);
    }
  }

  Future<PrecioContactoFreelancer> precioContacto() async {
    try {
      final r = await _db.rpc('freelancer_contact_price');
      return PrecioContactoFreelancer.fromJson(
        r is Map ? Map<String, dynamic>.from(r) : null,
      );
    } catch (e) {
      debugPrint('FreelancerService.precioContacto: $e');
      return const PrecioContactoFreelancer();
    }
  }

  /// Si ya abrí la conversación con este freelancer.
  Future<bool> conversacionAbierta(String freelancerId) async {
    final uid = _uid;
    if (uid == null) return false;
    try {
      final r = await _db
          .from('freelancer_contact_ledger')
          .select('id')
          .eq('actor_id', uid)
          .eq('freelancer_id', freelancerId)
          .maybeSingle();
      return r != null;
    } catch (e) {
      debugPrint('FreelancerService.conversacionAbierta: $e');
      return false;
    }
  }

  /// El servicio del que hablan, si la conversación se abrió desde uno.
  /// Sirve para los dos lados: la empresa que la abrió y el freelancer.
  Future<ServicioFreelancer?> servicioDeConversacion(String otroId) async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final r = await _db
          .from('freelancer_contact_ledger')
          .select('service_id')
          .or('and(actor_id.eq.$uid,freelancer_id.eq.$otroId),'
              'and(actor_id.eq.$otroId,freelancer_id.eq.$uid)')
          .not('service_id', 'is', null)
          .limit(1)
          .maybeSingle();
      final id = r?['service_id']?.toString();
      if (id == null || id.isEmpty) return null;
      final fila = await _db
          .from('freelancer_services')
          .select()
          .eq('id', id)
          .maybeSingle();
      return fila == null
          ? null
          : ServicioFreelancer.fromJson(Map<String, dynamic>.from(fila));
    } catch (e) {
      debugPrint('FreelancerService.servicioDeConversacion: $e');
      return null;
    }
  }

  Future<AperturaConversacion> abrirConversacion(
    String freelancerId, {
    String? servicioId,
  }) async {
    try {
      final r = await _db.rpc(
        'open_freelancer_conversation',
        params: {'p_freelancer': freelancerId, 'p_service': servicioId},
      );
      return AperturaConversacion.fromJson(
        r is Map ? Map<String, dynamic>.from(r) : null,
      );
    } catch (e) {
      debugPrint('FreelancerService.abrirConversacion: $e');
      return const AperturaConversacion(ResultadoContacto.error);
    }
  }
}
