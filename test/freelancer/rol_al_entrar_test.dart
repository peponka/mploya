import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/services/freelancer_service.dart';
import 'package:mploya/services/rol_al_entrar.dart';

/// Rol al entrar y paso a freelancer (15/12/2026). No toca la red.
void main() {
  group('accionAlEntrar', () {
    AccionAlEntrar a(String? e, String? c, [int paso = 3]) =>
        accionAlEntrar(elegido: e, deLaCuenta: c, pasoAlta: paso);

    test('candidato que tocó "Soy freelancer": se le ofrece pasar', () {
      expect(a('freelancer', 'candidato'), AccionAlEntrar.ofrecerPasarAFreelancer);
    });
    test('confidencial (y su nombre viejo stealth) también puede pasar', () {
      expect(a('freelancer', 'confidencial'), AccionAlEntrar.ofrecerPasarAFreelancer);
      expect(a('freelancer', 'stealth'), AccionAlEntrar.ofrecerPasarAFreelancer);
    });
    test('empresa que tocó "Soy candidato": entra como empresa y se le avisa', () {
      expect(a('candidato', 'empresa'), AccionAlEntrar.avisarRolDeLaCuenta);
      expect(a('freelancer', 'empresa'), AccionAlEntrar.avisarRolDeLaCuenta);
      expect(a('freelancer', 'headhunter'), AccionAlEntrar.avisarRolDeLaCuenta);
    });
    test('freelancer que tocó "Soy candidato": sigue freelancer y se le avisa', () {
      expect(a('candidato', 'freelancer'), AccionAlEntrar.avisarRolDeLaCuenta);
    });
    test('mismo rol o sin botón: entra normal', () {
      expect(a('empresa', 'empresa'), AccionAlEntrar.normal);
      expect(a('empresa', 'company'), AccionAlEntrar.normal);
      expect(a('confidencial', 'stealth'), AccionAlEntrar.normal);
      expect(a(null, 'candidato'), AccionAlEntrar.normal);
      expect(a('', 'candidato'), AccionAlEntrar.normal);
      expect(a('freelancer', null), AccionAlEntrar.normal);
    });
    test('cuenta a mitad del alta: la sigue el registro de siempre', () {
      expect(a('freelancer', 'candidato', 0), AccionAlEntrar.normal);
      expect(a('freelancer', 'candidato', 1), AccionAlEntrar.normal);
      expect(a('freelancer', 'candidato', 2), AccionAlEntrar.ofrecerPasarAFreelancer);
    });
  });

  group('debeGuardarRolInicial (entrar no cambia el rol)', () {
    test('sin fila o en el paso 0: sí', () {
      expect(debeGuardarRolInicial(null), isTrue);
      expect(debeGuardarRolInicial({'onboarding_step': 0}), isTrue);
      expect(debeGuardarRolInicial({'onboarding_step': null}), isTrue);
    });
    test('cuenta con rol elegido: nunca', () {
      expect(debeGuardarRolInicial({'onboarding_step': 1}), isFalse);
      expect(debeGuardarRolInicial({'onboarding_step': 3}), isFalse);
      expect(debeGuardarRolInicial({'onboarding_step': '3'}), isFalse);
    });
  });

  test('puedePasarAFreelancer', () {
    expect(puedePasarAFreelancer('candidato'), isTrue);
    expect(puedePasarAFreelancer('confidencial'), isTrue);
    expect(puedePasarAFreelancer('empresa'), isFalse);
    expect(puedePasarAFreelancer('headhunter'), isFalse);
    expect(puedePasarAFreelancer('freelancer'), isFalse);
  });

  group('errorPasoAFreelancer (mensajes de la migración 085)', () {
    const casos = {
      'PostgrestException(message: become_freelancer: falta el video nuevo, code: 22023)':
          ErrorPasoAFreelancer.faltaVideoNuevo,
      'become_freelancer: video invalido': ErrorPasoAFreelancer.video,
      'become_freelancer: ya es freelancer': ErrorPasoAFreelancer.yaEsFreelancer,
      'become_freelancer: rol no permitido': ErrorPasoAFreelancer.rolNoPermitido,
      'become_freelancer: descripcion invalida': ErrorPasoAFreelancer.queHace,
      'become_freelancer: rubros invalidos': ErrorPasoAFreelancer.queHace,
      'become_freelancer: especialidad invalida': ErrorPasoAFreelancer.queHace,
      'become_freelancer: ciudad requerida': ErrorPasoAFreelancer.ciudad,
      'become_freelancer: servicio invalido': ErrorPasoAFreelancer.servicio,
      'become_freelancer: sesion no disponible': ErrorPasoAFreelancer.sinSesion,
      'Could not find the function public.become_freelancer (PGRST202)':
          ErrorPasoAFreelancer.sinFuncion,
      'SocketException: Failed host lookup': ErrorPasoAFreelancer.otro,
    };
    casos.forEach((m, esperado) {
      test(m, () => expect(errorPasoAFreelancer(m), esperado));
    });
  });

  test('DatosPasoAFreelancer arma los parámetros de become_freelancer', () {
    final p = const DatosPasoAFreelancer(
      especialidad: '  Contadora freelance ',
      queHace: ' Llevo la contabilidad de pymes y profesionales. ',
      rubros: ['Contabilidad', ' ', 'impuestos'],
      ciudad: ' Asunción ',
      videoUrl: 'https://x.supabase.co/storage/v1/object/public/videos/pitches/u_1.mp4',
      servicio: ServicioFreelancer(
        id: '',
        freelancerId: '',
        titulo: ' Contabilidad mensual ',
        descripcion: '   ',
        precioDesdeUsd: 150,
        diasEntrega: 30,
      ),
    ).toParams();
    expect(p['p_headline'], 'Contadora freelance');
    expect(p['p_about'], 'Llevo la contabilidad de pymes y profesionales.');
    expect(p['p_tags'], ['Contabilidad', 'impuestos']);
    expect(p['p_city'], 'Asunción');
    expect(p['p_service_title'], 'Contabilidad mensual');
    expect(p['p_service_description'], isNull);
    expect(p['p_service_price'], 150);
    expect(p['p_service_days'], 30);
    expect(p.keys.toSet(), {
      'p_headline', 'p_about', 'p_tags', 'p_city', 'p_video_url',
      'p_service_title', 'p_service_description', 'p_service_price',
      'p_service_days',
    });
  });
}
