// Genera assets/map/colectivo.png: el colectivo visto desde 24 direcciones.
//
//   dart run scripts/sprite_colectivo/generar.dart [salida.png]
//
// Es un modelo propio, dibujado por este archivo con trazado de rayos: un sedán
// negro con el letrero amarillo en el techo. No usa imágenes de terceros. Sólo
// hace falta volver a correrlo para cambiar el dibujo.
//
// Cuadros de izquierda a derecha y de arriba abajo, cada 15° en sentido
// horario; el primero mira hacia arriba. El ángulo es el que se ve en pantalla,
// no el del auto en el suelo: así queda alineado con su calle aunque se lo mire
// de costado. Lo lee `AutoSprite` (lib/widgets/map/map_images.dart), que tiene
// que coincidir con [direcciones], [columnas] y [lado].

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

const direcciones = 24;
const columnas = 6;

/// Lado de cada cuadro, en píxeles.
const lado = 168;

/// Metros que caben en un cuadro.
const _campo = 5.3;

/// Rayos por lado de cada píxel.
const _muestras = 4;

/// Altura de la cámara sobre el horizonte.
const _elevacion = 47 * math.pi / 180;

/// Altura del auto que queda en el centro del cuadro.
const _centroZ = 0.42;

/// Ancho del filete claro que lo separa del mapa, en píxeles.
const _filete = 3.2;

Future<void> main(List<String> args) async {
  final salida = args.isEmpty ? 'assets/map/colectivo.png' : args.first;
  final cuadros = await Future.wait([
    for (var i = 0; i < direcciones; i++) Isolate.run(() => _cuadro(i)),
  ]);
  const ancho = lado * columnas;
  const alto = lado * (direcciones ~/ columnas);
  final hoja = Uint8List(ancho * alto * 4);
  for (final (i, cuadro) in cuadros.indexed) {
    final x0 = (i % columnas) * lado;
    final y0 = (i ~/ columnas) * lado;
    for (var y = 0; y < lado; y++) {
      final desde = y * lado * 4;
      final hasta = ((y0 + y) * ancho + x0) * 4;
      hoja.setRange(hasta, hasta + lado * 4, cuadro, desde);
    }
  }
  final png = _png(hoja, ancho, alto);
  File(salida).writeAsBytesSync(png);
  stdout.writeln('$salida: $ancho×$alto, ${png.length ~/ 1024} kB');
}

// --- Vectores -----------------------------------------------------------------

/// x a la derecha del auto, y hacia adelante, z hacia arriba.
typedef _V = (double, double, double);

_V _mas(_V a, _V b, [double k = 1]) =>
    (a.$1 + b.$1 * k, a.$2 + b.$2 * k, a.$3 + b.$3 * k);
