import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/widgets/map/map_objects.dart';

/// Una imagen que la app dibuja y le entrega a MapLibre: el mapa es una vista
/// nativa y no puede llevar widgets adentro.
abstract interface class MapImage {
  /// Nombre de la imagen en el estilo: dos imágenes iguales comparten una.
  String get key;

  /// La imagen en PNG, a la densidad de la pantalla.
  Future<Uint8List> toPng(double devicePixelRatio);
}

/// Ícono de un marcador. La app lo dibuja una vez y se lo entrega a MapLibre
/// como imagen: el mapa es una vista nativa y no puede llevar widgets adentro.
///
/// Reproduce los marcadores que antes eran widgets de Flutter: un círculo de
/// color con borde, sombra y un ícono de Material al centro, o un ícono solo.
/// [tapTarget] agranda la imagen con borde transparente: MapLibre detecta el
/// toque sobre la imagen entera, así que el área táctil sigue midiendo lo que
/// medía el widget aunque el dibujo sea más chico.
@immutable
class MarkerIcon implements MapImage {
  const MarkerIcon.circle({
    required double this.diameter,
    required this.color,
    required Color this.borderColor,
    required this.borderWidth,
    this.glyph,
    this.glyphColor,
    this.glyphSize = 0,
    this.shadow,
    this.tapTarget = 0,
  }) : glyphShadows = const [];

  const MarkerIcon.glyph({
    required IconData this.glyph,
    required this.glyphSize,
    required this.color,
    this.glyphShadows = const [],
    this.tapTarget = 0,
  }) : diameter = null,
       borderColor = null,
       borderWidth = 0,
       glyphColor = null,
       shadow = null;

  /// Del círculo; `null` en un ícono solo.
  final double? diameter;
  final Color color;
  final Color? borderColor;
  final double borderWidth;
  final IconData? glyph;
  final Color? glyphColor;
  final double glyphSize;
  final BoxShadow? shadow;
  final List<Shadow> glyphShadows;
  final double tapTarget;

  @override
  String get key => [
    diameter ?? 'g',
    color.toARGB32(),
    borderColor?.toARGB32(),
    borderWidth,
    glyph?.codePoint,
    glyphColor?.toARGB32(),
    glyphSize,
    if (shadow case final s?) ...[
      s.color.toARGB32(),
      s.blurRadius,
      s.offset.dx,
      s.offset.dy,
    ],
    for (final s in glyphShadows) ...[s.color.toARGB32(), s.blurRadius],
    tapTarget,
  ].join('_');

  double get _contenido => diameter ?? glyphSize;

  double get _margenSombra {
    final s = shadow;
    if (s != null) {
      return s.blurRadius +
          s.spreadRadius +
          math.max(s.offset.dx.abs(), s.offset.dy.abs());
    }
    return glyphShadows.fold(0, (m, s) => math.max(m, s.blurRadius));
  }

  /// Lado de la imagen, en píxeles lógicos.
  double get extent =>
      math.max(tapTarget, _contenido + 2 * _margenSombra).ceilToDouble();

  @override
  Future<Uint8List> toPng(double devicePixelRatio) async {
    final lado = extent;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    pintar(canvas, Offset(lado / 2, lado / 2));
    final pixeles = lado * devicePixelRatio;
    return _aPng(recorder.endRecording(), pixeles, pixeles);
  }

  /// Dibuja el marcador con su centro en [centro].
  void pintar(Canvas canvas, Offset centro) {
    if (diameter case final diametro?) {
      final radio = diametro / 2;
      if (shadow case final s?) {
        canvas.drawCircle(
          centro + s.offset,
          radio + s.spreadRadius,
          Paint()
            ..color = s.color
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              Shadow.convertRadiusToSigma(s.blurRadius),
            ),
        );
      }
      canvas.drawCircle(centro, radio, Paint()..color = color);
      // Como `Border.all` sobre un círculo: el borde va por dentro.
      canvas.drawCircle(
        centro,
        radio - borderWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..color = borderColor!,
      );
    }
    if (glyph case final g?) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: String.fromCharCode(g.codePoint),
          style: TextStyle(
            fontFamily: g.fontFamily,
            package: g.fontPackage,
            fontSize: glyphSize,
            height: 1,
            color: glyphColor ?? color,
            shadows: glyphShadows,
          ),
        ),
      )..layout();
      painter.paint(
        canvas,
        centro - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    }
  }
}

