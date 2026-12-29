import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/place_result.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/models/route_path.dart';
import 'package:taxi1/screens/main_screen.dart';
import 'package:taxi1/screens/map/map_cards.dart';
import 'package:taxi1/screens/map/passenger_map.dart';
import 'package:taxi1/services/firebase_telemetria_service.dart';
import 'package:taxi1/services/line_planner.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/services/route_service.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/utils/tile_coords.dart';
import 'package:taxi1/widgets/app_map.dart';
import 'package:taxi1/widgets/line_suggestions_sheet.dart';
import 'package:taxi1/widgets/map_attribution.dart';
import 'package:taxi1/widgets/map_compass_button.dart';
import 'package:taxi1/widgets/map_overlay_card.dart';
import 'package:taxi1/widgets/map_search_bar.dart';
import 'package:taxi1/widgets/map_style_sheet.dart';
import 'package:taxi1/widgets/state_views.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with SingleTickerProviderStateMixin {
  final _mapController = AppMapController();

  bool _followUser = true;
  bool _mapReady = false;

  /// Rumbo actual de la cámara (grados desde el norte), observado únicamente
  /// por el botón de brújula para evitar reconstruir toda la pantalla al rotar.
  final _rumbo = ValueNotifier<double>(0);

  final routeService = RouteService.instance;
  final prefs = PreferencesService.instance;
  final recorridos = RecorridosService.instance;
  final location = LocationService.instance;

  /// Destino final buscado por el pasajero.
  PlaceResult? _destino;

  /// Sugerencia de viaje seleccionada para llegar a [_destino].
  LineSuggestion? _viaje;

  /// Último centro del mapa tras detenerse la cámara (foco de puntos de seña
  /// cuando el usuario explora otra zona de la ciudad).
  LatLng? _centroMapa;

  /// Puntos de seña por sentido para la línea actualmente en foco.
  List<PuntoDeSena> _senas = const [];
  Sentido? _sentidoSena;
  String? _senasDe;

  /// Identificador de línea seleccionada al tocar un vehículo, cuando sólo se
  /// desea inspeccionar su trazado sin calcular ruta peatonal.
  String? _sinCaminata;

  /// UID del colectivo tocado en el mapa.
  String? _colectivoSeleccionadoUid;

  /// Si se dibujan todas las líneas a la vez mientras no hay ninguna elegida.
  bool _verTodas = false;

  late final AnimationController _centerBtnController;
  late final Animation<double> _centerScale;

  @override
  void initState() {
    super.initState();

    // Escucha cambios estructurales de la vista. Las actualizaciones de alta
    // frecuencia (GPS y flota en vivo) se delegan a `MapaPasajero`.
    prefs.addListener(_onChanged);
    routeService.addListener(_onChanged);
    recorridos.addListener(_onRecorridosChanged);
    location.addListener(_onLocationChanged);

    _centerBtnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _centerScale = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(parent: _centerBtnController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    // La telemetría del chofer no se detiene acá: la gobierna TurnoService.
    prefs.removeListener(_onChanged);
    routeService.removeListener(_onChanged);
    recorridos.removeListener(_onRecorridosChanged);
    location.removeListener(_onLocationChanged);
    _centerBtnController.dispose();
    _rumbo.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  /// Actualiza el estado de la vista cuando cambia la línea seleccionada.
  void _onRecorridosChanged() {
    if (!mounted) return;
    final linea = recorridos.selected;
    if (linea == null) {
      _colectivoSeleccionadoUid = null;
    }
    final viaje = _viaje;
    if (viaje != null && linea?.id != viaje.recorrido.id) {
      _viaje = null;
      _destino = null;
      routeService.clearDestination();
    }
    if (linea != null && recorridos.tomarEncuadre()) {
      _followUser = false;
      unawaited(
        _encuadrar([for (final (_, t) in linea.trayectos) ...t.trazado]),
      );
    }
    _prepararSena();
    if (mounted) setState(() {});
  }

  LatLng _foco() => PuntosDeSena.foco(
    posicion: location.position,
    centroMapa: _centroMapa,
    siguiendo: _followUser,
  );

  /// Al detenerse la cámara, actualiza el centro de referencia si el
  /// desplazamiento supera los 100 metros.
  void _onCameraIdle(LatLng centro) {
    final antes = _centroMapa;
    if (antes != null &&
        const Distance().as(LengthUnit.Meter, antes, centro) < 100) {
      return;
    }
    if (mounted) setState(() => _centroMapa = centro);
  }

  /// Calcula los puntos de seña de la línea seleccionada y solicita la ruta
  /// peatonal hacia el sentido más cercano.
  void _prepararSena() {
    final linea = recorridos.selected;
    if (_viaje != null || linea == null) {
      if (_senasDe != null && _viaje == null) routeService.clearDestination();
      _senas = const [];
      _senasDe = null;
      _sentidoSena = null;
      return;
    }
    if (_senasDe == linea.id) return;
    _senasDe = linea.id;
    _senas = PuntosDeSena.deVariante(linea, _foco());
    if (_senas.isEmpty) {
      _sentidoSena = null;
      return;
    }
    final cercana = _senas.reduce((a, b) => a.metros <= b.metros ? a : b);
    _sentidoSena = cercana.sentido;
    if (_sinCaminata == linea.id) {
      routeService.clearDestination();
      return;
    }
    unawaited(_caminarA(cercana));
  }

  /// Distancia en metros desde la posición del usuario a [punto], o `null` sin GPS.
  double? _metrosDesdeUsuario(LatLng punto) {
    final yo = location.position;
    return yo == null ? null : const Distance().as(LengthUnit.Meter, yo, punto);
  }

  /// Verifica si [sena] se encuentra dentro del radio máximo de caminata.
  bool _aMano(PuntoDeSena sena) {
    final metros = _metrosDesdeUsuario(sena.punto);
    return metros != null && metros <= PuntosDeSena.radio;
  }

  Future<void> _caminarA(PuntoDeSena sena) async {
    if (!mounted) return;
    final desde = location.position;
    if (desde == null || !_aMano(sena)) {
      routeService.clearDestination();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final destino = WalkTarget(location: sena.punto, label: l10n.hailHere);
    routeService.setDestination(destino);
    await routeService.fetchRoute(desde, destino);
  }

  /// Cambia el punto de seña activo al sentido opuesto.
  void _cambiarSentidoSena(Sentido sentido) {
    if (sentido == _sentidoSena) return;
    final sena = _senas.where((s) => s.sentido == sentido).firstOrNull;
    if (sena == null) return;
    setState(() => _sentidoSena = sentido);
    unawaited(_caminarA(sena));
  }

  /// Selecciona una variante desde el mapa, calcula sus puntos de seña y
  /// encuadra su trazado completo.
  void _onTapVariante(Recorrido elegida) {
    setState(() {
      _colectivoSeleccionadoUid = null;
      _followUser = false;
    });
    recorridos.select(elegida);
    final sena = _senas.where((s) => s.sentido == _sentidoSena).firstOrNull;
    final desde = location.position;
    unawaited(
      _encuadrar([
        for (final (_, t) in elegida.trayectos) ...t.trazado,
        if (desde != null && sena != null && _aMano(sena)) desde,
      ]),
    );
  }

  /// Ajusta la cámara para que [puntos] entren en el área visible del mapa.
  Future<void> _encuadrar(List<LatLng> puntos) async {
    if (!mounted || !_mapReady || puntos.isEmpty) return;
    final size = MediaQuery.sizeOf(context);
    final vista = encuadre(
      puntos,
      ancho: size.width,
      alto: size.height * 0.55,
      zoomMaximo: kStreetZoom,
    );
    await _centerOn(vista.centro, zoom: vista.zoom);
  }

  /// Seguir al usuario mueve la cámara, pero no reconstruye la pantalla.
  void _onLocationChanged() {
    final position = location.position;
    if (position == null) {
      if (location.issue == LocationIssue.disabledByPreference &&
          _followUser &&
          mounted) {
        setState(() => _followUser = false);
      }
      return;
    }
    if (_followUser && _mapReady) unawaited(_mapController.moveTo(position));
  }

  void _onMapReady() {
    _mapReady = true;
    final position = location.position;
    if (_followUser && position != null) {
      unawaited(_mapController.moveTo(position));
    }
  }

  /// Centra la cámara respetando la preferencia "Animaciones".
  Future<void> _centerOn(LatLng point, {double? zoom}) async {
    if (!_mapReady) return;
    if (prefs.animationsEnabled) {
      await _mapController.animateTo(point, zoom: zoom);
    } else {
      await _mapController.moveTo(point, zoom: zoom);
    }
  }

  /// Planifica un viaje en colectivo hacia [place] ejecutando los 2 niveles
  /// del optimizador híbrido en cascada:
  /// 1. Nivel 1 ([LinePlanner.suggest]): evalúa todas las líneas en RAM con
  ///    métricas subrogadas y tablas LUT.
  /// 2. Nivel 2 ([LinePlanner.verifyWithValhalla]): verifica el tramo peatonal
  ///    de la alternativa elegida sobre el grafo vial real.
  Future<void> _onDestinationSelected(PlaceResult place) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _destino = place;
      _followUser = false;
    });
    unawaited(_centerOn(place.location, zoom: kPlaceZoom));

    final origin = location.position ?? routeService.origin;
    if (origin == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.suggestLocationNeeded)));
      return;
    }

    final sugerencias = LinePlanner.suggest(
      user: origin,
      destino: place.location,
    );

    if (!mounted) return;
    final elegido = await showLineSuggestionsSheet(
      context,
      destino: place.name,
      suggestions: sugerencias,
    );
    if (elegido == null || !mounted) return;

    // Fija el viaje antes de seleccionar la línea para que el listener de
    // recorridos mantenga sincronizado el estado del trayecto activo.
    setState(() => _viaje = elegido);
    recorridos.select(elegido.recorrido, sentido: elegido.sentido);
    final subida = WalkTarget(location: elegido.subida, label: l10n.boardHere);
    routeService.setDestination(subida);
    final desde = location.position ?? origin;
    unawaited(
      _encuadrar([desde, elegido.subida, elegido.bajada, place.location]),
    );
    await LinePlanner.verifyWithValhalla(
      user: desde,
      destino: place.location,
      suggestion: elegido,
      walkRouter: (from, _) async {
        final ok = await routeService.fetchRoute(from, subida);
        final info = routeService.routeInfo;
        if (!ok || info == null) return null;
        return RoutePath(
          points: info.points,
          distanceMeters: info.distanceMeters,
          durationSeconds: info.durationSeconds,
          provider: info.provider,
        );
      },
    );
  }

  void _clearDestino() {
    setState(() {
      _destino = null;
      _viaje = null;
      _colectivoSeleccionadoUid = null;
    });
    routeService.clearDestination();
    recorridos.clearSelection();
  }

  Future<void> _recenter() async {
    final position = location.position;
    if (position == null) {
      await location.retry();
      return;
    }
    _centerBtnController.forward(from: 0);
    await _centerOn(position, zoom: kStreetZoom);
    if (!mounted) return;
    _centerBtnController.reverse();
    setState(() => _followUser = true);
  }

  /// Reorienta el mapa hacia el norte respetando la preferencia de animaciones.
  Future<void> _reorient() =>
      _mapController.resetBearing(animate: prefs.animationsEnabled);

  Future<void> _onTapColectivo(ColectivoActivo colectivo) async {
    final id = colectivo.recorridoId;
    final linea = id == null ? null : recorridos.byId(id);
    final yaEnFoco =
        _colectivoSeleccionadoUid == colectivo.uid &&
        recorridos.selected?.id == linea?.id &&
        linea != null;

    // Al tocar un colectivo con ruta asignada (sin viaje armado), aislamos su
    // línea, expandimos el radio de esa línea a 2 km y ajustamos la cámara para
    // ver tanto la ruta completa como el vehículo sin tapar el mapa con un
    // modal. Un segundo toque sobre el mismo vehículo abre su ficha detallada.
    if (_viaje == null && linea != null && !yaEnFoco) {
      setState(() {
        _colectivoSeleccionadoUid = colectivo.uid;
        _followUser = false;
      });
      _sinCaminata = linea.id;
      recorridos.select(linea);
      _sinCaminata = null;
      final sena = _senas.where((s) => s.sentido == _sentidoSena).firstOrNull;
      final desde = location.position;
      unawaited(
        _encuadrar([
          for (final (_, t) in linea.trayectos) ...t.trazado,
          LatLng(colectivo.latitud, colectivo.longitud),
          if (desde != null && sena != null && _aMano(sena)) desde,
        ]),
      );
      return;
    }

    if (!mounted) return;
    final ahora = FirebaseTelemetriaService.instance.serverNow();
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => ColectivoSheet(colectivo: colectivo, ahora: ahora),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final linea = recorridos.selected;
    final viaje = _viaje;
    final mapStyle = MapStyle.fromPref(prefs.mapType);
    final lineas = recorridos.publicas;

    return Scaffold(
      body: Stack(
        children: [
          MapaPasajero(
            controller: _mapController,
            style: mapStyle,
            lineas: lineas,
            verTodas: _verTodas,
            colectivoSeleccionadoUid: _colectivoSeleccionadoUid,
            linea: linea,
            sentido: recorridos.selectedSentido,
            viaje: viaje,
            destino: _destino,
            senas: _senas,
            sentidoSena: _sentidoSena,
            onMapReady: _onMapReady,
            onCameraIdle: _onCameraIdle,
            onBearingChanged: (rumbo) => _rumbo.value = rumbo,
            onUserGesture: () {
              if (_followUser) setState(() => _followUser = false);
            },
            onTapColectivo: _onTapColectivo,
            onTapVariante: _onTapVariante,
            onTapSentido: _cambiarSentidoSena,
          ),

          // Todos los controles flotantes viven en un solo Column que ocupa la
          // pantalla: el botón de recentrado sube solo cuando la tarjeta de
          // estado crece, ya sea por la info de ruta o por el tamaño de fuente.
          Positioned.fill(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _topOverlays(l10n),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: MapCredit(style: mapStyle)),
                        const SizedBox(width: AppSpacing.sm),
                        _recenterButton(l10n),
                      ],
                    ),
                    ..._routeCards(l10n),
                    // Sólo con un viaje armado: qué línea tomar y cuánto
                    // caminar. Sin viaje no hay tarjeta abajo.
                    if (viaje != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      TripCard(
                        viaje: viaje,
                        routeInfo: routeService.routeInfo,
                        onClose: _clearDestino,
                        onTap: () {
                          setState(() => _followUser = false);
                          _centerOn(viaje.subida, zoom: kStreetZoom);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topOverlays(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Buscador de direcciones en el borde superior del mapa. Como la vista
        // cartográfica ocupa toda la pantalla sin AppBar, el botón del menú
        // lateral se integra dentro de la barra de búsqueda.
        MapSearchBar(
          leading: IconButton(
            icon: const Icon(Icons.menu),
            tooltip: l10n.openMenu,
            onPressed: MainNavigationController.instance.openDrawer,
          ),
          onSelected: _onDestinationSelected,
          destinationLabel: _destino?.name,
          onCleared: _clearDestino,
        ),
        const SizedBox(height: AppSpacing.sm),
        _secondaryOverlays(l10n),
      ],
    );
  }

  Widget _secondaryOverlays(AppLocalizations l10n) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListenableBuilder(
                listenable: location,
                builder: (context, _) {
                  final notice = _locationNotice(l10n);
                  if (notice == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: notice,
                  );
                },
              ),
              ValueListenableBuilder<TelemetriaState>(
                valueListenable: FirebaseTelemetriaService.instance.state,
                builder: (context, state, _) => state.failed
                    ? InlineNotice(
                        icon: Icons.cloud_off,
                        message: l10n.telemetryUnavailable,
                        tone: StatusTone.error,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Column(
          children: [
            // Cambiar entre calles y satélite es el ajuste que más se toca con
            // el mapa a la vista; tenerlo solo en Preferencias obligaba a salir
            // del mapa para volver a entrar.
            FloatingActionButton.small(
              heroTag: 'map_layers',
              tooltip: l10n.mapLayers,
              onPressed: () => showMapStyleSheet(context),
              child: const Icon(Icons.layers_outlined),
            ),
            const SizedBox(height: AppSpacing.sm),
            _todasButton(l10n),
            // Lo último, como en Google Maps: al aparecer y
            // desaparecer no mueve a ningún otro botón.
            const SizedBox(height: AppSpacing.sm),
            MapCompassButton(
              bearing: _rumbo,
              tooltip: l10n.reorientMap,
              animate: prefs.animationsEnabled,
              onPressed: _reorient,
            ),
          ],
        ),
      ],
    );
  }

  /// Tarjetas de lo que se está mostrando o calculando: la línea dibujada y
  /// el aviso de ruta en cálculo. Van abajo, junto a la tarjeta de la ruta y
  /// al alcance del pulgar, y dejan la parte de arriba sólo para buscar.
  List<Widget> _routeCards(AppLocalizations l10n) {
    return [
      // La línea elegida: dónde hacerle seña y cuánto caminar, con una X. Con
      // un viaje armado no hace falta: la tarjeta del viaje ya dice todo.
      if (_viaje == null)
        if (recorridos.selected case final linea?) ...[
          const SizedBox(height: AppSpacing.md),
          SenaCard(
            linea: linea,
            senas: _senas,
            sentido: _sentidoSena,
            colectivoSeleccionado: _colectivoSeleccionadoUid == null
                ? null
                : FirebaseTelemetriaService.instance.state.value.colectivos
                      .where((c) => c.uid == _colectivoSeleccionadoUid)
                      .firstOrNull,
            metrosDesdeTi: _senas
                .where((s) => s.sentido == _sentidoSena)
                .map((s) => _metrosDesdeUsuario(s.punto))
                .firstOrNull,
            routeInfo: routeService.routeInfo,
            onClose: () {
              setState(() => _colectivoSeleccionadoUid = null);
              recorridos.clearSelection();
            },
            onSwitch: _cambiarSentidoSena,
            onTap: () {
              final sena = _senas
                  .where((s) => s.sentido == _sentidoSena)
                  .firstOrNull;
              if (sena == null) return;
              setState(() => _followUser = false);
              _centerOn(sena.punto, zoom: kStreetZoom);
            },
          ),
        ],
      if (routeService.loadingRoute) ...[
        const SizedBox(height: AppSpacing.md),
        MapOverlayCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.md),
              Flexible(
                child: Text(
                  l10n.calculatingRoute,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  /// "Ver todas las líneas". Con una elegida o un viaje armado no hace nada
  /// útil: se esconde, pero guarda su lugar para no mover a los demás.
  Widget _todasButton(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Visibility(
      visible:
          _viaje == null &&
          recorridos.selected == null &&
          recorridos.publicas.isNotEmpty,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: FloatingActionButton.small(
        heroTag: 'todas_las_lineas',
        tooltip: _verTodas ? l10n.mapAllLinesHide : l10n.mapAllLinesShow,
        backgroundColor: _verTodas ? scheme.primaryContainer : null,
        foregroundColor: _verTodas ? scheme.onPrimaryContainer : null,
        onPressed: () => setState(() => _verTodas = !_verTodas),
        child: const Icon(Icons.route),
      ),
    );
  }

  Widget _recenterButton(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    // Mantiene la misma escala compacta que los botones de capas y brújula.
    final button = FloatingActionButton.small(
      heroTag: 'recenter',
      tooltip: _followUser ? l10n.recenterActive : l10n.recenterInactive,
      backgroundColor: _followUser ? scheme.primaryContainer : null,
      foregroundColor: _followUser ? scheme.onPrimaryContainer : null,
      onPressed: _recenter,
      child: Icon(_followUser ? Icons.my_location : Icons.location_searching),
    );

    return prefs.animationsEnabled
        ? ScaleTransition(scale: _centerScale, child: button)
        : button;
  }

  Widget? _locationNotice(AppLocalizations l10n) {
    return switch (location.issue) {
      LocationIssue.none => null,
      LocationIssue.disabledByPreference => InlineNotice(
        icon: Icons.location_disabled,
        message: l10n.locationDisabledByPreference,
        actionLabel: l10n.preferencesTitle,
        onAction: () =>
            MainNavigationController.instance.openPreferences(context),
      ),
      LocationIssue.serviceDisabled => InlineNotice(
        icon: Icons.location_off_outlined,
        message: l10n.locationOffMessage,
        actionLabel: l10n.openSettings,
        onAction: location.openLocationSettings,
      ),
      LocationIssue.denied => InlineNotice(
        icon: Icons.lock_outline,
        message: l10n.locationDeniedMessage,
        actionLabel: l10n.openSettings,
        onAction: location.openAppSettings,
      ),
    };
  }
}
