import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/carriles.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/app_map.dart';

/// Las líneas de mapa que dibujan [recorrido]: la elegida en el mapa del
/// pasajero, la del chofer, la de la consola de flota y la del editor.
///
/// [oscuro] es si lo que hay debajo lo es (ver `mapaOscuro`): cambia el tono de
/// la línea y su contorno.
///
/// Sin [sentido] van los dos, cada uno por su carril: corridos a la derecha de
/// su marcha, como los autos, quedan lado a lado donde comparten la calle y
/// cada uno por la suya donde no. Con [destacado], ése va a todo color y el
/// otro en un tono claro: es el sentido en que el pasajero eligió tomarlo.
///
/// Con [sentido], sólo ése, al centro de la calle (es el que lleva al destino
/// del pasajero). Si además viene [tramo] —de qué metro a qué metro de la
/// línea se viaja—, ese trozo va a todo color y el resto del sentido, claro.
///
/// Con [badge], una de las líneas lleva la insignia de la línea (con su
/// variante si tiene cartola, p. ej. "10 T"); con [arrows], flechas quietas
/// hacia donde va. [onTap] es para tocar la línea o su insignia.
List<MapLine> recorridoLines(
  Recorrido recorrido, {
  required bool oscuro,
  Sentido? sentido,
  Sentido? destacado,
  ({double desde, double hasta})? tramo,
  bool badge = false,
  bool arrows = false,
  VoidCallback? onTap,
}) {
  final colores = LineColors.para(recorrido.colorValue, oscuro: oscuro);
  final insignia = badge ? insigniaDeLinea(recorrido, colores) : null;

  // Sola por su calle: ancha, con su contorno y su sombra.
  MapLine entera(List<LatLng> puntos) => MapLine(
    points: puntos,
    color: colores.color,
    width: 7,
    borderColor: colores.casing,
    borderWidth: 1.5,
    shadow: true,
    badge: insignia,
    arrows: arrows,
    onTap: onTap,
  );

  if (sentido != null) {
    final t = recorrido.trayecto(sentido);
    if (t == null || !t.dibujable) return const [];
    final viaje = tramo == null
        ? const <LatLng>[]
        : subLinea(t.trazado, tramo.desde, tramo.hasta);
    if (viaje.isEmpty) return [entera(t.trazado)];
    return [
      // Por dónde sigue la línea antes y después del viaje: referencia.
      MapLine(
        points: t.trazado,
        color: colores.tenue,
        width: 4,
        borderColor: colores.casing,
        borderWidth: 1,
        onTap: onTap,
      ),
      entera(viaje),
    ];
  }

  final sentidos = recorrido.trayectos.toList(growable: false);
  if (sentidos.length < 2) {
    return [for (final (_, t) in sentidos) entera(t.trazado)];
  }

  bool fuerte(Sentido s) => destacado == null || destacado == s;
  // La insignia, en una sola de las dos: la destacada o, sin destacada, la
  // ida. En las dos se repetiría el doble a lo largo de la misma calle.
  final conInsignia = destacado ?? Sentido.ida;
  MapLine carril(Sentido s, Trayecto t) => MapLine(
    points: t.trazado,
    color: fuerte(s) ? colores.color : colores.tenue,
    width: MapLine.laneWidth,
    borderColor: colores.casing,
    borderWidth: MapLine.laneBorder,
    lane: MapLine.ownLane,
    shadow: fuerte(s),
    badge: s == conInsignia ? insignia : null,
    arrows: arrows && fuerte(s),
    onTap: onTap,
  );
  return [
    // La tenue primero y, entre iguales, el regreso: en un cruce la que
    // importa queda encima.
    for (final (s, t) in sentidos.reversed)
      if (!fuerte(s)) carril(s, t),
    for (final (s, t) in sentidos.reversed)
      if (fuerte(s)) carril(s, t),
  ];
}

/// Todas las [recorridos] a la vez, para "Ver todas las líneas": un trazo
/// delgado por línea, lado a lado donde comparten la calle (ver [Carriles]),
/// sin flechas ni sombras. Es para comparar por dónde pasa cada una; el
/// detalle se ve al tocarla.
List<MapLine> todasLasLineas(
  List<Recorrido> recorridos, {
  required bool oscuro,
  required void Function(Recorrido) onTap,
}) {
  final tramos = Carriles.deLineas(recorridos);
  return [
    for (final tramo in tramos)
      if (recorridos[tramo.linea] case final r)
        if (LineColors.para(r.colorValue, oscuro: oscuro) case final colores)
          MapLine(
            points: tramo.puntos,
            color: colores.color,
            width: 4,
            borderColor: colores.casing,
            borderWidth: 1,
            lane: tramo.carril,
            // En un tramo corto no cabe sin tapar a los de al lado.
            badge: polylineLength(tramo.puntos) < 600
                ? null
                : insigniaDeLinea(r, colores),
            onTap: () => onTap(r),
          ),
  ];
}

/// La insignia de [recorrido] sobre su propia línea ("10 T").
LineBadge insigniaDeLinea(Recorrido recorrido, LineColors colores) => LineBadge(
  text: PuntosDeSena.etiqueta(recorrido),
  color: colores.color,
  textColor: colores.texto,
  borderColor: colores.casing,
);

/// Un ícono por línea, donde va más sola: con el mapa sin nada elegido dicen
/// qué líneas hay y por dónde andan, sin dibujar los recorridos. Tocarlo la
/// elige.
List<MapMarker> iconosDeLineas(
  List<Recorrido> recorridos, {
  required bool oscuro,
  required String Function(Recorrido) semanticLabel,
  required void Function(Recorrido) onTap,
}) {
  final lugares = PuntosDeSena.lugaresDeIconos(recorridos);
  return [
    for (final r in recorridos)
      if (lugares[r.id] case final lugar?)
        MapMarker(
          id: 'linea_${r.id}',
          point: lugar,
          icon: LineIcon(
            text: PuntosDeSena.etiqueta(r),
            colors: LineColors.para(r.colorValue, oscuro: oscuro),
          ),
          semanticLabel: semanticLabel(r),
          onTap: () => onTap(r),
        ),
  ];
}