/// Un colectivo visto desde arriba, con la trompa hacia arriba de la imagen:
/// MapLibre lo gira con su rumbo (ver [MapVehicle]). Va sobre un disco con un
/// anillo del color de su línea asignada (o estado en servicio); como es
/// redondo, no cambia al girar.
@immutable
class CarIcon implements MapImage {
  const CarIcon({
    required this.bodyColor,
    required this.signColor,
    required this.ringColor,
    required this.borderColor,
    this.diameter = 44,
    this.tapTarget = 0,
  });

  /// La carrocería y el letrero del techo.
  final Color bodyColor;
  final Color signColor;

  /// El anillo y el tinte del disco: identifica el color de la línea o estado.
  final Color ringColor;

  /// El fondo del disco y el filete que lo separa del mapa.
  final Color borderColor;

  /// Del disco; el auto mide lo que cabe adentro.
  final double diameter;
  final double tapTarget;

  @override
  String get key => [
    'auto',
    bodyColor.toARGB32(),
    signColor.toARGB32(),
    ringColor.toARGB32(),
    borderColor.toARGB32(),
    diameter,
    tapTarget,
  ].join('_');

  /// Lado de la imagen, en píxeles lógicos. Es cuadrada y lleva el auto al
  /// centro, para que gire sobre sí mismo.
  double get extent => math.max(tapTarget, diameter + 2).ceilToDouble();

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    final lado = extent;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    _pintar(canvas, Offset(lado / 2, lado / 2));
    final pixeles = lado * devicePixelRatio;
    return _aPng(recorder.endRecording(), pixeles, pixeles);
  }

  void _pintar(Canvas canvas, Offset c) {
    final radio = diameter / 2;
    // Las medidas del auto son las de un disco de 44 px.
    final u = diameter / 44;

    // El disco: un fondo que despega al auto de lo que haya debajo (calles,
    // la foto del satélite), teñido con el color de su línea y su anillo.
    canvas
      ..drawCircle(c, radio, Paint()..color = borderColor)
      ..drawCircle(
        c,
        radio - 1.2,
        Paint()..color = Color.lerp(borderColor, ringColor, 0.22)!,
      )
      ..drawCircle(
        c,
        radio - 1.2 - 1.5 * u,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * u
          ..color = ringColor,
      );

    final ancho = 17 * u;
    final largo = 34 * u;
    final frente = c.dy - largo / 2;
    final cola = c.dy + largo / 2;
    final izquierda = c.dx - ancho / 2;
    final derecha = c.dx + ancho / 2;
    RRect caja(
      double left,
      double top,
      double right,
      double bottom,
      double radio,
    ) => RRect.fromRectAndRadius(
      Rect.fromLTRB(left, top, right, bottom),
      Radius.circular(radio),
    );

    // La carrocería: más redonda en la trompa que en la cola.
    final cuerpo = RRect.fromRectAndCorners(
      Rect.fromLTRB(izquierda, frente, derecha, cola),
      topLeft: Radius.elliptical(6.5 * u, 8 * u),
      topRight: Radius.elliptical(6.5 * u, 8 * u),
      bottomLeft: Radius.elliptical(5.5 * u, 5 * u),
      bottomRight: Radius.elliptical(5.5 * u, 5 * u),
    );
    // Los espejos, a la altura del parabrisas.
    final espejos = [
      caja(
        izquierda - 1.7 * u,
        frente + 9.4 * u,
        izquierda + u,
        frente + 11.8 * u,
        u,
      ),
      caja(
        derecha - u,
        frente + 9.4 * u,
        derecha + 1.7 * u,
        frente + 11.8 * u,
        u,
      ),
    ];
    // Un filete claro alrededor de todo, para que el auto negro se lea sobre
    // el mapa oscuro y sobre su propio disco.
    final filete = Paint()..color = const Color(0xFFFFFFFF);
    final carroceria = Paint()..color = bodyColor;
    canvas.drawRRect(
      cuerpo.inflate(0.6),
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.8 * u),
    );
    for (final espejo in espejos) {
      canvas.drawRRect(espejo.inflate(1), filete);
    }
    canvas.drawRRect(cuerpo.inflate(1), filete);
    for (final espejo in espejos) {
      canvas.drawRRect(espejo, carroceria);
    }
    canvas.drawRRect(cuerpo, carroceria);

    // Los vidrios: una cabina más clara y, encima, el techo; lo que asoma por
    // delante es el parabrisas y por detrás, la luneta, más angosta.
    canvas
      ..drawRRect(
        caja(
          izquierda + 1.7 * u,
          frente + 8.4 * u,
          derecha - 1.7 * u,
          cola - 5.4 * u,
          3.2 * u,
        ),
        Paint()..color = Color.lerp(bodyColor, const Color(0xFFC4D4E3), 0.5)!,
      )
      ..drawRRect(
        caja(
          izquierda + 2.9 * u,
          frente + 14.2 * u,
          derecha - 2.9 * u,
          cola - 9 * u,
          2.2 * u,
        ),
        Paint()..color = Color.lerp(bodyColor, const Color(0xFFFFFFFF), 0.07)!,
      );

    // El letrero del techo, atravesado: lo que distingue a un colectivo.
    final letrero = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + 1.4 * u),
        width: 9.4 * u,
        height: 3.8 * u,
      ),
      Radius.circular(1.2 * u),
    );
    canvas
      ..drawRRect(letrero, Paint()..color = signColor)
      ..drawRRect(
        letrero.deflate(0.3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x99000000),
      );

    // Faros adelante y luces rojas atrás: dicen para dónde va aunque el auto
    // se vea chico.
    final faros = Paint()..color = const Color(0xFFFFF1B8);
    final luces = Paint()..color = const Color(0xFFE5484D);
    for (final lado in const [-1.0, 1.0]) {
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(c.dx + lado * 5 * u, frente + 2.3 * u),
              width: 3.6 * u,
              height: 1.8 * u,
            ),
            Radius.circular(0.9 * u),
          ),
          faros,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(c.dx + lado * 5.2 * u, cola - 1.7 * u),
              width: 3.2 * u,
              height: 1.5 * u,
            ),
            Radius.circular(0.7 * u),
          ),
          luces,
        );
    }
  }
}

