import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/services/basemap_service.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/map/map_images.dart';
import 'package:taxi1/widgets/map/map_objects.dart';
import 'package:taxi1/widgets/map_attribution.dart';

export 'package:taxi1/widgets/map/map_images.dart';
export 'package:taxi1/widgets/map/map_objects.dart';

// ---------------------------------------------------------------------------
// Controlador
// ---------------------------------------------------------------------------

/// Mueve la cámara del [AppMap] al que se le pasa.
class AppMapController {
  ml.MapLibreMapController? _map;

  bool get isReady => _map != null;

  /// Sin animación: para seguir al usuario con cada punto del GPS.
  Future<void> moveTo(LatLng point, {double? zoom}) async {
    final map = _map;
    if (map == null) return;
    await map.moveCamera(_actualizacion(point, zoom));
  }

  Future<void> animateTo(
    LatLng point, {
    double? zoom,
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    final map = _map;
    if (map == null) return;
    await map.animateCamera(_actualizacion(point, zoom), duration: duration);
  }

  /// Deja el norte arriba; sin [animate], de golpe.
  Future<void> resetBearing({bool animate = true}) async {
    final map = _map;
    if (map == null) return;
    if (animate) {
      await map.animateCamera(
        ml.CameraUpdate.bearingTo(0),
        duration: const Duration(milliseconds: 500),
      );
    } else {
      await map.moveCamera(ml.CameraUpdate.bearingTo(0));
    }
  }

  /// Plana y con el norte arriba: para mostrar una zona entera después de
  /// navegar con la cámara inclinada.
  Future<void> animateToOverview(
    LatLng point, {
    required double zoom,
    Duration duration = const Duration(milliseconds: 700),
  }) async {
    final map = _map;
    if (map == null) return;
    await map.animateCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(target: _ml(point), zoom: zoom),
      ),
      duration: duration,
    );
  }

  static ml.CameraUpdate _actualizacion(LatLng point, double? zoom) =>
      zoom == null
      ? ml.CameraUpdate.newLatLng(_ml(point))
      : ml.CameraUpdate.newLatLngZoom(_ml(point), zoom);
}

ml.LatLng _ml(LatLng p) => ml.LatLng(p.latitude, p.longitude);

/// El rumbo a una fracción [t] del giro de [desde] a [hasta], en grados, por
/// el lado corto: de 350° a 10° pasa por el norte, no da la vuelta entera.
@visibleForTesting
double girarHacia(double desde, double hasta, double t) {
  final diferencia = (hasta - desde + 540) % 360 - 180;
  return (desde + diferencia * t + 360) % 360;
}

/// Por dónde va dibujado un vehículo: el camino entre donde estaba dibujado
/// al llegar su posición nueva y esa posición.
class _Deslizamiento {
  const _Deslizamiento({
    required this.desde,
    required this.hasta,
    required this.rumboDesde,
    required this.rumboHasta,
    required this.inicio,
    required this.duracion,
  });

  /// Ya en su lugar: un vehículo recién aparecido, o uno que no se anima.
  const _Deslizamiento.quieto(LatLng punto, double rumbo, this.inicio)
    : desde = punto,
      hasta = punto,
      rumboDesde = rumbo,
      rumboHasta = rumbo,
      duracion = Duration.zero;

  /// Lo que tarda en girar: un auto dobla en la esquina, no a lo largo de
  /// toda la cuadra.
  static const giro = Duration(milliseconds: 600);

  final LatLng desde;
  final LatLng hasta;
  final double rumboDesde;
  final double rumboHasta;

  /// Cuándo llegó la posición [hasta].
  final DateTime inicio;
  final Duration duracion;

  bool terminado(DateTime ahora) =>
      duracion <= Duration.zero || ahora.difference(inicio) >= duracion;

  /// Dónde va y hacia dónde apunta en el momento [ahora].
  (LatLng, double) en(DateTime ahora) {
    if (terminado(ahora)) return (hasta, rumboHasta);
    final pasado = ahora.difference(inicio).inMicroseconds;
    if (pasado <= 0) return (desde, rumboDesde);
    // A velocidad pareja: entre una posición y la siguiente el auto no frena.
    final t = (pasado / duracion.inMicroseconds).clamp(0.0, 1.0);
    final g = (pasado / math.min(duracion.inMicroseconds, giro.inMicroseconds))
        .clamp(0.0, 1.0);
    return (
      LatLng(
        desde.latitude + (hasta.latitude - desde.latitude) * t,
        desde.longitude + (hasta.longitude - desde.longitude) * t,
      ),
      girarHacia(rumboDesde, rumboHasta, Curves.easeOut.transform(g)),
    );
  }
}

/// Radio en píxeles, en el zoom 0, de un círculo de [meters] metros en la
/// [latitude] dada. En MapLibre el mundo mide 512 px en el zoom 0 y el doble
/// en cada nivel siguiente; Mercator estira las distancias por 1/cos(lat).
@visibleForTesting
double circleRadiusAtZoom0(double meters, double latitude) =>
    meters * 512 / (40075016.686 * math.cos(latitude * math.pi / 180));

// ---------------------------------------------------------------------------
// El mapa
// ---------------------------------------------------------------------------

