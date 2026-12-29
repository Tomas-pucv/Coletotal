import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/utils/polyline.dart';

/// Un trozo de una línea, y cuánto se corre para no tapar a las demás.
class TramoEnCarril {
  const TramoEnCarril({
    required this.linea,
    required this.puntos,
    required this.carril,
  });

  /// Posición de la línea en la lista que se repartió.
  final int linea;
  final List<LatLng> puntos;

  /// En anchos de línea, hacia la derecha del sentido de [puntos]. Cero es el
  /// eje de la calle.
  final double carril;
}

/// Reparte las calles entre las líneas que las comparten.
///
/// Las variantes de una línea van juntas por el centro y se abren después.
/// Dibujadas una encima de otra sólo se ve la última; aquí, donde comparten la
/// calle van lado a lado, como en un plano de metro, y donde van solas, por el
/// medio.
abstract final class Carriles {
  /// Hasta qué distancia dos trazados van por la misma calle: las dos pistas de
  /// una avenida, más el error de haberlos dibujado por separado.
  static const double mismaCalle = 18;

  /// Cada cuántos metros se miran los trazados.
  static const double _paso = 20;

  /// Un cambio de carril más corto que esto (un cruce, una curva dibujada
  /// distinto) se ignora: se vería como un diente en la línea.
  static const double _minimo = 120;

  /// Dos calles que se cruzan no se comparten: tienen que ir parecido, en el
  /// mismo sentido o en el contrario (coseno de 35°).
  static const double _paralelas = 0.82;

  /// Los tramos de todas las [lineas], cada una con un solo trazo por calle
  /// aunque vaya y vuelva por ella: hacia dónde va se ve al elegirla.
  static List<TramoEnCarril> deLineas(List<Recorrido> lineas) {
    final clave = PuntosDeSena.claveDeTrazados(lineas);
    if (clave != _clave) {
      _clave = clave;
      _ultimo = repartir([
        for (final r in lineas)
          unSoloTrazo([for (final (_, t) in r.trayectos) t.trazado]),
      ]);
    }
    return _ultimo;
  }

  // Los trazados cambian muy rara vez y el mapa se redibuja con cada posición.
  static String? _clave;
  static List<TramoEnCarril> _ultimo = const [];

  /// La primera de [trazados] y, de las siguientes, sólo lo que no va por una
  /// calle ya dibujada.
  static List<List<LatLng>> unSoloTrazo(List<List<LatLng>> trazados) {
    final resultado = <List<LatLng>>[];
    for (final trazado in trazados) {
      if (trazado.length < 2) continue;
      final plano = _Plano(trazado.first);
      final vistos = _Indice();
      for (final previo in resultado) {
        vistos.agregar(plano.muestrear(previo, 0));
      }
      final muestras = plano.muestrear(trazado, 1);
      final tramos = _tramos(muestras, [
        for (final m in muestras) vistos.cercanas(m).isEmpty ? 1.0 : 0.0,
      ]);
      resultado.addAll([
        for (final (desde, hasta, propio) in tramos)
          if (propio == 1)
            // Se alarga un poco para que llegue a tocar a la otra.
            subLinea(trazado, math.max(0, desde - _paso), hasta + _paso),
      ]);
    }
    return resultado;
  }

  /// El carril de cada tramo de [lineas] (de cada una, sus trazos).
  static List<TramoEnCarril> repartir(List<List<List<LatLng>>> lineas) {
    final origen = lineas
        .expand((l) => l)
        .where((t) => t.isNotEmpty)
        .firstOrNull
        ?.first;
    if (origen == null) return const [];
    final plano = _Plano(origen);
    final muestras = [
      for (final (i, trazos) in lineas.indexed)
        [for (final trazo in trazos) plano.muestrear(trazo, i)],
    ];
    final indice = _Indice();
    for (final m in muestras.expand((l) => l)) {
      indice.agregar(m);
    }

    return [
      for (final (i, trazos) in lineas.indexed)
        for (final (j, trazo) in trazos.indexed)
          for (final (desde, hasta, carril) in _tramos(muestras[i][j], [
            for (final m in muestras[i][j]) _carril(m, indice),
          ]))
            if (subLinea(trazo, desde, hasta) case final puntos
                when puntos.length > 1)
              TramoEnCarril(linea: i, puntos: puntos, carril: carril),
    ];
  }

  /// Las líneas que comparten la calle se ordenan siempre igual, y todas
  /// respecto de la misma: así cada una conserva su lado aunque unas vayan y
  /// otras vengan, o la calle dé vueltas.
  static double _carril(_Muestra m, _Indice indice) {
    final sentidos = <int, double>{m.linea: 1};
    for (final otra in indice.cercanas(m)) {
      if (otra.linea != m.linea) {
        sentidos.putIfAbsent(otra.linea, () => m.coseno(otra).sign);
      }
    }
    if (sentidos.length == 1) return 0;
    final orden = sentidos.keys.toList()..sort();
    final lugar = orden.indexOf(m.linea) - (orden.length - 1) / 2;
    return lugar * sentidos[orden.first]!;
  }