double _punto(_V a, _V b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;
_V _unidad(_V a) {
  final n = math.sqrt(_punto(a, a));
  return (a.$1 / n, a.$2 / n, a.$3 / n);
}

_V _mezcla(_V a, _V b, double t) => (
  a.$1 + (b.$1 - a.$1) * t,
  a.$2 + (b.$2 - a.$2) * t,
  a.$3 + (b.$3 - a.$3) * t,
);
double _suave(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

// --- El modelo ----------------------------------------------------------------

/// Unión e intersección con los cantos redondeados.
double _union(double a, double b, double k) {
  final h = math.max(k - (a - b).abs(), 0) / k;
  return math.min(a, b) - h * h * k / 4;
}

double _corte(double a, double b, double k) => -_union(-a, -b, k);

double _caja(
  double x,
  double y,
  double z,
  double a,
  double b,
  double c,
  double r,
) {
  final qx = x.abs() - a + r;
  final qy = y.abs() - b + r;
  final qz = z.abs() - c + r;
  final fx = math.max(qx, 0.0);
  final fy = math.max(qy, 0.0);
  final fz = math.max(qz, 0.0);
  return math.sqrt(fx * fx + fy * fy + fz * fz) +
      math.min(math.max(qx, math.max(qy, qz)), 0) -
      r;
}

/// Un plano que pasa por (y0, z0), en el perfil del auto, con la normal dada.
double _plano(double y, double z, double y0, double z0, double ny, double nz) {
  final n = math.sqrt(ny * ny + nz * nz);
  return ((y - y0) * ny + (z - z0) * nz) / n;
}

const _ejes = [1.30, -1.28];
const _radioRueda = 0.33;

double _carroceria(_V p) {
  final (x0, y, z) = p;
  final x = x0.abs();
  // La parte de abajo: más angosta en las puntas, capó y maletero en caída.
  final ancho = 0.88 - 0.13 * _suave(1.1, 2.2, y.abs());
  var abajo = _caja(x, y, z - 0.60, ancho, 2.12, 0.38, 0.17);
  abajo = _corte(abajo, _plano(y, z, 0.95, 0.985, 0.13, 1), 0.10);
  abajo = _corte(abajo, _plano(y, z, -1.30, 1.00, -0.06, 1), 0.10);
  abajo = _corte(abajo, _plano(y, z, 2.10, 0.62, 1, 0.22), 0.16);
  abajo = _corte(abajo, _plano(y, z, -2.10, 0.66, -1, 0.12), 0.14);
  // La cabina: parabrisas y luneta tendidos, costados hacia adentro.
  var arriba = z - 1.47;
  arriba = _corte(arriba, _plano(y, z, 1.08, 0.93, 0.62, 1), 0.10);
  arriba = _corte(arriba, _plano(y, z, -1.42, 0.97, -0.80, 1), 0.12);
  arriba = _corte(arriba, ((x - 0.80) + (z - 0.92) * 0.36) / 1.063, 0.12);
  arriba = math.max(arriba, 0.70 - z);
  var d = _union(abajo, arriba, 0.05);
  // Los pasos de rueda.
  for (final eje in _ejes) {
    final hueco =
        math.sqrt(
          (y - eje) * (y - eje) + (z - _radioRueda) * (z - _radioRueda),
        ) -
        0.395;
    d = _corte(d, -math.max(hueco, 0.60 - x), 0.03);
  }
  return d;
}

double _ruedas(_V p) {
  final x = p.$1.abs() - 0.745;
  var d = 9.0;
  for (final eje in _ejes) {
    final dy = p.$2 - eje;
    final dz = p.$3 - _radioRueda;
    final r = math.sqrt(dy * dy + dz * dz) - _radioRueda + 0.04;
    final a = x.abs() - 0.10;
    final fuera = math.sqrt(
      math.pow(math.max(r, 0), 2) + math.pow(math.max(a, 0), 2),
    );
    d = math.min(d, fuera + math.min(math.max(r, a), 0) - 0.04);
  }
  return d;
}

/// El letrero, más grande que el real para que se note en un mapa.
double _letrero(_V p) =>
    _caja(p.$1, p.$2 + 0.12, p.$3 - 1.64, 0.62, 0.20, 0.17, 0.05);

double _espejos(_V p) =>
    _caja(p.$1.abs() - 0.93, p.$2 - 0.80, p.$3 - 1.01, 0.11, 0.07, 0.075, 0.05);

double _distancia(_V p) => math.min(
  math.min(_carroceria(p), _ruedas(p)),
  math.min(_letrero(p), _espejos(p)),
);

_V _normal(_V p) {
  const e = 0.002;
  double d(double x, double y, double z) =>
      _distancia((p.$1 + x, p.$2 + y, p.$3 + z));
  return _unidad((
    d(e, 0, 0) - d(-e, 0, 0),
    d(0, e, 0) - d(0, -e, 0),
    d(0, 0, e) - d(0, 0, -e),
  ));
}

// --- Los colores --------------------------------------------------------------

/// Color, brillo y luz propia de un punto de la superficie.
(_V, double, double) _material(_V p, _V n) {
  final (x0, y, z) = p;
  final x = x0.abs();
  final cerca = _distancia(p) + 1e-4;
  if (_letrero(p) <= cerca) {
    // Un marco negro y, en las caras largas, los renglones de su recorrido.
    final cara = n.$2.abs() > 0.7;
    final alto = z - 1.64;
    final renglon =
        cara &&
        x < 0.46 &&
        ((alto - 0.055).abs() < 0.035 || (alto + 0.06).abs() < 0.022);
    if (renglon) return (const (0.06, 0.06, 0.07), 0.1, 0);
    return (const (0.96, 0.70, 0.01), 0.10, 0.45);
  }
  if (_ruedas(p) <= cerca) {
    for (final eje in _ejes) {
      final r = math.sqrt(
        (y - eje) * (y - eje) + (z - _radioRueda) * (z - _radioRueda),
      );
      if (r < 0.21 && n.$1.abs() > 0.5) {
        return (
          r < 0.06 ? const (0.35, 0.36, 0.38) : const (0.70, 0.72, 0.75),
          0.4,
          0,
        );
      }
    }
    return (const (0.035, 0.035, 0.04), 0.05, 0);
  }

  const pintura = (0.030, 0.032, 0.038);
  const vidrio = (0.16, 0.22, 0.29);
  // Las ventanas: en la cabina, menos el techo y los pilares.
  if (z > 0.985 && z < 1.415 && _espejos(p) > cerca) {
    final costado = n.$1.abs() > 0.75;
    if (costado) {
      final parabrisas = 1.08 - (z - 0.93) / 0.62;
      final luneta = -1.42 + (z - 0.97) / 0.80;
      final pilar = (y + 0.10).abs() < 0.045;
      if (!pilar && y < parabrisas - 0.13 && y > luneta + 0.20 && z < 1.385) {
        return (vidrio, 0.75, 0);
      }
    } else if (n.$2.abs() > 0.25 && n.$1.abs() < 0.45) {
      return (vidrio, 0.85, 0);
    }
  }
  // Luces, parrilla y patente, exageradas: dicen para dónde va.
  if (y > 1.72 && x > 0.40 && z > 0.58 && z < 0.80 && n.$2 > 0.15) {
    return (const (1.0, 0.97, 0.86), 0.2, 0.85);
  }
  if (y > 1.95 && x < 0.34 && z > 0.60 && z < 0.74) {
    return (const (0.22, 0.23, 0.25), 0.5, 0);
  }
  if (y < -1.90 && x > 0.40 && z > 0.62 && z < 0.86) {
    return (const (0.95, 0.08, 0.08), 0.2, 0.55);
  }
  if (y.abs() > 1.95 && x < 0.24 && z > 0.38 && z < 0.52) {
    return (const (0.92, 0.92, 0.90), 0.1, 0.1);
  }
  if (z < 0.34) return (const (0.05, 0.05, 0.055), 0.05, 0);
  // Las puertas, con la patente pintada como la llevan los colectivos.
  if (n.$1.abs() > 0.7 && z < 0.95 && y < 1.0 && y > -1.15) {
    final junta = [0.86, -0.10, -0.98].any((j) => (y - j).abs() < 0.014);
    if (junta) return (const (0.0, 0.0, 0.0), 0, 0);
    if ((y - 0.38).abs() < 0.27 && (z - 0.70).abs() < 0.055) {
      return (const (0.88, 0.88, 0.86), 0.1, 0);
    }
  }
  return (pintura, 0.62, 0);
}

/// Lo que se refleja en la pintura: un cielo claro sobre un horizonte oscuro.
/// En un auto negro es lo único que dibuja su forma.
_V _cielo(_V r) {
  final arriba = _suave(-0.05, 0.95, r.$3);
  return _mezcla(const (0.10, 0.10, 0.11), const (0.78, 0.86, 0.97), arriba);
}

// --- La cámara ----------------------------------------------------------------

Uint8List _cuadro(int indice) {
  final enPantalla = 2 * math.pi * indice / direcciones;
  // Mirado de costado, el suelo se aplasta: este es el giro del auto que en la
  // pantalla se ve a [enPantalla].
  final giro = math.atan2(
    math.sin(enPantalla) * math.sin(_elevacion),
    math.cos(enPantalla),
  );
  final cosG = math.cos(giro);
  final senG = math.sin(giro);
  // Del mundo al auto, que siempre mira hacia +y.
  _V alAuto(_V v) =>
      (v.$1 * cosG - v.$2 * senG, v.$1 * senG + v.$2 * cosG, v.$3);

  final cosE = math.cos(_elevacion);
  final senE = math.sin(_elevacion);
  final adelante = alAuto((0, cosE, -senE));
  final derecha = alAuto(const (1, 0, 0));
  final arriba = alAuto((0, senE, cosE));
  // La luz no gira con el auto: viene siempre de arriba a la izquierda.
  final sol = alAuto(_unidad(const (-0.34, 0.30, 1.15)));
  final medio = _unidad(_mas(sol, adelante, -1));

  const n = lado * _muestras;
  final color = Float64List(lado * lado * 3);
  final auto = Float64List(lado * lado);
  final sombra = Float64List(lado * lado);

  double? alcanzar(_V desde, _V hacia, double hasta) {
    var t = 0.0;
    for (var i = 0; i < 160 && t < hasta; i++) {
      final d = _distancia(_mas(desde, hacia, t));
      if (d < 0.0008) return t;
      t += d * 0.75;
    }
    return null;
  }

  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      final sx = ((i + 0.5) / n - 0.5) * _campo;
      final sy = (0.5 - (j + 0.5) / n) * _campo;
      var origen = _mas((0.0, 0.0, _centroZ), derecha, sx);
      origen = _mas(_mas(origen, arriba, sy), adelante, -6);
      final pixel = (j ~/ _muestras) * lado + i ~/ _muestras;
      final t = alcanzar(origen, adelante, 12);
      final suelo = -origen.$3 / adelante.$3;
      if (t == null || t > suelo) {
        // La sombra en el suelo, más suave lejos del auto.
        final p = _mas(origen, adelante, suelo);
        var luz = 1.0;
        var s = 0.03;
        while (s < 3.2 && luz > 0) {
          final d = _distancia(_mas(p, sol, s));
          luz = math.min(luz, 9 * d / s);
          s += math.max(d * 0.8, 0.03);
        }
        sombra[pixel] += 1 - math.max(luz, 0);
        continue;
      }
      final p = _mas(origen, adelante, t);
      final normal = _normal(p);
      final (base, brillo, propia) = _material(p, normal);
      final tapado = alcanzar(_mas(p, normal, 0.02), sol, 4) != null;
      final directa = tapado ? 0.0 : math.max(_punto(normal, sol), 0.0);
      final ambiente = 0.42 + 0.30 * normal.$3;
      final reflejo = _mas(adelante, normal, -2 * _punto(adelante, normal));
      final borde = math
          .pow(1 - math.max(-_punto(adelante, normal), 0.0), 3)
          .toDouble();
      final espejo = brillo * (0.24 + 0.55 * borde);
      final destello = tapado
          ? 0.0
          : brillo * 0.9 * math.pow(math.max(_punto(normal, medio), 0.0), 60);
      final luz = propia + (1 - propia) * (ambiente + 0.85 * directa);
      var c = (base.$1 * luz, base.$2 * luz, base.$3 * luz);
      c = _mezcla(c, _cielo(reflejo), espejo);
      c = _mas(c, const (1, 1, 1), destello.toDouble());
      color[pixel * 3] += math.min(c.$1, 1);
      color[pixel * 3 + 1] += math.min(c.$2, 1);
      color[pixel * 3 + 2] += math.min(c.$3, 1);
      auto[pixel] += 1;
    }
  }

  const total = _muestras * _muestras;
  final rgba = Uint8List(lado * lado * 4);
  for (var y = 0; y < lado; y++) {
    for (var x = 0; x < lado; x++) {
      final k = y * lado + x;
      final cubre = auto[k] / total;
      // El filete: lo que queda a menos de [_filete] píxeles del auto.
      var contorno = 0.0;
      const r = 4;
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          final xx = x + dx;
          final yy = y + dy;
          if (xx < 0 || yy < 0 || xx >= lado || yy >= lado) continue;
          final cerca = (_filete + 0.5 - math.sqrt(dx * dx + dy * dy)).clamp(
            0.0,
            1.0,
          );
          contorno = math.max(contorno, cerca * auto[yy * lado + xx] / total);
        }
      }
      // De abajo arriba: la sombra, el filete y el auto.
      final oscuro = 0.34 * sombra[k] / total;
      var a = oscuro;
      var (rojo, verde, azul) = (0.0, 0.0, 0.0);
      a = contorno + a * (1 - contorno);
      rojo = verde = azul = contorno;
      final n = auto[k] == 0 ? 1.0 : auto[k];
      rojo = color[k * 3] / n * cubre + rojo * (1 - cubre);
      verde = color[k * 3 + 1] / n * cubre + verde * (1 - cubre);
      azul = color[k * 3 + 2] / n * cubre + azul * (1 - cubre);
      a = cubre + a * (1 - cubre);
      if (a <= 0) continue;
      int byte(double v) => (v / a * 255).round().clamp(0, 255);
      rgba[k * 4] = byte(rojo);
      rgba[k * 4 + 1] = byte(verde);
      rgba[k * 4 + 2] = byte(azul);
      rgba[k * 4 + 3] = (a * 255).round();
    }
  }
  return rgba;
}