/// Mapa común a las pantallas de la app (pasajero, turno, flota y editor de
/// recorridos), dibujado por MapLibre con la GPU.
///
/// El mapa base sale de los archivos offline ([BasemapService]); la vista
/// satelital es la única que necesita conexión. Encima, la app dibuja lo suyo
/// con capas propias: [lines], [circles], [markers] y [vehicles], en ese
/// orden. Cambiar cualquiera de esas listas sólo actualiza sus datos, sin
/// volver a dibujar el mapa base.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    this.controller,
    required this.initialCenter,
    this.initialZoom = kInitialZoom,
    this.style = MapStyle.normal,
    this.markers = const [],
    this.vehicles = const [],
    this.animateVehicles = true,
    this.lines = const [],
    this.circles = const [],
    this.pulse,
    this.navigation,
    this.rotateGesturesEnabled = true,
    this.attributionAlignment = Alignment.bottomLeft,
    this.onMapReady,
    this.onUserGesture,
    this.onLongPress,
    this.onBearingChanged,
    this.onCameraIdle,
  });

  final AppMapController? controller;
  final LatLng initialCenter;
  final double initialZoom;
  final MapStyle style;
  final List<MapMarker> markers;

  /// Los colectivos: autos que giran con su rumbo, encima de los marcadores.
  final List<MapVehicle> vehicles;

  /// Si los [vehicles] se deslizan de una posición a la siguiente. Sin esto
  /// saltan: para la preferencia "Animaciones" y para un mapa que no se está
  /// viendo (otra pestaña), donde deslizarlos sería trabajo perdido.
  final bool animateVehicles;
  final List<MapLine> lines;
  final List<MapCircle> circles;
  final MapPulse? pulse;

  /// La flecha de navegación y cómo la sigue la cámara (pantalla de turno).
  /// Tiene que estar desde que se crea el mapa: MapLibre arma su flecha al
  /// crearse.
  final MapNavigation? navigation;
  final bool rotateGesturesEnabled;

  /// Dónde va el crédito del mapa. Con `null` lo pone la pantalla, con
  /// [MapCredit]: las que tienen una tarjeta abajo la taparían.
  final Alignment? attributionAlignment;

  /// Cuando ya se puede mover la cámara.
  final VoidCallback? onMapReady;

  /// El usuario arrastró o pellizcó el mapa (para dejar de seguirlo). Con
  /// [navigation], también cuando un gesto le quitó la cámara a la flecha.
  final VoidCallback? onUserGesture;

  final ValueChanged<LatLng>? onLongPress;

  /// Hacia dónde mira el mapa, en grados desde el norte (en sentido horario),
  /// mientras se rota: para la brújula del pasajero.
  final ValueChanged<double>? onBearingChanged;

  /// El centro del mapa cada vez que la cámara se detiene: el pasajero lo usa
  /// como foco de los puntos de seña cuando se aleja de su posición.
  final ValueChanged<LatLng>? onCameraIdle;

  /// MapLibre funciona en Android, iOS y la web; en el escritorio y en los
  /// tests de widgets el mapa queda sólo con su fondo.
  static bool get supported => kIsWeb || Platform.isAndroid || Platform.isIOS;

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> with TickerProviderStateMixin {
  static const _lineas = 'app_lineas';
  static const _insignias = 'app_insignias';
  static const _circulos = 'app_circulos';
  static const _pulso = 'app_pulso';
  static const _marcadores = 'app_marcadores';
  static const _ocultables = 'app_marcadores_ocultables';
  static const _vehiculos = 'app_vehiculos';
  static const _autos = 'app_vehiculos_autos';
  static const _etiquetas = 'app_vehiculos_etiquetas';

  /// Entre una flecha y la siguiente, en píxeles lógicos: las reparte
  /// MapLibre a lo largo de la línea, a esta distancia en cualquier zoom.
  static const double _espacioFlechas = 75;

  /// Entre una insignia de línea y la siguiente, en píxeles lógicos.
  static const double _espacioInsignias = 420;

  /// Cuánto baja la etiqueta de un vehículo desde su centro, en píxeles
  /// lógicos: justo debajo del disco del auto.
  static const double _bajoElAuto = 21;

  /// Entre un cuadro y el siguiente de los vehículos que se deslizan: veinte
  /// por segundo, porque cada uno es una llamada al mapa nativo.
  static const _cuadro = Duration(milliseconds: 50);

  /// Un vehículo que aparece a más de esto de donde estaba (volvió la señal
  /// después de un túnel) salta: deslizarlo lo haría cruzar manzanas.
  static const double _saltoMaximo = 300;

  /// Imágenes ya dibujadas, por ícono y densidad: se reusan entre mapas y al
  /// recargar el estilo.
  static final Map<String, Future<Uint8List>> _png = {};

  final BasemapService _basemap = BasemapService.instance;
  ml.MapLibreMapController? _map;

  /// El estilo pedido a MapLibre y si ya terminó de cargar con nuestras capas.
  String? _estilo;
  bool _estiloListo = false;

  /// La capa de nombres del estilo bajo la que van las líneas, el halo y el
  /// pulso, para que no tapen los nombres de calles y ciudades. Los
  /// marcadores van encima de todo.
  String? _debajoDe;

  /// Distancia entre los puntos de una línea punteada, en píxeles lógicos.
  /// Con los puntos de 8 px de la ruta a pie quedan 4 px entre uno y otro.
  static const double _espacioPuntos = 12;

  /// Imágenes agregadas al estilo actual (se pierden al cambiarlo).
  final Set<String> _imagenes = {};

  /// Sube con cada estilo cargado: un envío que empezó con el estilo anterior
  /// no anota nada como enviado al nuevo.
  int _generacion = 0;

  /// Lo último enviado a cada fuente, para no reenviar lo que no cambió.
  final Map<String, String> _enviado = {};
  bool _sincronizando = false;
  bool _pendiente = false;

  late final AnimationController _animacion;
  bool _pintandoPulso = false;

  /// Por dónde va dibujado cada vehículo, y el reloj que los mueve mientras
  /// alguno no llega a su lugar.
  final Map<String, _Deslizamiento> _deslizamientos = {};
  late final Ticker _reloj;
  Duration _ultimoCuadro = Duration.zero;

  /// Desde dónde se ven los autos dibujados: el giro del mapa y su
  /// inclinación, en grados.
  ({double rumbo, double inclinacion}) _camaraAutos = (
    rumbo: 0,
    inclinacion: 0,
  );
  bool _pintandoVehiculos = false;
  bool _vehiculosPendientes = false;

  /// Lo último que se le aplicó a la flecha de navegación y a su cámara.
  MapUserFix? _fixEnviado;
  MapFollow _seguimiento = MapFollow.none;
  double? _zoomSeguimiento;
  EdgeInsets? _margen;
  bool _navegando = false;
  bool _navegacionPendiente = false;

  /// Cuándo la app cambió el seguimiento por su cuenta: MapLibre avisa que se
  /// soltó el seguimiento también cuando lo suelta la app, y eso no es un
  /// gesto del usuario.
  DateTime _cambioPropio = DateTime.fromMillisecondsSinceEpoch(0);

  double _densidad = 1;
  bool _accesible = false;
  List<({String texto, VoidCallback alTocar, Offset punto})> _semanticas =
      const [];

  Offset? _inicioGesto;
  bool _gestoAvisado = false;

  /// Último rumbo avisado: los movimientos de cámara llegan en cada cuadro y
  /// la mayoría no cambia el rumbo.
  double _rumbo = 0;

  @override
  void initState() {
    super.initState();
    _animacion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..addListener(_pintarPulso);
    _reloj = createTicker(_alAvanzar);
    _actualizarVehiculos();
    _basemap.addListener(_onBasemapChanged);
    if (!_basemap.isReady) unawaited(_basemap.load());
  }

  @override
  void dispose() {
    _basemap.removeListener(_onBasemapChanged);
    _animacion.dispose();
    _reloj.dispose();
    widget.controller?._map = null;
    final map = _map;
    if (map != null) map.onFeatureTapped.remove(_alTocar);
    super.dispose();
  }

  void _onBasemapChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._map = null;
      widget.controller?._map = _map;
    }
    _actualizarVehiculos();
    _sincronizar();
    _animarVehiculos();
    _sincronizarNavegacion();
    _actualizarPulso();
    if (_accesible) unawaited(_actualizarSemanticas());
  }

  // --- MapLibre ------------------------------------------------------------

  void _alCrear(ml.MapLibreMapController map) {
    _map = map;
    widget.controller?._map = map;
    map.onFeatureTapped.add(_alTocar);
    widget.onMapReady?.call();
  }

  Future<void> _alCargarEstilo() async {
    final map = _map;
    if (map == null || !mounted) return;
    final estilo = _estilo;
    _generacion++;
    _imagenes.clear();
    _enviado.clear();
    // Con el estilo nuevo MapLibre rearma su flecha: se le vuelve a dar todo.
    _fixEnviado = null;
    _seguimiento = MapFollow.none;
    _zoomSeguimiento = null;
    _margen = null;
    try {
      await _agregarCapas(map, _debajoDe);
    } catch (e) {
      debugPrint('AppMap: no se pudieron agregar las capas: $e');
      return;
    }
    // Si mientras tanto se pidió otro estilo, su propia carga sigue.
    if (!mounted || estilo != _estilo) return;
    _estiloListo = true;
    _sincronizar();
    _sincronizarNavegacion();
    _actualizarPulso();
    if (_accesible) unawaited(_actualizarSemanticas());
  }

  /// [valor] tal cual en el zoom de calle (z15); más lejos se achica y más
  /// cerca se agranda. Así una línea ocupa siempre parecido de su calle, en
  /// vez de taparla de lejos y perderse en ella de cerca.
  static List<Object> _porZoom(Object valor) => [
    'interpolate',
    ['linear'],
    ['zoom'],
    10,
    ['*', 0.35, valor],
    13,
    ['*', 0.65, valor],
    15,
    valor,
    18,
    ['*', 1.7, valor],
  ];

  /// Los autos y sus etiquetas, más chicos al alejar: con toda la flota a la
  /// vista se tapaban entre ellos.
  static const List<Object> _tamanoVehiculos = [
    'interpolate',
    ['linear'],
    ['zoom'],
    11,
    ['*', 0.6, _escala],
    13,
    ['*', 0.78, _escala],
    15,
    _escala,
  ];
  static const List<Object> _escala = ['get', 'escala'];

  /// Capas de la app. Las líneas, sus flechas, el halo y el pulso van debajo
  /// de [debajoDe], la primera capa de nombres del mapa base; las insignias de
  /// las líneas, los marcadores y los vehículos, encima de todo.
  Future<void> _agregarCapas(
    ml.MapLibreMapController map,
    String? debajoDe,
  ) async {
    const vacio = {'type': 'FeatureCollection', 'features': <Object>[]};
    final ordenado = ['get', 'orden'];
    const continua = [
      '!',
      ['get', 'punteada'],
    ];
    const conBorde = [
      '+',
      ['get', 'ancho'],
      [
        '*',
        2,
        ['get', 'borde'],
      ],
    ];
    // Las que comparten la calle van corridas, cada una por su carril (ver
    // `MapLine.lane`).
    final corrida = _porZoom(const [
      '*',
      conBorde,
      ['get', 'carril'],
    ]);

    await map.addGeoJsonSource(_lineas, vacio);
    // La sombra: una línea negra desenfocada un poco más ancha, que despega
    // el recorrido del mapa.
    await map.addLineLayer(
      _lineas,
      '${_lineas}_sombra',
      ml.LineLayerProperties(
        lineColor: 'rgba(0, 0, 0, 0.32)',
        lineWidth: _porZoom(const ['+', conBorde, 3]),
        lineBlur: 4,
        lineOffset: corrida,
        lineTranslate: const [0, 1.5],
        lineJoin: 'round',
        lineCap: 'round',
        lineSortKey: ordenado,
      ),
      belowLayerId: debajoDe,
      filter: const [
        'all',
        continua,
        ['get', 'sombra'],
      ],
      enableInteraction: false,
    );
    await map.addLineLayer(
      _lineas,
      '${_lineas}_borde',
      ml.LineLayerProperties(
        lineColor: ['get', 'colorBorde'],
        lineWidth: _porZoom(conBorde),
        lineOffset: corrida,
        lineJoin: 'round',
        lineCap: 'round',
        lineSortKey: ordenado,
      ),
      belowLayerId: debajoDe,
      filter: continua,
      enableInteraction: false,
    );
    await map.addLineLayer(
      _lineas,
      _lineas,
      ml.LineLayerProperties(
        lineColor: ['get', 'color'],
        lineWidth: _porZoom(const ['get', 'ancho']),
        lineOffset: corrida,
        lineJoin: 'round',
        lineCap: 'round',
        lineSortKey: ordenado,
      ),
      belowLayerId: debajoDe,
      filter: continua,
      // Tocar una línea la elige (ver `MapLine.onTap`).
      enableInteraction: true,
    );
    // Las flechas, quietas, encima de las líneas y debajo de la ruta a pie:
    // son contexto, no la indicación que hay que seguir. Las reparte MapLibre
    // a lo largo de la línea y las gira con cada tramo.
    await map.addSymbolLayer(
      _lineas,
      '${_lineas}_flechas',
      ml.SymbolLayerProperties(
        iconImage: const ['get', 'flecha'],
        symbolPlacement: 'line',
        symbolSpacing: _espacioFlechas,
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        // Crecen con la línea, pero de lejos se achican menos que ella: tienen
        // que seguir leyéndose.
        iconSize: const [
          'interpolate',
          ['linear'],
          ['zoom'],
          13,
          0.75,
          15,
          1,
          18,
          1.6,
        ],
        // Hacia abajo de una flecha que apunta a la derecha es la derecha de
        // su sentido: el lado de su carril. MapLibre multiplica este corrimiento
        // por el tamaño del ícono, así que sigue al carril en cualquier zoom.
        iconOffset: const [
          'case',
          [
            '==',
            ['get', 'carril'],
            MapLine.ownLane,
          ],
          [
            'literal',
            [0, MapLine.laneOffset],
          ],
          [
            'literal',
            [0, 0],
          ],
        ],
      ),
      belowLayerId: debajoDe,
      filter: ['has', 'flecha'],
      // Más lejos, en una línea de pocos píxeles, serían puro ruido.
      minzoom: 13,
      enableInteraction: false,
    );
    // Las líneas punteadas se renderizan con un símbolo circular cada
    // [_espacioPuntos] para garantizar que el borde y el centro de cada punto
    // permanezcan perfectamente concéntricos en MapLibre Native.
    await map.addSymbolLayer(
      _lineas,
      '${_lineas}_puntos',
      const ml.SymbolLayerProperties(
        iconImage: ['get', 'icono'],
        symbolPlacement: 'line',
        symbolSpacing: _espacioPuntos,
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      belowLayerId: debajoDe,
      filter: ['get', 'punteada'],
      enableInteraction: false,
    );
    // Los nombres de calles van encima de las líneas, con un halo opaco para
    // que se lean. Sobre una línea continua el halo casi no se nota, pero
    // sobre la punteada borraba todos los puntos que quedaban bajo un nombre y
    // la ruta a pie parecía cortada. Esta copia invisible de los puntos va
    // encima de los nombres y sí cuenta para colocarlos: MapLibre ya no pone
    // un nombre donde taparía la ruta a pie, sino en otro tramo de la calle.
    await map.addSymbolLayer(
      _lineas,
      '${_lineas}_reserva',
      const ml.SymbolLayerProperties(
        iconImage: ['get', 'icono'],
        symbolPlacement: 'line',
        symbolSpacing: _espacioPuntos,
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: false,
        iconOpacity: 0,
      ),
      filter: ['get', 'punteada'],
      enableInteraction: false,
    );
    // Las insignias de las líneas, encima de los nombres de calles: donde va
    // una, MapLibre no pone un nombre. Entre ellas tampoco se tapan; si dos se
    // topan, gana la de la línea elegida (la última de la lista).
    await map.addSymbolLayer(
      _lineas,
      _insignias,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'insignia'],
        iconOpacity: ['get', 'opacidadInsignia'],
        symbolPlacement: 'line',
        symbolSpacing: _espacioInsignias,
        iconRotationAlignment: 'viewport',
        iconPadding: 6,
        symbolSortKey: ['-', ordenado],
      ),
      filter: ['has', 'insignia'],
      minzoom: 11,
      enableInteraction: true,
    );

    await map.addGeoJsonSource(_circulos, vacio);
    await map.addCircleLayer(
      _circulos,
      _circulos,
      ml.CircleLayerProperties(
        // Metros a píxeles: en MapLibre el mundo mide 512·2^zoom píxeles, así
        // que el radio en píxeles se duplica con cada nivel de zoom.
        // `r0` es el radio en el zoom 0 (ver `_circulosGeoJson`).
        circleRadius: [
          'interpolate',
          ['exponential', 2],
          ['zoom'],
          0,
          ['get', 'r0'],
          24,
          [
            '*',
            ['get', 'r0'],
            16777216,
          ],
        ],
        circleColor: ['get', 'color'],
        circleStrokeColor: ['get', 'colorBorde'],
        circleStrokeWidth: ['get', 'borde'],
        circlePitchAlignment: 'map',
      ),
      belowLayerId: debajoDe,
      enableInteraction: false,
    );

    await map.addGeoJsonSource(_pulso, vacio);
    await map.addCircleLayer(
      _pulso,
      _pulso,
      _propiedadesPulso(0, 0, const Color(0x00000000)),
      belowLayerId: debajoDe,
      enableInteraction: false,
    );

    // Los que se esconden si se tapan, debajo de los que se ven siempre. Sí
    // les quitan el lugar a los nombres de calles.
    await map.addGeoJsonSource(_ocultables, vacio);
    await map.addSymbolLayer(
      _ocultables,
      _ocultables,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'icono'],
        iconOpacity: ['get', 'opacidad'],
        symbolSortKey: ordenado,
      ),
    );

    await map.addGeoJsonSource(_marcadores, vacio);
    await map.addSymbolLayer(
      _marcadores,
      _marcadores,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'icono'],
        iconOpacity: ['get', 'opacidad'],
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        symbolSortKey: ordenado,
      ),
    );

    // Los vehículos, encima de los marcadores: lo que se mueve no queda
    // debajo de lo que está quieto. Son tres capas: el disco, acostado en el
    // suelo también con la cámara inclinada del chofer; el auto, de pie, con
    // el cuadro que toca según hacia dónde va (ver [CarSprite]); y su etiqueta.
    await map.addGeoJsonSource(_vehiculos, vacio);
    await map.addSymbolLayer(
      _vehiculos,
      _vehiculos,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'icono'],
        iconOpacity: ['get', 'opacidad'],
        iconSize: _tamanoVehiculos,
        iconRotationAlignment: 'map',
        iconPitchAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        symbolSortKey: ordenado,
      ),
    );
    await map.addSymbolLayer(
      _vehiculos,
      _autos,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'auto'],
        iconOpacity: ['get', 'opacidad'],
        iconSize: _tamanoVehiculos,
        iconRotationAlignment: 'viewport',
        iconPitchAlignment: 'viewport',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        symbolSortKey: ordenado,
      ),
    );
    await map.addSymbolLayer(
      _vehiculos,
      _etiquetas,
      ml.SymbolLayerProperties(
        iconImage: ['get', 'etiqueta'],
        iconOpacity: ['get', 'opacidad'],
        iconSize: _tamanoVehiculos,
        iconAnchor: 'top',
        iconOffset: const [0, _bajoElAuto],
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        symbolSortKey: ordenado,
      ),
      filter: ['has', 'etiqueta'],
      // Más lejos no se leen, y el anillo del auto ya dice qué línea es.
      minzoom: 12,
    );
  }

  void _alTocar(
    math.Point<double> point,
    ml.LatLng coordinates,
    String id,
    String layerId,
    ml.Annotation? annotation,
  ) {
    if (layerId == _lineas || layerId == _insignias) {
      // El id es `linea_<posición en la lista>` (ver `_lineasGeoJson`).
      final lines = widget.lines;
      final i = int.tryParse(id.replaceFirst('linea_', ''));
      if (i != null && i >= 0 && i < lines.length) lines[i].onTap?.call();
      return;
    }
    if (layerId == _vehiculos || layerId == _autos || layerId == _etiquetas) {
      for (final vehiculo in widget.vehicles) {
        if (vehiculo.id == id) {
          vehiculo.onTap?.call();
          return;
        }
      }
      return;
    }
    if (layerId != _marcadores && layerId != _ocultables) return;
    for (final marker in widget.markers) {
      if (marker.id == id) {
        marker.onTap?.call();
        return;
      }
    }
  }

  void _alMantenerPresionado(math.Point<double> point, ml.LatLng coordinates) {
    widget.onLongPress?.call(
      LatLng(coordinates.latitude, coordinates.longitude),
    );
  }

  void _alQuedarQuieta() {
    if (_accesible) unawaited(_actualizarSemanticas());
    if (_map?.cameraPosition case final camara?) {
      final c = camara.target;
      widget.onCameraIdle?.call(LatLng(c.latitude, c.longitude));
      // Cómo quedó al final, por si el último movimiento no lo trajo.
      _alMoverCamara(camara);
    }
  }

  void _alMoverCamara(ml.CameraPosition posicion) {
    _avisarRumbo(posicion.bearing);
    // Al girar o inclinar el mapa, los autos se ven desde otro lado. Al
    // moverlo o acercarlo, no: ahí no hay nada que reenviar.
    if ((posicion.bearing - _camaraAutos.rumbo).abs() < 1 &&
        (posicion.tilt - _camaraAutos.inclinacion).abs() < 1) {
      return;
    }
    _camaraAutos = (rumbo: posicion.bearing, inclinacion: posicion.tilt);
    if (widget.vehicles.isNotEmpty) _pintarVehiculos();
  }

  void _avisarRumbo(double rumbo) {
    if ((rumbo - _rumbo).abs() < 0.1) return;
    _rumbo = rumbo;
    widget.onBearingChanged?.call(rumbo);
  }

  // --- Datos de la app -----------------------------------------------------

  /// Envía a MapLibre lo que cambió. Las llamadas al mapa son asíncronas: si
  /// llega otro cambio mientras tanto, se envía al terminar, con los datos
  /// más recientes.
  void _sincronizar() {
    if (!_estiloListo || _map == null) return;
    if (_sincronizando) {
      _pendiente = true;
      return;
    }
    _sincronizando = true;
    unawaited(() async {
      try {
        do {
          _pendiente = false;
          await _enviar(_map!);
        } while (_pendiente && mounted && _estiloListo && _map != null);
      } catch (e) {
        // El mapa se cerró o cambió de estilo a mitad del envío; la próxima
        // carga del estilo vuelve a enviar todo.
        debugPrint('AppMap: no se pudo actualizar el mapa: $e');
      } finally {
        _sincronizando = false;
      }
    }());
  }

  Future<void> _enviar(ml.MapLibreMapController map) async {
    final generacion = _generacion;
    bool vigente() => _estiloListo && generacion == _generacion;

    final markers = widget.markers;
    final iconos = <MapImage>[
      for (final marker in markers) marker.icon,
      for (final vehiculo in widget.vehicles) ...[vehiculo.icon, ?vehiculo.tag],
      if (widget.vehicles.isNotEmpty) ...CarSprite.all,
      for (final line in widget.lines) ...[
        if (line.dotted) line.dotIcon,
        ?line.badge,
        if (line.arrows) LineArrow.de(line),
      ],
    ];
    for (final icono in iconos) {
      if (_imagenes.contains(icono.key)) continue;
      if (_png.length >= 256) _png.clear();
      final cacheKey = '${icono.key}@$_densidad';
      final png = await _png.putIfAbsent(
        cacheKey,
        () => icono.toPng(_densidad),
      );
      if (!vigente()) return;
      await map.addImage(icono.key, png);
      if (!vigente()) return;
      _imagenes.add(icono.key);
    }

    final pulso = widget.pulse;
    final fuentes = {
      _lineas: _lineasGeoJson(widget.lines),
      _circulos: _circulosGeoJson(widget.circles),
      _marcadores: _marcadoresGeoJson([
        for (final m in markers)
          if (!m.collides) m,
      ]),
      _ocultables: _marcadoresGeoJson([
        for (final m in markers)
          if (m.collides) m,
      ]),
      _pulso: {
        'type': 'FeatureCollection',
        'features': [if (pulso != null) _punto('pulso', pulso.point, const {})],
      },
    };
    for (final MapEntry(key: id, value: datos) in fuentes.entries) {
      final texto = jsonEncode(datos);
      if (_enviado[id] == texto) continue;
      if (!vigente()) return;
      await map.setGeoJsonSource(id, datos);
      if (!vigente()) return;
      _enviado[id] = texto;
    }
    // Los vehículos van aparte, porque se mueven solos entre un cambio y
    // otro. Recién ahora están sus imágenes en el mapa.
    _pintarVehiculos();
    _animarVehiculos();
  }

  static Map<String, dynamic> _punto(
    String id,
    LatLng p,
    Map<String, dynamic> properties,
  ) => {
    'type': 'Feature',
    // En Android el id tiene que ir en la raíz: es lo que llega al tocar.
    'id': id,
    'properties': properties,
    'geometry': {
      'type': 'Point',
      'coordinates': [p.longitude, p.latitude],
    },
  };

  /// Un NaN haría fallar el JSON entero, y con él todo lo demás del mapa.
  static bool _finito(LatLng p) => p.latitude.isFinite && p.longitude.isFinite;

  static Map<String, dynamic> _lineasGeoJson(List<MapLine> lines) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, line) in lines.indexed)
        if (line.points.where(_finito).length > 1)
          {
            'type': 'Feature',
            'id': 'linea_$i',
            'properties': {
              'color': _css(line.color),
              'colorBorde': _css(line.borderColor),
              'ancho': line.width,
              'borde': line.borderWidth,
              'orden': i,
              'punteada': line.dotted,
              'carril': line.lane,
              'sombra': line.shadow,
              if (line.arrows) 'flecha': LineArrow.de(line).key,
              if (line.dotted) 'icono': line.dotIcon.key,
              if (line.badge case final badge?) ...{
                'insignia': badge.key,
                'opacidadInsignia': line.badgeOpacity,
              },
            },
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final p in line.points)
                  if (_finito(p)) [p.longitude, p.latitude],
              ],
            },
          },
    ],
  };

  static Map<String, dynamic> _circulosGeoJson(List<MapCircle> circles) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, c) in circles.indexed)
        if (_finito(c.center))
          _punto('circulo_$i', c.center, {
            'r0': circleRadiusAtZoom0(c.radiusMeters, c.center.latitude),
            'color': _css(c.color),
            'colorBorde': _css(c.borderColor),
            'borde': c.borderWidth,
          }),
    ],
  };

  static Map<String, dynamic> _marcadoresGeoJson(List<MapMarker> markers) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, m) in markers.indexed)
        if (_finito(m.point))
          _punto(m.id, m.point, {
            'icono': m.icon.key,
            'opacidad': m.opacity,
            'orden': i,
          }),
    ],
  };

  static String _css(Color c) =>
      'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, '
      '${(c.b * 255).round()}, ${c.a.toStringAsFixed(3)})';

  // --- Vehículos -----------------------------------------------------------

  /// Anota hacia dónde tiene que ir cada vehículo. Uno nuevo aparece en su
  /// lugar; uno que ya estaba parte de donde va dibujado en este momento, y
  /// tarda en llegar lo que tardó en llegar su posición nueva: así se mueve
  /// sin detenerse entre una y otra.
  void _actualizarVehiculos() {
    final ahora = DateTime.now();
    final vigentes = <String>{};
    for (final vehiculo in widget.vehicles) {
      vigentes.add(vehiculo.id);
      final antes = _deslizamientos[vehiculo.id];
      if (antes != null &&
          antes.hasta == vehiculo.point &&
          antes.rumboHasta == vehiculo.heading) {
        continue;
      }
      final quieto = _Deslizamiento.quieto(
        vehiculo.point,
        vehiculo.heading,
        ahora,
      );
      if (antes == null || !widget.animateVehicles) {
        _deslizamientos[vehiculo.id] = quieto;
        continue;
      }
      final (desde, rumbo) = antes.en(ahora);
      final salto = metrosEntre(desde, vehiculo.point);
      if (!salto.isFinite || salto > _saltoMaximo) {
        _deslizamientos[vehiculo.id] = quieto;
        continue;
      }
      final espera = ahora.difference(antes.inicio).inMilliseconds;
      _deslizamientos[vehiculo.id] = _Deslizamiento(
        desde: desde,
        hasta: vehiculo.point,
        rumboDesde: rumbo,
        rumboHasta: vehiculo.heading,
        inicio: ahora,
        // Sin moverse sólo gira. Si no, entre 0,8 y 4 s: una posición que
        // demoró más (el auto estuvo detenido) no se alcanza a paso de tortuga.
        duracion: salto == 0
            ? _Deslizamiento.giro
            : Duration(milliseconds: espera.clamp(800, 4000)),
      );
    }
    _deslizamientos.removeWhere((id, _) => !vigentes.contains(id));
  }

  /// Echa a andar el reloj si algún vehículo todavía no llega a su lugar. Sólo
  /// con el mapa listo: en los tests y en el escritorio no hay a quién
  /// enviarle nada, y un reloj andando no los dejaría terminar.
  void _animarVehiculos() {
    if (_map == null || !_estiloListo || _reloj.isActive) return;
    final ahora = DateTime.now();
    if (_deslizamientos.values.every((d) => d.terminado(ahora))) return;
    _ultimoCuadro = Duration.zero;
    _reloj.start();
  }

  void _alAvanzar(Duration transcurrido) {
    if (transcurrido - _ultimoCuadro < _cuadro) return;
    _ultimoCuadro = transcurrido;
    // El último cuadro los deja a todos en su lugar exacto.
    final ahora = DateTime.now();
    if (_deslizamientos.values.every((d) => d.terminado(ahora))) _reloj.stop();
    _pintarVehiculos();
  }

  /// Envía al mapa dónde va cada vehículo en este momento. Si el envío
  /// anterior todavía no termina, queda uno pendiente con lo más reciente: no
  /// se acumulan llamadas.
  void _pintarVehiculos() {
    final map = _map;
    if (map == null || !_estiloListo) return;
    if (_pintandoVehiculos) {
      _vehiculosPendientes = true;
      return;
    }
    final vehiculos = widget.vehicles;
    // Sus imágenes las agrega `_enviar`, que al terminar vuelve a llamar acá.
    if (vehiculos.isNotEmpty &&
        !CarSprite.all.every((auto) => _imagenes.contains(auto.key))) {
      return;
    }
    for (final v in vehiculos) {
      if (!_imagenes.contains(v.icon.key)) return;
      if (v.tag case final tag? when !_imagenes.contains(tag.key)) return;
    }
    final datos = _vehiculosGeoJson(vehiculos, DateTime.now());
    final texto = jsonEncode(datos);
    if (_enviado[_vehiculos] == texto) return;

    final generacion = _generacion;
    _pintandoVehiculos = true;
    map
        .setGeoJsonSource(_vehiculos, datos)
        .then((_) {
          if (generacion == _generacion) _enviado[_vehiculos] = texto;
        })
        .catchError((Object _) {})
        .whenComplete(() {
          _pintandoVehiculos = false;
          if (_vehiculosPendientes && mounted) {
            _vehiculosPendientes = false;
            _pintarVehiculos();
          }
        });
  }

  Map<String, dynamic> _vehiculosGeoJson(
    List<MapVehicle> vehiculos,
    DateTime ahora,
  ) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, v) in vehiculos.indexed)
        if (_deslizamientos[v.id]?.en(ahora) case (
          final punto,
          final rumbo,
        ) when _finito(punto))
          _punto(v.id, punto, {
            'icono': v.icon.key,
            'auto': CarSprite.para(
              heading: rumbo,
              bearing: _camaraAutos.rumbo,
              tilt: _camaraAutos.inclinacion,
            ).key,
            'escala': v.icon.scale,
            'opacidad': v.opacity,
            'orden': i,
            if (v.tag case final tag?) 'etiqueta': tag.key,
          }),
    ],
  };

  // --- Pulso ---------------------------------------------------------------

  void _actualizarPulso() {
    final animar = widget.pulse != null && _estiloListo;
    if (animar && !_animacion.isAnimating) {
      _animacion.repeat();
    } else if (!animar && _animacion.isAnimating) {
      _animacion
        ..stop()
        ..reset();
    }
  }

  /// Un cuadro del pulso. Si el anterior todavía no llega al mapa, se salta:
  /// así nunca se acumulan llamadas.
  void _pintarPulso() {
    final map = _map;
    final pulso = widget.pulse;
    if (map == null || pulso == null || !_estiloListo || _pintandoPulso) {
      return;
    }
    final t = _animacion.value;
    final radio =
        pulso.fromRadius +
        (pulso.toRadius - pulso.fromRadius) * Curves.easeOut.transform(t);
    final opacidad = 0.55 * (1 - Curves.easeIn.transform(t));
    _pintandoPulso = true;
    map
        .setLayerProperties(
          _pulso,
          _propiedadesPulso(radio, opacidad, pulso.color),
        )
        .catchError((Object _) {})
        .whenComplete(() => _pintandoPulso = false);
  }

  static ml.CircleLayerProperties _propiedadesPulso(
    double radio,
    double opacidad,
    Color color,
  ) => ml.CircleLayerProperties(
    circleRadius: radio,
    circleOpacity: opacidad,
    circleColor: _css(color.withValues(alpha: 1)),
    circlePitchAlignment: 'map',
  );

  // --- Navegación ----------------------------------------------------------

  /// Lleva la flecha y la cámara a lo que pide [AppMap.navigation]. Como las
  /// fuentes: si llega otro cambio mientras tanto, se aplica al terminar.
  void _sincronizarNavegacion() {
    if (!_estiloListo || _map == null || widget.navigation == null) return;
    if (_navegando) {
      _navegacionPendiente = true;
      return;
    }
    _navegando = true;
    unawaited(() async {
      try {
        do {
          _navegacionPendiente = false;
          await _aplicarNavegacion(_map!);
        } while (_navegacionPendiente && mounted && _estiloListo);
      } catch (e) {
        debugPrint('AppMap: no se pudo actualizar la navegación: $e');
      } finally {
        _navegando = false;
      }
    }());
  }

  Future<void> _aplicarNavegacion(ml.MapLibreMapController map) async {
    final nav = widget.navigation;
    if (nav == null) return;
    final generacion = _generacion;
    bool vigente() => mounted && _estiloListo && generacion == _generacion;

    // La posición primero: el seguimiento parte de ella.
    final fix = nav.fix;
    if (fix != null && fix != _fixEnviado) {
      await map.updateManualLocation(
        ml.ManualLocationUpdate(
          target: _ml(fix.point),
          bearing: fix.heading,
          speed: fix.speed,
          horizontalAccuracy: fix.accuracy,
          timestamp: fix.time,
        ),
      );
      if (!vigente()) return;
      _fixEnviado = fix;
    }
    final punto = _fixEnviado?.point;
    if (punto == null) return;

    final navegando = nav.follow == MapFollow.navigation;
    final margen = navegando ? nav.insets : EdgeInsets.zero;
    final cambiaModo = nav.follow != _seguimiento;
    final cambiaZoom =
        nav.follow != MapFollow.none && nav.zoom != _zoomSeguimiento;
    // El panel de abajo cambia de alto al iniciar el turno, por ejemplo.
    final cambiaMargen = nav.follow != MapFollow.none && margen != _margen;
    if (!cambiaModo && !cambiaZoom && !cambiaMargen) return;

    // MapLibre no deja mover la cámara mientras sigue a la flecha (cualquier
    // movimiento suelta el seguimiento; sólo la inclinación tiene su propia
    // llamada). Así que se suelta, se lleva la cámara a donde tiene que estar y
    // se vuelve a seguir. Con el zoom pasa pocas veces: la pantalla lo cambia
    // por tramos de velocidad.
    _cambioPropio = DateTime.now();
    await map.updateMyLocationTrackingMode(ml.MyLocationTrackingMode.none);
    if (!vigente()) return;
    _seguimiento = MapFollow.none;
    if (nav.follow == MapFollow.none) {
      _zoomSeguimiento = null;
      return;
    }

    final rapido = Duration(milliseconds: cambiaModo ? 900 : 700);
    // El margen también es un movimiento de cámara: va con el seguimiento
    // suelto.
    if (margen != _margen) {
      await map.updateContentInsets(margen, true);
      if (!vigente()) return;
      _margen = margen;
    }
    await map.animateCamera(
      cambiaModo
          ? ml.CameraUpdate.newCameraPosition(
              ml.CameraPosition(
                target: _ml(punto),
                zoom: nav.zoom,
                // Al pasar a navegación, de frente hacia donde va; al salir,
                // plano y con el norte arriba.
                bearing: navegando
                    ? (_fixEnviado?.heading ?? map.cameraPosition?.bearing ?? 0)
                    : 0,
                tilt: navegando ? nav.tilt : 0,
              ),
            )
          : ml.CameraUpdate.zoomTo(nav.zoom),
      duration: rapido,
    );
    if (!vigente()) return;
    _cambioPropio = DateTime.now();
    await map.updateMyLocationTrackingMode(
      navegando
          ? ml.MyLocationTrackingMode.trackingGps
          : ml.MyLocationTrackingMode.tracking,
    );
    if (!vigente()) return;
    if (navegando) {
      // Por si volver a seguir la enderezó.
      try {
        await map.setTrackingCameraOptions(
          tilt: nav.tilt.clamp(0, 60).toDouble(),
          duration: const Duration(milliseconds: 300),
        );
      } catch (_) {
        // El seguimiento todavía estaba cambiando: queda la del movimiento.
      }
    }
    if (!vigente()) return;
    _seguimiento = nav.follow;
    _zoomSeguimiento = nav.zoom;
  }

  /// MapLibre soltó el seguimiento. Si no fue la app, fue un gesto que el
  /// [Listener] no alcanzó a ver (un doble toque para acercar, por ejemplo).
  void _alSoltarseSeguimiento() {
    final nav = widget.navigation;
    if (nav == null || nav.follow == MapFollow.none) return;
    if (DateTime.now().difference(_cambioPropio) < const Duration(seconds: 2)) {
      return;
    }
    _seguimiento = MapFollow.none;
    widget.onUserGesture?.call();
  }

  // --- Lector de pantalla --------------------------------------------------

  /// Con TalkBack activo, un botón invisible encima de cada marcador y de cada
  /// vehículo con su descripción: son imágenes dentro del mapa nativo y el
  /// lector de pantalla no las ve. Se ubican cada vez que la cámara se detiene.
  Future<void> _actualizarSemanticas() async {
    final map = _map;
    if (map == null || !_estiloListo) return;
    final conEtiqueta = [
      for (final m in widget.markers)
        if ((m.semanticLabel, m.onTap) case (final texto?, final alTocar?))
          (texto: texto, alTocar: alTocar, donde: m.point),
      for (final v in widget.vehicles)
        if ((v.semanticLabel, v.onTap) case (final texto?, final alTocar?))
          (texto: texto, alTocar: alTocar, donde: v.point),
    ];
    List<math.Point<num>> puntos;
    try {
      puntos = await map.toScreenLocationBatch(
        conEtiqueta.map((e) => _ml(e.donde)),
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    // En Android llegan en píxeles físicos; en iOS y la web, lógicos.
    final escala = !kIsWeb && Platform.isAndroid ? _densidad : 1.0;
    setState(() {
      _semanticas = [
        for (final (i, e) in conEtiqueta.indexed)
          (
            texto: e.texto,
            alTocar: e.alTocar,
            punto: Offset(puntos[i].x / escala, puntos[i].y / escala),
          ),
      ];
    });
  }

  // --- Gestos --------------------------------------------------------------

  void _alTocarPantalla(PointerDownEvent event) {
    _inicioGesto = event.position;
    _gestoAvisado = false;
  }

  void _alArrastrar(PointerMoveEvent event) {
    final inicio = _inicioGesto;
    if (inicio == null || _gestoAvisado) return;
    if ((event.position - inicio).distance > kTouchSlop) {
      _gestoAvisado = true;
      widget.onUserGesture?.call();
    }
  }

  // --- Widget --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    _densidad = MediaQuery.devicePixelRatioOf(context);
    final accesible = MediaQuery.accessibleNavigationOf(context);
    if (accesible != _accesible) {
      _accesible = accesible;
      if (accesible) {
        unawaited(_actualizarSemanticas());
      } else {
        _semanticas = const [];
      }
    }

    final atribucion = switch (widget.attributionAlignment) {
      final esquina? => MapAttribution(style: widget.style, alignment: esquina),
      null => null,
    };
    if (!AppMap.supported || !_basemap.isReady) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: scheme.surfaceContainerHighest),
          ?atribucion,
        ],
      );
    }

    final estilo = _basemap.style(
      widget.style,
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
    if (estilo != _estilo) {
      // MapLibre cambia el estilo en el mismo mapa y avisa al terminar
      // (`_alCargarEstilo`); mientras tanto no se le envía nada.
      _estilo = estilo;
      _debajoDe = _basemap.labelsLayerId(
        widget.style,
        isDark: Theme.of(context).brightness == Brightness.dark,
      );
      _estiloListo = false;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: _alTocarPantalla,
          onPointerMove: _alArrastrar,
          child: ml.MapLibreMap(
            styleString: estilo,
            initialCameraPosition: ml.CameraPosition(
              target: _ml(widget.initialCenter),
              zoom: widget.initialZoom,
            ),
            onMapCreated: _alCrear,
            onStyleLoadedCallback: _alCargarEstilo,
            onMapLongClick: _alMantenerPresionado,
            onCameraIdle: _alQuedarQuieta,
            onCameraMove: _alMoverCamara,
            // Los autos se dibujan según desde dónde se los mira.
            trackCameraPosition: true,
            cameraTargetBounds: ml.CameraTargetBounds(
              ml.LatLngBounds(
                southwest: _ml(kChileBounds.southWest),
                northeast: _ml(kChileBounds.northEast),
              ),
            ),
            minMaxZoomPreference: const ml.MinMaxZoomPreference(
              kMinZoom,
              kMaxZoom,
            ),
            rotateGesturesEnabled: widget.rotateGesturesEnabled,
            tiltGesturesEnabled: false,
            // La pantalla del pasajero tiene su propio botón de brújula.
            compassEnabled: false,
            // La flecha de navegación: la de MapLibre, alimentada con las
            // posiciones de la app (ver [MapNavigation]).
            myLocationEnabled: widget.navigation != null,
            locationSource: widget.navigation != null
                ? const ml.ManualLocationSource()
                : const ml.PlatformLocationSource(),
            myLocationRenderMode: widget.navigation != null
                ? ml.MyLocationRenderMode.gps
                : ml.MyLocationRenderMode.normal,
            onCameraTrackingDismissed: _alSoltarseSeguimiento,
            // El crédito lo muestra [MapAttribution], siempre a la vista; el
            // botón "i" de MapLibre queda fuera de la pantalla.
            attributionButtonMargins: const math.Point(-1000, -1000),
            // Sin las capas de anotaciones de maplibre_gl: la app dibuja con
            // las suyas.
            annotationOrder: const [],
            foregroundLoadColor: scheme.surfaceContainerHighest,
          ),
        ),
        for (final semantica in _semanticas)
          Positioned(
            left: semantica.punto.dx - 24,
            top: semantica.punto.dy - 24,
            width: 48,
            height: 48,
            child: Semantics(
              button: true,
              label: semantica.texto,
              onTap: semantica.alTocar,
              child: const SizedBox.expand(),
            ),
          ),
        ?atribucion,
      ],
    );
  }
}
