
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/place_result.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/navigation/app_destination.dart';
import 'package:taxi1/screens/main_screen.dart';
import 'package:taxi1/screens/map/map_cards.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/services/firebase_telemetria_service.dart';
import 'package:taxi1/services/line_planner.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/services/route_service.dart';
import 'package:taxi1/services/turno_service.dart';
import 'package:taxi1/theme/app_colors.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/widgets/app_map.dart';
import 'package:taxi1/widgets/colectivo_marker.dart';
import 'package:taxi1/widgets/recorrido_lines.dart';

/// Vista cartográfica del pasajero.
///
/// Se suscribe directamente a las fuentes de alta frecuencia (GPS y flota en
/// vivo) para actualizar el lienzo de [AppMap] sin reconstruir los controles
/// flotantes de la pantalla principal.
class MapaPasajero extends StatelessWidget {
  const MapaPasajero({
    super.key,
    required this.controller,
    required this.style,
    required this.lineas,
    required this.centroMapa,
    required this.colectivoSeleccionadoUid,
    required this.linea,
    required this.sentido,
    required this.viaje,
    required this.destino,
    required this.senas,
    required this.sentidoSena,
    required this.onMapReady,
    required this.onCameraIdle,
    required this.onBearingChanged,
    required this.onUserGesture,
    required this.onTapColectivo,
    required this.onTapVariante,
    required this.onTapSentido,
  });

  final AppMapController controller;
  final MapStyle style;

  /// Líneas activas de la garita pública.
  final List<Recorrido> lineas;

  /// Último centro de la cámara cuando el usuario explora el mapa sin GPS.
  final LatLng? centroMapa;

  /// UID del colectivo tocado para mantenerlo visible en Modo Foco.
  final String? colectivoSeleccionadoUid;

  /// La línea en foco, si el usuario tocó un colectivo o eligió un recorrido.
  final Recorrido? linea;

  /// Sentido de [linea] a dibujar, o `null` para los dos.
  final Sentido? sentido;
  final LineSuggestion? viaje;
  final PlaceResult? destino;

  /// Los puntos de seña de [linea] y el sentido elegido.
  final List<PuntoDeSena> senas;
  final Sentido? sentidoSena;

  final VoidCallback onMapReady;
  final ValueChanged<LatLng> onCameraIdle;
  final ValueChanged<double> onBearingChanged;
  final VoidCallback onUserGesture;
  final ValueChanged<ColectivoActivo> onTapColectivo;
  final ValueChanged<Recorrido> onTapVariante;
  final ValueChanged<Sentido> onTapSentido;

