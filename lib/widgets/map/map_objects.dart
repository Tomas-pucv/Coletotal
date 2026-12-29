import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/widgets/map/map_images.dart';

/// Un marcador. El orden de la lista es el orden de dibujo: los últimos van
/// encima.
@immutable
class MapMarker {
  const MapMarker({
    required this.id,
    required this.point,
    required this.icon,
    this.opacity = 1,
    this.collides = false,
    this.onTap,
    this.semanticLabel,
  });

  final String id;
  final LatLng point;
  final MapImage icon;
  final double opacity;

  /// Si otro marcador con [collides] ya ocupa su lugar, MapLibre lo esconde
  /// hasta que haya espacio (al acercar el mapa). Los que no, se ven siempre,
  /// encima de éstos.
  final bool collides;
  final VoidCallback? onTap;

  /// Lo que lee el lector de pantalla (ver `_AppMapState._semanticas`).
  final String? semanticLabel;
}

/// Un colectivo en el mapa: un auto ([CarSprite]) que apunta hacia donde va
/// y, cuando llega una posición nueva, se desliza hasta ella en vez de
/// saltar. Los vehículos van encima de los marcadores.
@immutable
class MapVehicle {
  const MapVehicle({
    required this.id,
    required this.point,
    required this.icon,
    this.heading = 0,
    this.tag,
    this.opacity = 1,
    this.onTap,
    this.semanticLabel,
  });

  final String id;
  final LatLng point;

  /// El disco bajo el auto; su tamaño es también el del auto.
  final CarDisc icon;

  /// Hacia dónde apunta, en grados desde el norte (en sentido horario).
  final double heading;

  /// Etiqueta debajo del auto (su línea: "10 T"). No gira con él.
  final LineBadge? tag;
  final double opacity;
  final VoidCallback? onTap;

  /// Lo que lee el lector de pantalla (ver `_AppMapState._semanticas`).
  final String? semanticLabel;
}

/// Una línea con borde (el trazado de un recorrido, la ruta a pie).
@immutable
class MapLine {
  const MapLine({
    required this.points,
    required this.color,
    required this.width,
    this.borderColor = const Color(0x00000000),
    this.borderWidth = 0,
    this.dotted = false,
    this.lane = 0,
    this.shadow = false,
    this.badge,
    this.badgeOpacity = 1,
    this.arrows = false,
    this.onTap,
  });

  /// El carril propio de cada sentido, cuando se ven los dos: medio ancho a la
  /// derecha del eje de la calle, como un auto por su pista.
  static const double ownLane = 0.5;

  /// Ancho y borde de una línea que va por su carril ([ownLane]).
  static const double laneWidth = 6;
  static const double laneBorder = 1;

  /// Cuánto se corre [ownLane] del eje de su calle: la mitad de lo que mide con
  /// sus bordes. Sus flechas se corren lo mismo.
  static const double laneOffset = laneWidth / 2 + laneBorder;

  final List<LatLng> points;
  final Color color;

  /// En el zoom de calle (z15). Más lejos el mapa la dibuja más angosta y más
  /// cerca más ancha, con su borde, para que siempre ocupe parecido de la
  /// calle por la que va.
  final double width;
  final Color borderColor;

  /// Cuánto sobresale el borde a cada lado, como en flutter_map.
  final double borderWidth;

  /// Punteada: para lo que se recorre a pie, distinto de la línea continua
  /// de los colectivos. Cada punto es un círculo de [width] con su borde.
  final bool dotted;

  /// Cuánto se corre del eje de la calle hacia la derecha de su sentido (el
  /// orden de [points]), en anchos de esta línea con sus bordes. Así las que
  /// comparten la calle quedan lado a lado en vez de taparse. Negativo es a la
  /// izquierda.
  final double lane;

  /// Con una sombra suave debajo, que la despega del mapa.
  final bool shadow;

  /// Insignia repetida a lo largo de la línea, por encima de los nombres de
  /// calles. Si dos se topan, MapLibre muestra sólo una.
  final LineBadge? badge;
  final double badgeOpacity;

  /// Flechas chicas a lo largo de la línea, en el orden de [points]: hacia
  /// dónde va el colectivo. Quietas: sólo en la línea elegida, no en todas, al
  /// centro de la calle o en [ownLane].
  final bool arrows;

  /// Al tocar la línea o su insignia.
  final VoidCallback? onTap;

  /// El punto con que se dibuja una línea [dotted].
  MarkerIcon get dotIcon => MarkerIcon.circle(
    diameter: width + 2 * borderWidth,
    color: color,
    borderColor: borderColor,
    borderWidth: borderWidth,
  );
}

/// Un círculo medido en metros (el halo de precisión del GPS).
@immutable
class MapCircle {
  const MapCircle({
    required this.center,
    required this.radiusMeters,
    required this.color,
    required this.borderColor,
    required this.borderWidth,
  });

  final LatLng center;
  final double radiusMeters;
  final Color color;
  final Color borderColor;
  final double borderWidth;
}

/// El pulso tipo radar del punto de seña o subida seleccionado.
@immutable
class MapPulse {
  const MapPulse({
    required this.point,
    required this.color,
    required this.fromRadius,
    required this.toRadius,
  });

  final LatLng point;
  final Color color;
  final double fromRadius;
  final double toRadius;
}

/// Cómo sigue la cámara a la flecha de navegación ([MapNavigation]).
enum MapFollow {
  /// La cámara queda donde el usuario la deje.
  none,

  /// Sigue la posición, plana y con el norte arriba.
  position,

  /// Navegación, como en Google Maps: sigue la posición y el rumbo, inclinada,
  /// con la flecha en la parte de abajo de la pantalla.
  navigation,
}

/// Un arreglo del GPS para la flecha de navegación.
@immutable
class MapUserFix {
  const MapUserFix({
    required this.point,
    required this.time,
    this.heading,
    this.speed,
    this.accuracy,
  });

  final LatLng point;
  final DateTime time;

  /// Hacia dónde apunta la flecha, en grados desde el norte.
  final double? heading;

  /// En m/s.
  final double? speed;

  /// En metros.
  final double? accuracy;

  @override
  bool operator ==(Object other) =>
      other is MapUserFix &&
      other.point == point &&
      other.time == time &&
      other.heading == heading &&
      other.speed == speed &&
      other.accuracy == accuracy;

  @override
  int get hashCode => Object.hash(point, time, heading, speed, accuracy);
}

/// La flecha de navegación del chofer y la cámara que la sigue.
///
/// La flecha es la de MapLibre (su "location component"), alimentada con las
/// posiciones de la app en vez de con su propio GPS: MapLibre la desliza entre
/// un arreglo y otro, y su cámara la sigue sin saltos.
@immutable
class MapNavigation {
  const MapNavigation({
    this.fix,
    this.follow = MapFollow.none,
    this.zoom = 16,
    this.tilt = 50,
    this.insets = EdgeInsets.zero,
  });

  /// La última posición; `null` mientras no hay ninguna (no se dibuja flecha).
  final MapUserFix? fix;
  final MapFollow follow;

  /// Zoom mientras sigue a la flecha.
  final double zoom;

  /// Inclinación en [MapFollow.navigation], en grados (hasta 60).
  final double tilt;

  /// Margen de la cámara en [MapFollow.navigation]: con margen arriba, la
  /// flecha queda más abajo en la pantalla y se ve más camino por delante.
  final EdgeInsets insets;
}
