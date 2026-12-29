import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/config/garita_config.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/app_map.dart';
import 'package:taxi1/widgets/recorrido_lines.dart';

/// Las líneas a la vista en el mapa: la elegida, con sus dos sentidos lado a
/// lado; todas a la vez, y el ícono de cada una.
void main() {
  const lng = -71.4425;

  Trayecto recto(double desde, double hasta) {
    final puntos = [
      for (var i = 0; i <= 10; i++)
        LatLng(desde + (hasta - desde) * i / 10, lng),
    ];
    return Trayecto(
      puntos: [puntos.first, puntos.last],
      geometria: encodePolyline(puntos),
      trazado: puntos,
    );
  }

  Recorrido linea(String id, {String? nombre, bool conVuelta = true}) =>
      Recorrido(
        id: id,
        garitaId: kGaritaPublica,
        nombre: nombre ?? 'Línea $id',
        colorValue: kRecorridoColors.first,
        ida: recto(-33.040, -33.090),
        vuelta: conVuelta ? recto(-33.090, -33.040) : null,
      );

  group('Recorrido.sigla', () {
    String sigla(String nombre) => linea('x', nombre: nombre).sigla;

    test('toma la primera palabra con un número', () {
      expect(sigla('PRUEBA 1: Centro – El Belloto'), '1');
      expect(sigla('Línea 12a Centro'), '12A');
      expect(sigla('105'), '105');
      expect(sigla('Variante 2B – Pompeya'), '2B');
    });

    test('corta a cuatro caracteres', () {
      expect(sigla('Recorrido 123456'), '1234');
    });

    test('sin números, las iniciales sin artículos', () {
      expect(sigla('El Belloto – Centro'), 'BC');
      expect(sigla('Hospital de Quilpué'), 'HQ');
      expect(sigla('Ñuñoa'), 'Ñ');
    });
  });

  group('recorridoLines', () {
    final uno = linea('1');
    final colores = LineColors.para(uno.colorValue, oscuro: false);

    test('los dos sentidos van lado a lado, cada uno por su carril', () {
      final lineas = recorridoLines(
        uno,
        oscuro: false,
        badge: true,
        arrows: true,
      );
      expect(lineas, hasLength(2));
      // El regreso primero: en un cruce, la ida queda encima.
      final [regreso, ida] = lineas;
      expect(regreso.points.first, uno.vuelta!.trazado.first);
      expect(ida.points.first, uno.ida.trazado.first);
      for (final l in lineas) {
        expect(l.lane, MapLine.ownLane);
        // Las flechas se corren medio carril: tienen que medir lo mismo.
        expect(l.width, MapLine.laneWidth);
        expect(l.borderWidth, MapLine.laneBorder);
        expect(l.color, colores.color);
        expect(l.arrows, isTrue);
        expect(l.shadow, isTrue);
        expect(l.dotted, isFalse);
      }
      // La insignia en una sola: en las dos se repetiría el doble.
      expect(ida.badge?.text, '1');
      expect(regreso.badge, isNull);
    });

    test('el sentido destacado va a todo color y encima; el otro, claro y sin '
        'flechas', () {
      final lineas = recorridoLines(
        uno,
        oscuro: false,
        destacado: Sentido.vuelta,
        badge: true,
        arrows: true,
      );
      final [ida, regreso] = lineas;
      expect(ida.points.first, uno.ida.trazado.first);
      expect(ida.color, colores.tenue);
      expect(ida.arrows, isFalse);
      expect(ida.shadow, isFalse);
      expect(ida.badge, isNull);
      expect(regreso.color, colores.color);
      expect(regreso.arrows, isTrue);
      expect(regreso.badge?.text, '1');
      // Las dos siguen en su carril y miden lo mismo: quedan pegadas una a
      // la otra.
      expect(lineas.every((l) => l.lane == MapLine.ownLane), isTrue);
      expect(ida.width, regreso.width);
      expect(ida.borderWidth, regreso.borderWidth);
    });

    test('con un sentido, sólo ése y por el medio de la calle, aunque sea el '
        'regreso', () {
      final lineas = recorridoLines(
        uno,
        oscuro: false,
        sentido: Sentido.vuelta,
      );
      expect(lineas, hasLength(1));
      expect(lineas.single.points.first, uno.vuelta!.trazado.first);
      expect(lineas.single.lane, 0);
      expect(lineas.single.color, colores.color);
    });

    test('una línea sin regreso va sola, por el medio de la calle', () {
      final lineas = recorridoLines(
        linea('2', conVuelta: false),
        oscuro: false,
      );
      expect(lineas, hasLength(1));
      expect(lineas.single.lane, 0);
    });

    test('en un viaje, el tramo que se recorre va a todo color sobre el resto '
        'del sentido, claro', () {
      // La ida mide unos 5,56 km: de los 1.000 a los 3.000 m.
      final lineas = recorridoLines(
        uno,
        oscuro: false,
        sentido: Sentido.ida,
        tramo: (desde: 1000, hasta: 3000),
        badge: true,
        arrows: true,
      );
      expect(lineas, hasLength(2));
      final [resto, viaje] = lineas;
      expect(resto.points, uno.ida.trazado);
      expect(resto.color, colores.tenue);
      expect(resto.arrows, isFalse);
      expect(resto.badge, isNull);
      expect(viaje.color, colores.color);
      expect(viaje.arrows, isTrue);
      expect(viaje.badge?.text, '1');
      expect(viaje.width, greaterThan(resto.width));
      expect(polylineLength(viaje.points), closeTo(2000, 5));
      // Empieza en la subida, no en el vértice anterior del trazado.
      expect(
        nearestOnPolyline(uno.ida.trazado, viaje.points.first)!.desdeInicio,
        closeTo(1000, 5),
      );
    });

    test('un tramo sin largo no deja la línea sin dibujar', () {
      final lineas = recorridoLines(
        uno,
        oscuro: false,
        sentido: Sentido.ida,
        tramo: (desde: 2000, hasta: 2000),
      );
      expect(lineas, hasLength(1));
      expect(lineas.single.points, uno.ida.trazado);
    });

    test('sobre un mapa oscuro cambian el tono y el contorno, también en la '
        'insignia y las flechas', () {
      final claro = recorridoLines(uno, oscuro: false, badge: true).last;
      final oscuro = recorridoLines(uno, oscuro: true, badge: true).last;
      expect(claro.borderColor.computeLuminance(), greaterThan(0.9));
      expect(oscuro.borderColor.computeLuminance(), lessThan(0.05));
      expect(
        oscuro.color.computeLuminance(),
        greaterThan(claro.color.computeLuminance()),
      );
      expect(oscuro.badge!.color, oscuro.color);
      expect(oscuro.badge!.textColor, oscuro.borderColor);
      // Las flechas se pintan con el contorno: una imagen por color.
      expect(
        LineArrow.de(oscuro).key,
        isNot(LineArrow.de(claro).key),
      );
    });

    test('tocar la línea o su insignia avisa', () {
      var tocada = 0;
      for (final l in recorridoLines(
        uno,
        oscuro: false,
        onTap: () => tocada++,
      )) {
        l.onTap!();
      }
      expect(tocada, 2);
    });
  });

  group('todasLasLineas', () {
    final uno = linea('1');
    final dos = linea('2', conVuelta: false);

    test('un trazo delgado por línea, lado a lado, sin flechas ni sombra', () {
      final lineas = todasLasLineas([uno, dos], oscuro: false, onTap: (_) {});
      // La 1 vuelve por la misma calle: no se dibuja dos veces.
      expect(lineas, hasLength(2));
      expect(lineas.map((l) => l.lane), [-0.5, 0.5]);
      expect(lineas.map((l) => l.badge?.text), ['1', '2']);
      for (final l in lineas) {
        expect(l.width, lessThan(MapLine.laneWidth));
        expect(l.arrows, isFalse);
        expect(l.shadow, isFalse);
      }
    });

    test('tocarla dice cuál es', () {
      final tocadas = <String>[];
      for (final l in todasLasLineas(
        [uno, dos],
        oscuro: false,
        onTap: (r) => tocadas.add(r.id),
      )) {
        l.onTap!();
      }
      expect(tocadas, ['1', '2']);
    });
  });

  test('iconosDeLineas: uno por línea, sobre su recorrido, y dice cuál es', () {
    final uno = linea('1');
    Recorrido? tocada;
    final [icono] = iconosDeLineas(
      [uno],
      oscuro: false,
      semanticLabel: (r) => r.nombre,
      onTap: (r) => tocada = r,
    );
    expect((icono.icon as LineIcon).text, '1');
    expect(icono.semanticLabel, 'Línea 1');
    expect(
      nearestOnPolyline(uno.ida.trazado, icono.point)!.metros,
      lessThan(1),
    );
    icono.onTap!();
    expect(tocada, uno);
  });

  test('sin pedirlas, la línea va sin insignias ni flechas', () {
    final lineas = recorridoLines(linea('1'), oscuro: false);
    expect(lineas, hasLength(2));
    expect(lineas.every((l) => l.badge == null && !l.arrows), isTrue);
  });

  group('subLinea', () {
    final trazado = recto(-33.040, -33.090).trazado;

    test('corta entre dos distancias, sin pasarse de los extremos', () {
      final entera = subLinea(trazado, -50, 99999);
      expect(entera.first, trazado.first);
      expect(entera.last, trazado.last);
      expect(polylineLength(entera), closeTo(polylineLength(trazado), 1e-6));
    });

    test('sin nada entre medio, vacía', () {
      expect(subLinea(trazado, 3000, 1000), isEmpty);
      expect(subLinea(trazado, 99999, 100000), isEmpty);
      expect(subLinea(const [], 0, 100), isEmpty);
    });
  });
}
