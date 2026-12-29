import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taxi1/config/garita_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/app_user.dart';
import 'package:taxi1/screens/auth/agregar_correo_screen.dart';
import 'package:taxi1/screens/auth/auth_widgets.dart';
import 'package:taxi1/screens/auth/login_screen.dart';
import 'package:taxi1/screens/auth/recuperar_clave_screen.dart';
import 'package:taxi1/screens/auth/register_screen.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/services/turno_service.dart';
import 'package:taxi1/theme/app_theme.dart';
import 'package:taxi1/utils/patente.dart';

/// Entrar con correo o patente, recuperar la contraseña y agregarle un correo a
/// una cuenta que sólo tiene patente. Con un Firebase Auth de mentira.
void main() {
  final auth = AuthService.instance;
  late _Auth firebase;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firebase = _Auth();
    auth.debugAuth = firebase;
    auth.debugSetProfile(
      const AppUser(
        uid: 'yo',
        rol: UserRole.colectivero,
        nombre: 'Juan Pérez',
        garitaId: kGaritaPublica,
        patente: 'BBCC12',
      ),
    );
  });

  tearDown(() {
    TurnoService.instance.debugSetEnTurno(false);
    auth.debugSetProfile(null);
    auth.debugAuth = null;
  });

  Matcher falla(AuthErrorCode code) =>
      throwsA(isA<AuthFailure>().having((e) => e.code, 'code', code));

  group('entrar', () {
    test(
      'un correo va tal cual; una patente, como su correo sintético',
      () async {
        for (final (escrito, conductor, esperado) in [
          (' Juan@correo.cl ', 1, 'Juan@correo.cl'),
          ('bb-cc 12', 1, 'bbcc12@chofer.coletotal.app'),
          ('BBCC12', 2, 'bbcc12.c2@chofer.coletotal.app'),
        ]) {
          firebase.error = 'wrong-password';
          await expectLater(
            auth.signInColectivero(
              identificador: escrito,
              clave: 'x',
              conductor: conductor,
            ),
            falla(AuthErrorCode.credencialesInvalidas),
          );
          expect(firebase.llamadas.last, 'entrar $esperado');
        }
      },
    );

    test('lo que no es ni correo ni patente no llega a Firebase', () async {
      await expectLater(
        auth.signInColectivero(identificador: 'juan', clave: 'x'),
        falla(AuthErrorCode.patenteInvalida),
      );
      expect(firebase.llamadas, isEmpty);
    });
  });

  group('recuperar la contraseña', () {
    test('manda el enlace, en español', () async {
      await auth.enviarRecuperacion(' juan@correo.cl ');
      expect(firebase.llamadas, ['idioma es', 'recuperar juan@correo.cl']);
    });

    test('no revela si la cuenta no existe', () async {
      firebase.error = 'user-not-found';
      await auth.enviarRecuperacion('nadie@correo.cl');
    });

    test('sí avisa de lo que el usuario puede arreglar', () async {
      for (final (codigo, esperado) in [
        ('network-request-failed', AuthErrorCode.sinConexion),
        ('too-many-requests', AuthErrorCode.demasiadosIntentos),
        ('invalid-email', AuthErrorCode.correoInvalido),
      ]) {
        firebase.error = codigo;
        await expectLater(auth.enviarRecuperacion('a@b.cl'), falla(esperado));
      }
    });
  });

  group('agregar un correo', () {
    test('sólo le falta al chofer que entra con su patente', () {
      expect(auth.sinCorreo, isTrue);
      firebase.usuario.correo = 'juan@correo.cl';
      expect(auth.sinCorreo, isFalse);
      firebase.usuario.correo = patenteToEmail('BBCC12');
      auth.debugSetProfile(null);
      expect(auth.sinCorreo, isFalse);
    });

    test('comprueba la contraseña antes de mandar el enlace', () async {
      await auth.agregarCorreo(correo: 'juan@correo.cl', clave: 'secreta');
      expect(firebase.llamadas, [
        'comprobar bbcc12@chofer.coletotal.app secreta',
        'idioma es',
        'confirmar juan@correo.cl',
      ]);

      firebase.llamadas.clear();
      firebase.error = 'invalid-credential';
      await expectLater(
        auth.agregarCorreo(correo: 'otro@correo.cl', clave: 'mala'),
        falla(AuthErrorCode.credencialesInvalidas),
      );
      expect(firebase.llamadas.any((l) => l.startsWith('confirmar')), isFalse);
    });

    test('mientras no se abre el enlace, todo sigue igual', () async {
      expect(await auth.cerrarSiCambioElCorreo(), isNull);
      expect(firebase.llamadas, isEmpty, reason: 'sin nada pendiente');

      await auth.agregarCorreo(correo: 'juan@correo.cl', clave: 'secreta');
      expect(await auth.cerrarSiCambioElCorreo(), isNull);
      // Sin red no se sabe: no se le impide trabajar.
      firebase.error = 'network-request-failed';
      expect(await auth.cerrarSiCambioElCorreo(), isNull);
      expect(auth.isSignedIn, isTrue);
    });

    test('lo que pidió otro chofer en el mismo teléfono no cuenta', () async {
      await auth.agregarCorreo(correo: 'juan@correo.cl', clave: 'secreta');
      firebase.usuario
        ..uid = 'otro'
        ..correo = 'ana@correo.cl';
      expect(await auth.cerrarSiCambioElCorreo(), isNull);
      expect(auth.isSignedIn, isTrue);
    });

    test(
      'ya confirmado, cierra la sesión y dice con qué correo volver',
      () async {
        await auth.agregarCorreo(correo: 'juan@correo.cl', clave: 'secreta');
        firebase.error = 'user-token-expired';
        expect(await auth.cerrarSiCambioElCorreo(), 'juan@correo.cl');
        expect(auth.isSignedIn, isFalse);
        expect(firebase.llamadas.last, 'salir');
        // Una sola vez.
        firebase.error = null;
        expect(await auth.cerrarSiCambioElCorreo(), isNull);
      },
    );
  });

  group('pantallas', () {
    Widget app(Widget pantalla) => MaterialApp(
      theme: buildAppTheme(brightness: Brightness.light),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: pantalla,
    );

    testWidgets('el cupo de conductor aparece sólo con una patente', (
      tester,
    ) async {
      await tester.pumpWidget(app(const LoginScreen()));
      final campo = find.byType(EmailField);
      expect(find.text('Correo o patente'), findsOneWidget);
      expect(find.byType(ConductorSlotSelector), findsNothing);
      await tester.enterText(campo, 'bbcc12');
      await tester.pump();
      expect(find.byType(ConductorSlotSelector), findsOneWidget);
      await tester.enterText(campo, 'juan@correo.cl');
      await tester.pump();
      expect(find.byType(ConductorSlotSelector), findsNothing);
    });

    testWidgets('"¿Olvidaste tu contraseña?" lleva el correo ya escrito y '
        'contesta lo mismo exista o no', (tester) async {
      await tester.pumpWidget(app(const LoginScreen()));
      await tester.enterText(find.byType(EmailField), 'juan@correo.cl');
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pumpAndSettle();
      expect(find.byType(RecuperarClaveScreen), findsOneWidget);
      expect(find.text('juan@correo.cl'), findsOneWidget);

      firebase.error = 'user-not-found';
      await tester.tap(find.text('Enviar enlace'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Si hay una cuenta con juan@correo.cl'),
        findsOneWidget,
      );
      expect(find.text('Enviar otra vez'), findsOneWidget);
    });

    testWidgets('un chofer nuevo se registra con correo y patente, sin elegir '
        'cupo', (tester) async {
      await tester.pumpWidget(app(const RegisterScreen()));
      expect(find.byType(EmailField), findsOneWidget);
      expect(find.byType(PatenteField), findsOneWidget);
      expect(find.byType(ConductorSlotSelector), findsNothing);

      // Un correo sintético no es un buzón.
      await tester.enterText(
        find.byType(EmailField),
        'bbcc12@chofer.coletotal.app',
      );
      tester.state<FormState>(find.byType(Form)).validate();
      await tester.pump();
      expect(find.text('Escribe un correo válido.'), findsOneWidget);
    });

    testWidgets('al agregar el correo explica cómo se entra después; en turno '
        'no deja', (tester) async {
      TurnoService.instance.debugSetEnTurno(true);
      await tester.pumpWidget(app(const AgregarCorreoScreen()));
      expect(find.textContaining('Termina tu turno'), findsOneWidget);
      final enviar = find.byType(BotonDeEnvio);
      expect(tester.widget<BotonDeEnvio>(enviar).onPressed, isNull);

      TurnoService.instance.debugSetEnTurno(false);
      await tester.pump();
      await tester.enterText(find.byType(EmailField), 'juan@correo.cl');
      await tester.enterText(find.byType(PasswordField), 'secreta');
      await tester.tap(enviar);
      await tester.pumpAndSettle();
      expect(find.text('Te escribimos a juan@correo.cl'), findsOneWidget);
      expect(find.textContaining('ya no con la patente'), findsOneWidget);
      expect(find.textContaining('antes de tu próximo turno'), findsOneWidget);
    });
  });
}

