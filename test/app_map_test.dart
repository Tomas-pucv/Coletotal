import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/widgets/app_map.dart';

void main() {
  group('MarkerIcon', () {
    MarkerIcon paradero({Color color = Colors.green}) => MarkerIcon.circle(
      diameter: 28,
      color: color,
      borderColor: Colors.white,
      borderWidth: 2,
      glyph: Icons.directions_bus,
      glyphColor: Colors.white,
      glyphSize: 16,
      shadow: const BoxShadow(
        color: Color(0x40000000),
        blurRadius: 4,
        offset: Offset(0, 2),
      ),
      tapTarget: 48,
    );

    test('dos marcadores iguales comparten la imagen', () {
      // Cada imagen distinta es una llamada al mapa nativo: los paraderos del
      // mismo color tienen que reusar la suya.
      expect(paradero().key, paradero().key);
      expect(paradero().key, isNot(paradero(color: Colors.red).key));
    });

    test('el área táctil no se achica por dibujar dentro del mapa', () {
      // MapLibre detecta el toque sobre la imagen entera: el paradero de 28 px
      // conserva los 48 px de área táctil que tenía como widget.
      expect(paradero().extent, 48);
      // Y la sombra no queda cortada: un colectivo de 40 px con sombra de 6
      // necesita más que sus 40.
      final colectivo = MarkerIcon.circle(
        diameter: 40,
        color: Colors.green,
        borderColor: Colors.white,
        borderWidth: 2,
        shadow: const BoxShadow(blurRadius: 6, offset: Offset(0, 2)),
      );
      expect(colectivo.extent, greaterThan(40));
    });

    testWidgets('se dibuja a la densidad de la pantalla', (tester) async {
      await tester.runAsync(() async {
        final png = await paradero().toPng(3);
        final codec = await ui.instantiateImageCodec(png);
        final imagen = (await codec.getNextFrame()).image;
        expect((imagen.width, imagen.height), (144, 144));
        imagen.dispose();
      });
    });
  });

  group('CarDisc', () {
    CarDisc disco({Color anillo = Colors.green, double diametro = 44}) =>
        CarDisc(
          ringColor: anillo,
          borderColor: Colors.white,
          diameter: diametro,
          tapTarget: 48,
        );

    test('los autos de la misma línea comparten el disco', () {
      expect(disco().key, disco().key);
      expect(disco().key, isNot(disco(anillo: Colors.red).key));
      expect(disco().key, isNot(disco(diametro: 52).key));
    });

    test('conserva el área táctil, y el disco más grande no queda cortado', () {
      expect(disco().extent, 48);
      expect(disco(diametro: 52).extent, greaterThan(52));
    });

    test('un disco más grande lleva un auto más grande', () {
      expect(disco().scale, 1);
      expect(disco(diametro: 52).scale, greaterThan(1));
    });

    testWidgets('la imagen es cuadrada, con el disco al centro', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final png = await disco().toPng(3);
        final codec = await ui.instantiateImageCodec(png);
        final imagen = (await codec.getNextFrame()).image;
        expect((imagen.width, imagen.height), (144, 144));
        imagen.dispose();
      });
    });
  });

  group('CarSprite', () {
    int cuadro(double heading, {double bearing = 0, double tilt = 0}) =>
        CarSprite.para(heading: heading, bearing: bearing, tilt: tilt).frame;

    test('hay un cuadro cada 15°, en sentido horario desde el norte', () {
      expect(cuadro(0), 0);
      expect(cuadro(15), 1);
      expect(cuadro(90), 6);
      expect(cuadro(180), 12);
      expect(cuadro(270), 18);
      // Al más cercano, y al norte también por el otro lado.
      expect(cuadro(7), 0);
      expect(cuadro(8), 1);
      expect(cuadro(353), 0);
      expect(cuadro(352), 23);
    });

    test('al girar el mapa, el auto se ve desde otro lado', () {
      // Navegando hacia el este, el que va adelante se ve de espaldas y el que
      // viene de frente, de frente.
      expect(cuadro(90, bearing: 90), 0);
      expect(cuadro(270, bearing: 90), 12);
      expect(cuadro(10, bearing: 350), 1);
    });

    test('con el mapa inclinado sigue la calle como se ve en la pantalla', () {
      // Una calle a 45° se ve a 63° con la cámara a 60°.
      expect(cuadro(45), 3);
      expect(cuadro(45, tilt: 60), 4);
      // Derecho y de costado no cambian.
      expect(cuadro(0, tilt: 60), 0);
      expect(cuadro(90, tilt: 60), 6);
    });

    test('un rumbo inválido no rompe el mapa', () {
      expect(cuadro(double.nan), 0);
    });

    testWidgets('cada dirección tiene su dibujo, entero y sin cortes', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final vistos = <int>{};
        for (final auto in CarSprite.all) {
          final codec = await ui.instantiateImageCodec(await auto.toPng(3));
          final imagen = (await codec.getNextFrame()).image;
          expect((imagen.width, imagen.height), (168, 168));
          final datos = (await imagen.toByteData())!.buffer.asUint8List();
          imagen.dispose();
          vistos.add(Object.hashAll(datos));
          int alfa(int x, int y) => datos[(y * 168 + x) * 4 + 3];
          expect(alfa(84, 84), 255, reason: 'cuadro ${auto.frame}');
          for (var k = 0; k < 168; k++) {
            for (final (x, y) in [(k, 0), (k, 167), (0, k), (167, k)]) {
              expect(alfa(x, y), 0, reason: 'cuadro ${auto.frame} en $x,$y');
            }
          }
        }
        expect(vistos, hasLength(CarSprite.directions));
      });
    });
  });

  test('un vehículo gira por el lado corto', () {
    // De 350° a 10° pasa por el norte: no da la vuelta entera.
    expect(girarHacia(350, 10, 0.5), closeTo(0, 1e-9));
    expect(girarHacia(10, 350, 0.5), closeTo(0, 1e-9));
    expect(girarHacia(90, 180, 0), closeTo(90, 1e-9));
    expect(girarHacia(90, 180, 1), closeTo(180, 1e-9));
  });

  test('las flechas de un carril se corren lo mismo que su línea', () {
    // La línea se corre la mitad de lo que mide con sus bordes; sus flechas,
    // `MapLine.laneOffset`. Si no coinciden, las flechas quedan fuera de ella.
    expect(MapLine.laneOffset, MapLine.laneWidth / 2 + MapLine.laneBorder);
  });

  test('la ruta a pie va punteada, con puntos del ancho de la línea', () {
    const linea = MapLine(
      points: [kQuilpueCenter, kQuilpueCenter],
      color: Color(0xFF4A3F9E),
      width: 5,
      borderColor: Colors.white,
      borderWidth: 1.5,
      dotted: true,
    );
    // Un círculo de 5 px con su borde de 1,5 px a cada lado.
    expect(linea.dotIcon.diameter, 8);
    expect(linea.dotIcon.borderColor, Colors.white);
    // Por omisión, continua: así van las líneas de los colectivos.
    expect(
      const MapLine(
        points: [kQuilpueCenter],
        color: Colors.red,
        width: 6,
      ).dotted,
      isFalse,
    );
  });

  test('el halo del GPS mide en metros lo que mide en el mapa', () {
    // En el zoom 0 de MapLibre el ecuador mide 512 px: un píxel son
    // 40.075 km / 512 ≈ 78,3 km. A 60° de latitud Mercator lo estira al doble.
    expect(circleRadiusAtZoom0(78271.517, 0), closeTo(1, 1e-6));
    expect(circleRadiusAtZoom0(39135.758, 60), closeTo(1, 1e-6));
    // 100 m en Quilpué con el mapa en z15 (una cuadra en pantalla).
    final pixeles = circleRadiusAtZoom0(100, kQuilpueCenter.latitude) * 32768;
    expect(pixeles, inInclusiveRange(45, 55));
  });

  testWidgets('sin MapLibre (escritorio, tests) queda el fondo y el crédito', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AppMap(initialCenter: kQuilpueCenter)),
    );
    expect(AppMap.supported, isFalse);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
  });
}
