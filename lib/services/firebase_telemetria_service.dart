import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/rumbos_de_flota.dart';
import 'package:taxi1/services/session_log_service.dart';

/// Lo que se sabe de la flota en vivo en un momento dado.
@immutable
class TelemetriaState {
  const TelemetriaState({
    this.colectivos = const [],
    this.failed = false,
    this.loaded = false,
  });

  /// Unidades vigentes, ya sin las que llevan demasiado tiempo en silencio.
  final List<ColectivoActivo> colectivos;

  /// Si la última lectura de Realtime Database falló.
  final bool failed;

  /// Si ya llegó al menos una lectura (para no mostrar "no hay unidades"
  /// antes de saberlo).
  final bool loaded;
}

/// Servicio de publicación y lectura de posiciones en vivo de la flota.
///
/// Utiliza Firebase Realtime Database para absorber escrituras GPS de alta
/// frecuencia, gestión de desconexión (`onDisconnect`) y lectura reactiva
/// sincronizada con el reloj del servidor (`.info/serverTimeOffset`).
///
/// El inicio y término de la transmisión son coordinados por `TurnoService`.
class FirebaseTelemetriaService {
  FirebaseTelemetriaService._();
  static final FirebaseTelemetriaService instance =
      FirebaseTelemetriaService._();

  FirebaseDatabase get _rtdb => FirebaseDatabase.instance;
  DatabaseReference get _db => _rtdb.ref('colectivos_activos');

  // --- Lectura: una sola suscripción para toda la app -----------------------

  /// Estado compartido de la flota activa para todas las pantallas de la app.
  ValueListenable<TelemetriaState> get state => _state;
  final ValueNotifier<TelemetriaState> _state = ValueNotifier(
    const TelemetriaState(),
  );

  /// Intervalo mínimo entre emisiones hacia la interfaz para acotar el
  /// redibujado del mapa ante múltiples unidades transmitiendo en paralelo.
  static const Duration _throttle = Duration(seconds: 1);

  /// Intervalo de reevaluación periódica de vigencia para descartar unidades
  /// que dejaron de reportar señal aunque no lleguen nuevos eventos de red.
  static const Duration _refiltro = Duration(seconds: 15);

  StreamSubscription<DatabaseEvent>? _readSub;
  StreamSubscription<DatabaseEvent>? _offsetSub;
  Timer? _throttleTimer;
  Timer? _refiltroTimer;
  Timer? _retryTimer;
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  List<ColectivoActivo> _raw = const [];
  List<ColectivoActivo> _simulados = const [];
  final RumbosDeFlota _rumbos = RumbosDeFlota();
  bool _readFailed = false;
  bool _readLoaded = false;
  int _serverOffsetMs = 0;

  /// Hora del servidor según este teléfono.
  ///
  /// Las marcas `ts` las pone el servidor, así que la antigüedad de una unidad
  /// se mide contra esto y no contra `DateTime.now()`: el reloj de un teléfono
  /// puede estar desfasado minutos.
  DateTime serverNow() =>
      DateTime.now().add(Duration(milliseconds: _serverOffsetMs));

  /// Abre la lectura de la flota. Se llama una vez desde `main()`.
  void startListening() {
    if (_readSub != null) return;

    _offsetSub ??= _rtdb.ref('.info/serverTimeOffset').onValue.listen((event) {
      final value = event.snapshot.value;
      if (value is num) _serverOffsetMs = value.toInt();
    }, onError: (Object e) => debugPrint('Telemetría: sin offset: $e'));

    _readSub = _db.onValue.listen(
      (event) {
        _raw = parseSnapshot(event.snapshot.value);
        _readFailed = false;
        _readLoaded = true;
        _scheduleEmit();
      },
      onError: (Object e) {
        debugPrint('Telemetría: no se pudo leer la flota: $e');
        _readFailed = true;
        _emit();
        // Un error de RTDB cierra el stream: se reintenta en vez de dejar el
        // mapa sin colectivos hasta reiniciar la app.
        _readSub?.cancel();
        _readSub = null;
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(seconds: 30), startListening);
      },
    );

