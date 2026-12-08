/// Interruptores de funciones que todavía no están listas para el público.
///
/// Pagos (dLocal Go, 2/12/2026). Mientras esto sea `false`, la app muestra
/// "Cobro próximamente" y no ofrece prueba gratis ni botones de pago.
/// Para activarlo:
///   1. Correr `supabase/migrations/067_pagos_dlocal.sql`.
///   2. Desplegar las edge functions `crear-pago` y `pago-aviso`
///      (esta última sin verificación de JWT).
///   3. Cargar los secrets DLOCALGO_API_KEY, DLOCALGO_SECRET_KEY,
///      DLOCALGO_ENV (sandbox | production) y APP_URL.
///   4. Poner esto en `true`, compilar y desplegar.
///
/// Precios (catálogo `payment_products`): créditos 10/US$9, 30/US$25,
/// 100/US$75 (desbloquear = 5 créditos, lo pagan empresa y headhunter);
/// Plan Headhunter US$99 por 30 días, con 15 días gratis sin tarjeta; el
/// confidencial y el candidato común son gratis (solo Boost opcional); Boost
/// candidato 2,99/4,99/8,99 y empresa 3,99/6,99/11,99. Solo se paga en la web.
const bool kPagosActivos = false;

/// Funciones que no son el núcleo de Mploya (8/12/2026, revisión de diseño).
///
/// El núcleo es: video, vacante, "Me interesa", postulación y chat. Lo demás
/// suma pantallas y confunde mientras no haya usuarios que lo pidan. Con esto
/// en `false` se esconden de los menús (el código queda; nada se borra):
///   - Candidato: CV con IA, Validá tus habilidades, Practicá entrevistas,
///     Desafío de video.
///   - Empresa: Match IA (repetía el Inicio), Filtros avanzados (repetía
///     Buscar talento), Ofertas, Contrataciones, Rendimiento de vacantes.
/// Para volver a mostrarlas: poner `true`, compilar y desplegar.
const bool kFuncionesExtra = false;
