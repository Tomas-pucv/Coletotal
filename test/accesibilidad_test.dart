import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taxi1/config/garita_config.dart';
import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/app_user.dart';
import 'package:taxi1/models/colectivo_activo.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/screens/auth/agregar_correo_screen.dart';
import 'package:taxi1/screens/auth/login_screen.dart';
import 'package:taxi1/screens/auth/recuperar_clave_screen.dart';
import 'package:taxi1/screens/auth/register_screen.dart';
import 'package:taxi1/screens/driver/turno_screen.dart';
import 'package:taxi1/screens/lineas_screen.dart';
import 'package:taxi1/screens/map_screen.dart';
import 'package:taxi1/screens/preferences_screen.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/services/firebase_telemetria_service.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/services/turno_service.dart';
import 'package:taxi1/theme/app_theme.dart';
import 'package:taxi1/utils/polyline.dart';
import 'package:taxi1/widgets/app_drawer.dart';
import 'package:taxi1/widgets/map_overlay_card.dart';

/// 48 px, como pide Android. El crédito del mapa queda chico a propósito: abre
/// el navegador, y más grande se tocaría sin querer manejando.
class _BlancoDeToque extends MinimumTapTargetGuideline {
  const _BlancoDeToque()
    : super(
        size: const Size(48, 48),
        link: 'https://support.google.com/accessibility/android/answer/7101858',
      );

  @override
  bool shouldSkipNode(SemanticsNode node) =>
      super.shouldSkipNode(node) || node.label.startsWith('© OpenStreetMap');
}

/// Lo que cualquier pantalla tiene que cumplir: que nada se corte en un teléfono
/// chico con la letra al doble, que los botones se puedan tocar y tengan
/// nombre para el lector de pantalla, y que el texto contraste con su fondo.
void main() {
  // La letra de las pruebas es mucho más ancha que una de verdad: con ella se
  // cortaría lo que en un teléfono cabe de sobra.
  setUpAll(() async {
    final carpeta =
        '${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final peso in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('$carpeta/Roboto-$peso.ttf').readAsBytesSync();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await roboto.load();
  });

  const chofer = AppUser(
    uid: 'yo',
    rol: UserRole.colectivero,
    nombre: 'María Fernanda Sepúlveda Riquelme',
    garitaId: kGaritaPublica,
    patente: 'BBCC12',
  );

  Recorrido linea(String id, String nombre, int color, double dx) {
    final puntos = [
      for (var i = 0; i <= 10; i++)
        LatLng(-33.040 - i * 0.005, kQuilpueCenter.longitude + dx),
    ];
    return Recorrido(
      id: id,
      garitaId: kGaritaPublica,
      nombre: nombre,
      colorValue: color,
      linea: 'Línea 10',
      codigoVariante: id.toUpperCase(),
      nombreVariante: 'Belloto 2000 - Las Rosas, Troncos Viejos',
      ida: Trayecto(
        puntos: [puntos.first, puntos.last],
        geometria: encodePolyline(puntos),
        trazado: puntos,
      ),
    );
  }

  final pantallas = <String, (Widget Function(), AppUser?, bool)>{
    'mapa del pasajero': (() => const MapScreen(), null, false),
    'líneas': (() => const LineasScreen(), null, false),
    'preferencias': (() => const PreferencesScreen(), null, false),
    'inicio de sesión': (() => const LoginScreen(), null, false),
    'registro': (() => const RegisterScreen(), null, false),
    'recuperar contraseña': (() => const RecuperarClaveScreen(), null, false),
    'agregar correo': (() => const AgregarCorreoScreen(), chofer, false),
    'chofer fuera de turno': (() => const TurnoScreen(), chofer, false),
    'chofer en turno': (() => const TurnoScreen(), chofer, true),
    'menú del chofer': (() => const Scaffold(body: AppDrawer()), chofer, false),
  };

  Future<void> abrir(
    WidgetTester tester,
    (Widget Function(), AppUser?, bool) pantalla, {
    required Size medida,
    double letra = 1,
    String? fuente,
    Brightness tema = Brightness.light,
  }) async {
    final (crear, usuario, enTurno) = pantalla;
    tester.view.physicalSize = medida;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.load();
    AuthService.instance.debugSetProfile(usuario);
    TurnoService.instance.debugSetEnTurno(enTurno);
    RecorridosService.instance.debugSetRecorridos([
      linea('t', 'Línea 10 T · Belloto 2000', 0xFFB0338A, 0.001),
      linea('v1', 'Línea 10 V-1 · Troncos Viejos', 0xFF00727C, 0.004),
    ]);
    LocationService.instance.debugSetPosition(kQuilpueCenter, speed: 8);
    FirebaseTelemetriaService.instance.debugSetColectivos([
      ColectivoActivo(
        uid: 'otro',
        idVehiculo: 'BBCC20',
        garitaId: kGaritaPublica,
        recorridoId: 't',
        latitud: -33.047,
        longitud: kQuilpueCenter.longitude,
        ts: DateTime.now().millisecondsSinceEpoch,
      ),
    ]);
    addTearDown(() {
      TurnoService.instance.debugSetEnTurno(false);
      AuthService.instance.debugSetProfile(null);
      LocationService.instance.debugSetPosition(null);
      FirebaseTelemetriaService.instance.debugSetColectivos(const []);
      RecorridosService.instance.debugSetRecorridos(const []);
    });
    final colores = buildAppTheme(brightness: tema);
    await tester.pumpWidget(
      MaterialApp(
        theme: colores.copyWith(
          textTheme: colores.textTheme.apply(fontFamily: fuente),
        ),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, hijo) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(letra)),
          child: hijo!,
        ),
        home: crear(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  // La licencia de OpenStreetMap lo exige, y la tarjeta de abajo lo tapaba.
  for (final nombre in [
    'mapa del pasajero',
    'chofer fuera de turno',
    'chofer en turno',
  ]) {
    testWidgets('$nombre: el crédito del mapa queda a la vista', (
      tester,
    ) async {
      await abrir(tester, pantallas[nombre]!, medida: const Size(360, 640));
      final credito = tester.getRect(find.text('© OpenStreetMap'));
      for (final tarjeta in find.byType(MapOverlayCard).evaluate()) {
        final caja = tester.getRect(find.byWidget(tarjeta.widget));
        expect(caja.overlaps(credito), isFalse, reason: '$caja sobre $credito');
      }
      await cerrar(tester);
    });
  }

  for (final MapEntry(key: nombre, value: pantalla) in pantallas.entries) {
    testWidgets('$nombre: nada se corta con 320 px y la letra al doble', (
      tester,
    ) async {
      await abrir(tester, pantalla, medida: const Size(320, 568), letra: 2);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    for (final tema in Brightness.values) {
      testWidgets('$nombre: se toca, se nombra y se lee (${tema.name})', (
        tester,
      ) async {
        final semantica = tester.ensureSemantics();
        await abrir(tester, pantalla, medida: const Size(390, 844), tema: tema);
        await expectLater(tester, meetsGuideline(const _BlancoDeToque()));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await cerrar(tester);

        // El contraste se mide sobre los píxeles: con trazos finos y suavizados
        // sale menos de lo que es, así que va con la letra maciza de las
        // pruebas, y más ancho porque ocupa el doble.
        await abrir(
          tester,
          pantalla,
          medida: const Size(800, 1000),
          tema: tema,
          fuente: 'FlutterTest',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await cerrar(tester);
        semantica.dispose();
      });
    }
  }
}