/// Lo justo de Firebase Auth: anota lo que se le pide y falla con [error].
class _Auth extends Fake implements FirebaseAuth {
  final llamadas = <String>[];
  String? error;
  late final usuario = _Usuario(this);

  void anotar(String llamada, {bool puedeFallar = true}) {
    llamadas.add(llamada);
    if (error case final codigo? when puedeFallar) {
      throw FirebaseAuthException(code: codigo);
    }
  }

  @override
  User? get currentUser => usuario;

  @override
  Future<void> setLanguageCode(String? code) async =>
      anotar('idioma $code', puedeFallar: false);

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async => anotar('recuperar $email');

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    anotar('entrar $email');
    throw FirebaseAuthException(code: 'wrong-password');
  }

  @override
  Future<void> signOut() async => anotar('salir', puedeFallar: false);
}

class _Usuario extends Fake implements User {
  _Usuario(this._auth);

  final _Auth _auth;
  String correo = patenteToEmail('BBCC12');

  @override
  String uid = 'yo';

  @override
  String? get email => correo;

  @override
  Future<UserCredential> reauthenticateWithCredential(
    AuthCredential credential,
  ) async {
    final c = credential as EmailAuthCredential;
    _auth.anotar('comprobar ${c.email} ${c.password}');
    return _Credencial();
  }

  @override
  Future<void> verifyBeforeUpdateEmail(
    String newEmail, [
    ActionCodeSettings? actionCodeSettings,
  ]) async => _auth.anotar('confirmar $newEmail');

  @override
  Future<void> reload() async => _auth.anotar('recargar');
}

class _Credencial extends Fake implements UserCredential {}
