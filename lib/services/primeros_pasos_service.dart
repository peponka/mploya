import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/tr.dart';
import 'my_profile_service.dart';

/// Bienvenida, primeros pasos y festejos (3/12/2026, Pedro: "que vea que nos
/// importa"). El objetivo es que en los primeros minutos cada persona haga
/// una cosa de valor: grabar su video o publicar su primera vacante.
enum Hito { primerVideo, primeraVacante, primeraBusqueda, primeraPostulacion }

/// Avisa a la app que se logró un hito por primera vez (confeti).
final hitoLogrado = ValueNotifier<Hito?>(null);

void festejar(Hito h) {
  hitoLogrado.value = null;
  hitoLogrado.value = h;
}

/// Un paso de la lista. [accion] la resuelve la pantalla (sabe navegar).
class Paso {
  final String id;
  final String titulo;
  final String detalle;
  final bool hecho;
  const Paso(this.id, this.titulo, this.detalle, this.hecho);
}

class PrimerosPasos {
  final String rol; // candidato | confidencial | empresa | headhunter
  final String nombre;
  final List<Paso> pasos;
  final DateTime? creado;
  const PrimerosPasos(this.rol, this.nombre, this.pasos, this.creado);

  int get hechos => pasos.where((p) => p.hecho).length;
  bool get completo => pasos.isNotEmpty && hechos == pasos.length;
  Paso? get siguiente {
    for (final p in pasos) {
      if (!p.hecho) return p;
    }
    return null;
  }
}

class PrimerosPasosService {
  PrimerosPasosService._();
  static final PrimerosPasosService instance = PrimerosPasosService._();

  SupabaseClient get _db => Supabase.instance.client;

  static String _rolDe(String? t) {
    final s = (t ?? '').toLowerCase().trim();
    if (s == 'stealth' || s.startsWith('confidenc') || s.startsWith('confidential')) {
      return 'confidencial';
    }
    if (s == 'empresa' || s == 'company') return 'empresa';
    if (s == 'headhunter') return 'headhunter';
    return 'candidato';
  }

  static bool _lleno(dynamic v) {
    if (v == null) return false;
    if (v is String) return v.trim().isNotEmpty;
    if (v is List) return v.isNotEmpty;
    return true;
  }

  Future<int> _contar(String tabla, String columna, String uid) async {
    try {
      final r = await _db.from(tabla).select('id').eq(columna, uid).limit(1);
      return (r as List).length;
    } catch (e) {
      debugPrint('primeros pasos · $tabla: $e');
      return 0;
    }
  }

  Future<PrimerosPasos?> cargar() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final perfil = await loadMyProfile(client: _db);
    if (perfil == null) return null;
    final rol = _rolDe(perfil['account_type']?.toString());
    final nombre = ((perfil['company'] ?? '').toString().trim().isNotEmpty &&
            rol == 'empresa')
        ? perfil['company'].toString().trim()
        : (perfil['name'] ?? '').toString().trim().split(' ').first;
    final creado = DateTime.tryParse(perfil['created_at']?.toString() ?? '');
    final foto = _lleno(perfil['avatar_url']);
    final video = _lleno(perfil['video_url']);
    final skills = _lleno(perfil['skills']);
    final about = _lleno(perfil['about']);
    final titular = _lleno(perfil['headline']);
    final ubicacion = _lleno(perfil['city']);

