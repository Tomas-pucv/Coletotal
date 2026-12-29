import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';

/// GPS falso: registra cada solicitud de permiso y la configuración con la que
/// se abre cada stream, que es justo lo que el plugin real no deja ver.
class _FakeGeolocator extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  LocationPermission permission = LocationPermission.denied;
  Completer<LocationPermission> pendingRequest = Completer();
  int requestCount = 0;
  final List<LocationSettings?> streamSettings = [];
  StreamController<Position>? controller;
  bool encendido = true;

  @override
  Future<bool> isLocationServiceEnabled() async => encendido;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() {
    requestCount++;
    return pendingRequest.future;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streamSettings.add(locationSettings);
    // `onCancel` devuelve un Future propio: el que da por omisión es de otra
    // zona y no termina con el reloj simulado de `testWidgets`.
    controller = StreamController<Position>(onCancel: () async {});
    return controller!.stream;
  }
}

Position _pos(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026, 10, 5),
  accuracy: 8,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeGeolocator fake;
  final service = LocationService.instance;

  /// Lo que se le pidió al servicio en primer plano del turno, y si Android lo
  /// deja encender.
  final servicio = <String>[];
  var seEnciende = true;
  const canal = MethodChannel('cl.coletotal/segundo_plano');
  final mensajero =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.load();
  });

  setUp(() async {
    await service.debugReset();
    fake = _FakeGeolocator();
    GeolocatorPlatform.instance = fake;
    servicio.clear();
    seEnciende = true;
    mensajero.setMockMethodCallHandler(canal, (call) async {
      servicio.add(call.method);
      return call.method == 'iniciarServicio' ? seEnciende : null;
    });
    await PreferencesService.instance.setLocationTracking(true);
  });

  tearDown(() async {
    await service.debugReset();
    mensajero.setMockMethodCallHandler(canal, null);
  });

  test(
    'dos pantallas que piden permiso a la vez comparten una solicitud',
    () async {
      // El mapa y la pestaña Paraderos lo pedían juntos en el primer arranque.
      // El plugin guarda un solo callback, así que el segundo pedido dejaba al
      // primero esperando para siempre.
      final a = service.ensurePermission();
      final b = service.ensurePermission();

      fake.pendingRequest.complete(LocationPermission.whileInUse);

      expect(await a, LocationIssue.none);
      expect(await b, LocationIssue.none);
      expect(fake.requestCount, 1);
    },
  );

  test(
    'un permiso denegado se informa como problema, sin abrir el GPS',
    () async {
      fake.pendingRequest.complete(LocationPermission.deniedForever);
      await service.start();

      expect(service.issue, LocationIssue.denied);
      expect(fake.streamSettings, isEmpty);
    },
  );

  test('si la pantalla se cierra en turno, el GPS se reabre apenas vuelve a '
      'estar disponible', () async {
    // geolocator corta las posiciones al quedarse sin pantalla; el lado nativo
    // lo repone y avisa. Fuera de turno no hay nada que reabrir.
    Future<void> avisar() async {
      await mensajero.handlePlatformMessage(
        canal.name,
        canal.codec.encodeMethodCall(const MethodCall('gpsRepuesto')),
        (_) {},
      );
      await pumpEventQueue();
    }

    fake.permission = LocationPermission.whileInUse;
    await service.start();
    await avisar();
    expect(fake.streamSettings, hasLength(1));

    await service.setDriverMode(true);
    expect(fake.streamSettings, hasLength(2));
    final anterior = fake.controller!;
    await avisar();
    expect(fake.streamSettings, hasLength(3));
    expect(anterior.hasListener, isFalse);
    // El servicio sigue: desde el fondo Android no dejaría volver a encenderlo.
    expect(servicio.where((m) => m == 'iniciarServicio'), hasLength(1));
    expect(servicio, isNot(contains('detenerServicio')));

    final llegada = service.positions.first;
    fake.controller!.add(_pos(-33.05, -71.44));
    expect((await llegada).latitude, -33.05);
  });

  test('si Android no dejó encender el servicio, se reintenta al volver a la '
      'app', () async {
    fake.permission = LocationPermission.whileInUse;
    seEnciende = false;
    await service.start();
    await service.setDriverMode(true);
    expect(servicio, ['iniciarServicio']);

    seEnciende = true;
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(servicio, ['iniciarServicio', 'iniciarServicio']);
    // El GPS ya andaba: no hace falta reabrirlo.
    expect(fake.streamSettings, hasLength(2));

    // Encendido, no se vuelve a pedir.
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(servicio, hasLength(2));
  });

  test('el turno reabre el GPS con sus ajustes y enciende su servicio en '
      'primer plano', () async {
    // Antes la configuración del turno nunca llegaba al plugin: el mapa ya
    // tenía un stream abierto y geolocator devolvía ese.
    fake.permission = LocationPermission.whileInUse;
    await service.start();
    expect(fake.streamSettings, hasLength(1));
    expect(servicio, isEmpty);

    expect(await service.setDriverMode(true), LocationIssue.none);
    expect(fake.streamSettings, hasLength(2));
    final turno = fake.streamSettings.last as AndroidSettings;
    // Un arreglo por segundo aunque el auto esté detenido.
    expect(turno.intervalDuration, const Duration(seconds: 1));
    expect(turno.distanceFilter, 0);
    // El servicio es propio: el de geolocator se apaga al reabrir el stream.
    expect(turno.foregroundNotificationConfig, isNull);
    expect(servicio, ['iniciarServicio']);

    await service.setDriverMode(false);
    expect(servicio, ['iniciarServicio', 'detenerServicio']);
  });

  group('GPS perdido en turno', () {
    Future<void> enTurno(WidgetTester tester) async {
      // Otra vez, ya dentro del reloj simulado de la prueba.
      unawaited(service.debugReset());
      await tester.pump();
      fake.permission = LocationPermission.whileInUse;
      unawaited(service.setDriverMode(true));
      await tester.pump();
      expect(fake.streamSettings, hasLength(1));
      fake.controller!.add(_pos(-33.0472, -71.4425));
      await tester.pump();
      expect(service.gpsPerdido, isFalse);
    }

    Future<void> terminar(WidgetTester tester) async {
      unawaited(service.setDriverMode(false));
      await tester.pump();
      unawaited(service.debugReset());
      await tester.pump();
    }

    testWidgets('un error lo avisa una vez y lo reabre solo, sin apagar el '
        'servicio', (tester) async {
      await enTurno(tester);
      final errores = <Object>[];
      final sub = service.positions.listen((_) {}, onError: errores.add);

      // Antes, tras un error, el GPS sólo volvía al abrir la app.
      fake.controller!.addError(const LocationServiceDisabledException());
      await tester.pump();
      expect(service.gpsPerdido, isTrue);
      expect(errores, hasLength(1));
      expect(fake.streamSettings, hasLength(1));

      await tester.pump(LocationService.esperasReintento.first);
      expect(fake.streamSettings, hasLength(2));
      expect(service.gpsPerdido, isTrue, reason: 'todavía no hay posición');

      fake.controller!.add(_pos(-33.0480, -71.4425));
      await tester.pump();
      expect(service.gpsPerdido, isFalse);
      expect(errores, hasLength(1));
      expect(servicio.where((m) => m == 'iniciarServicio'), hasLength(1));
      expect(servicio, isNot(contains('detenerServicio')));

      unawaited(sub.cancel());
      await terminar(tester);
    });

    testWidgets('si se queda callado sin dar error, también se reabre', (
      tester,
    ) async {
      await enTurno(tester);

      await tester.pump(
        LocationService.esperaSinGps - const Duration(seconds: 1),
      );
      expect(service.gpsPerdido, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(service.gpsPerdido, isTrue);

      await tester.pump(LocationService.esperasReintento.first);
      expect(fake.streamSettings, hasLength(2));
      await terminar(tester);
    });

    testWidgets('con el GPS apagado insiste, cada vez más espaciado y sin '
        'pedir permisos', (tester) async {
      await enTurno(tester);
      fake.encendido = false;
      fake.permission = LocationPermission.denied;
      fake.controller!.addError(const LocationServiceDisabledException());
      await tester.pump();

      await tester.pump(const Duration(minutes: 3));
      expect(fake.streamSettings, hasLength(1));
      expect(fake.requestCount, 0);
      expect(service.issue, LocationIssue.serviceDisabled);

      // Lo encienden: vuelve solo en el próximo intento.
      fake.encendido = true;
      fake.permission = LocationPermission.whileInUse;
      await tester.pump(LocationService.esperasReintento.last);
      expect(fake.streamSettings, hasLength(2));
      await terminar(tester);
    });

    testWidgets('al terminar el turno se deja de reintentar', (tester) async {
      await enTurno(tester);
      fake.controller!.addError(const LocationServiceDisabledException());
      await tester.pump();
      unawaited(service.setDriverMode(false));
      await tester.pump();
      expect(service.gpsPerdido, isFalse);

      final abiertos = fake.streamSettings.length;
      await tester.pump(const Duration(minutes: 5));
      expect(fake.streamSettings, hasLength(abiertos));
      await terminar(tester);
    });
  });

  test('descarta posiciones inválidas y publica las buenas', () async {
    fake.permission = LocationPermission.whileInUse;
    await service.start();

    final recibidas = <Position>[];
    final sub = service.positions.listen(recibidas.add);

    fake.controller!.add(_pos(0, 0)); // emulador sin arreglo
    fake.controller!.add(_pos(-33.0472, -71.4425));
    await Future<void>.delayed(Duration.zero);

    expect(recibidas, hasLength(1));
    expect(service.position?.latitude, closeTo(-33.0472, 1e-9));
    expect(service.accuracy, 8);
    await sub.cancel();
  });

  test(
    'apagar la ubicación en Preferencias cierra el GPS y la olvida',
    () async {
      fake.permission = LocationPermission.whileInUse;
      await service.start();
      fake.controller!.add(_pos(-33.0472, -71.4425));
      await Future<void>.delayed(Duration.zero);
      expect(service.position, isNotNull);

      await PreferencesService.instance.setLocationTracking(false);
      await Future<void>.delayed(Duration.zero);
      await service.retry();

      expect(service.issue, LocationIssue.disabledByPreference);
      expect(service.position, isNull);
    },
  );
}