    _refiltroTimer ??= Timer.periodic(_refiltro, (_) {
      if (_raw.isNotEmpty) _emit();
    });
  }

  /// Convierte el nodo `colectivos_activos` en unidades, sin filtrar.
  ///
  /// Una unidad mal formada no tumba a las demás: se salta y se registra.
  @visibleForTesting
  static List<ColectivoActivo> parseSnapshot(Object? data) {
    if (data is! Map) return const [];
    final result = <ColectivoActivo>[];
    for (final entry in data.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      try {
        result.add(ColectivoActivo.fromJson(Map<String, dynamic>.from(value)));
      } catch (e) {
        debugPrint('Telemetría: nodo ilegible (${entry.key}): $e');
      }
    }
    return result;
  }

  /// Las unidades de [raw] que siguen vigentes a la hora del servidor [ahora].
  @visibleForTesting
  static List<ColectivoActivo> vigentes(
    List<ColectivoActivo> raw,
    DateTime ahora,
  ) => raw.where((c) => !c.isStale(ahora)).toList(growable: false);

  /// Actualiza los colectivos simulados en movimiento para demostración en el
  /// mapa.
  void setSimulados(List<ColectivoActivo> simulados) {
    _simulados = List.unmodifiable(simulados);
    if (simulados.isNotEmpty) _readLoaded = true;
    _emit();
  }

  /// Fija la flota sin tocar la red. Sólo para tests.
  @visibleForTesting
  void debugSetColectivos(List<ColectivoActivo> colectivos) {
    _raw = colectivos;
    _simulados = const [];
    _readLoaded = true;
    _emit();
  }

  void _scheduleEmit() {
    final since = DateTime.now().difference(_lastEmit);
    if (since >= _throttle) {
      _emit();
      return;
    }
    _throttleTimer ??= Timer(_throttle - since, () {
      _throttleTimer = null;
      _emit();
    });
  }

  void _emit() {
    _lastEmit = DateTime.now();
    final reales = vigentes(_raw, serverNow());
    final flota = _simulados.isEmpty
        ? reales
        : [
            ...reales,
            for (final s in _simulados)
              if (reales.every((r) => r.uid != s.uid)) s,
          ];
    _state.value = TelemetriaState(
      // El rumbo de cada unidad sale de comparar su posición con la del aviso
      // anterior, también el de las simuladas. Si dos posiciones llegan en el
      // mismo aviso no importa: el rumbo se mide desde la última que contó.
      colectivos: _rumbos.aplicar(flota),
      failed: _readFailed,
      loaded: _readLoaded,
    );
  }

  // --- Escritura: el turno de este chofer ------------------------------------

  StreamSubscription<Position>? _positionSub;
  StreamSubscription<DatabaseEvent>? _connectedSub;
  ColectivoActivo? _current;
  bool _isTracking = false;
  bool _hasFix = false;
  bool _gpsPerdido = false;
  bool _connected = false;
  bool _onDisconnectArmed = false;
  int _trackingGeneration = 0;

  /// En movimiento se publica cada posición del GPS, que en turno da una por
  /// segundo.
  static const Duration intervaloEnMovimiento = Duration(seconds: 1);

  /// Detenido (en la garita, en un semáforo) basta con dar señales de vida: el
  /// plan gratuito de Firebase limita lo que descargan los pasajeros por día,
  /// y una posición repetida les cuesta igual que una nueva.
  static const Duration intervaloDetenido = Duration(seconds: 5);

  /// Desde esta velocidad (m/s) se lo da por andando: a paso de peatón. Menos
  /// es el ruido del GPS de un auto detenido.
  static const double velocidadEnMovimiento = 1;

  /// Para los teléfonos que no informan la velocidad: lo que tiene que haberse
  /// corrido desde la última posición publicada, si la precisión lo respalda.
  static const double metrosEnMovimiento = 8;

  Position? _ultimaPublicada;
  DateTime? _ultimaPosicionPublicada;
  Timer? _posicionPendiente;

  /// Cada cuánto publicar, según si el colectivo se movió desde [ultima].
  @visibleForTesting
  static Duration intervaloPara(Position? ultima, Position ahora) {
    if (ultima == null || ahora.speed >= velocidadEnMovimiento) {
      return intervaloEnMovimiento;
    }
    final corrido = Geolocator.distanceBetween(
      ultima.latitude,
      ultima.longitude,
      ahora.latitude,
      ahora.longitude,
    );
    return corrido >= math.max(metrosEnMovimiento, ahora.accuracy)
        ? intervaloEnMovimiento
        : intervaloDetenido;
  }

  /// Cuánto falta para poder publicar otra posición, dada la [ultima]
  /// publicada: cero si ya se puede.
  @visibleForTesting
  static Duration esperaParaPublicar(
    DateTime? ultima,
    DateTime ahora,
    Duration intervalo,
  ) {
    if (ultima == null) return Duration.zero;
    final pasado = ahora.difference(ultima);
    return pasado >= intervalo ? Duration.zero : intervalo - pasado;
  }

  /// Momento de la última posición que el servidor confirmó.
  ValueListenable<DateTime?> get ultimoEnvio => _ultimoEnvio;
  final ValueNotifier<DateTime?> _ultimoEnvio = ValueNotifier(null);

  /// Si el teléfono del chofer tiene conexión con Realtime Database.
  ValueListenable<bool> get conectado => _conectado;
  final ValueNotifier<bool> _conectado = ValueNotifier(true);

  bool get isTracking => _isTracking;
  ColectivoActivo? get current => _current;

  /// Empieza a transmitir la posición de este chofer.
  ///
  /// El GPS ya tiene que estar en modo turno (`LocationService.setDriverMode`):
  /// acá sólo se escuchan sus posiciones. Antes este método abría su propio
  /// stream de geolocator, cuya configuración el plugin ignoraba porque el mapa
  /// ya tenía uno abierto.
  Future<void> iniciarTracking({
    required String uid,
    required String patente,
    required String garitaId,
    String? recorridoId,
    String? recorridoNombre,
  }) async {
    if (_isTracking && _current?.uid == uid) return;
    await detenerTracking();

    _current = ColectivoActivo(
      uid: uid,
      idVehiculo: patente,
      garitaId: garitaId,
      latitud: 0,
      longitud: 0,
      recorridoId: recorridoId,
      recorridoNombre: recorridoNombre,
    );
    _isTracking = true;
    _hasFix = false;
    _onDisconnectArmed = false;

    _positionSub = LocationService.instance.positions.listen(
      _onPosition,
      onError: (Object e) {
        _gpsPerdido = true;
        SessionLogService.instance.logEvent('GPS_LOST', {
          'error': e.toString(),
        });
      },
    );

    // Presencia: mientras no hay conexión no se escribe nada. Encolar una
    // escritura por cada arreglo de GPS sólo acumulaba cientos de posiciones
    // viejas que se reenviaban todas juntas al recuperar la señal.
    _connectedSub = _rtdb.ref('.info/connected').onValue.listen((event) {
      _onConnectedChanged(event.snapshot.value == true);
    });
  }

  void _onPosition(Position position) {
    final actual = _current;
    if (!_isTracking || actual == null) return;
    if (_gpsPerdido) {
      _gpsPerdido = false;
      SessionLogService.instance.logRecuperado('GPS_LOST');
    }
    _current = actual.copyWith(
      latitud: position.latitude,
      longitud: position.longitude,
    );
    _hasFix = true;
    // Si todavía no toca, la última posición sale al cumplirse el plazo: el
    // temporizador publica `_current`, que siempre es la más reciente. Se
    // rearma con cada una, porque al partir el plazo pasa de 5 s a 1 s.
    final espera = esperaParaPublicar(
      _ultimaPosicionPublicada,
      DateTime.now(),
      intervaloPara(_ultimaPublicada, position),
    );
    _posicionPendiente?.cancel();
    if (espera == Duration.zero) {
      _publicarPosicion(position);
    } else {
      _posicionPendiente = Timer(espera, () => _publicarPosicion(position));
    }
  }

  void _publicarPosicion(Position position) {
    _posicionPendiente?.cancel();
    _posicionPendiente = null;
    _ultimaPosicionPublicada = DateTime.now();
    _ultimaPublicada = position;
    unawaited(_publicar());
  }

  void _onConnectedChanged(bool connected) {
    final antes = _connected;
    _connected = connected;
    _conectado.value = connected;
    if (connected == antes) return;

    if (connected) {
      // El `onDisconnect` del servidor se consume al dispararse: tras cada
      // reconexión hay que volver a registrarlo.
      _onDisconnectArmed = false;
      if (_isTracking) SessionLogService.instance.logRecuperado('NETWORK_LOST');
      // Ese `onDisconnect` dejó el nodo como desconectado: hay que escribirlo
      // entero, sin esperar al envío que haya quedado a medias.
      _envio++;
      _enviando = false;
      unawaited(_publicar(completo: true));
    } else if (_isTracking) {
      SessionLogService.instance.logEvent('NETWORK_LOST');
    }
  }

  /// Cambia la línea que el chofer dice estar cubriendo; `null` la quita.
  Future<void> setRecorrido(String? id, String? nombre) async {
    final actual = _current;
    if (actual == null) return;
    _current = id == null
        ? actual.copyWith(clearRecorrido: true)
        : actual.copyWith(recorridoId: id, recorridoNombre: nombre);
    if (_isTracking) await _publicar(completo: true);
  }

  /// Si el servidor tiene el nodo entero, y basta con mandarle la posición.
  bool _nodoCompleto = false;

  /// Si hay un envío sin confirmar, y si mientras tanto llegó algo más nuevo.
  /// [_envio] distingue al envío vigente del que quedó de antes de un corte.
  bool _enviando = false;
  bool _hayMasNuevo = false;
  int _envio = 0;

  /// Lo que se escribe en el nodo del chofer. Entero la primera vez, y después
  /// sólo la posición: los pasajeros descargan lo que se escribe, y el resto no
  /// cambia de un segundo a otro.
  @visibleForTesting
  static Map<String, dynamic> cuerpo(
    ColectivoActivo colectivo, {
    required bool completo,
  }) => {
    if (completo)
      ...colectivo.copyWith(conectado: true).toJson()
    else ...{
      'latitud': colectivo.latitud,
      'longitud': colectivo.longitud,
    },
    // Marca de tiempo asignada por el servidor para independizar el cálculo de
    // vigencia respecto del reloj local de cada dispositivo.
    'ts': ServerValue.timestamp,
  };

  /// Publica la última posición. De a una: con mala señal, las que llegan
  /// mientras una espera confirmación no se acumulan, sale sólo la más nueva.
  Future<void> _publicar({bool completo = false}) async {
    if (completo) _nodoCompleto = false;
    final actual = _current;
    final gen = _trackingGeneration;
    if (actual == null || !_isTracking || !_hasFix || !_connected) return;
    if (_enviando) {
      _hayMasNuevo = true;
      return;
    }
    _enviando = true;
    _hayMasNuevo = false;
    final envio = ++_envio;

    final ref = _db.child(actual.uid);
    final entero = !_nodoCompleto;
    // Antes de esperar la confirmación: si entretanto cambia el recorrido, ese
    // cambio vuelve a pedir el nodo entero.
    _nodoCompleto = true;
    try {
      final datos = cuerpo(actual, completo: entero);
      await (entero ? ref.set(datos) : ref.update(datos));
      if (!_isTracking || gen != _trackingGeneration) return;
      _ultimoEnvio.value = DateTime.now();
      SessionLogService.instance.marcarSenal();

      // Registra el hook `onDisconnect` una vez creado el nodo completo para
      // que la validación de esquema en las reglas de RTDB sea satisfecha.
      if (!_onDisconnectArmed && _isTracking) {
        _onDisconnectArmed = true;
        unawaited(
          ref
              .onDisconnect()
              .update({'conectado': false, 'ts': ServerValue.timestamp})
              .catchError((Object e) {
                _onDisconnectArmed = false;
                debugPrint('Telemetría: no se registró el onDisconnect: $e');
              }),
        );
      }
    } catch (e) {
      debugPrint('Telemetría: no se pudo publicar la posición: $e');
      // Por si lo rechazado fue escribir sólo la posición en un nodo que ya no
      // existe: el próximo envío lo crea de nuevo.
      _nodoCompleto = false;
      SessionLogService.instance.logEvent('NETWORK_FAIL', {
        'error': e.toString(),
      });
    } finally {
      if (envio == _envio) {
        _enviando = false;
        if (_hayMasNuevo && gen == _trackingGeneration) {
          _hayMasNuevo = false;
          unawaited(_publicar());
        }
      }
    }
  }

  /// Saca del mapa a un chofer que ya no transmite: el de un turno que se cortó
  /// y no se va a continuar.
  Future<void> quitarDelMapa(String uid) async {
    if (_isTracking) return;
    try {
      await _db.child(uid).remove().timeout(const Duration(seconds: 4));
    } catch (e) {
      // Sin red queda en la cola, y de todos modos ya se ve sin señal.
      debugPrint('Telemetría: no se pudo quitar el vehículo: $e');
    }
  }

  /// Detiene la transmisión GPS del turno y remueve el nodo activo en RTDB.
  ///
  /// Debe ejecutarse antes de cerrar la sesión de Auth mientras el token sigue
  /// vigente. Aplica un límite de espera de 4 segundos para no bloquear la UI
  /// cuando el dispositivo se encuentra sin cobertura.
  Future<void> detenerTracking() async {
    _trackingGeneration++;
    _isTracking = false;
    _posicionPendiente?.cancel();
    _posicionPendiente = null;
    _ultimaPosicionPublicada = null;
    _ultimaPublicada = null;
    _nodoCompleto = false;
    _envio++;
    _enviando = false;
    _hayMasNuevo = false;
    await _positionSub?.cancel();
    _positionSub = null;
    await _connectedSub?.cancel();
    _connectedSub = null;
    _connected = false;
    _hasFix = false;
    _gpsPerdido = false;
    _onDisconnectArmed = false;
    _ultimoEnvio.value = null;
    _conectado.value = true;

    final actual = _current;
    _current = null;
    if (actual == null) return;

    final ref = _db.child(actual.uid);
    try {
      final cancelFuture = ref.onDisconnect().cancel().catchError((Object e) {
        debugPrint('Telemetría: error al cancelar onDisconnect: $e');
      });
      final removeFuture = ref.remove().catchError((Object e) {
        debugPrint('Telemetría: error al remover nodo tras timeout: $e');
      });
      await Future.wait([
        cancelFuture,
        removeFuture,
      ]).timeout(const Duration(seconds: 4));
    } on TimeoutException {
      debugPrint('Telemetría: sin confirmación del borrado; queda en cola.');
    } catch (e) {
      debugPrint('Telemetría: no se pudo remover el vehículo: $e');
    }
  }
}