/// Un marcador de [MarkerIcon.circle] con una etiqueta chica debajo (el nombre
/// de un terminal: "Alto el Yugo"). El círculo sigue en el centro de la
/// imagen, que es el punto del mapa: la etiqueta no lo corre.
@immutable
class TaggedIcon implements MapImage {
  const TaggedIcon({
    required this.base,
    required this.tag,
    required this.tagColor,
    required this.tagTextColor,
  });

  final MarkerIcon base;
  final String tag;
  final Color tagColor;
  final Color tagTextColor;

  static const double _altoEtiqueta = 16;
  static const double _separacion = 2;

  @override
  String get key => [
    base.key,
    'etiqueta',
    tag,
    tagColor.toARGB32(),
    tagTextColor.toARGB32(),
  ].join('_');

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    final texto = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: tag,
        style: TextStyle(
          fontSize: 11,
          height: 1,
          fontWeight: FontWeight.w800,
          color: tagTextColor,
        ),
      ),
    )..layout();
    final anchoEtiqueta = texto.width + 10;
    final radio = (base.diameter ?? base.glyphSize) / 2;
    // Simétrica en alto: el círculo queda en el centro.
    final abajo = radio + _separacion + _altoEtiqueta + 2;
    final alto = 2 * math.max(abajo, base.extent / 2);
    final ancho = math.max(base.extent, anchoEtiqueta + 4);
    final centro = Offset(ancho / 2, alto / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    base.pintar(canvas, centro);
    final caja = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: centro.translate(0, radio + _separacion + _altoEtiqueta / 2),
        width: anchoEtiqueta,
        height: _altoEtiqueta,
      ),
      const Radius.circular(_altoEtiqueta / 2),
    );
    canvas
      ..drawRRect(caja, Paint()..color = tagColor)
      ..drawRRect(
        caja.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFFFFFFF),
      );
    texto
      ..paint(canvas, caja.center - Offset(texto.width / 2, texto.height / 2))
      ..dispose();
    return _aPng(
      recorder.endRecording(),
      ancho * devicePixelRatio,
      alto * devicePixelRatio,
    );
  }
}