// --- PNG ----------------------------------------------------------------------

Uint8List _png(Uint8List rgba, int ancho, int alto) {
  final filas = BytesBuilder();
  for (var y = 0; y < alto; y++) {
    // Cada fila como diferencia con la de arriba: comprime mejor.
    filas.addByte(2);
    final fila = Uint8List(ancho * 4);
    for (var i = 0; i < fila.length; i++) {
      final k = y * ancho * 4 + i;
      fila[i] = rgba[k] - (y == 0 ? 0 : rgba[k - ancho * 4]);
    }
    filas.add(fila);
  }
  final salida = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void trozo(String tipo, List<int> datos) {
    final cuerpo = [...tipo.codeUnits, ...datos];
    salida
      ..add(_entero(datos.length))
      ..add(cuerpo)
      ..add(_entero(_crc(cuerpo)));
  }

  trozo('IHDR', [..._entero(ancho), ..._entero(alto), 8, 6, 0, 0, 0]);
  trozo('IDAT', ZLibCodec(level: 9).encode(filas.takeBytes()));
  trozo('IEND', const []);
  return salida.takeBytes();
}

List<int> _entero(int v) => [
  (v >> 24) & 255,
  (v >> 16) & 255,
  (v >> 8) & 255,
  v & 255,
];

int _crc(List<int> datos) {
  var c = 0xFFFFFFFF;
  for (final b in datos) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = c.isOdd ? (c >> 1) ^ 0xEDB88320 : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}
