import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/theme/app_colors.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/utils/patente.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/app_map.dart';
import 'package:taxi1/widgets/recorrido_lines.dart';

/// Hasta qué distancia de su línea un colectivo que todavía no se movió se
/// dibuja apuntando como ella. Más lejos no la está recorriendo.
const double kRadioRumboDeLinea = 60;

/// Los colectivos a dibujar, estén donde estén: el pasajero decide mirando el
/// mapa, y un límite de distancia hacía creer que no había servicio.
///
/// Con [recorridoId], sólo los de esa línea, más [incluirUid]: el que el
/// pasajero tocó no desaparece si su chofer cambia de recorrido.
List<ColectivoActivo> colectivosVisibles(
  List<ColectivoActivo> todos, {
  String? recorridoId,
  String? incluirUid,
}) => todos
    .where(
      (c) =>
          // (0, 0) es un teléfono que todavía no tiene posición.
          !(c.latitud == 0 && c.longitud == 0) &&
          (recorridoId == null ||
              c.recorridoId == recorridoId ||
              c.uid == incluirUid),
    )
    .toList(growable: false);

/// La línea que cubre [colectivo], o `null` si el chofer no eligió ninguna o
/// ya no existe.
Recorrido? lineaDeColectivo(ColectivoActivo colectivo) {
  final id = colectivo.recorridoId;
  return id == null ? null : RecorridosService.instance.byId(id);
}

/// Hacia dónde apunta [colectivo] en el mapa, en grados desde el norte.
///
/// Su rumbo, si ya se movió ([ColectivoActivo.rumbo]). Si no —recién apareció,
/// o espera en la garita—, el de su línea en ese lugar, por el sentido que le
/// pase más cerca: es hacia donde va a salir. Sin línea, al norte.
double rumboDeColectivo(ColectivoActivo colectivo) {
  if (colectivo.rumbo case final rumbo?) return rumbo;
  final id = colectivo.recorridoId;
  final linea = id == null ? null : RecorridosService.instance.byId(id);
  if (linea == null) return 0;
  final aqui = LatLng(colectivo.latitud, colectivo.longitud);
  PuntoEnLinea? mejor;
  for (final (_, trayecto) in linea.trayectos) {
    final cerca = nearestOnPolyline(trayecto.trazado, aqui);
    if (cerca != null &&
        cerca.metros <= kRadioRumboDeLinea &&
        (mejor == null || cerca.metros < mejor.metros)) {
      mejor = cerca;
    }
  }
  return mejor?.rumbo ?? 0;
}

/// El disco bajo el auto es blanco en cualquier tema: el auto es negro. Por eso
/// su anillo lleva siempre el tono de la línea para fondo claro.
const Color _discoDelAuto = Color(0xFFFFFFFF);

/// Un colectivo en servicio, para el mapa del pasajero, el del chofer y la
/// consola de flota: un auto negro con su letrero amarillo, visto desde
/// arriba, que apunta hacia donde va.
///
/// Con [linea], el anillo que lo rodea es del color de su línea —el mismo de
/// su recorrido en el mapa— y una etiqueta debajo dice cuál es ("10 T"). Sin
/// línea, el anillo es el verde de "en servicio". [oscuro] es si el mapa lo es
/// (ver `mapaOscuro`), para el tono de la etiqueta. [selected] es la unidad
/// elegida en la consola de flota: se dibuja más grande.
///
/// Con [conPatente], la etiqueta dice también quién es ("10 T · BBCC·12"): es
/// para los choferes, que se reconocen entre ellos por la patente.
MapVehicle colectivoMarker(
  ColectivoActivo colectivo, {
  required bool isMe,
  required bool offline,
  required Color primary,
  required AppLocalizations l10n,
  required bool oscuro,
  Recorrido? linea,
  bool selected = false,
  bool conPatente = false,
  VoidCallback? onTap,
}) {
  return MapVehicle(
    id: 'colectivo_${colectivo.uid}',
    point: LatLng(colectivo.latitud, colectivo.longitud),
    heading: rumboDeColectivo(colectivo),
    icon: CarIcon(
      bodyColor: kColeTotalInk,
      signColor: kColeTotalYellow,
      ringColor: isMe
          ? primary
          // El verde del tema claro: es el que se lee sobre el disco blanco.
          : linea == null
          ? AppStatusColors.light.disponible
          : LineColors.para(linea.colorValue, oscuro: false).color,
      borderColor: _discoDelAuto,
      diameter: isMe || selected ? 52 : 44,
      tapTarget: AppSpacing.minTapTarget,
    ),
    tag: _etiqueta(colectivo, linea, oscuro: oscuro, conPatente: conPatente),
    // Sin señal se atenúa en vez de desaparecer: la unidad existe, pero su
    // posición puede estar desfasada (túnel, cerro sin cobertura).
    opacity: offline ? 0.45 : 1,
    semanticLabel: l10n.colectivoSemanticLabel(
      formatPatente(colectivo.idVehiculo),
      offline
          ? l10n.colectivoNoSignal
          : (colectivo.recorridoNombre ?? l10n.turnoOn),
    ),
    onTap: onTap,
  );
}

LineBadge? _etiqueta(
  ColectivoActivo colectivo,
  Recorrido? linea, {
  required bool oscuro,
  required bool conPatente,
}) {
  final patente = conPatente ? formatPatente(colectivo.idVehiculo) : '';
  if (linea == null) {
    if (patente.isEmpty) return null;
    // Sin línea no hay color que mostrar: el verde de su anillo.
    final verde = AppStatusColors.light.disponible;
    return LineBadge(
      text: patente,
      color: verde,
      textColor: AppStatusColors.onColorFor(verde),
      borderColor: _discoDelAuto,
    );
  }
  final insignia = insigniaDeLinea(
    linea,
    LineColors.para(linea.colorValue, oscuro: oscuro),
  );
  if (patente.isEmpty) return insignia;
  return LineBadge(
    text: '${insignia.text} · $patente',
    color: insignia.color,
    textColor: insignia.textColor,
    borderColor: insignia.borderColor,
  );
}
