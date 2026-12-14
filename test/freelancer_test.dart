import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/services/freelancer_service.dart';
import 'package:mploya/utils/ocultar_contacto.dart';

/// Lógica crítica del freelancer (migración 083). No toca la red.
///
/// Los casos de `ocultarContacto` son los mismos que se probaron contra la
/// función SQL `_ocultar_contacto`: si cambia una, cambiar la otra.
void main() {
  group('ocultarContacto', () {
    const casos = {
      'escribime a juan.perez@gmail.com o al 0981 123 456':
          'escribime a •••••@••••• o al •••• ••• •••',
      'mi whatsapp +595 981 123456 y wa.me/595981123456':
          'mi whatsapp •••• ••• ••• y ••••',
      'cobro 1.500.000 Gs, entrega en 15 días, US\$ 450':
          'cobro 1.500.000 Gs, entrega en 15 días, US\$ 450',
      'seguime en instagram.com/lucia.ux o @lucia.ux':
          'seguime en •••• o @•••••',
      'el proyecto 2026 tiene 3 etapas de 10 días':
          'el proyecto 2026 tiene 3 etapas de 10 días',
      'llamame al (021) 600-123': 'llamame al •••• ••• •••',
    };
    casos.forEach((entrada, salida) {
      test(entrada, () => expect(ocultarContacto(entrada), salida));
    });

    test('avisa sólo si hay algo para tapar', () {
      expect(tieneDatosDeContacto('hola, ¿cuándo arrancamos?'), isFalse);
      expect(tieneDatosDeContacto('mi mail es a@b.com'), isTrue);
    });
  });

  group('AperturaConversacion', () {
    test('abierta sin cobro (cobros apagados)', () {
      final a = AperturaConversacion.fromJson({
        'status': 'opened',
        'charged': false,
        'credit_cost': 2,
      });
      expect(a.resultado, ResultadoContacto.abierta);
      expect(a.cobrada, isFalse);
      expect(a.puedeEscribir, isTrue);
    });

    test('abierta con cobro', () {
      final a = AperturaConversacion.fromJson({
        'status': 'opened',
        'charged': true,
        'credit_cost': 2,
        'remaining_balance': 5,
      });
      expect(a.cobrada, isTrue);
      expect(a.saldo, 5);
    });

    test('ya abierta deja escribir', () {
      expect(
        AperturaConversacion.fromJson({'status': 'already_open'}).puedeEscribir,
        isTrue,
      );
    });

    test('sin créditos no deja escribir', () {
      final a = AperturaConversacion.fromJson({
        'error': 'insufficient_funds',
        'balance': 1,
        'credit_cost': 2,
      });
      expect(a.resultado, ResultadoContacto.sinCreditos);
      expect(a.saldo, 1);
      expect(a.puedeEscribir, isFalse);
    });

    test('errores conocidos y desconocidos', () {
      expect(
        AperturaConversacion.fromJson({'error': 'not_allowed'}).resultado,
        ResultadoContacto.noPermitido,
      );
      expect(
        AperturaConversacion.fromJson({
          'error': 'freelancer_unavailable',
        }).resultado,
        ResultadoContacto.noDisponible,
      );
      expect(
        AperturaConversacion.fromJson(null).resultado,
        ResultadoContacto.error,
      );
    });
  });

  group('ServicioFreelancer', () {
    test('lee la fila de la base', () {
      final s = ServicioFreelancer.fromJson({
        'id': 'a',
        'freelancer_id': 'f',
        'title': 'Diseño de app móvil',
        'description': '',
        'price_from_usd': '450.00',
        'delivery_days': 15,
      });
      expect(s.descripcion, isNull);
      expect(s.precioTexto, 'US\$450');
      expect(s.plazoTexto, '15 días');
    });

    test('formato de precio', () {
      expect(formatoUsd(1250), 'US\$1.250');
      expect(formatoUsd(99.5), 'US\$99,50');
      expect(formatoUsd(1), 'US\$1');
    });

    test('precio de contacto sin configurar', () {
      final p = PrecioContactoFreelancer.fromJson(null);
      expect(p.creditos, isNull);
      expect(p.cobrando, isFalse);
    });
  });
}
