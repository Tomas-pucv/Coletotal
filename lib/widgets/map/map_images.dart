import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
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

/// Lo que va en el suelo bajo un colectivo: un disco con un anillo del color de
/// su línea (o el de "en servicio"). El auto es otra imagen, [CarSprite].
@immutable
class CarDisc implements MapImage {
  const CarDisc({
    required this.ringColor,
    required this.borderColor,
    this.diameter = baseDiameter,
    this.tapTarget = 0,
  });

  /// Con este diámetro el auto va a su tamaño ([CarSprite.size]).
  static const double baseDiameter = 44;

  /// El anillo y el tinte del disco: identifica el color de la línea o estado.
  final Color ringColor;

  /// El fondo del disco y el filete que lo separa del mapa.
  final Color borderColor;

  final double diameter;
  final double tapTarget;

  /// Cuánto se agranda el auto para calzar con su disco.
  double get scale => diameter / baseDiameter;

  @override
  String get key => [
    'disco',
    ringColor.toARGB32(),
    borderColor.toARGB32(),
    diameter,
    tapTarget,
  ].join('_');

  /// Lado de la imagen, en píxeles lógicos.
  double get extent => math.max(tapTarget, diameter + 2).ceilToDouble();

  @override
  Future<Uint8List> toPng(double devicePixelRatio) {
    final lado = extent;
    final c = Offset(lado / 2, lado / 2);
    final radio = diameter / 2;
    final anillo = 3 * scale;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(devicePixelRatio)
      ..drawCircle(c, radio, Paint()..color = borderColor)
      ..drawCircle(
        c,
        radio - 1.2,
        Paint()..color = Color.lerp(borderColor, ringColor, 0.22)!,
      )
      ..drawCircle(
        c,
        radio - 1.2 - anillo / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = anillo
          ..color = ringColor,
      );
    final pixeles = lado * devicePixelRatio;
    return _aPng(recorder.endRecording(), pixeles, pixeles);
  }
}

/// El colectivo —un sedán negro con el letrero amarillo en el techo— visto
/// desde una de sus [directions] direcciones.
///
/// Los cuadros salen de una sola imagen, que genera
/// `scripts/sprite_colectivo/generar.dart`. Son los mismos para toda la flota:
/// lo que cambia de un colectivo a otro es su disco ([CarDisc]).
@immutable
class CarSprite implements MapImage {
  const CarSprite(this.frame) : assert(frame >= 0 && frame < directions);

  /// El cuadro que muestra a un auto con rumbo [heading] en un mapa girado
  /// [bearing] e inclinado [tilt], todo en grados.
  ///
  /// Se elige por la dirección en que se ve su calle en la pantalla: con el
  /// mapa inclinado el suelo se aplasta, y una calle en diagonal se ve más
  /// acostada de lo que es.
  factory CarSprite.para({
    required double heading,
    double bearing = 0,
    double tilt = 0,
  }) {
    final enElSuelo = (heading - bearing) * math.pi / 180;
    final enPantalla = math.atan2(
      math.sin(enElSuelo),
      math.cos(enElSuelo) * math.cos(tilt * math.pi / 180),
    );
    if (!enPantalla.isFinite) return const CarSprite(0);
    return CarSprite(
      (enPantalla / (2 * math.pi) * directions).round() % directions,
    );
  }

  static const String asset = 'assets/map/colectivo.png';
  static const int directions = 24;
  static const int _columnas = 6;

  /// Lado del cuadro en el mapa, en píxeles lógicos. El auto ocupa la mayor
  /// parte; el resto es su sombra.
  static const double size = 56;

  static List<CarSprite> get all => [
    for (var i = 0; i < directions; i++) CarSprite(i),
  ];

  /// Desde el cuadro 0, que mira hacia arriba, en sentido horario.
  final int frame;

  @override
  String get key => 'auto_$frame';

  static Future<ui.Image>? _hoja;

  static Future<ui.Image> _cargarHoja() async {
    final datos = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(datos.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  @override
  Future<Uint8List> toPng(double devicePixelRatio) async {
    final ui.Image hoja;
    try {
      hoja = await (_hoja ??= _cargarHoja());
    } catch (_) {
      // Que el próximo intento la vuelva a leer.
      _hoja = null;
      rethrow;
    }
    final lado = hoja.width / _columnas;
    final pixeles = size * devicePixelRatio;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      hoja,
      Rect.fromLTWH(
        (frame % _columnas) * lado,
        (frame ~/ _columnas) * lado,
        lado,
        lado,
      ),
      Rect.fromLTWH(0, 0, pixeles, pixeles),
      Paint()..filterQuality = FilterQuality.medium,
    );
    return _aPng(recorder.endRecording(), pixeles, pixeles);
  }

  @override
  bool operator ==(Object other) => other is CarSprite && other.frame == frame;

  @override
  int get hashCode => frame.hashCode;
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
