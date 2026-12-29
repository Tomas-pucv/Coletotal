import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taxi1/config/garita_config.dart';
import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/screens/map_screen.dart';
import 'package:taxi1/services/firebase_telemetria_service.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/services/route_service.dart';
import 'package:taxi1/theme/app_colors.dart';
import 'package:taxi1/theme/app_theme.dart';
import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/app_map.dart';

/// Qué muestra el mapa del pasajero y cómo se ve cada cosa.
///
/// - Sin nada elegido: todos los colectivos en servicio, estén donde estén, y
///   un ícono por línea. Las líneas no se dibujan, salvo que se pida verlas.
/// - Con una línea elegida (su ícono, uno de sus colectivos, la lista): sólo
///   ella, con sus dos sentidos lado a lado, sus terminales y sus colectivos.
void main() {
  final centro = kQuilpueCenter;

  Trayecto recto(double lon) {
    final puntos = [
      for (var i = 0; i <= 10; i++) LatLng(-33.040 - i * 0.005, lon),
    ];
    return Trayecto(
      puntos: [puntos.first, puntos.last],
      geometria: encodePolyline(puntos),
      trazado: puntos,
    );
  }

  Trayecto invertido(Trayecto t) => Trayecto(
    puntos: t.puntos.reversed.toList(),
    geometria: encodePolyline(t.trazado.reversed.toList()),
    trazado: t.trazado.reversed.toList(),
  );

  final t = Recorrido(
    id: 't',
    garitaId: kGaritaPublica,
    nombre: 'Línea 10 T · Belloto 2000',
    colorValue: 0xFFB0338A,
    linea: 'Línea 10',
    codigoVariante: 'T',
    nombreVariante: 'Belloto 2000',
    ida: recto(centro.longitude + 0.001),
    vuelta: invertido(recto(centro.longitude + 0.005)),
    callesIda: const ['QUILPUÉ', 'SERRANO', 'ALTO EL YUGO'],
    callesVuelta: const ['ALTO EL YUGO', 'SERRANO', 'QUILPUÉ'],
  );
  final v1 = Recorrido(
    id: 'v1',
    garitaId: kGaritaPublica,
    nombre: 'Línea 10 V-1 · Troncos Viejos',
    colorValue: 0xFF00727C,
    linea: 'Línea 10',
    codigoVariante: 'V-1',
    nombreVariante: 'Troncos Viejos',
    ida: recto(centro.longitude + 0.002),
  );
  final v2 = Recorrido(
    id: 'v2',
    garitaId: kGaritaPublica,
    nombre: 'Línea 10 V-2 · Cumming',
    colorValue: 0xFFD95F02,
    linea: 'Línea 10',
    codigoVariante: 'V-2',
    nombreVariante: 'Cumming',
    ida: recto(centro.longitude + 0.003),
  );

  Widget app() => MaterialApp(
    theme: buildAppTheme(brightness: Brightness.light),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: const MapScreen(),
  );

  AppMap mapa(WidgetTester tester) =>
      tester.widget<AppMap>(find.byType(AppMap));
  MapMarker marcador(WidgetTester tester, String id) =>
      mapa(tester).markers.firstWhere((m) => m.id == id);

  /// Los colectivos son autos (`AppMap.vehicles`), no marcadores.
  MapVehicle auto(WidgetTester tester, String id) =>
      mapa(tester).vehicles.firstWhere((v) => v.id == id);
  Set<String> autos(WidgetTester tester) =>
      mapa(tester).vehicles.map((v) => v.id).toSet();

  /// Las líneas dibujadas, por su insignia. De los dos sentidos de una línea
  /// sólo uno la lleva.
  Set<String> insignias(WidgetTester tester) =>
      mapa(tester).lines.map((l) => l.badge?.text).nonNulls.toSet();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.load();
  });

  setUp(() {
    LocationService.instance.debugSetPosition(centro);
    RecorridosService.instance.debugSetRecorridos([t, v1, v2]);
    FirebaseTelemetriaService.instance.debugSetColectivos(const []);
  });

  tearDown(() {
    RecorridosService.instance.clearSelection();
    RecorridosService.instance.debugSetRecorridos(const []);
    FirebaseTelemetriaService.instance.debugSetColectivos(const []);
    RouteService.instance.clearDestination();
    LocationService.instance.debugSetPosition(null);
  });

  ColectivoActivo colectivo(
    String uid,
    Recorrido? linea, {
    String patente = 'BBCC10',
    double alSur = 0,
  }) => ColectivoActivo(
    uid: uid,
    idVehiculo: patente,
    latitud: centro.latitude - alSur,
    longitud: centro.longitude + 0.001,
    recorridoId: linea?.id,
    recorridoNombre: linea?.nombre,
  );
  // Un grado de latitud son unos 111 km.
  const a15km = 0.135;

  /// Los íconos de las líneas, por el nombre que llevan.
  Map<String, MapMarker> iconos(WidgetTester tester) => {
    for (final m in mapa(tester).markers)
      if (m.icon case LineIcon(:final text)) text: m,
  };

  testWidgets('sin nada elegido se ven todos los colectivos, a cualquier '
      'distancia, y ninguna línea dibujada', (tester) async {
    FirebaseTelemetriaService.instance.debugSetColectivos([
      colectivo('cerca', t, alSur: 0.002),
      colectivo('lejos', v1, alSur: a15km),
      colectivo('sin_linea', null, alSur: 0.05),
      // Un teléfono que todavía no tiene posición.
      const ColectivoActivo(
        uid: 'sin_gps',
        idVehiculo: 'ZZZZ99',
        latitud: 0,
        longitud: 0,
        recorridoId: 't',
      ),
    ]);
    await tester.pumpWidget(app());
    await tester.pump();

    expect(autos(tester), {
      'colectivo_cerca',
      'colectivo_lejos',
      'colectivo_sin_linea',
    });
    expect(mapa(tester).lines, isEmpty);
  });

  testWidgets('hay un ícono por línea, con o sin colectivos en servicio; '
      'tocarlo la elige', (tester) async {
    // Sin GPS no se pide ninguna ruta a pie por la red.
    LocationService.instance.debugSetPosition(null);
    await tester.pumpWidget(app());
    await tester.pump();

    expect(iconos(tester).keys, unorderedEquals(['10 T', '10 V-1', '10 V-2']));
    iconos(tester)['10 V-1']!.onTap!();
    await tester.pump();

    expect(RecorridosService.instance.selected?.id, 'v1');
    expect(insignias(tester), {'10 V-1'});
    // Con una elegida, los demás íconos sobran.
    expect(iconos(tester), isEmpty);
  });

  testWidgets('"Ver todas las líneas" las dibuja y las quita, y tocar una la '
      'elige', (tester) async {
    LocationService.instance.debugSetPosition(null);
    await tester.pumpWidget(app());
    await tester.pump();

    await tester.tap(find.byTooltip('Ver todas las líneas'));
    await tester.pump();
    expect(insignias(tester), {'10 T', '10 V-1', '10 V-2'});
    // Sin flechas ni sombras: son para comparar, no para seguir.
    expect(mapa(tester).lines.any((l) => l.arrows || l.shadow), isFalse);

    mapa(tester).lines.firstWhere((l) => l.badge?.text == '10 V-2').onTap!();
    await tester.pump();
    expect(RecorridosService.instance.selected?.id, 'v2');
    expect(insignias(tester), {'10 V-2'});
    // Con una elegida no hay nada que ofrecer.
    expect(find.byTooltip('Ocultar las líneas').hitTestable(), findsNothing);

    RecorridosService.instance.clearSelection();
    await tester.pump();
    expect(insignias(tester), {'10 T', '10 V-1', '10 V-2'});
    await tester.tap(find.byTooltip('Ocultar las líneas'));
    await tester.pump();
    expect(mapa(tester).lines, isEmpty);
  });

  testWidgets('tocar un colectivo deja sólo su línea y los que la cubren, '
      'aunque estén lejos; cerrar la tarjeta vuelve a mostrar todo', (
    tester,
  ) async {
    FirebaseTelemetriaService.instance.debugSetColectivos([
      colectivo('c1', t, alSur: 0.0027),
      colectivo('c1_lejos', t, patente: 'BBCC99', alSur: a15km),
      colectivo('c_otra', v1, patente: 'DDEE11', alSur: 0.0035),
    ]);
    await tester.pumpWidget(app());
    await tester.pump();
    expect(autos(tester), hasLength(3));

    auto(tester, 'colectivo_c1').onTap!();
    await tester.pump();

    expect(RecorridosService.instance.selected?.id, 't');
    expect(insignias(tester), {'10 T'});
    // Las flechas van en el sentido del punto de seña elegido.
    expect(mapa(tester).lines.last.arrows, isTrue);
    expect(autos(tester), {'colectivo_c1', 'colectivo_c1_lejos'});
    expect(
      mapa(tester).markers.map((m) => m.id),
      containsAll(['sena_ida', 'sena_vuelta']),
    );
    expect(find.textContaining('BBCC·10'), findsOneWidget);

    await tester.tap(find.byTooltip('Quitar recorrido'));
    await tester.pump();
    expect(RecorridosService.instance.selected, isNull);
    expect(mapa(tester).lines, isEmpty);
    expect(autos(tester), hasLength(3));
    expect(iconos(tester), hasLength(3));
  });

  testWidgets('el colectivo tocado sigue a la vista si su chofer cambia de '
      'recorrido', (tester) async {
    FirebaseTelemetriaService.instance.debugSetColectivos([colectivo('c1', t)]);
    await tester.pumpWidget(app());
    await tester.pump();
    auto(tester, 'colectivo_c1').onTap!();
    await tester.pump();

    FirebaseTelemetriaService.instance.debugSetColectivos([
      colectivo('c1', v1),
      colectivo('c2', v1),
    ]);
    await tester.pump();
    expect(autos(tester), {'colectivo_c1'});
  });

  testWidgets('elegida desde lejos, no propone caminar 15 km: dice a cuánto '
      'pasa', (tester) async {
    LocationService.instance.debugSetPosition(const LatLng(-33.0458, -71.6197));
    await tester.pumpWidget(app());
    await tester.pump();

    RecorridosService.instance.select(t);
    await tester.pump();
    expect(mapa(tester).lines, isNotEmpty);
    expect(RouteService.instance.destination, isNull);
    expect(find.textContaining('km de ti'), findsOneWidget);
  });

  testWidgets('los colectivos son autos con el anillo del color de su línea '
      'y su etiqueta', (tester) async {
    FirebaseTelemetriaService.instance.debugSetColectivos([
      ColectivoActivo(
        uid: 'c1',
        idVehiculo: 'BBCC12',
        latitud: centro.latitude,
        longitud: centro.longitude,
        recorridoId: 't',
        rumbo: 135,
      ),
      ColectivoActivo(
        uid: 'sin_linea',
        idVehiculo: 'DDEE34',
        latitud: centro.latitude - 0.001,
        longitud: centro.longitude,
      ),
    ]);
    await tester.pumpWidget(app());
    await tester.pump();

    final conLinea = auto(tester, 'colectivo_c1');
    expect(conLinea.heading, 135);
    expect(
      conLinea.icon.ringColor,
      LineColors.para(t.colorValue, oscuro: false).color,
    );
    expect(conLinea.tag?.text, '10 T');
    expect(conLinea.onTap, isNotNull);
    // Sin línea: el verde de "en servicio", sin etiqueta y hacia el norte.
    final sinLinea = auto(tester, 'colectivo_sin_linea');
    expect(sinLinea.icon.ringColor, AppStatusColors.light.disponible);
    expect(sinLinea.tag, isNull);
    expect(sinLinea.heading, 0);
    // Ya no son un marcador más.
    expect(
      mapa(tester).markers.where((m) => m.id.startsWith('colectivo_')),
      isEmpty,
    );
    // Se deslizan: "Animaciones" está encendida y el mapa es la pestaña a la
    // vista.
    expect(mapa(tester).animateVehicles, isTrue);
  });

  testWidgets('la línea en foco va con sus dos sentidos lado a lado, y '
      'resalta el del punto de seña elegido', (tester) async {
    // Sin GPS: el foco es el centro de Quilpué, y no se pide ninguna ruta a
    // pie por la red.
    LocationService.instance.debugSetPosition(null);
    await tester.pumpWidget(app());
    await tester.pump();
    RecorridosService.instance.select(t);
    await tester.pump();

    var lineas = mapa(tester).lines;
    expect(lineas, hasLength(2));
    expect(lineas.every((l) => l.lane == MapLine.ownLane), isTrue);
    final colores = LineColors.para(t.colorValue, oscuro: false);
    // El punto de seña más cercano es el de la ida: va a todo color y encima,
    // con las flechas; el regreso, en un tono claro.
    expect(lineas.last.points.first, t.ida.trazado.first);
    expect(lineas.last.color, colores.color);
    expect(lineas.last.arrows, isTrue);
    expect(lineas.first.color, colores.tenue);
    expect(lineas.first.arrows, isFalse);

    // Al cambiar de sentido en la tarjeta, cambia el que se resalta.
    await tester.tap(find.byTooltip('Tomarlo en el otro sentido'));
    await tester.pump();
    lineas = mapa(tester).lines;
    expect(lineas.last.points.first, t.vuelta!.trazado.first);
    expect(lineas.last.color, colores.color);
    expect(lineas.first.color, colores.tenue);

    // Una línea sin regreso va sola, por el medio de la calle.
    RecorridosService.instance.select(v1);
    await tester.pump();
    expect(mapa(tester).lines.single.lane, 0);
  });

  testWidgets('la línea en foco marca sus terminales con el nombre de la '
      'cartola', (tester) async {
    LocationService.instance.debugSetPosition(null);
    await tester.pumpWidget(app());
    await tester.pump();
    Iterable<MapMarker> terminales() =>
        mapa(tester).markers.where((m) => m.id.startsWith('terminal_'));
    // Sin línea en foco, ninguno.
    expect(terminales(), isEmpty);

    RecorridosService.instance.select(t);
    await tester.pump();
    // La T vuelve por otra calle: cada sentido tiene sus dos extremos.
    expect(terminales(), hasLength(4));
    expect(marcador(tester, 'terminal_0').point, t.ida.trazado.first);
    expect((marcador(tester, 'terminal_0').icon as TaggedIcon).tag, 'Centro');
    expect(marcador(tester, 'terminal_1').point, t.ida.trazado.last);
    expect(
      (marcador(tester, 'terminal_1').icon as TaggedIcon).tag,
      'Alto el Yugo',
    );
    // Van debajo de todo lo demás: primero en la lista.
    expect(mapa(tester).markers.first.id, 'terminal_0');

    // Sin cartola no hay nombre: el anillo solo.
    RecorridosService.instance.select(v1);
    await tester.pump();
    expect(terminales(), hasLength(2));
    expect(terminales().every((m) => m.icon is MarkerIcon), isTrue);
  });
}
