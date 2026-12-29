import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/theme/line_colors.dart';

/// Que las líneas se lean sobre cualquier mapa y no se confundan entre sí.
void main() {
  // El fondo y el agua de `assets/map/style_light.json` y `style_dark.json`.
  const mapas = {
    false: [Color(0xFFE2DFDA), Color(0xFF80DEEA)],
    true: [Color(0xFF1F1F1F), Color(0xFF31353F)],
  };

  List<LineColors> paleta(bool oscuro) => [
    for (final c in kRecorridoColors) LineColors.para(c, oscuro: oscuro),
  ];

  for (final MapEntry(key: oscuro, value: fondos) in mapas.entries) {
    group(oscuro ? 'sobre oscuro' : 'sobre claro', () {
      test('todas se separan de su contorno, y su texto se lee', () {
        for (final c in paleta(oscuro)) {
          expect(
            LineColors.contraste(c.color, c.casing),
            greaterThanOrEqualTo(4.5),
          );
        }
      });

      test('todas se separan del mapa y del agua', () {
        for (final c in paleta(oscuro)) {
          for (final fondo in fondos) {
            expect(
              LineColors.contraste(c.color, fondo),
              greaterThanOrEqualTo(3),
              reason: '${c.color} sobre $fondo',
            );
          }
        }
      });

      test('se distinguen entre sí, también con daltonismo', () {
        for (final vision in _Vision.values) {
          final colores = [
            for (final c in paleta(oscuro)) vision.oklab(c.color),
          ];
          for (var i = 0; i < colores.length; i++) {
            for (var j = 0; j < i; j++) {
              expect(
                _distancia(colores[i], colores[j]),
                greaterThan(10),
                reason: '$i y $j, ${vision.name}',
              );
            }
          }
        }
      });

      test('el tono de referencia es opaco y más suave', () {
        for (final c in paleta(oscuro)) {
          expect(c.tenue.a, 1);
          expect(
            LineColors.contraste(c.tenue, c.casing),
            lessThan(LineColors.contraste(c.color, c.casing)),
          );
        }
      });
    });
  }

  test('un color que no es de la paleta también queda legible', () {
    for (final guardado in [0xFFD95F02, 0xFFFFFF00, 0xFF000000, 0xFFFFFFFF]) {
      for (final oscuro in [false, true]) {
        final c = LineColors.para(guardado, oscuro: oscuro);
        expect(
          LineColors.contraste(c.color, c.casing),
          greaterThanOrEqualTo(4.5),
          reason: '${guardado.toRadixString(16)}, oscuro: $oscuro',
        );
      }
    }
  });
}

/// Cómo ve un color cada quien, con las matrices de Machado, Oliveira y
/// Fernandes (2009) para deuteranopía y protanopía.
enum _Vision {
  normal([
    [1, 0, 0],
    [0, 1, 0],
    [0, 0, 1],
  ]),
  deuteranopia([
    [0.367322, 0.860646, -0.227968],
    [0.280085, 0.672501, 0.047413],
    [-0.011820, 0.042940, 0.968881],
  ]),
  protanopia([
    [0.152286, 1.052583, -0.204868],
    [0.114503, 0.786281, 0.099216],
    [-0.003882, -0.048116, 1.051998],
  ]);

  const _Vision(this.matriz);
  final List<List<double>> matriz;

  /// En OKLab, donde la distancia entre dos colores se parece a cuán distintos
  /// se ven.
  List<double> oklab(Color c) {
    double lineal(double v) => v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    final rgb = [lineal(c.r), lineal(c.g), lineal(c.b)];
    List<double> por(List<List<double>> m, List<double> v) => [
      for (final fila in m) fila[0] * v[0] + fila[1] * v[1] + fila[2] * v[2],
    ];
    final visto = [for (final v in por(matriz, rgb)) v.clamp(0.0, 1.0)];
    final lms = por(const [
      [0.4122214708, 0.5363325363, 0.0514459929],
      [0.2119034982, 0.6806995451, 0.1073969566],
      [0.0883024619, 0.2817188376, 0.6299787005],
    ], visto);
    return por(
      const [
        [0.2104542553, 0.7936177850, -0.0040720468],
        [1.9779984951, -2.4285922050, 0.4505937099],
        [0.0259040371, 0.7827717662, -0.8086757660],
      ],
      [for (final v in lms) math.pow(v, 1 / 3).toDouble()],
    );
  }
}

double _distancia(List<double> a, List<double> b) =>
    100 *
    math.sqrt(
      [
        for (var i = 0; i < 3; i++) (a[i] - b[i]) * (a[i] - b[i]),
      ].reduce((x, y) => x + y),
    );
