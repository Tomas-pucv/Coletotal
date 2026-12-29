import 'package:material_ui/material_ui.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/models/recorrido.dart';

/// Con qué colores se dibuja una línea de colectivos.
///
/// Cada recorrido guarda en Firestore uno de los colores de
/// [kRecorridoColors], que dice **cuál** es. Con qué tono se pinta depende de
/// lo que haya debajo: esos colores son oscuros, y sobre el mapa oscuro o la
/// foto del satélite casi no se veían (contraste de 1,6 a 3,4). Aquí cada uno
/// tiene una variante para fondo claro y otra para fondo oscuro, sin cambiar lo
/// guardado.
///
/// Los tonos se eligieron midiendo: todos contrastan 4,5 o más con su contorno,
/// 3 o más con el mapa, y se distinguen entre sí también con daltonismo
/// (`test/line_colors_test.dart`).
@immutable
class LineColors {
  const LineColors._(this.color, this.casing);

  /// Los colores de la línea que guarda [guardado] (`Recorrido.colorValue`).
  factory LineColors.para(int guardado, {required bool oscuro}) {
    final casing = oscuro ? _contornoOscuro : _contornoClaro;
    final tonos = _tonos[guardado];
    if (tonos != null) {
      return LineColors._(oscuro ? tonos.$2 : tonos.$1, casing);
    }
    // Un color que no es de la paleta (de una versión anterior): el mismo,
    // aclarado u oscurecido hasta que se lea.
    final original = Color(guardado).withValues(alpha: 1);
    final hacia = oscuro ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    var color = original;
    for (var t = 0.0; t <= 1; t += 0.05) {
      color = Color.lerp(original, hacia, t)!;
      if (contraste(color, casing) >= 4.5) break;
    }
    return LineColors._(color, casing);
  }

  /// Los de [recorrido] en las tarjetas y listas de la app.
  factory LineColors.of(BuildContext context, Recorrido recorrido) =>
      LineColors.para(
        recorrido.colorValue,
        oscuro: Theme.of(context).brightness == Brightness.dark,
      );

  final Color color;

  /// El contorno que la separa del mapa. También es el color que se lee encima
  /// de ella (el texto de su insignia, sus flechas).
  final Color casing;

  Color get texto => casing;

  /// Para lo que se muestra sólo como referencia (el sentido contrario, el
  /// resto de la línea en un viaje). Opaco: con transparencia, donde se cruza
  /// consigo misma o con una calle se veían manchas.
  Color get tenue => Color.lerp(color, casing, 0.55)!;

  static const Color _contornoClaro = Color(0xFFFFFFFF);
  static const Color _contornoOscuro = Color(0xFF1B1B1F);

  /// Color guardado → (sobre claro, sobre oscuro).
  static const Map<int, (Color, Color)> _tonos = {
    0xFFB0338A: (Color(0xFF8A0E77), Color(0xFFF96096)), // magenta
    0xFF00727C: (Color(0xFF317E8D), Color(0xFF1ED6E2)), // teal
    0xFF7B3FA0: (Color(0xFF9A50D5), Color(0xFFBD7BF9)), // violeta
    0xFF5D4037: (Color(0xFFA26542), Color(0xFFEF9730)), // café
    0xFF37474F: (Color(0xFF282E3A), Color(0xFFE2F0FE)), // gris
    0xFF827717: (Color(0xFF515300), Color(0xFFDCF761)), // oliva
  };

  /// Razón de contraste entre dos colores, según WCAG (de 1 a 21).
  static double contraste(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
  }
}

/// Si lo que hay debajo de las líneas es oscuro: el mapa del tema oscuro, o la
/// foto del satélite con cualquier tema.
bool mapaOscuro(BuildContext context, MapStyle style) =>
    style == MapStyle.satellite ||
    Theme.of(context).brightness == Brightness.dark;