    final List<Paso> pasos;
    switch (rol) {
      case 'empresa':
        final vacantes = await _contar('jobs', 'company_id', uid);
        pasos = [
          Paso('logo', tr('Subí el logo de tu empresa'),
              tr('Los candidatos confían más en una marca que reconocen.'), foto),
          Paso('descripcion', tr('Contá quiénes son'),
              tr('Unas líneas sobre la empresa y su cultura.'), about),
          Paso('video', tr('Grabá tu video institucional'),
              tr('Mostrá el equipo y la oficina en un minuto.'), video),
          Paso('vacante', tr('Publicá tu primera vacante'),
              tr('Empezá a recibir candidatos con video.'), vacantes > 0),
          Paso('verificacion', tr('Verificá tu empresa'),
              tr('La insignia de verificada da confianza a los candidatos.'),
              perfil['is_verified'] == true),
        ];
      case 'headhunter':
        final busquedas = await _contar('jobs', 'company_id', uid);
        final clientes = await _contar('headhunter_clients', 'headhunter_id', uid);
        pasos = [
          Paso('foto', tr('Subí tu foto'),
              tr('Los candidatos responden más a una cara conocida.'), foto),
          Paso('video', tr('Grabá tu video de presentación'),
              tr('Contá cómo trabajás en un minuto.'), video),
          Paso('cliente', tr('Cargá tu primer cliente'),
              tr('La empresa para la que buscás talento.'), clientes > 0),
          Paso('busqueda', tr('Abrí tu primera búsqueda'),
              tr('Y sumá candidatos al pipeline.'), busquedas > 0),
        ];
      case 'confidencial':
        final post = await _contar('job_applications', 'candidate_id', uid);
        pasos = [
          Paso('titular', tr('Contá a qué te dedicás'),
              tr('Tu puesto y experiencia, sin tu nombre.'), titular),
          Paso('video', tr('Grabá tu video'),
              tr('Solo lo ven las empresas que te desbloquean.'), video),
          Paso('habilidades', tr('Sumá tus habilidades'),
              tr('Así te encuentran las empresas indicadas.'), skills),
          Paso('postulacion', tr('Postulate a tu primera vacante'),
              tr('Sin mostrar quién sos.'), post > 0),
        ];
      default:
        final post = await _contar('job_applications', 'candidate_id', uid);
        pasos = [
          Paso('foto', tr('Subí tu foto'),
              tr('Un perfil con foto recibe más mensajes.'), foto),
          Paso('video', tr('Grabá tu video de presentación'),
              tr('Un minuto contando quién sos. Es lo que te distingue.'), video),
          Paso('ubicacion', tr('Contá dónde vivís'),
              tr('Así te mostramos primero las vacantes cerca tuyo.'), ubicacion),
          Paso('habilidades', tr('Sumá tus habilidades'),
              tr('Así te muestran las vacantes que encajan con vos.'), skills),
          Paso('postulacion', tr('Postulate a tu primera vacante'),
              tr('Con tu video, en un toque.'), post > 0),
        ];
    }
    return PrimerosPasos(rol, nombre, pasos, creado);
  }

  // ── Bienvenida (una sola vez por cuenta y dispositivo) ────────────────────

  String _claveBienvenida(String uid) => 'mploya_bienvenida_$uid';
  String _claveOculta(String uid) => 'mploya_pasos_ocultos_$uid';

  /// La bienvenida se muestra a cuentas nuevas (hasta 14 días) que todavía
  /// no la vieron en este dispositivo.
  Future<bool> bienvenidaPendiente(PrimerosPasos p) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    final c = p.creado;
    if (c != null && DateTime.now().difference(c).inDays > 14) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return !(prefs.getBool(_claveBienvenida(uid)) ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<void> marcarBienvenidaVista() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_claveBienvenida(uid), true);
    } catch (_) {}
  }

  Future<bool> tarjetaOculta() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_claveOculta(uid)) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> ocultarTarjeta() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_claveOculta(uid), true);
    } catch (_) {}
  }

  /// ¿Es la primera postulación de esta cuenta? (para el confeti)
  Future<bool> esPrimeraPostulacion() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final r = await _db
          .from('job_applications')
          .select('id')
          .eq('candidate_id', uid)
          .limit(2);
      return (r as List).length == 1;
    } catch (_) {
      return false;
    }
  }

  /// ¿Es la primera vacante/búsqueda de esta cuenta? (para el confeti)
  Future<bool> esPrimeraVacante() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final r = await _db.from('jobs').select('id').eq('company_id', uid).limit(2);
      return (r as List).length == 1;
    } catch (_) {
      return false;
    }
  }
}
