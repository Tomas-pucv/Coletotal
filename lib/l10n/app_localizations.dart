import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('es')];

  /// No description provided for @navMap.
  ///
  /// In es, this message translates to:
  /// **'Mapa'**
  String get navMap;

  /// No description provided for @navRoutes.
  ///
  /// In es, this message translates to:
  /// **'Líneas'**
  String get navRoutes;

  /// No description provided for @navPreferences.
  ///
  /// In es, this message translates to:
  /// **'Preferencias'**
  String get navPreferences;

  /// No description provided for @calculatingRoute.
  ///
  /// In es, this message translates to:
  /// **'Calculando ruta…'**
  String get calculatingRoute;

  /// No description provided for @closeRoute.
  ///
  /// In es, this message translates to:
  /// **'Cerrar ruta'**
  String get closeRoute;

  /// No description provided for @routeErrorDefault.
  ///
  /// In es, this message translates to:
  /// **'No se pudo obtener la ruta. Inténtalo de nuevo.'**
  String get routeErrorDefault;

  /// No description provided for @reorientMap.
  ///
  /// In es, this message translates to:
  /// **'Orientar al norte'**
  String get reorientMap;

  /// No description provided for @recenterActive.
  ///
  /// In es, this message translates to:
  /// **'Seguimiento activo'**
  String get recenterActive;

  /// No description provided for @recenterInactive.
  ///
  /// In es, this message translates to:
  /// **'Centrar en mi ubicación'**
  String get recenterInactive;

  /// No description provided for @telemetryUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo cargar la posición de los colectivos.'**
  String get telemetryUnavailable;

  /// No description provided for @mapLayers.
  ///
  /// In es, this message translates to:
  /// **'Capas del mapa'**
  String get mapLayers;

  /// No description provided for @mapAllLinesShow.
  ///
  /// In es, this message translates to:
  /// **'Ver todas las líneas'**
  String get mapAllLinesShow;

  /// No description provided for @mapAllLinesHide.
  ///
  /// In es, this message translates to:
  /// **'Ocultar las líneas'**
  String get mapAllLinesHide;

  /// No description provided for @moreSettings.
  ///
  /// In es, this message translates to:
  /// **'Más ajustes'**
  String get moreSettings;

  /// No description provided for @veryClose.
  ///
  /// In es, this message translates to:
  /// **'Muy cerca'**
  String get veryClose;

  /// No description provided for @closeDistance.
  ///
  /// In es, this message translates to:
  /// **'Cerca'**
  String get closeDistance;

  /// No description provided for @mediumDistance.
  ///
  /// In es, this message translates to:
  /// **'A media distancia'**
  String get mediumDistance;

  /// No description provided for @far.
  ///
  /// In es, this message translates to:
  /// **'Lejos'**
  String get far;

  /// No description provided for @recentStops.
  ///
  /// In es, this message translates to:
  /// **'Consultados recientemente'**
  String get recentStops;

  /// No description provided for @locationOffMessage.
  ///
  /// In es, this message translates to:
  /// **'Activa el GPS del teléfono para ver tu posición y las líneas cercanas.'**
  String get locationOffMessage;

  /// No description provided for @locationDeniedMessage.
  ///
  /// In es, this message translates to:
  /// **'ColeTotal necesita acceso a tu ubicación para calcular rutas y mostrarte las líneas más cercanas.'**
  String get locationDeniedMessage;

  /// No description provided for @locationDisabledByPreference.
  ///
  /// In es, this message translates to:
  /// **'Tienes el rastreo de ubicación desactivado en Preferencias.'**
  String get locationDisabledByPreference;

  /// No description provided for @openSettings.
  ///
  /// In es, this message translates to:
  /// **'Abrir ajustes'**
  String get openSettings;

  /// No description provided for @retry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get retry;

  /// No description provided for @preferencesTitle.
  ///
  /// In es, this message translates to:
  /// **'Preferencias'**
  String get preferencesTitle;

  /// No description provided for @mapNormal.
  ///
  /// In es, this message translates to:
  /// **'Calles'**
  String get mapNormal;

  /// No description provided for @mapNormalDesc.
  ///
  /// In es, this message translates to:
  /// **'Mapa estándar'**
  String get mapNormalDesc;

  /// No description provided for @satellite.
  ///
  /// In es, this message translates to:
  /// **'Satélite'**
  String get satellite;

  /// No description provided for @satelliteDesc.
  ///
  /// In es, this message translates to:
  /// **'Foto aérea · requiere conexión'**
  String get satelliteDesc;

  /// No description provided for @sectionAppearance.
  ///
  /// In es, this message translates to:
  /// **'Apariencia'**
  String get sectionAppearance;

  /// No description provided for @themeLabel.
  ///
  /// In es, this message translates to:
  /// **'Tema'**
  String get themeLabel;

  /// No description provided for @themeSystemShort.
  ///
  /// In es, this message translates to:
  /// **'Auto'**
  String get themeSystemShort;

  /// No description provided for @themeLightShort.
  ///
  /// In es, this message translates to:
  /// **'Claro'**
  String get themeLightShort;

  /// No description provided for @themeDarkShort.
  ///
  /// In es, this message translates to:
  /// **'Oscuro'**
  String get themeDarkShort;

  /// No description provided for @themeSystem.
  ///
  /// In es, this message translates to:
  /// **'Automático (según el sistema)'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In es, this message translates to:
  /// **'Tema claro'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In es, this message translates to:
  /// **'Tema oscuro'**
  String get themeDark;

  /// No description provided for @fontSize.
  ///
  /// In es, this message translates to:
  /// **'Tamaño de fuente'**
  String get fontSize;

  /// No description provided for @fontSizePreviewHint.
  ///
  /// In es, this message translates to:
  /// **'Así se verán las líneas y recorridos'**
  String get fontSizePreviewHint;

  /// No description provided for @compactMode.
  ///
  /// In es, this message translates to:
  /// **'Modo compacto'**
  String get compactMode;

  /// No description provided for @compactModeDesc.
  ///
  /// In es, this message translates to:
  /// **'Filas más juntas, cabe más en pantalla'**
  String get compactModeDesc;

  /// No description provided for @animations.
  ///
  /// In es, this message translates to:
  /// **'Animaciones'**
  String get animations;

  /// No description provided for @animationsDesc.
  ///
  /// In es, this message translates to:
  /// **'Transiciones y pulso de los puntos de seña'**
  String get animationsDesc;

  /// No description provided for @sectionPrivacy.
  ///
  /// In es, this message translates to:
  /// **'Privacidad'**
  String get sectionPrivacy;

  /// No description provided for @locationTracking.
  ///
  /// In es, this message translates to:
  /// **'Rastreo de ubicación'**
  String get locationTracking;

  /// No description provided for @locationTrackingDesc.
  ///
  /// In es, this message translates to:
  /// **'Necesario para centrar el mapa y calcular rutas'**
  String get locationTrackingDesc;

  /// No description provided for @disableTrackingTitle.
  ///
  /// In es, this message translates to:
  /// **'Deshabilitar rastreo'**
  String get disableTrackingTitle;

  /// No description provided for @disableTrackingMessage.
  ///
  /// In es, this message translates to:
  /// **'¿Estás seguro? El mapa necesita tu ubicación para funcionar correctamente.'**
  String get disableTrackingMessage;

  /// No description provided for @cancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In es, this message translates to:
  /// **'Confirmar'**
  String get confirm;

  /// No description provided for @sectionAbout.
  ///
  /// In es, this message translates to:
  /// **'Acerca de'**
  String get sectionAbout;

  /// No description provided for @aboutVersion.
  ///
  /// In es, this message translates to:
  /// **'ColeTotal versión {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Líneas y recorridos de Transportes Serrano, Quilpué.'**
  String get aboutSubtitle;

  /// No description provided for @errInvalidCoords.
  ///
  /// In es, this message translates to:
  /// **'Origen o destino inválido (coordenadas fuera de rango).'**
  String get errInvalidCoords;

  /// No description provided for @errNoRoute.
  ///
  /// In es, this message translates to:
  /// **'No se pudo obtener la ruta. Verifica tu conexión.'**
  String get errNoRoute;

  /// No description provided for @errProvider.
  ///
  /// In es, this message translates to:
  /// **'El servicio de rutas no respondió correctamente.'**
  String get errProvider;

  /// No description provided for @errGeneric.
  ///
  /// In es, this message translates to:
  /// **'Ocurrió un error al calcular la ruta.'**
  String get errGeneric;

  /// No description provided for @distanceKm.
  ///
  /// In es, this message translates to:
  /// **'{value} km'**
  String distanceKm(String value);

  /// No description provided for @distanceM.
  ///
  /// In es, this message translates to:
  /// **'{value} m'**
  String distanceM(String value);

  /// No description provided for @durationMin.
  ///
  /// In es, this message translates to:
  /// **'{minutes} min'**
  String durationMin(String minutes);

  /// No description provided for @durationHour.
  ///
  /// In es, this message translates to:
  /// **'{h} h'**
  String durationHour(String h);

  /// No description provided for @durationHourMin.
  ///
  /// In es, this message translates to:
  /// **'{h} h {m} min'**
  String durationHourMin(String h, String m);

  /// No description provided for @navTurno.
  ///
  /// In es, this message translates to:
  /// **'Turno'**
  String get navTurno;

  /// No description provided for @navFlota.
  ///
  /// In es, this message translates to:
  /// **'Flota'**
  String get navFlota;

  /// No description provided for @navGarita.
  ///
  /// In es, this message translates to:
  /// **'Garita'**
  String get navGarita;

  /// No description provided for @navRecorridos.
  ///
  /// In es, this message translates to:
  /// **'Recorridos'**
  String get navRecorridos;

  /// No description provided for @navDrivers.
  ///
  /// In es, this message translates to:
  /// **'Conductores'**
  String get navDrivers;

  /// No description provided for @roleGuest.
  ///
  /// In es, this message translates to:
  /// **'Invitado'**
  String get roleGuest;

  /// No description provided for @roleColectivero.
  ///
  /// In es, this message translates to:
  /// **'Conductor'**
  String get roleColectivero;

  /// No description provided for @roleAdmin.
  ///
  /// In es, this message translates to:
  /// **'Administrador'**
  String get roleAdmin;

  /// No description provided for @roleColectiveroSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Transmites tu posición a la garita'**
  String get roleColectiveroSubtitle;

  /// No description provided for @roleAdminSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Gestionas los datos de la garita'**
  String get roleAdminSubtitle;

  /// No description provided for @openMenu.
  ///
  /// In es, this message translates to:
  /// **'Abrir menú'**
  String get openMenu;

  /// No description provided for @drawerDriverSection.
  ///
  /// In es, this message translates to:
  /// **'Mi jornada'**
  String get drawerDriverSection;

  /// No description provided for @drawerAdminSection.
  ///
  /// In es, this message translates to:
  /// **'Garita'**
  String get drawerAdminSection;

  /// No description provided for @signIn.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get signIn;

  /// No description provided for @createAccount.
  ///
  /// In es, this message translates to:
  /// **'Crear cuenta'**
  String get createAccount;

  /// No description provided for @signOut.
  ///
  /// In es, this message translates to:
  /// **'Cerrar sesión'**
  String get signOut;

  /// No description provided for @signOutShort.
  ///
  /// In es, this message translates to:
  /// **'Salir'**
  String get signOutShort;

  /// No description provided for @signOutMessage.
  ///
  /// In es, this message translates to:
  /// **'Volverás al modo invitado y dejarás de transmitir tu ubicación.'**
  String get signOutMessage;

  /// No description provided for @authLoginTitle.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get authLoginTitle;

  /// No description provided for @authRegisterTitle.
  ///
  /// In es, this message translates to:
  /// **'Crear cuenta'**
  String get authRegisterTitle;

  /// No description provided for @authRoleQuestion.
  ///
  /// In es, this message translates to:
  /// **'¿Cómo vas a entrar?'**
  String get authRoleQuestion;

  /// No description provided for @authPatente.
  ///
  /// In es, this message translates to:
  /// **'Patente'**
  String get authPatente;

  /// No description provided for @authPatenteHint.
  ///
  /// In es, this message translates to:
  /// **'BBBB12'**
  String get authPatenteHint;

  /// No description provided for @authEmail.
  ///
  /// In es, this message translates to:
  /// **'Correo electrónico'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In es, this message translates to:
  /// **'Contraseña'**
  String get authPassword;

  /// No description provided for @authPasswordConfirm.
  ///
  /// In es, this message translates to:
  /// **'Repite la contraseña'**
  String get authPasswordConfirm;

  /// No description provided for @authName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get authName;

  /// No description provided for @authNameHint.
  ///
  /// In es, this message translates to:
  /// **'Cómo quieres que te vean en la garita'**
  String get authNameHint;

  /// No description provided for @authCodigo.
  ///
  /// In es, this message translates to:
  /// **'Código de garita'**
  String get authCodigo;

  /// No description provided for @authCodigoHelp.
  ///
  /// In es, this message translates to:
  /// **'Te lo entrega el administrador de tu garita.'**
  String get authCodigoHelp;

  /// No description provided for @authCodigoChecking.
  ///
  /// In es, this message translates to:
  /// **'Comprobando código…'**
  String get authCodigoChecking;

  /// No description provided for @authCodigoValid.
  ///
  /// In es, this message translates to:
  /// **'Código válido para {garita}'**
  String authCodigoValid(String garita);

  /// No description provided for @authCodigoInvalid.
  ///
  /// In es, this message translates to:
  /// **'Ese código no existe, no está habilitado o no corresponde a este rol.'**
  String get authCodigoInvalid;

  /// No description provided for @authSubmitLogin.
  ///
  /// In es, this message translates to:
  /// **'Entrar'**
  String get authSubmitLogin;

  /// No description provided for @authSubmitRegister.
  ///
  /// In es, this message translates to:
  /// **'Crear cuenta'**
  String get authSubmitRegister;

  /// No description provided for @authNoAccount.
  ///
  /// In es, this message translates to:
  /// **'¿No tienes cuenta? Regístrate'**
  String get authNoAccount;

  /// No description provided for @authHasAccount.
  ///
  /// In es, this message translates to:
  /// **'¿Ya tienes cuenta? Inicia sesión'**
  String get authHasAccount;

  /// No description provided for @authRequired.
  ///
  /// In es, this message translates to:
  /// **'Completa este campo'**
  String get authRequired;

  /// No description provided for @authPatenteInvalid.
  ///
  /// In es, this message translates to:
  /// **'Patente inválida. Debe ser como BBBB12 o AB1234.'**
  String get authPatenteInvalid;

  /// No description provided for @authEmailInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe un correo válido.'**
  String get authEmailInvalid;

  /// No description provided for @authPasswordShort.
  ///
  /// In es, this message translates to:
  /// **'Mínimo 6 caracteres.'**
  String get authPasswordShort;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In es, this message translates to:
  /// **'Las contraseñas no coinciden.'**
  String get authPasswordMismatch;

  /// No description provided for @authEmailHelp.
  ///
  /// In es, this message translates to:
  /// **'Con él entras y recuperas tu contraseña. Usa uno que puedas abrir.'**
  String get authEmailHelp;

  /// No description provided for @authEmailOrPatente.
  ///
  /// In es, this message translates to:
  /// **'Correo o patente'**
  String get authEmailOrPatente;

  /// No description provided for @authEmailOrPatenteInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe tu correo o una patente como BBBB12.'**
  String get authEmailOrPatenteInvalid;

  /// No description provided for @authForgotPassword.
  ///
  /// In es, this message translates to:
  /// **'¿Olvidaste tu contraseña?'**
  String get authForgotPassword;

  /// No description provided for @gotIt.
  ///
  /// In es, this message translates to:
  /// **'Entendido'**
  String get gotIt;

  /// No description provided for @authSlot.
  ///
  /// In es, this message translates to:
  /// **'Conductor {n}'**
  String authSlot(int n);

  /// No description provided for @authSlotHelp.
  ///
  /// In es, this message translates to:
  /// **'Si varios conductores usan el mismo auto, cada uno entra con su número y su propia contraseña.'**
  String get authSlotHelp;

  /// No description provided for @codesTitle.
  ///
  /// In es, this message translates to:
  /// **'Códigos de garita'**
  String get codesTitle;

  /// No description provided for @codesDesc.
  ///
  /// In es, this message translates to:
  /// **'Crea, activa o desactiva códigos para inscribir conductores y administradores'**
  String get codesDesc;

  /// No description provided for @codesEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin códigos de acceso'**
  String get codesEmptyTitle;

  /// No description provided for @codesEmptyBody.
  ///
  /// In es, this message translates to:
  /// **'Crea un código de conductor o de administrador para inscribir usuarios en tu garita.'**
  String get codesEmptyBody;

  /// No description provided for @codesNotice.
  ///
  /// In es, this message translates to:
  /// **'Comparte el código de conductor sólo con los conductores de tu línea. Si un código se filtra, apágalo aquí y crea uno nuevo.'**
  String get codesNotice;

  /// No description provided for @codeNew.
  ///
  /// In es, this message translates to:
  /// **'Nuevo código'**
  String get codeNew;

  /// No description provided for @codeNewTitle.
  ///
  /// In es, this message translates to:
  /// **'Nuevo código de garita'**
  String get codeNewTitle;

  /// No description provided for @codeLabel.
  ///
  /// In es, this message translates to:
  /// **'Código'**
  String get codeLabel;

  /// No description provided for @codeHint.
  ///
  /// In es, this message translates to:
  /// **'Ej: CONDUCTORSERRANOS'**
  String get codeHint;

  /// No description provided for @codeRandom.
  ///
  /// In es, this message translates to:
  /// **'Generar código aleatorio'**
  String get codeRandom;

  /// No description provided for @codeTooShort.
  ///
  /// In es, this message translates to:
  /// **'Mínimo 4 caracteres.'**
  String get codeTooShort;

  /// No description provided for @codeUseConductor.
  ///
  /// In es, this message translates to:
  /// **'Usa CONDUCTOR en lugar de CHOFER o COLECTIVERO.'**
  String get codeUseConductor;

  /// No description provided for @codeRoleOn.
  ///
  /// In es, this message translates to:
  /// **'{rol} · Activo'**
  String codeRoleOn(String rol);

  /// No description provided for @codeRoleOff.
  ///
  /// In es, this message translates to:
  /// **'{rol} · Desactivado'**
  String codeRoleOff(String rol);

  /// No description provided for @codeCopy.
  ///
  /// In es, this message translates to:
  /// **'Copiar código'**
  String get codeCopy;

  /// No description provided for @codeCopied.
  ///
  /// In es, this message translates to:
  /// **'Código {codigo} copiado.'**
  String codeCopied(String codigo);

  /// No description provided for @codeSaved.
  ///
  /// In es, this message translates to:
  /// **'Código {codigo} guardado.'**
  String codeSaved(String codigo);

  /// No description provided for @codeDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar código'**
  String get codeDelete;

  /// No description provided for @codeDeleted.
  ///
  /// In es, this message translates to:
  /// **'Código eliminado.'**
  String get codeDeleted;

  /// No description provided for @codeDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'Eliminar código de garita'**
  String get codeDeleteTitle;

  /// No description provided for @codeDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará el código «{codigo}». Quienes ya se registraron conservan su cuenta, pero nadie más podrá inscribirse con él.'**
  String codeDeleteBody(String codigo);

  /// No description provided for @routeLineLabel.
  ///
  /// In es, this message translates to:
  /// **'Línea'**
  String get routeLineLabel;

  /// No description provided for @routeLineHint.
  ///
  /// In es, this message translates to:
  /// **'Ej: Línea 10'**
  String get routeLineHint;

  /// No description provided for @routeVariantLabel.
  ///
  /// In es, this message translates to:
  /// **'Variante'**
  String get routeVariantLabel;

  /// No description provided for @routeVariantHint.
  ///
  /// In es, this message translates to:
  /// **'Ej: T, V-1'**
  String get routeVariantHint;

  /// No description provided for @routeVariantName.
  ///
  /// In es, this message translates to:
  /// **'Nombre de la variante'**
  String get routeVariantName;

  /// No description provided for @routeVariantNameHint.
  ///
  /// In es, this message translates to:
  /// **'Ej: Belloto 2000 - Las Rosas, Troncos Viejos...'**
  String get routeVariantNameHint;

  /// No description provided for @routeNameHint.
  ///
  /// In es, this message translates to:
  /// **'Ej: Línea 10 [T] Belloto 2000'**
  String get routeNameHint;

  /// No description provided for @routeStreetsCount.
  ///
  /// In es, this message translates to:
  /// **'Calles {sentido} ({cantidad})'**
  String routeStreetsCount(String sentido, int cantidad);

  /// No description provided for @routeStreetHint.
  ///
  /// In es, this message translates to:
  /// **'Agregar calle o pegar varias (;)'**
  String get routeStreetHint;

  /// No description provided for @routeStreetNotFound.
  ///
  /// In es, this message translates to:
  /// **'No se encontró la calle «{calle}» en Quilpué: quedó fuera del trazado automático.'**
  String routeStreetNotFound(String calle);

  /// No description provided for @routeStreetsAdded.
  ///
  /// In es, this message translates to:
  /// **'{total, plural, one{1 calle agregada} other{{total} calles agregadas}} ({trazadas} en el mapa)'**
  String routeStreetsAdded(int total, int trazadas);

  /// No description provided for @routePasteTooltip.
  ///
  /// In es, this message translates to:
  /// **'Pegar la cartola completa'**
  String get routePasteTooltip;

  /// No description provided for @routePasteTitle.
  ///
  /// In es, this message translates to:
  /// **'Pegar cartola ({sentido})'**
  String routePasteTitle(String sentido);

  /// No description provided for @routePasteBody.
  ///
  /// In es, this message translates to:
  /// **'Pega las calles de la cartola oficial del MTT, separadas por punto y coma o en líneas distintas.'**
  String get routePasteBody;

  /// No description provided for @routePasteHint.
  ///
  /// In es, this message translates to:
  /// **'SERRANO; COVADONGA; SAN MARTIN; BAQUEDANO; ...'**
  String get routePasteHint;

  /// No description provided for @routePasteAction.
  ///
  /// In es, this message translates to:
  /// **'Trazar'**
  String get routePasteAction;

  /// No description provided for @recoverTitle.
  ///
  /// In es, this message translates to:
  /// **'Recuperar contraseña'**
  String get recoverTitle;

  /// No description provided for @recoverIntro.
  ///
  /// In es, this message translates to:
  /// **'Te enviaremos un enlace para elegir una contraseña nueva.'**
  String get recoverIntro;

  /// No description provided for @recoverSend.
  ///
  /// In es, this message translates to:
  /// **'Enviar enlace'**
  String get recoverSend;

  /// No description provided for @recoverResend.
  ///
  /// In es, this message translates to:
  /// **'Enviar otra vez'**
  String get recoverResend;

  /// No description provided for @recoverSent.
  ///
  /// In es, this message translates to:
  /// **'Si hay una cuenta con {correo}, en unos minutos te llegará el enlace. Revisa también el correo no deseado.'**
  String recoverSent(String correo);

  /// No description provided for @recoverPatenteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Entras sólo con tu patente?'**
  String get recoverPatenteTitle;

  /// No description provided for @recoverPatenteBody.
  ///
  /// In es, this message translates to:
  /// **'Esa cuenta no tiene un correo al que escribirte. Pide en tu garita un código nuevo y regístrate otra vez, ahora con tu correo.'**
  String get recoverPatenteBody;

  /// No description provided for @addEmailTitle.
  ///
  /// In es, this message translates to:
  /// **'Agrega tu correo'**
  String get addEmailTitle;

  /// No description provided for @addEmailIntro.
  ///
  /// In es, this message translates to:
  /// **'Si algún día olvidas tu contraseña, podrás recuperarla con él. Los pasajeros y la garita no lo ven.'**
  String get addEmailIntro;

  /// No description provided for @addEmailCurrentPassword.
  ///
  /// In es, this message translates to:
  /// **'Tu contraseña actual'**
  String get addEmailCurrentPassword;

  /// No description provided for @addEmailWrongPassword.
  ///
  /// In es, this message translates to:
  /// **'Esa no es tu contraseña actual.'**
  String get addEmailWrongPassword;

  /// No description provided for @addEmailSend.
  ///
  /// In es, this message translates to:
  /// **'Enviar enlace de confirmación'**
  String get addEmailSend;

  /// No description provided for @addEmailInShift.
  ///
  /// In es, this message translates to:
  /// **'Termina tu turno para agregar el correo: al confirmarlo se cierra tu sesión.'**
  String get addEmailInShift;

  /// No description provided for @addEmailSentTitle.
  ///
  /// In es, this message translates to:
  /// **'Te escribimos a {correo}'**
  String addEmailSentTitle(String correo);

  /// No description provided for @addEmailSentBody.
  ///
  /// In es, this message translates to:
  /// **'Abre el enlace para confirmarlo. Desde entonces entras con tu correo, ya no con la patente. La contraseña es la misma.'**
  String get addEmailSentBody;

  /// No description provided for @addEmailSentWarning.
  ///
  /// In es, this message translates to:
  /// **'Ábrelo antes de tu próximo turno, no durante: al confirmarlo se cierra tu sesión y tu auto deja de verse en el mapa.'**
  String get addEmailSentWarning;

  /// No description provided for @addEmailConfirmed.
  ///
  /// In es, this message translates to:
  /// **'Tu correo quedó confirmado. Vuelve a entrar con {correo}.'**
  String addEmailConfirmed(String correo);

  /// No description provided for @addEmailReminder.
  ///
  /// In es, this message translates to:
  /// **'Agrega tu correo para no perder tu cuenta'**
  String get addEmailReminder;

  /// No description provided for @addEmailDismiss.
  ///
  /// In es, this message translates to:
  /// **'Ahora no'**
  String get addEmailDismiss;

  /// No description provided for @authShowPassword.
  ///
  /// In es, this message translates to:
  /// **'Mostrar contraseña'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In es, this message translates to:
  /// **'Ocultar contraseña'**
  String get authHidePassword;

  /// No description provided for @authWelcome.
  ///
  /// In es, this message translates to:
  /// **'Hola, {nombre}'**
  String authWelcome(String nombre);

  /// No description provided for @authGuestHint.
  ///
  /// In es, this message translates to:
  /// **'El invitado no necesita cuenta: cierra esta pantalla y sigue usando el mapa.'**
  String get authGuestHint;

  /// No description provided for @errAuthCredentials.
  ///
  /// In es, this message translates to:
  /// **'Patente o contraseña incorrecta. Si agregaste un correo a tu cuenta, entra con él.'**
  String get errAuthCredentials;

  /// No description provided for @errAuthCredentialsEmail.
  ///
  /// In es, this message translates to:
  /// **'Correo o contraseña incorrecta.'**
  String get errAuthCredentialsEmail;

  /// No description provided for @errAuthAccountInUse.
  ///
  /// In es, this message translates to:
  /// **'Ya existe una cuenta registrada con esos datos.'**
  String get errAuthAccountInUse;

  /// No description provided for @errAuthWeakPassword.
  ///
  /// In es, this message translates to:
  /// **'La contraseña es muy débil: usa al menos 6 caracteres.'**
  String get errAuthWeakPassword;

  /// No description provided for @errAuthPatenteInvalid.
  ///
  /// In es, this message translates to:
  /// **'Patente inválida.'**
  String get errAuthPatenteInvalid;

  /// No description provided for @errAuthCodigoInvalid.
  ///
  /// In es, this message translates to:
  /// **'Código de garita inválido para ese rol.'**
  String get errAuthCodigoInvalid;

  /// No description provided for @errAuthDisabled.
  ///
  /// In es, this message translates to:
  /// **'Tu cuenta está deshabilitada. Habla con tu garita.'**
  String get errAuthDisabled;

  /// No description provided for @errAuthTooMany.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos. Espera unos minutos y vuelve a probar.'**
  String get errAuthTooMany;

  /// No description provided for @errAuthNetwork.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión. Revisa tu red e inténtalo de nuevo.'**
  String get errAuthNetwork;

  /// No description provided for @errAuthUnknown.
  ///
  /// In es, this message translates to:
  /// **'No se pudo completar la operación. Inténtalo de nuevo.'**
  String get errAuthUnknown;

  /// No description provided for @sectionAccount.
  ///
  /// In es, this message translates to:
  /// **'Cuenta'**
  String get sectionAccount;

  /// No description provided for @turnoTitle.
  ///
  /// In es, this message translates to:
  /// **'Turno'**
  String get turnoTitle;

  /// No description provided for @turnoOn.
  ///
  /// In es, this message translates to:
  /// **'En servicio'**
  String get turnoOn;

  /// No description provided for @turnoOff.
  ///
  /// In es, this message translates to:
  /// **'Fuera de servicio'**
  String get turnoOff;

  /// No description provided for @turnoStart.
  ///
  /// In es, this message translates to:
  /// **'Iniciar turno'**
  String get turnoStart;

  /// No description provided for @turnoEnd.
  ///
  /// In es, this message translates to:
  /// **'Terminar turno'**
  String get turnoEnd;

  /// No description provided for @capacityAvailable.
  ///
  /// In es, this message translates to:
  /// **'Disponible'**
  String get capacityAvailable;

  /// No description provided for @capacityHalf.
  ///
  /// In es, this message translates to:
  /// **'Medio lleno'**
  String get capacityHalf;

  /// No description provided for @capacityFull.
  ///
  /// In es, this message translates to:
  /// **'Lleno'**
  String get capacityFull;

  /// No description provided for @capacityAvailableLong.
  ///
  /// In es, this message translates to:
  /// **'Disponible (con asientos)'**
  String get capacityAvailableLong;

  /// No description provided for @capacityHalfLong.
  ///
  /// In es, this message translates to:
  /// **'Medio lleno (pocos cupos)'**
  String get capacityHalfLong;

  /// No description provided for @capacityFullLong.
  ///
  /// In es, this message translates to:
  /// **'Lleno (sin cupos)'**
  String get capacityFullLong;

  /// No description provided for @colectivoTitle.
  ///
  /// In es, this message translates to:
  /// **'Colectivo {patente}'**
  String colectivoTitle(String patente);

  /// No description provided for @colectivoNoRoute.
  ///
  /// In es, this message translates to:
  /// **'Sin recorrido informado'**
  String get colectivoNoRoute;

  /// No description provided for @colectivoLastSignal.
  ///
  /// In es, this message translates to:
  /// **'Última señal hace {tiempo}'**
  String colectivoLastSignal(String tiempo);

  /// No description provided for @colectivoNoSignal.
  ///
  /// In es, this message translates to:
  /// **'Sin señal'**
  String get colectivoNoSignal;

  /// No description provided for @colectivoSemanticLabel.
  ///
  /// In es, this message translates to:
  /// **'Colectivo {patente}, {estado}'**
  String colectivoSemanticLabel(String patente, String estado);

  /// No description provided for @turnoIssueTracking.
  ///
  /// In es, this message translates to:
  /// **'Tienes el rastreo de ubicación desactivado en Preferencias. Actívalo para poder iniciar tu turno.'**
  String get turnoIssueTracking;

  /// No description provided for @turnoIssueInactive.
  ///
  /// In es, this message translates to:
  /// **'Tu cuenta está deshabilitada por la garita. Habla con el administrador.'**
  String get turnoIssueInactive;

  /// No description provided for @turnoIssueLocation.
  ///
  /// In es, this message translates to:
  /// **'No se pudo acceder al GPS. Revisa que esté encendido y que la app tenga permiso.'**
  String get turnoIssueLocation;

  /// No description provided for @turnoConsent.
  ///
  /// In es, this message translates to:
  /// **'Al iniciar el turno compartes tu ubicación en tiempo real con los pasajeros y con tu garita, mientras el turno esté activo. Puedes detenerlo cuando quieras (Ley 19.628).'**
  String get turnoConsent;

  /// No description provided for @turnoOnlyDrivers.
  ///
  /// In es, this message translates to:
  /// **'Esta sección es para los conductores de la garita.'**
  String get turnoOnlyDrivers;

  /// No description provided for @turnoNotificationTitle.
  ///
  /// In es, this message translates to:
  /// **'ColeTotal — en servicio'**
  String get turnoNotificationTitle;

  /// No description provided for @turnoNotificationText.
  ///
  /// In es, this message translates to:
  /// **'Transmitiendo tu posición a los pasajeros'**
  String get turnoNotificationText;

  /// No description provided for @turnoNotificationNoGps.
  ///
  /// In es, this message translates to:
  /// **'Sin GPS: los pasajeros te ven donde estabas'**
  String get turnoNotificationNoGps;

  /// No description provided for @turnoOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin señal: tu posición se enviará apenas vuelva la conexión.'**
  String get turnoOffline;

  /// No description provided for @turnoRoute.
  ///
  /// In es, this message translates to:
  /// **'Recorrido'**
  String get turnoRoute;

  /// No description provided for @turnoRouteChange.
  ///
  /// In es, this message translates to:
  /// **'Cambiar'**
  String get turnoRouteChange;

  /// No description provided for @turnoRouteChoose.
  ///
  /// In es, this message translates to:
  /// **'Elegir'**
  String get turnoRouteChoose;

  /// No description provided for @turnoRouteNone.
  ///
  /// In es, this message translates to:
  /// **'Sin recorrido asignado'**
  String get turnoRouteNone;

  /// No description provided for @turnoRoutePick.
  ///
  /// In es, this message translates to:
  /// **'Elegir recorrido'**
  String get turnoRoutePick;

  /// No description provided for @turnoRouteEmpty.
  ///
  /// In es, this message translates to:
  /// **'Tu garita todavía no tiene recorridos activos.'**
  String get turnoRouteEmpty;

  /// No description provided for @turnoRecenter.
  ///
  /// In es, this message translates to:
  /// **'Volver a centrar'**
  String get turnoRecenter;

  /// No description provided for @turnoEndConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Terminar el turno?'**
  String get turnoEndConfirmTitle;

  /// No description provided for @turnoEndConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'Los pasajeros dejarán de ver tu colectivo en el mapa.'**
  String get turnoEndConfirmBody;

  /// No description provided for @turnoConsentTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu ubicación durante el turno'**
  String get turnoConsentTitle;

  /// No description provided for @turnoView2d.
  ///
  /// In es, this message translates to:
  /// **'Vista plana, con el norte arriba'**
  String get turnoView2d;

  /// No description provided for @turnoView3d.
  ///
  /// In es, this message translates to:
  /// **'Vista de navegación'**
  String get turnoView3d;

  /// No description provided for @turnoGuideTitle.
  ///
  /// In es, this message translates to:
  /// **'Para que tu turno no se corte'**
  String get turnoGuideTitle;

  /// No description provided for @turnoGuideIntro.
  ///
  /// In es, this message translates to:
  /// **'Este teléfono puede cerrar la app o cortarle la conexión con la pantalla bloqueada, y los pasajeros dejan de ver tu colectivo.'**
  String get turnoGuideIntro;

  /// No description provided for @turnoGuideXiaomi.
  ///
  /// In es, this message translates to:
  /// **'Abre los ajustes de ColeTotal, deja «Ahorro de batería» en «Sin restricciones» y activa el «Inicio automático».'**
  String get turnoGuideXiaomi;

  /// No description provided for @turnoGuideSamsung.
  ///
  /// In es, this message translates to:
  /// **'Abre los ajustes de ColeTotal, entra a «Batería» y elige «Sin restricciones». Después, en los ajustes de batería del teléfono, agrega ColeTotal a la lista de aplicaciones que nunca se suspenden.'**
  String get turnoGuideSamsung;

  /// No description provided for @turnoGuideHuawei.
  ///
  /// In es, this message translates to:
  /// **'En los ajustes de batería del teléfono, entra a «Inicio de aplicaciones», quita la administración automática de ColeTotal y deja activadas todas sus opciones.'**
  String get turnoGuideHuawei;

  /// No description provided for @turnoGuideOppo.
  ///
  /// In es, this message translates to:
  /// **'Abre los ajustes de ColeTotal, entra al uso de batería y permite que funcione en segundo plano. Si aparece, activa también el inicio automático.'**
  String get turnoGuideOppo;

  /// No description provided for @turnoGuideVivo.
  ///
  /// In es, this message translates to:
  /// **'En los ajustes de batería del teléfono, permite el consumo alto en segundo plano para ColeTotal. En los ajustes de la aplicación, activa el inicio automático.'**
  String get turnoGuideVivo;

  /// No description provided for @turnoGuideMotorola.
  ///
  /// In es, this message translates to:
  /// **'Abre los ajustes de ColeTotal, entra al uso de batería y elige «Sin restricciones».'**
  String get turnoGuideMotorola;

  /// No description provided for @turnoGuideGeneral.
  ///
  /// In es, this message translates to:
  /// **'Abre los ajustes de ColeTotal, entra a «Batería» y elige la opción sin restricciones.'**
  String get turnoGuideGeneral;

  /// No description provided for @turnoGuideNote.
  ///
  /// In es, this message translates to:
  /// **'Los nombres pueden cambiar según el modelo.'**
  String get turnoGuideNote;

  /// No description provided for @turnoGuideOpen.
  ///
  /// In es, this message translates to:
  /// **'Abrir ajustes'**
  String get turnoGuideOpen;

  /// No description provided for @turnoGuideLater.
  ///
  /// In es, this message translates to:
  /// **'Ahora no'**
  String get turnoGuideLater;

  /// No description provided for @turnoNotSending.
  ///
  /// In es, this message translates to:
  /// **'Sin transmitir'**
  String get turnoNotSending;

  /// No description provided for @turnoNoGps.
  ///
  /// In es, this message translates to:
  /// **'Sin GPS: los pasajeros te ven donde estabas. Buscando la señal…'**
  String get turnoNoGps;

  /// No description provided for @turnoGpsOff.
  ///
  /// In es, this message translates to:
  /// **'El GPS está apagado. Enciéndelo para que los pasajeros te vean.'**
  String get turnoGpsOff;

  /// No description provided for @turnoCutTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu turno se cortó a las {hora}'**
  String turnoCutTitle(String hora);

  /// No description provided for @turnoCutBody.
  ///
  /// In es, this message translates to:
  /// **'Los pasajeros ya no ven tu colectivo. ¿Quieres seguir transmitiendo?'**
  String get turnoCutBody;

  /// No description provided for @turnoCutMemory.
  ///
  /// In es, this message translates to:
  /// **'Al teléfono le faltó memoria y cerró la app.'**
  String get turnoCutMemory;

  /// No description provided for @turnoCutCrash.
  ///
  /// In es, this message translates to:
  /// **'La app falló y se cerró.'**
  String get turnoCutCrash;

  /// No description provided for @turnoCutClosed.
  ///
  /// In es, this message translates to:
  /// **'La app se cerró desde el teléfono.'**
  String get turnoCutClosed;

  /// No description provided for @turnoCutContinue.
  ///
  /// In es, this message translates to:
  /// **'Continuar turno'**
  String get turnoCutContinue;

  /// No description provided for @turnoCutEnd.
  ///
  /// In es, this message translates to:
  /// **'Terminar'**
  String get turnoCutEnd;

  /// No description provided for @turnoCutHelp.
  ///
  /// In es, this message translates to:
  /// **'Cómo evitarlo'**
  String get turnoCutHelp;

  /// No description provided for @agoSeconds.
  ///
  /// In es, this message translates to:
  /// **'{n} s'**
  String agoSeconds(String n);

  /// No description provided for @agoMinutes.
  ///
  /// In es, this message translates to:
  /// **'{n} min'**
  String agoMinutes(String n);

  /// No description provided for @save.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get delete;

  /// No description provided for @adminOnly.
  ///
  /// In es, this message translates to:
  /// **'Esta sección es para los administradores de garita.'**
  String get adminOnly;

  /// No description provided for @adminMetricUnits.
  ///
  /// In es, this message translates to:
  /// **'En servicio'**
  String get adminMetricUnits;

  /// No description provided for @adminMetricRoutes.
  ///
  /// In es, this message translates to:
  /// **'Líneas activas'**
  String get adminMetricRoutes;

  /// No description provided for @adminRoutesDesc.
  ///
  /// In es, this message translates to:
  /// **'Dibuja la ida y la vuelta de cada línea'**
  String get adminRoutesDesc;

  /// No description provided for @adminDriversDesc.
  ///
  /// In es, this message translates to:
  /// **'Habilita o deshabilita a tus conductores'**
  String get adminDriversDesc;

  /// No description provided for @adminFleetDesc.
  ///
  /// In es, this message translates to:
  /// **'Dónde está cada unidad ahora mismo'**
  String get adminFleetDesc;

  /// No description provided for @adminSectionData.
  ///
  /// In es, this message translates to:
  /// **'Datos de la línea'**
  String get adminSectionData;

  /// No description provided for @adminSectionOps.
  ///
  /// In es, this message translates to:
  /// **'Operación'**
  String get adminSectionOps;

  /// No description provided for @savedOffline.
  ///
  /// In es, this message translates to:
  /// **'Guardado sin conexión: se sincronizará al recuperar la señal.'**
  String get savedOffline;

  /// No description provided for @fleetEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ninguna unidad en servicio ahora mismo.'**
  String get fleetEmpty;

  /// No description provided for @fleetEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Aparecerán aquí en cuanto un conductor inicie su turno.'**
  String get fleetEmptyHint;

  /// No description provided for @fleetSeenNow.
  ///
  /// In es, this message translates to:
  /// **'Ahora mismo'**
  String get fleetSeenNow;

  /// No description provided for @fleetSeenAgo.
  ///
  /// In es, this message translates to:
  /// **'Hace {minutos} min'**
  String fleetSeenAgo(String minutos);

  /// No description provided for @fleetUnitsInService.
  ///
  /// In es, this message translates to:
  /// **'{count} en servicio'**
  String fleetUnitsInService(String count);

  /// No description provided for @fleetAllGaritas.
  ///
  /// In es, this message translates to:
  /// **'Todas las garitas'**
  String get fleetAllGaritas;

  /// No description provided for @routeAdd.
  ///
  /// In es, this message translates to:
  /// **'Nueva línea'**
  String get routeAdd;

  /// No description provided for @routeEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar línea'**
  String get routeEdit;

  /// No description provided for @routeName.
  ///
  /// In es, this message translates to:
  /// **'Nombre de la línea'**
  String get routeName;

  /// No description provided for @routeActive.
  ///
  /// In es, this message translates to:
  /// **'Línea activa'**
  String get routeActive;

  /// No description provided for @routeSaved.
  ///
  /// In es, this message translates to:
  /// **'Línea guardada.'**
  String get routeSaved;

  /// No description provided for @routeDeleted.
  ///
  /// In es, this message translates to:
  /// **'Línea eliminada.'**
  String get routeDeleted;

  /// No description provided for @routesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Todavía no hay líneas.'**
  String get routesEmpty;

  /// No description provided for @routeDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'Eliminar línea'**
  String get routeDeleteTitle;

  /// No description provided for @routeDeleteMessage.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará {nombre}, con su ida y su vuelta.'**
  String routeDeleteMessage(String nombre);

  /// No description provided for @routeTraceHint.
  ///
  /// In es, this message translates to:
  /// **'Mantén presionado el mapa para marcar el recorrido punto por punto. La app lo ajusta a las calles y a sus sentidos de tránsito.'**
  String get routeTraceHint;

  /// No description provided for @driversEmpty.
  ///
  /// In es, this message translates to:
  /// **'Todavía no hay conductores registrados en tu garita.'**
  String get driversEmpty;

  /// No description provided for @driversEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Entrégales el código de garita para que se registren.'**
  String get driversEmptyHint;

  /// No description provided for @driverInService.
  ///
  /// In es, this message translates to:
  /// **'En servicio'**
  String get driverInService;

  /// No description provided for @driverEnableHelp.
  ///
  /// In es, this message translates to:
  /// **'Un conductor deshabilitado no puede iniciar turno ni transmitir su posición.'**
  String get driverEnableHelp;

  /// No description provided for @driversPasswordHelp.
  ///
  /// In es, this message translates to:
  /// **'Un conductor con correo recupera su contraseña desde «¿Olvidaste tu contraseña?», al iniciar sesión. Si entra con su patente y la perdió, deshabilita su cuenta y entrégale un código nuevo para que se registre otra vez.'**
  String get driversPasswordHelp;

  /// No description provided for @driverSaved.
  ///
  /// In es, this message translates to:
  /// **'Cambios guardados.'**
  String get driverSaved;

  /// No description provided for @lineOnMap.
  ///
  /// In es, this message translates to:
  /// **'Recorrido de {nombre}'**
  String lineOnMap(String nombre);

  /// No description provided for @clearLine.
  ///
  /// In es, this message translates to:
  /// **'Quitar recorrido'**
  String get clearLine;

  /// No description provided for @searchAddressHint.
  ///
  /// In es, this message translates to:
  /// **'¿A qué dirección vas?'**
  String get searchAddressHint;

  /// No description provided for @searchNoResults.
  ///
  /// In es, this message translates to:
  /// **'No se encontró esa dirección.'**
  String get searchNoResults;

  /// No description provided for @searchSearching.
  ///
  /// In es, this message translates to:
  /// **'Buscando…'**
  String get searchSearching;

  /// No description provided for @searchClear.
  ///
  /// In es, this message translates to:
  /// **'Limpiar'**
  String get searchClear;

  /// No description provided for @suggestTitle.
  ///
  /// In es, this message translates to:
  /// **'Cómo llegar en colectivo'**
  String get suggestTitle;

  /// No description provided for @suggestSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Ordenadas por lo que caminas en total'**
  String get suggestSubtitle;

  /// No description provided for @suggestTakeLine.
  ///
  /// In es, this message translates to:
  /// **'Toma {linea} ({sentido})'**
  String suggestTakeLine(String linea, String sentido);

  /// No description provided for @suggestTotal.
  ///
  /// In es, this message translates to:
  /// **'{d} a pie en total'**
  String suggestTotal(String d);

  /// No description provided for @suggestEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ninguna línea pasa cerca de ti y de tu destino a la vez.'**
  String get suggestEmpty;

  /// No description provided for @suggestLocationNeeded.
  ///
  /// In es, this message translates to:
  /// **'Necesitamos tu ubicación para recomendarte una línea.'**
  String get suggestLocationNeeded;

  /// No description provided for @sentidoIda.
  ///
  /// In es, this message translates to:
  /// **'Ida'**
  String get sentidoIda;

  /// No description provided for @sentidoVuelta.
  ///
  /// In es, this message translates to:
  /// **'Vuelta'**
  String get sentidoVuelta;

  /// No description provided for @routeActiveDesc.
  ///
  /// In es, this message translates to:
  /// **'La ven los pasajeros y la pueden elegir los conductores'**
  String get routeActiveDesc;

  /// No description provided for @routeInactive.
  ///
  /// In es, this message translates to:
  /// **'Apagada'**
  String get routeInactive;

  /// No description provided for @routeSummaryBoth.
  ///
  /// In es, this message translates to:
  /// **'Ida {ida} · vuelta {vuelta}'**
  String routeSummaryBoth(String ida, String vuelta);

  /// No description provided for @routeSummaryIdaOnly.
  ///
  /// In es, this message translates to:
  /// **'Sólo ida · {ida}'**
  String routeSummaryIdaOnly(String ida);

  /// No description provided for @routeSummaryEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin recorrido dibujado'**
  String get routeSummaryEmpty;

  /// No description provided for @routeAddPointHint.
  ///
  /// In es, this message translates to:
  /// **'Mantén presionado el mapa para agregar el siguiente punto'**
  String get routeAddPointHint;

  /// No description provided for @routeUndoPoint.
  ///
  /// In es, this message translates to:
  /// **'Deshacer el último punto'**
  String get routeUndoPoint;

  /// No description provided for @routeClearPoints.
  ///
  /// In es, this message translates to:
  /// **'Borrar los puntos de este sentido'**
  String get routeClearPoints;

  /// No description provided for @routeVueltaFromIda.
  ///
  /// In es, this message translates to:
  /// **'Empezar la vuelta desde la ida'**
  String get routeVueltaFromIda;

  /// No description provided for @routePointsButton.
  ///
  /// In es, this message translates to:
  /// **'Puntos ({count})'**
  String routePointsButton(String count);

  /// No description provided for @routePointLabel.
  ///
  /// In es, this message translates to:
  /// **'Punto {n}'**
  String routePointLabel(String n);

  /// No description provided for @routeTrayectoSummary.
  ///
  /// In es, this message translates to:
  /// **'{count} puntos · {distancia}'**
  String routeTrayectoSummary(String count, String distancia);

  /// No description provided for @routeSnapping.
  ///
  /// In es, this message translates to:
  /// **'Ajustando a las calles…'**
  String get routeSnapping;

  /// No description provided for @routeSnapFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo ajustar a las calles. Revisa que los puntos estén sobre calles.'**
  String get routeSnapFailed;

  /// No description provided for @routeNeedsIda.
  ///
  /// In es, this message translates to:
  /// **'Marca al menos dos puntos en la ida.'**
  String get routeNeedsIda;

  /// No description provided for @linesSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Buscar línea…'**
  String get linesSearchHint;

  /// No description provided for @linesEmpty.
  ///
  /// In es, this message translates to:
  /// **'La garita todavía no ha publicado sus líneas.'**
  String get linesEmpty;

  /// No description provided for @linesNoMatch.
  ///
  /// In es, this message translates to:
  /// **'Ninguna línea coincide con tu búsqueda.'**
  String get linesNoMatch;

  /// No description provided for @linesPassesAt.
  ///
  /// In es, this message translates to:
  /// **'Pasa a {d} de ti'**
  String linesPassesAt(String d);

  /// No description provided for @linesOnlyIda.
  ///
  /// In es, this message translates to:
  /// **'Sólo ida'**
  String get linesOnlyIda;

  /// No description provided for @lineShowOnMap.
  ///
  /// In es, this message translates to:
  /// **'Ver en el mapa'**
  String get lineShowOnMap;

  /// No description provided for @suggestWalkToLine.
  ///
  /// In es, this message translates to:
  /// **'Camina {d} hasta la línea'**
  String suggestWalkToLine(String d);

  /// No description provided for @suggestRide.
  ///
  /// In es, this message translates to:
  /// **'Viaja {d} en colectivo'**
  String suggestRide(String d);

  /// No description provided for @suggestWalkFromLine.
  ///
  /// In es, this message translates to:
  /// **'Bájate a {d} de tu destino'**
  String suggestWalkFromLine(String d);

  /// No description provided for @boardHere.
  ///
  /// In es, this message translates to:
  /// **'Súbete aquí'**
  String get boardHere;

  /// No description provided for @alightHere.
  ///
  /// In es, this message translates to:
  /// **'Bájate aquí'**
  String get alightHere;

  /// No description provided for @tripBoardHint.
  ///
  /// In es, this message translates to:
  /// **'Hazle la seña al colectivo en el punto marcado'**
  String get tripBoardHint;

  /// No description provided for @hailHere.
  ///
  /// In es, this message translates to:
  /// **'Hazle seña aquí'**
  String get hailHere;

  /// No description provided for @hailToward.
  ///
  /// In es, this message translates to:
  /// **'Hacia {lugar}'**
  String hailToward(String lugar);

  /// No description provided for @hailTowardCenter.
  ///
  /// In es, this message translates to:
  /// **'Hacia el centro'**
  String get hailTowardCenter;

  /// No description provided for @hailBothWays.
  ///
  /// In es, this message translates to:
  /// **'Ida y regreso'**
  String get hailBothWays;

  /// No description provided for @hailLineTitle.
  ///
  /// In es, this message translates to:
  /// **'Línea {linea}'**
  String hailLineTitle(String linea);

  /// No description provided for @hailSwitch.
  ///
  /// In es, this message translates to:
  /// **'Tomarlo en el otro sentido'**
  String get hailSwitch;

  /// No description provided for @terminalCenter.
  ///
  /// In es, this message translates to:
  /// **'Centro'**
  String get terminalCenter;

  /// No description provided for @tapToSeeBoarding.
  ///
  /// In es, this message translates to:
  /// **'Tocar para ver dónde subir'**
  String get tapToSeeBoarding;

  /// No description provided for @routePointRemoved.
  ///
  /// In es, this message translates to:
  /// **'Punto eliminado'**
  String get routePointRemoved;

  /// No description provided for @undo.
  ///
  /// In es, this message translates to:
  /// **'Deshacer'**
  String get undo;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