/// Un punto de seña: una píldora del color de la línea con su [label] en
/// negrita y [detail] más chico ("10 T · Hacia el centro"), y abajo una punta
/// que termina en un punto, justo en el centro de la imagen: ahí, en el
/// mapa, se le hace la seña al colectivo.
@immutable
class HailBadge implements MapImage {
  const HailBadge({
    required this.label,
    required this.detail,
    required this.colors,
  });

  final String label;
  final String detail;
  final LineColors colors;

  static const double _alto = 26;
  static const double _punta = 7;
  static const double _sombra = 3;

  @override
  String get key => [
    'sena',
    label,
    detail,
    colors.color.toARGB32(),
    colors.casing.toARGB32(),
  ].join('_');

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    TextPainter pintor(String texto, double tamano, FontWeight peso) =>
        TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: texto,
            style: TextStyle(
              fontSize: tamano,
              height: 1,
              fontWeight: peso,
              color: colors.texto,
            ),
          ),
        )..layout();
    final rotulo = pintor(label, 14, FontWeight.w800);
    final detalle = detail.isEmpty ? null : pintor(detail, 12, FontWeight.w600);
    final anchoPildora =
        10 + rotulo.width + (detalle == null ? 0 : 6 + detalle.width) + 10;
    // La píldora y la punta van en la mitad de arriba; la de abajo, vacía,
    // deja la punta en el centro.
    final mitad = _sombra + _alto + _punta;
    final ancho = anchoPildora + 2 * _sombra;
    final alto = 2 * mitad;
    final centro = Offset(ancho / 2, mitad);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    final caja = RRect.fromRectAndRadius(
      Rect.fromLTWH(_sombra, _sombra, anchoPildora, _alto),
      const Radius.circular(_alto / 2),
    );
    final punta = ui.Path()
      ..moveTo(centro.dx - 6, _sombra + _alto - 1)
      ..lineTo(centro.dx + 6, _sombra + _alto - 1)
      ..lineTo(centro.dx, centro.dy - 3)
      ..close();
    final sombra = Paint()
      ..color = const Color(0x59000000)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        Shadow.convertRadiusToSigma(_sombra - 1),
      );
    final relleno = Paint()..color = colors.color;
    canvas
      ..drawRRect(caja.shift(const Offset(0, 1)), sombra)
      ..drawRRect(caja, relleno)
      ..drawPath(punta, relleno)
      ..drawRRect(
        caja.deflate(0.75),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colors.casing,
      )
      ..drawCircle(centro, 4.5, Paint()..color = colors.casing)
      ..drawCircle(centro, 3, relleno);
    var x = _sombra + 10;
    final medio = _sombra + _alto / 2;
    rotulo.paint(canvas, Offset(x, medio - rotulo.height / 2));
    x += rotulo.width + 6;
    detalle?.paint(canvas, Offset(x, medio - detalle.height / 2));
    rotulo.dispose();
    detalle?.dispose();
    return _aPng(
      recorder.endRecording(),
      ancho * devicePixelRatio,
      alto * devicePixelRatio,
    );
  }
}

/// Pasa a PNG un dibujo de [ancho] por [alto] píxeles físicos.
Future<Uint8List> _aPng(ui.Picture picture, double ancho, double alto) async {
  final image = await picture.toImage(ancho.ceil(), alto.ceil());
  picture.dispose();
  try {
    final datos = await image.toByteData(format: ui.ImageByteFormat.png);
    return datos!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Insignia de una línea de colectivos: su rótulo corto sobre su color. Se
/// repite a lo largo del trazado, como el escudo de una carretera.
@immutable
class LineBadge implements MapImage {
  const LineBadge({
    required this.text,
    required this.color,
    required this.textColor,
    required this.borderColor,
  });

  final String text;
  final Color color;
  final Color textColor;
  final Color borderColor;

  static const double _alto = 22;
  static const double _relleno = 6;
  static const double _borde = 1.5;
  static const double _sombra = 3;

  @override
  String get key => [
    'insignia',
    text,
    color.toARGB32(),
    textColor.toARGB32(),
    borderColor.toARGB32(),
  ].join('_');

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    final texto = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 13,
          height: 1,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    )..layout();
    final ancho = math.max(_alto, texto.width + 2 * _relleno);
    final caja = RRect.fromRectAndRadius(
      Rect.fromLTWH(_sombra, _sombra, ancho, _alto),
      const Radius.circular(6),
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    canvas
      ..drawRRect(
        caja.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x59000000)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            Shadow.convertRadiusToSigma(_sombra - 1),
          ),
      )
      ..drawRRect(caja, Paint()..color = color)
      ..drawRRect(
        caja.deflate(_borde / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _borde
          ..color = borderColor,
      );
    texto
      ..paint(canvas, caja.center - Offset(texto.width / 2, texto.height / 2))
      ..dispose();
    return _aPng(
      recorder.endRecording(),
      (ancho + 2 * _sombra) * devicePixelRatio,
      (_alto + 2 * _sombra) * devicePixelRatio,
    );
  }
}

