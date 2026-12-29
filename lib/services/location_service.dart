import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/segundo_plano.dart';

/// Motivo por el que no hay posición del usuario.
enum LocationIssue { none, disabledByPreference, serviceDisabled, denied }

/// Velocidad desde la que el rumbo del GPS vale algo, en m/s (5,4 km/h). Más
/// lento, el GPS calcula el rumbo con el ruido de la posición y gira al azar.
const double kVelocidadConRumbo = 1.5;

/// El rumbo que hay que mostrar con un arreglo nuevo del GPS: el [heading] del
/// arreglo si es confiable, si no el [anterior].
///
/// Un auto detenido no cambia de dirección: sin esto la flecha de navegación
/// apuntaba al norte en cada semáforo. [headingAccuracy] menor o igual a cero
/// es "no informada" (Android antes de la 8.0); mayor a 45° no sirve.
double? rumboConfiable({
  required double speed,
  required double heading,
  required double headingAccuracy,
  double? anterior,
}) {
  if (!speed.isFinite || speed < kVelocidadConRumbo) return anterior;
  if (!heading.isFinite || heading < 0 || heading > 360) return anterior;
  if (headingAccuracy.isFinite && headingAccuracy > 45) return anterior;
  return heading % 360;
}

/// Dueño único del GPS del teléfono.
///
/// Centraliza la suscripción al plugin `geolocator` para evitar dos
/// limitaciones de la plataforma nativa:
///
///  * **geolocator mantiene un solo stream de posiciones** y, mientras siga
///    vivo, ignora los `locationSettings` de quien lo pide después. Al
///    centralizar el stream aquí, la transición a modo conductor
///    ([setDriverMode]) cancela y reabre la suscripción con los ajustes del
///    turno.
///  * **geolocator guarda un solo callback de permiso.** Al exponer
///    [ensurePermission] con un `Future` compartido en vuelo, las pantallas
///    que solicitan ubicación simultáneamente en el arranque comparten la
///    misma solicitud sin pisarse.
///
/// Las pantallas escuchan este servicio y la telemetría se suscribe a
/// [positions].
///
/// En turno, además, vigila que el GPS siga dando posiciones: si se corta o se
/// queda callado, avisa ([gpsPerdido]) y lo reabre solo, también con la app en
/// segundo plano. Lo que mantiene viva a la app mientras tanto es el servicio
/// en primer plano del turno ([SegundoPlano.iniciarServicio]).
class LocationService extends ChangeNotifier with WidgetsBindingObserver {
  LocationService._();
  static final LocationService instance = LocationService._();

  final _prefs = PreferencesService.instance;

  LatLng? _position;
  LatLng? _defaultPassengerPosition;
  double? _accuracy;
  double? _speed;
  double? _heading;
  LocationIssue _issue = LocationIssue.none;
  bool _driverMode = false;
  bool _started = false;

  /// Cuánto puede pasar en turno sin una posición antes de darlo por perdido.
  /// En turno llega una por segundo, también con el auto detenido.
  static const Duration esperaSinGps = Duration(seconds: 15);

