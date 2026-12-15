// ─────────────────────────────────────────────────────────────────────────────
// Rol al entrar (15/12/2026, aprobado por Pedro).
//
// Regla: una cuenta = un mail = un rol. Entrar nunca cambia el rol de una
// cuenta que ya existe. Si la persona tocó otro botón al entrar:
//  - candidato o confidencial que tocó "Soy freelancer": se le ofrece pasar a
//    freelancer (video nuevo, qué hace y su primer servicio). El rol cambia
//    recién cuando termina.
//  - cualquier otro caso: entra con el rol de su cuenta y se le avisa.
//
// Funciones puras para poder probarlas sin Supabase.
// ─────────────────────────────────────────────────────────────────────────────

/// Clave de preferencias con el botón que tocó en la pantalla de entrada.
/// Se guarda al tocar "Entrar" / Google / Apple y se borra al llegar.
const kRolElegidoAlEntrar = 'mploya_rol_elegido';

enum AccionAlEntrar {
  /// Entra como siempre.
  normal,

  /// Abrir "Pasar a freelancer" encima de su inicio.
  ofrecerPasarAFreelancer,

  /// Entra con el rol de su cuenta y se le avisa cuál es.
  avisarRolDeLaCuenta,
}

/// Junta los nombres viejos con los de hoy.
String normalizarRol(String? rol) {
  final r = (rol ?? '').trim().toLowerCase();
  if (r == 'stealth' || r.startsWith('confidenc') || r.startsWith('confidential')) {
    return 'confidencial';
  }
  if (r == 'company') return 'empresa';
  return r;
}

/// Los que pueden pasar a freelancer con la misma cuenta.
bool puedePasarAFreelancer(String? rolDeLaCuenta) {
  final r = normalizarRol(rolDeLaCuenta);
  return r == 'candidato' || r == 'confidencial';
}

/// Qué hacer cuando una cuenta con el alta ya hecha ([pasoAlta] >= 2) entra
/// habiendo tocado [elegido] en la pantalla de entrada.
AccionAlEntrar accionAlEntrar({
  required String? elegido,
  required String? deLaCuenta,
  required int pasoAlta,
}) {
  final e = normalizarRol(elegido);
  final c = normalizarRol(deLaCuenta);
  if (e.isEmpty || c.isEmpty) return AccionAlEntrar.normal;
  // Cuenta nueva o a mitad del alta: la sigue el registro de siempre.
  if (pasoAlta < 2) return AccionAlEntrar.normal;
  if (e == c) return AccionAlEntrar.normal;
  if (e == 'freelancer' && puedePasarAFreelancer(c)) {
    return AccionAlEntrar.ofrecerPasarAFreelancer;
  }
  return AccionAlEntrar.avisarRolDeLaCuenta;
}

/// Si el ingreso puede guardar el rol inicial en la fila del usuario: sólo
/// cuando todavía no hay fila o está en el paso 0 (sin rol elegido).
bool debeGuardarRolInicial(Map<String, dynamic>? fila) {
  if (fila == null) return true;
  final paso = fila['onboarding_step'];
  final n = paso is num ? paso.toInt() : int.tryParse('${paso ?? ''}') ?? 0;
  return n <= 0;
}

/// Nombre del rol para mostrar ("empresa", "candidato"…), sin traducir.
String nombreDeRol(String? rol) {
  switch (normalizarRol(rol)) {
    case 'empresa':
      return 'empresa';
    case 'headhunter':
      return 'headhunter';
    case 'confidencial':
      return 'candidato confidencial';
    case 'freelancer':
      return 'freelancer';
    default:
      return 'candidato';
  }
}

/// Familia de rol, igual que en el servidor (086): candidato y confidencial
/// son la misma cuenta, que sólo cambia su privacidad.
String familiaDeRol(String? rol) {
  final r = normalizarRol(rol);
  return r == 'confidencial' ? 'candidato' : r;
}

/// Con qué rol sigue la cuenta cuando toca [elegido] en la pantalla de roles.
/// Una cuenta que ya eligió rol ([pasoAlta] >= 1) no cambia de rol (086): una
/// empresa no puede volverse candidato ni freelancer con el mismo mail.
/// Devuelve null cuando puede quedarse con [elegido].
String? rolQueSeQueda({
  required String? elegido,
  required String? deLaCuenta,
  required int pasoAlta,
}) {
  final c = normalizarRol(deLaCuenta);
  if (pasoAlta < 1 || c.isEmpty) return null;
  if (c == normalizarRol(elegido)) return null;
  return c;
}