  @override
  Widget build(BuildContext context) {
    final location = LocationService.instance;
    final auth = AuthService.instance;
    final turno = TurnoService.instance;
    final telemetria = FirebaseTelemetriaService.instance;
    final route = RouteService.instance;
    final prefs = PreferencesService.instance;
    final nav = MainNavigationController.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([
        location,
        auth,
        turno,
        telemetria.state,
        route,
        prefs,
        nav,
      ]),
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final status = AppStatusColors.of(context);
        final scheme = Theme.of(context).colorScheme;
        final position = location.position;
        final destination = route.destination;

        // El chofer en turno ya aparece como su propio colectivo: un punto azul
        // encima sería un segundo marcador para la misma persona. Fuera de
        // turno, en cambio, sí ve dónde está.
        final verPosicion =
            position != null && !(auth.isColectivero && turno.enTurno);

        final ahora = telemetria.serverNow();
        final linea = this.linea;
        final viaje = this.viaje;
        final destino = this.destino;
        final centroProximidad = position ?? centroMapa ?? kQuilpueCenter;

        // En Modo Radar (sin línea seleccionada): colectivos en un radio de
        // 1 km. En Modo Foco (con línea seleccionada): colectivos de esa misma
        // línea en un radio del doble (2 km).
        final colectivos = colectivosEnRadio(
          telemetria.state.value.colectivos,
          centroProximidad,
          radioKm: linea != null
              ? kRadioLineaSeleccionadaKm
              : kRadioRutasCercanasKm,
          recorridoId: linea?.id,
          incluirUid: colectivoSeleccionadoUid,
        );

        // En Modo Radar se cargan automáticamente las rutas de los colectivos
        // cercanos (dentro de 1 km); si entra uno nuevo se carga su línea, y si
        // sale desaparece.
        final rutasCercanas = linea == null && viaje == null
            ? recorridosDeColectivos(
                colectivos,
                lineas,
                centro: centroProximidad,
              )
            : const <Recorrido>[];

        final senaElegida = senas
            .where((s) => s.sentido == sentidoSena)
            .firstOrNull;
        void avisar(String texto) => ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(texto)));
        return AppMap(
          controller: controller,
          initialCenter: position ?? kQuilpueCenter,
          style: style,
          onMapReady: onMapReady,
          onCameraIdle: onCameraIdle,
          onUserGesture: onUserGesture,
          onBearingChanged: onBearingChanged,
          lines: [
            // Modo Radar (1 km): dibuja las líneas de los colectivos cercanos.
            if (linea == null && viaje == null)
              for (final r in rutasCercanas)
                ...recorridoLines(
                  r,
                  status,
                  badge: true,
                  arrows: false,
                  onTap: () => onTapVariante(r),
                ),
            // Modo Foco (vehículo o línea seleccionada): sólo esa línea, con
            // flechas e insignias. Sin viaje, sus dos sentidos, con el del
            // punto de seña elegido resaltado; en un viaje, su sentido, con el
            // tramo que se recorre arriba del colectivo resaltado.
            if (linea != null)
              ...recorridoLines(
                linea,
                status,
                sentido: sentido,
                destacado: viaje == null ? sentidoSena : null,
                tramo: viaje == null
                    ? null
                    : (desde: viaje.metrosSubida, hasta: viaje.metrosBajada),
                badge: true,
                arrows: true,
              ),
            // Ruta a pie hacia el punto de subida, punteada y con color propio
            // para distinguirla del trazado vehicular y del marcador de posición.
            if (destination != null && route.routePoints.isNotEmpty)
              MapLine(
                points: route.routePoints,
                width: 5,
                color: status.routeLine,
                borderColor: status.routeLineCasing,
                borderWidth: 1.5,
                dotted: true,
              ),
          ],
          // Halo de precisión horizontal reportada por el GPS.
          circles: [
            if (verPosicion)
              MapCircle(
                center: position,
                radiusMeters: (location.accuracy ?? 30).clamp(10, 200),
                color: status.userLocation.withValues(alpha: 0.15),
                borderColor: status.userLocation.withValues(alpha: 0.5),
                borderWidth: 2,
              ),
          ],
          // El pulso tipo radar marca dónde hacerle la seña al colectivo, y
          // respeta la preferencia "Animaciones".
          pulse: !prefs.animationsEnabled
              ? null
              : viaje != null
              ? MapPulse(
                  point: viaje.subida,
                  color: Color(viaje.recorrido.colorValue),
                  fromRadius: 20,
                  toRadius: 44,
                )
              : senaElegida != null
              ? MapPulse(
                  point: senaElegida.punto,
                  color: Color(senaElegida.recorrido.colorValue),
                  fromRadius: 16,
                  toRadius: 38,
                )
              : null,
          // Los colectivos: autos que giran y se deslizan, salvo sin
          // "Animaciones" o mientras se mira otra pestaña.
          vehicles: [
            for (final colectivo in colectivos)
              colectivoMarker(
                colectivo,
                isMe: auth.isColectivero && colectivo.uid == auth.uid,
                offline: colectivo.seemsOffline(ahora),
                primary: scheme.primary,
                l10n: l10n,
                linea: lineaDeColectivo(colectivo),
                onTap: () => onTapColectivo(colectivo),
              ),
          ],
          animateVehicles:
              prefs.animationsEnabled && nav.destination == AppDestination.mapa,
          markers: [
            // Dónde empieza y dónde termina la línea elegida, debajo de todo
            // lo demás. En un viaje no: ahí importan la subida y la bajada.
            if (linea != null && viaje == null)
              for (final (i, terminal) in PuntosDeSena.terminales(
                linea,
              ).indexed)
                _terminal(terminal, i, linea, scheme, l10n),
            // Bandera del destino final buscado: la dirección a la que el
            // usuario quiere llegar caminando después de bajarse.
            if (destino != null)
              MapMarker(
                id: 'destino',
                point: destino.location,
                icon: MarkerIcon.glyph(
                  glyph: Icons.flag,
                  glyphSize: 34,
                  color: scheme.primary,
                  glyphShadows: const [
                    Shadow(color: Color(0x80000000), blurRadius: 6),
                  ],
                  tapTarget: AppSpacing.minTapTarget,
                ),
                semanticLabel: destino.name,
                // Hacía de tooltip: el nombre del destino al tocarlo.
                onTap: () => avisar(destino.name),
              ),
            // Dónde subirse y dónde bajarse, con el color de la línea.
            if (viaje != null) ...[
              _parada(
                viaje.subida,
                id: 'subida',
                glyph: Icons.hail,
                color: Color(viaje.recorrido.colorValue),
                label: l10n.boardHere,
                status: status,
                onTap: () => avisar(l10n.boardHere),
              ),
              _parada(
                viaje.bajada,
                id: 'bajada',
                glyph: Icons.directions_walk,
                color: Color(viaje.recorrido.colorValue),
                label: l10n.alightHere,
                status: status,
                onTap: () => avisar(l10n.alightHere),
              ),
            ],

            // La línea elegida: el punto de seña de cada sentido (uno solo si
            // los dos pasan por el mismo lugar).
            for (final (sena, ambos) in senasAMostrar(senas, sentidoSena))
              _iconoSentido(
                sena,
                ambos: ambos,
                elegido: ambos || sena.sentido == sentidoSena,
                l10n: l10n,
              ),
            if (verPosicion)
              MapMarker(
                id: 'yo',
                point: position,
                icon: MarkerIcon.circle(
                  diameter: 24,
                  color: status.userLocation,
                  borderColor: status.markerBorder,
                  borderWidth: 3,
                  shadow: const BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Un extremo de la línea elegida: un anillo de su color sobre el trazado y,
  /// debajo, el nombre que le da la cartola ("Alto el Yugo", "Centro"). Sin
  /// cartola, el anillo solo.
  MapMarker _terminal(
    Terminal terminal,
    int i,
    Recorrido linea,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    final anillo = MarkerIcon.circle(
      diameter: 16,
      color: const Color(0xFFFFFFFF),
      borderColor: Color(linea.colorValue).withValues(alpha: 1),
      borderWidth: 4,
      shadow: const BoxShadow(
        color: Color(0x59000000),
        blurRadius: 4,
        offset: Offset(0, 1),
      ),
    );
    final nombre = switch (terminal.lugar) {
      null => null,
      DestinoSena(esCentro: true) => l10n.terminalCenter,
      DestinoSena(:final lugar) => lugar,
    };
    return MapMarker(
      id: 'terminal_$i',
      point: terminal.punto,
      // La etiqueta, en negro o en blanco según el tema: no es del color de
      // la línea, para que no se confunda con un punto de seña.
      icon: nombre == null
          ? anillo
          : TaggedIcon(
              base: anillo,
              tag: nombre,
              tagColor: scheme.inverseSurface,
              tagTextColor: scheme.onInverseSurface,
            ),
    );
  }

  MapMarker _iconoSentido(
    PuntoDeSena sena, {
    required bool ambos,
    required bool elegido,
    required AppLocalizations l10n,
  }) {
    final color = Color(sena.recorrido.colorValue).withValues(alpha: 1);
    final hacia = ambos ? l10n.hailBothWays : destinoTexto(sena, l10n);
    return MapMarker(
      id: 'sena_${sena.sentido.name}',
      point: sena.punto,
      // El sentido elegido dice hacia dónde va; el otro, compacto y más
      // tenue, para que dos íconos cerca no se tapen (el detalle está en la
      // tarjeta). Se puede tocar para cambiar.
      icon: HailBadge(
        label: PuntosDeSena.etiqueta(sena.recorrido),
        detail: elegido ? hacia : '',
        color: color,
        textColor: AppStatusColors.onColorFor(color),
      ),
      opacity: elegido ? 1 : 0.75,
      semanticLabel: '${l10n.hailHere}: $hacia',
      onTap: () => onTapSentido(sena.sentido),
    );
  }

  MapMarker _parada(
    LatLng punto, {
    required String id,
    required IconData glyph,
    required Color color,
    required String label,
    required AppStatusColors status,
    required VoidCallback onTap,
  }) {
    return MapMarker(
      id: id,
      point: punto,
      icon: MarkerIcon.circle(
        diameter: 32,
        color: color,
        borderColor: status.markerBorder,
        borderWidth: 3,
        glyph: glyph,
        glyphColor: AppStatusColors.onColorFor(color),
        glyphSize: 18,
        shadow: const BoxShadow(
          color: Color(0x59000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
        tapTarget: AppSpacing.minTapTarget,
      ),
      semanticLabel: label,
      onTap: onTap,
    );
  }
}