  /// Lo que se espera antes de cada intento de reabrir el GPS: seguidos al
  /// principio y después cada medio minuto, para no gastar batería en un
  /// túnel o con el GPS apagado.
  static const List<Duration> esperasReintento = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
    Duration(seconds: 30),
  ];

  bool _gpsPerdido = false;
  int _reintentos = 0;
  Timer? _vigia;
  Timer? _reintento;
  bool _servicioEncendido = false;

  StreamSubscription<Position>? _sub;
  final StreamController<Position> _positions =
      StreamController<Position>.broadcast();
  Future<LocationIssue>? _permissionInFlight;

  /// Los reinicios del stream se encadenan: dos cambios seguidos de modo no
  /// pueden dejar dos suscripciones abiertas contra el plugin.
  Future<void> _restartChain = Future<void>.value();

  /// Última posición válida conocida. `null` mientras no hay ninguna o si el
  /// usuario apagó la ubicación en Preferencias.
  LatLng? get position => _position;

  /// Precisión de [position], en metros.
  double? get accuracy => _accuracy;

  /// Velocidad del último arreglo, en m/s.
  double? get speed => _speed;

  /// Hacia dónde se mueve el usuario, en grados desde el norte: el último rumbo
  /// confiable ([rumboConfiable]), que se mantiene mientras está detenido.
  double? get heading => _heading;

  /// Hora del último arreglo.
  DateTime? get timestamp => _timestamp;
  DateTime? _timestamp;

  LocationIssue get issue => _issue;

  /// Si el GPS está configurado para el turno del chofer.
  bool get driverMode => _driverMode;

  /// En turno, si el GPS dejó de dar posiciones: los pasajeros ven al colectivo
  /// quieto donde estaba, y el chofer tiene que saberlo.
  bool get gpsPerdido => _driverMode && _gpsPerdido;

  /// Cada posición nueva del GPS, sin la siembra inicial de
  /// `getLastKnownPosition`: la telemetría no debe publicar una posición vieja
  /// como si fuera actual. Al perderse el GPS emite un error, uno por corte.
  Stream<Position> get positions => _positions.stream;

  /// Fija una ubicación por defecto para el pasajero (p. ej. el centro de
  /// Quilpué) para poder visualizar de inmediato los vehículos y el radar de
  /// aparición de recorridos aunque el GPS esté apagado o fuera de la comuna.
  void setDefaultPassengerPosition(LatLng? position) {
    _defaultPassengerPosition = position;
    if (!_driverMode && _wantsStream && _position == null && position != null) {
      _position = position;
      _accuracy ??= 15;
      notifyListeners();
    }
  }

  /// Abre el GPS según las preferencias. Se llama una vez desde `main()`.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _prefs.addListener(_onPrefsChanged);
    WidgetsBinding.instance.addObserver(this);
    await _restart();
  }

  /// Al volver a la app se reintenta si faltaba el GPS o el permiso: lo normal
  /// es que el usuario haya ido a los ajustes del teléfono justamente a eso, y
  /// antes tenía que volver a tocar "Reintentar" o el botón de centrar.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_issue == LocationIssue.serviceDisabled ||
        _issue == LocationIssue.denied ||
        gpsPerdido) {
      unawaited(_restart());
    }
  }

  /// Vuelve a intentar: tras activar el GPS o conceder el permiso desde los
  /// ajustes del teléfono.
  Future<void> retry() => _restart();

  /// Configura el GPS para el turno del chofer ([enabled]) o para el pasajero.
  ///
  /// Devuelve el problema de ubicación que impidió abrirlo, o
  /// [LocationIssue.none] si quedó funcionando.
  Future<LocationIssue> setDriverMode(bool enabled) async {
    if (_driverMode != enabled || _sub == null) {
      _driverMode = enabled;
      await _restart();
    }
    return _issue;
  }

  /// Pide permiso de ubicación una sola vez aunque varios lo pidan a la vez:
  /// todos comparten la misma solicitud en curso.
  Future<LocationIssue> ensurePermission() => _permissionInFlight ??=
      _checkPermission().whenComplete(() => _permissionInFlight = null);

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  // --- Interno ---------------------------------------------------------------

  /// El turno necesita el GPS aunque el pasajero lo tenga apagado en
  /// Preferencias; en la práctica `TurnoService` ya baja el turno cuando eso
  /// pasa, así que es sólo un orden de evaluación.
  bool get _wantsStream => _driverMode || _prefs.locationTracking;

  void _onPrefsChanged() {
    final abierto = _sub != null;
    if (_wantsStream != abierto) unawaited(_restart());
  }

  /// [automatico] es un reintento del turno: comprueba el permiso sin pedirlo,
  /// porque puede correr sin nadie mirando la pantalla.
  Future<void> _restart({bool automatico = false}) {
    final next = _restartChain.then((_) => _doRestart(automatico: automatico));
    _restartChain = next.catchError((Object e) {
      debugPrint('LocationService: no se pudo reiniciar el GPS: $e');
    });
    return _restartChain;
  }

  Future<void> _doRestart({required bool automatico}) async {
    // El turno pudo terminar mientras este reintento esperaba su lugar.
    if (automatico && !_driverMode) return;
    _soltarVigilancia();
    // Cancelar la única suscripción hace que geolocator descarte su stream
    // cacheado, y el próximo `getPositionStream` sí aplica la configuración
    // nueva.
    await _sub?.cancel();
    _sub = null;

    if (!_driverMode) {
      _gpsPerdido = false;
      _reintentos = 0;
      if (_servicioEncendido) {
        _servicioEncendido = false;
        await SegundoPlano.detenerServicio();
      }
    }

    if (!_wantsStream) {
      // Con la ubicación apagada no se muestra una posición vieja como si
      // fuera la actual.
      _position = null;
      _accuracy = null;
      _speed = null;
      _heading = null;
      _timestamp = null;
      _issue = LocationIssue.disabledByPreference;
      notifyListeners();
      return;
    }

    final issue = automatico
        ? await _checkPermission(pedir: false)
        : await ensurePermission();
    if (issue != LocationIssue.none) {
      if (_driverMode) _programarReintento();
      if (!_driverMode && _defaultPassengerPosition != null) {
        _position ??= _defaultPassengerPosition;
        _accuracy ??= 15;
      }
      _setIssue(issue);
      return;
    }

    // Mientras llega el primer arreglo (que en interiores puede tardar), la
    // última posición conocida ya sirve para centrar el mapa y ordenar las
    // líneas por cercanía.
    if (_position == null) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) _accept(last, fresh: false);
      } catch (_) {}
    }

    // Antes que el stream, y con el permiso ya concedido: sin él Android no
    // deja correr un servicio de ubicación. No se vuelve a encender en los
    // reintentos, porque desde el fondo Android tampoco deja.
    if (_driverMode && !_servicioEncendido) {
      final l10n = _textos;
      _servicioEncendido = await SegundoPlano.iniciarServicio(
        titulo: l10n.turnoNotificationTitle,
        texto: l10n.turnoNotificationText,
      );
    }

    _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      _accept,
      onError: (Object e) {
        debugPrint('LocationService: error del GPS: $e');
        _sub?.cancel();
        _sub = null;
        _setIssue(LocationIssue.serviceDisabled);
        if (_driverMode) {
          _perderGps(e);
          _programarReintento();
        }
      },
    );
    _setIssue(LocationIssue.none);
    _armarVigia();
  }

  // --- Vigilancia del GPS en turno -------------------------------------------

  static AppLocalizations get _textos =>
      lookupAppLocalizations(const Locale('es'));

  void _soltarVigilancia() {
    _vigia?.cancel();
    _vigia = null;
    _reintento?.cancel();
    _reintento = null;
  }

  /// Cada posición lo rearma; si se cumple, el GPS se quedó callado.
  void _armarVigia() {
    _vigia?.cancel();
    _vigia = !_driverMode
        ? null
        : Timer(esperaSinGps, () {
            _perderGps(
              TimeoutException('Sin posiciones del GPS', esperaSinGps),
            );
            _programarReintento();
          });
  }

  void _programarReintento() {
    _reintento?.cancel();
    final i = _reintentos < esperasReintento.length
        ? _reintentos
        : esperasReintento.length - 1;
    _reintentos++;
    _reintento = Timer(
      esperasReintento[i],
      () => unawaited(_restart(automatico: true)),
    );
  }

  void _perderGps(Object motivo) {
    if (_gpsPerdido) return;
    _gpsPerdido = true;
    // La telemetría lo registra en la auditoría del turno.
    _positions.addError(motivo);
    unawaited(SegundoPlano.actualizarServicio(_textos.turnoNotificationNoGps));
    notifyListeners();
  }

  void _recuperarGps() {
    _reintentos = 0;
    _reintento?.cancel();
    _reintento = null;
    if (!_gpsPerdido) return;
    _gpsPerdido = false;
    unawaited(SegundoPlano.actualizarServicio(_textos.turnoNotificationText));
  }

  Future<LocationIssue> _checkPermission({bool pedir = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationIssue.serviceDisabled;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && pedir) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return LocationIssue.denied;
      }
      return LocationIssue.none;
    } catch (e) {
      // En plataformas sin geolocator (Windows, web de escritorio) estas
      // llamadas lanzan.
      debugPrint('LocationService: no se pudo consultar el permiso: $e');
      return LocationIssue.serviceDisabled;
    }
  }

  LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        // En turno, un arreglo por segundo aunque el auto esté detenido: la
        // flecha de navegación se mueve con cada uno, y el silencio delata que
        // el GPS se cortó. La telemetría decide cuáles publica (ver
        // FirebaseTelemetriaService).
        distanceFilter: _driverMode ? 0 : 5,
        // Sin `foregroundNotificationConfig`: geolocator apaga ese servicio
        // cada vez que se reabre el stream, y desde el fondo Android no deja
        // volver a encenderlo. El del turno es propio (ver SegundoPlano).
        intervalDuration: _driverMode ? const Duration(seconds: 1) : null,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        // En turno también con el auto detenido: con un filtro de distancia,
        // un colectivo esperando en la garita se quedaba callado y a los tres
        // minutos desaparecía del mapa.
        distanceFilter: _driverMode ? 0 : 5,
        activityType: _driverMode
            ? ActivityType.automotiveNavigation
            : ActivityType.other,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: _driverMode,
        showBackgroundLocationIndicator: _driverMode,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );
  }

  void _accept(Position p, {bool fresh = true}) {
    final lat = p.latitude;
    final lng = p.longitude;
    // En emuladores o antes del primer arreglo real, Geolocator puede devolver
    // 0,0 o NaN, y un NaN rompe el mapa: sus puntos viajan a MapLibre como
    // JSON, que no admite NaN.
    if (!lat.isFinite || !lng.isFinite || (lat == 0.0 && lng == 0.0)) return;

    final candidato = LatLng(lat, lng);
    // Si hay una ubicación por defecto de pasajero (centro de Quilpué) y el GPS
    // reporta una coordenada fuera de la zona (> 10 km, p. ej. emulador en otra
    // ciudad), se mantiene al pasajero en la ubicación por defecto para probar
    // los vehículos y el radar de recorridos.
    if (!_driverMode && _defaultPassengerPosition != null) {
      final lejos =
          const Distance().as(
            LengthUnit.Kilometer,
            _defaultPassengerPosition!,
            candidato,
          ) >
          10;
      _position = lejos ? _defaultPassengerPosition : candidato;
    } else {
      _position = candidato;
    }
    _accuracy = p.accuracy;
    _speed = p.speed.isFinite && p.speed >= 0 ? p.speed : null;
    _heading = rumboConfiable(
      speed: p.speed,
      heading: p.heading,
      headingAccuracy: p.headingAccuracy,
      anterior: _heading,
    );
    _timestamp = p.timestamp;
    _issue = LocationIssue.none;
    if (fresh) {
      _recuperarGps();
      if (_sub != null) _armarVigia();
      _positions.add(p);
    }
    notifyListeners();
  }

  void _setIssue(LocationIssue issue) {
    if (_issue == issue) return;
    _issue = issue;
    notifyListeners();
  }

  /// Devuelve el servicio a su estado inicial. Sólo para tests.
  @visibleForTesting
  Future<void> debugReset() async {
    _soltarVigilancia();
    _gpsPerdido = false;
    _reintentos = 0;
    _servicioEncendido = false;
    _restartChain = Future.value();
    await _sub?.cancel();
    _sub = null;
    _prefs.removeListener(_onPrefsChanged);
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _driverMode = false;
    _defaultPassengerPosition = null;
    _position = null;
    _accuracy = null;
    _speed = null;
    _heading = null;
    _timestamp = null;
    _issue = LocationIssue.none;
    _permissionInFlight = null;
    _restartChain = Future<void>.value();
  }

  /// Fija la posición sin GPS. Sólo para tests de pantallas que la usan.
  @visibleForTesting
  void debugSetPosition(
    LatLng? position, {
    double? speed,
    double? heading,
    bool? gpsPerdido,
  }) {
    if (gpsPerdido != null) {
      _driverMode = gpsPerdido;
      _gpsPerdido = gpsPerdido;
    }
    _defaultPassengerPosition = null;
    _position = position;
    _speed = speed;
    _heading = heading;
    notifyListeners();
  }
}