  /// Junta las muestras seguidas con el mismo valor en tramos `(desde, hasta,
  /// valor)`, en metros desde el inicio, y absorbe los demasiado cortos.
  static List<(double, double, double)> _tramos(
    List<_Muestra> muestras,
    List<double> valores,
  ) {
    if (muestras.isEmpty) return const [];
    final corridas = <({int inicio, int fin, double valor})>[];
    void sumar(int inicio, int fin, double valor) {
      if (corridas.isNotEmpty && corridas.last.valor == valor) {
        final previa = corridas.removeLast();
        corridas.add((inicio: previa.inicio, fin: fin, valor: valor));
      } else {
        corridas.add((inicio: inicio, fin: fin, valor: valor));
      }
    }

    var inicio = 0;
    final crudas = <({int inicio, int fin, double valor})>[];
    for (var i = 1; i <= muestras.length; i++) {
      if (i < muestras.length && valores[i] == valores[inicio]) continue;
      crudas.add((inicio: inicio, fin: i - 1, valor: valores[inicio]));
      inicio = i;
    }
    final minimo = (_minimo / _paso).round();
    for (final (i, c) in crudas.indexed) {
      final corta = c.fin - c.inicio + 1 < minimo;
      sumar(
        c.inicio,
        c.fin,
        !corta || crudas.length == 1
            ? c.valor
            : corridas.isNotEmpty
            ? corridas.last.valor
            : crudas[i + 1].valor,
      );
    }
    return [
      for (final (i, c) in corridas.indexed)
        (
          i == 0 ? 0 : (muestras[c.inicio - 1].s + muestras[c.inicio].s) / 2,
          i == corridas.length - 1
              ? double.infinity
              : (muestras[c.fin].s + muestras[c.fin + 1].s) / 2,
          c.valor,
        ),
    ];
  }
}

/// Un punto de un trazado: dónde está, hacia dónde va y a cuántos metros de su
/// inicio.
class _Muestra {
  const _Muestra(this.linea, this.x, this.y, this.ux, this.uy, this.s);

  final int linea;
  final double x, y, ux, uy, s;

  double coseno(_Muestra o) => ux * o.ux + uy * o.uy;

  bool mismaCalleQue(_Muestra o) {
    if (coseno(o).abs() < Carriles._paralelas) return false;
    final dx = x - o.x;
    final dy = y - o.y;
    return (dx * o.uy - dy * o.ux).abs() <= Carriles.mismaCalle &&
        (dx * o.ux + dy * o.uy).abs() <= Carriles._paso * 0.75;
  }
}

/// En metros, sobre un plano: a la escala de una ciudad el error no se nota, y
/// medir es mucho más rápido que sobre la esfera.
class _Plano {
  _Plano(LatLng origen) : _kx = _ky * math.cos(origen.latitude * math.pi / 180);

  static const double _ky = 111195;
  final double _kx;

  List<_Muestra> muestrear(List<LatLng> trazado, int linea) {
    final muestras = <_Muestra>[];
    var recorrido = 0.0;
    var proxima = 0.0;
    for (var i = 1; i < trazado.length; i++) {
      final x = trazado[i - 1].longitude * _kx;
      final y = trazado[i - 1].latitude * _ky;
      final dx = trazado[i].longitude * _kx - x;
      final dy = trazado[i].latitude * _ky - y;
      final largo = math.sqrt(dx * dx + dy * dy);
      if (largo == 0) continue;
      final ux = dx / largo;
      final uy = dy / largo;
      while (proxima <= recorrido + largo) {
        final d = proxima - recorrido;
        muestras.add(_Muestra(linea, x + ux * d, y + uy * d, ux, uy, proxima));
        proxima += Carriles._paso;
      }
      recorrido += largo;
    }
    return muestras;
  }
}

/// Las muestras por casillas del plano, para no comparar todas con todas.
class _Indice {
  static const double _casilla = 30;
  final Map<(int, int), List<_Muestra>> _casillas = {};

  static (int, int) _de(_Muestra m) =>
      ((m.x / _casilla).floor(), (m.y / _casilla).floor());

  void agregar(List<_Muestra> muestras) {
    for (final m in muestras) {
      (_casillas[_de(m)] ??= []).add(m);
    }
  }

  List<_Muestra> cercanas(_Muestra m) {
    final (cx, cy) = _de(m);
    return [
      for (var x = cx - 1; x <= cx + 1; x++)
        for (var y = cy - 1; y <= cy + 1; y++)
          for (final o in _casillas[(x, y)] ?? const <_Muestra>[])
            if (m.mismaCalleQue(o)) o,
    ];
  }
}
