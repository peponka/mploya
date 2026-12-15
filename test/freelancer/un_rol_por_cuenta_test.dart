import 'package:flutter_test/flutter_test.dart';
import 'package:mploya/services/rol_al_entrar.dart';

void main() {
  group('rolQueSeQueda (una cuenta, un rol)', () {
    test('empresa que toca candidato o freelancer sigue siendo empresa', () {
      for (final e in ['candidato', 'freelancer', 'headhunter', 'confidencial']) {
        expect(rolQueSeQueda(elegido: e, deLaCuenta: 'empresa', pasoAlta: 3), 'empresa');
      }
    });
    test('company (nombre viejo) cuenta como empresa', () {
      expect(rolQueSeQueda(elegido: 'candidato', deLaCuenta: 'company', pasoAlta: 1), 'empresa');
      expect(rolQueSeQueda(elegido: 'empresa', deLaCuenta: 'company', pasoAlta: 1), isNull);
    });
    test('candidato que toca empresa sigue siendo candidato', () {
      expect(rolQueSeQueda(elegido: 'empresa', deLaCuenta: 'candidato', pasoAlta: 2), 'candidato');
    });
    test('confidencial que toca candidato sigue confidencial, sin aviso', () {
      final q = rolQueSeQueda(elegido: 'candidato', deLaCuenta: 'stealth', pasoAlta: 2);
      expect(q, 'confidencial');
      expect(familiaDeRol(q), familiaDeRol('candidato'));
    });
    test('cuenta nueva o sin rol elige libre', () {
      expect(rolQueSeQueda(elegido: 'freelancer', deLaCuenta: null, pasoAlta: 0), isNull);
      expect(rolQueSeQueda(elegido: 'empresa', deLaCuenta: 'candidato', pasoAlta: 0), isNull);
      expect(rolQueSeQueda(elegido: 'empresa', deLaCuenta: '', pasoAlta: 2), isNull);
    });
    test('mismo rol no cambia nada', () {
      expect(rolQueSeQueda(elegido: 'empresa', deLaCuenta: 'empresa', pasoAlta: 3), isNull);
    });
  });
}
