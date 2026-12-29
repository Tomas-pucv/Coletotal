import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/config/garita_config.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/carriles.dart';
import 'package:taxi1/utils/polyline.dart';

/// Las líneas que comparten la calle van lado a lado; las que van solas, por el
/// medio.
void main() {
  const lng = -71.4425;
  const arriba = LatLng(-33.040, lng);
  const junta = LatLng(-33.060, lng);
  const abajo = LatLng(-33.080, lng);
  const alEste = LatLng(-33.060, lng + 0.02);

  List<TramoEnCarril> repartir(List<List<LatLng>> lineas) => Carriles.repartir([
    for (final l in lineas) [l],
  ]);
  double largo(Iterable<TramoEnCarril> tramos) =>
      tramos.fold(0, (suma, t) => suma + polylineLength(t.puntos));

  test('una línea sola va por el medio, entera y en un solo trozo', () {
    final tramo = repartir([
      [arriba, junta, alEste],
    ]).single;
    expect(tramo.carril, 0);
    expect(
      polylineLength(tramo.puntos),
      closeTo(polylineLength([arriba, junta, alEste]), 1),
    );
  });

  test('donde comparten la calle van una al lado de la otra; donde se separan, '
      'cada una por el medio', () {
    final tramos = repartir([
      [arriba, junta, abajo],
      [arriba, junta, alEste],
    ]);
    for (final linea in [0, 1]) {
      final suyos = tramos.where((t) => t.linea == linea).toList();
      expect(suyos, hasLength(2));
      expect(suyos.last.carril, 0);
      // Se separan en la junta, no antes ni mucho después.
      expect(polylineLength(suyos.first.puntos), closeTo(2224, 60));
      // Sin huecos: el segundo parte donde terminó el primero.
      expect(suyos.last.puntos.first, suyos.first.puntos.last);
    }
    expect(
      tramos.where((t) => t.carril != 0).map((t) => t.carril),
      unorderedEquals([-0.5, 0.5]),
    );
  });

  test('si una va y la otra viene, igual quedan en lados distintos', () {
    final [va, viene] = repartir([
      [arriba, abajo],
      [abajo, arriba],
    ]);
    // Cada carril se mide a la derecha de su propia marcha: el mismo número en
    // sentidos contrarios es el otro lado de la calle.
    expect(va.carril, viene.carril);
    expect(va.carril.abs(), 0.5);
  });

  test('tres líneas ocupan tres carriles, centrados en la calle', () {
    final tramos = repartir([
      for (var i = 0; i < 3; i++) [arriba, abajo],
    ]);
    expect(tramos.map((t) => t.carril), [-1, 0, 1]);
  });

  test('trazadas por pistas distintas de la misma avenida, la comparten; por '
      'la calle paralela, no', () {
    // 0,0001 grados de longitud son unos 9,3 m.
    List<LatLng> corrida(double grados) => [
      LatLng(arriba.latitude, lng + grados),
      LatLng(abajo.latitude, lng + grados),
    ];
    expect(
      repartir([corrida(0), corrida(0.0001)]).every((t) => t.carril != 0),
      isTrue,
    );
    expect(
      repartir([corrida(0), corrida(0.0010)]).every((t) => t.carril == 0),
      isTrue,
    );
  });

  test('cruzarse no es compartir la calle', () {
    final tramos = repartir([
      [arriba, abajo],
      [const LatLng(-33.060, lng - 0.02), alEste],
    ]);
    expect(tramos, hasLength(2));
    expect(tramos.every((t) => t.carril == 0), isTrue);
  });

  group('unSoloTrazo', () {
    test('el regreso por la misma calle no se dibuja de nuevo', () {
      final trazos = Carriles.unSoloTrazo([
        [arriba, abajo],
        [abajo, arriba],
      ]);
      expect(trazos, [
        [arriba, abajo],
      ]);
    });

    test('del regreso queda sólo la parte que va por otra calle', () {
      final trazos = Carriles.unSoloTrazo([
        [arriba, junta, abajo],
        [alEste, junta, arriba],
      ]);
      expect(trazos, hasLength(2));
      expect(trazos.last.first, alEste);
      // Los 1.864 m de la calle propia, y un poco más para tocar a la otra.
      expect(polylineLength(trazos.last), closeTo(1864, 60));
    });
  });

  test(
    'deLineas dibuja todo una vez y no repite el cálculo si nada cambió',
    () {
      Trayecto por(List<LatLng> puntos) => Trayecto(
        puntos: puntos,
        geometria: encodePolyline(puntos),
        trazado: puntos,
      );
      Recorrido linea(String id, List<LatLng> ida, List<LatLng>? vuelta) =>
          Recorrido(
            id: id,
            garitaId: kGaritaPublica,
            nombre: id,
            colorValue: kRecorridoColors.first,
            ida: por(ida),
            vuelta: vuelta == null ? null : por(vuelta),
          );
      final a = linea('a', [arriba, abajo], [abajo, arriba]);
      final b = linea('b', [arriba, junta, alEste], null);
      final tramos = Carriles.deLineas([a, b]);
      expect(
        largo(tramos.where((t) => t.linea == 0)),
        closeTo(polylineLength([arriba, abajo]), 1),
      );
      expect(Carriles.deLineas([a, b]), same(tramos));
      expect(Carriles.deLineas([a]), isNot(same(tramos)));
      expect(Carriles.deLineas(const []), isEmpty);
    },
  );
}