/// El ícono de una línea en el mapa sin nada elegido: una píldora de su color
/// con su nombre ("10 T"). Más grande que una [LineBadge], porque es un botón:
/// el borde transparente completa los 48 px que necesita el dedo.
@immutable
class LineIcon implements MapImage {
  const LineIcon({required this.text, required this.colors});

  final String text;
  final LineColors colors;

  static const double _alto = 30;
  static const double _sombra = 4;
  static const double _toque = 48;
  static const double _glifo = 17;

  @override
  String get key => [
    'icono_linea',
    text,
    colors.color.toARGB32(),
    colors.casing.toARGB32(),
  ].join('_');

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    TextPainter pintor(String texto, TextStyle estilo) => TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: texto,
        style: estilo.copyWith(height: 1, color: colors.texto),
      ),
    )..layout();
    const icono = Icons.route;
    final glifo = pintor(
      String.fromCharCode(icono.codePoint),
      TextStyle(
        fontFamily: icono.fontFamily,
        package: icono.fontPackage,
        fontSize: _glifo,
      ),
    );
    final rotulo = pintor(
      text,
      const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    );
    final anchoPildora = 9 + glifo.width + 5 + rotulo.width + 11;
    final ancho = math.max(_toque, anchoPildora + 2 * _sombra);
    final centro = Offset(ancho / 2, _toque / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    final caja = RRect.fromRectAndRadius(
      Rect.fromCenter(center: centro, width: anchoPildora, height: _alto),
      const Radius.circular(_alto / 2),
    );
    canvas
      ..drawRRect(
        caja.shift(const Offset(0, 1.5)),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            Shadow.convertRadiusToSigma(_sombra - 1),
          ),
      )
      ..drawRRect(caja, Paint()..color = colors.casing)
      ..drawRRect(caja.deflate(2), Paint()..color = colors.color);
    glifo
      ..paint(canvas, Offset(caja.left + 9, centro.dy - glifo.height / 2))
      ..dispose();
    rotulo
      ..paint(
        canvas,
        Offset(caja.right - 11 - rotulo.width, centro.dy - rotulo.height / 2),
      )
      ..dispose();
    return _aPng(
      recorder.endRecording(),
      ancho * devicePixelRatio,
      _toque * devicePixelRatio,
    );
  }
}

/// Flecha que muestra hacia dónde va una línea. Apunta a la derecha, que en
/// una imagen colocada sobre una línea es hacia adelante: MapLibre la gira con
/// cada tramo. Es un galón del [color] que se lee sobre la línea, con un borde
/// del color de ella ([halo]): sobresale un poco, porque metida dentro de la
/// línea no se distinguía.
@immutable
class LineArrow implements MapImage {
  const LineArrow({required this.color, required this.halo});

  /// La de [line]: del color de su contorno, bordeada del suyo.
  LineArrow.de(MapLine line) : color = line.borderColor, halo = line.color;

  final Color color;
  final Color halo;

  static const double _lado = 20;

  @override
  String get key => 'flecha_${color.toARGB32()}_${halo.toARGB32()}';

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);
    final galon = ui.Path()
      ..moveTo(7, 5)
      ..lineTo(12.5, 10)
      ..lineTo(7, 15);
    Paint trazo(Color color, double ancho) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ancho
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas
      ..drawPath(galon, trazo(halo, 6.5))
      ..drawPath(galon, trazo(color, 3));
    final pixeles = _lado * devicePixelRatio;
    return _aPng(recorder.endRecording(), pixeles, pixeles);
  }
}
