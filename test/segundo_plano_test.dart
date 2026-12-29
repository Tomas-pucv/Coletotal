import 'package:flutter_test/flutter_test.dart';
import 'package:taxi1/services/segundo_plano.dart';

void main() {
  test('reconoce las marcas que cortan a las apps, y sus submarcas', () {
    const casos = {
      'Xiaomi': MarcaConRestricciones.xiaomi,
      'redmi': MarcaConRestricciones.xiaomi,
      'samsung': MarcaConRestricciones.samsung,
      'HONOR': MarcaConRestricciones.huawei,
      'realme': MarcaConRestricciones.oppo,
      'vivo': MarcaConRestricciones.vivo,
      ' motorola ': MarcaConRestricciones.motorola,
      'Google': null,
      '': null,
    };
    casos.forEach((fabricante, marca) {
      expect(
        MarcaConRestricciones.deFabricante(fabricante),
        marca,
        reason: fabricante,
      );
    });
    expect(MarcaConRestricciones.deFabricante(null), isNull);
  });

  test('los permisos que faltan se recuerdan como mucho una vez al día', () {
    // Antes se pedían una sola vez en la vida del teléfono.
    final ahora = DateTime(2026, 12, 29, 8);
    expect(SegundoPlano.tocaPedir(null, ahora), isTrue);
    expect(
      SegundoPlano.tocaPedir(ahora.subtract(const Duration(hours: 5)), ahora),
      isFalse,
    );
    expect(
      SegundoPlano.tocaPedir(ahora.subtract(const Duration(days: 1)), ahora),
      isTrue,
    );
    // Con el reloj corregido hacia atrás no se queda esperando meses.
    expect(
      SegundoPlano.tocaPedir(ahora.add(const Duration(days: 90)), ahora),
      isTrue,
    );
  });
}
