import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:taxi1/config/map_config.dart';
import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/app_user.dart';
import 'package:taxi1/models/recorrido.dart';
import 'package:taxi1/navigation/app_destination.dart';
import 'package:taxi1/screens/auth/agregar_correo_screen.dart';
import 'package:taxi1/screens/main_screen.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/services/firebase_telemetria_service.dart';
import 'package:taxi1/services/location_service.dart';
import 'package:taxi1/services/preferences_service.dart';
import 'package:taxi1/services/puntos_de_sena.dart';
import 'package:taxi1/services/recorridos_service.dart';
import 'package:taxi1/services/segundo_plano.dart';
import 'package:taxi1/services/session_log_service.dart' show TurnoInterrumpido;
import 'package:taxi1/services/turno_service.dart';
import 'package:taxi1/theme/app_colors.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/theme/breakpoints.dart';
import 'package:taxi1/theme/line_colors.dart';
import 'package:taxi1/utils/navegacion.dart';
import 'package:taxi1/utils/tile_coords.dart';
import 'package:taxi1/widgets/app_map.dart';
import 'package:taxi1/widgets/colectivo_marker.dart';
import 'package:taxi1/widgets/insignia_linea.dart';
import 'package:taxi1/widgets/map_attribution.dart';
import 'package:taxi1/widgets/map_overlay_card.dart';
import 'package:taxi1/widgets/map_style_sheet.dart';
import 'package:taxi1/widgets/recorrido_lines.dart';
import 'package:taxi1/widgets/state_views.dart';

/// Pantalla de jornada del conductor, diseñada como vista de navegación con el
/// mapa a pantalla completa y el vehículo representado por una flecha direccional.
///
/// Fuera de turno, la cámara sigue al conductor con el norte arriba y presenta
/// el botón de "Iniciar turno". En turno, la cámara se inclina y rota con el
/// sentido de marcha, manteniendo abajo el selector de línea y el control para
/// finalizar el turno.
class TurnoScreen extends StatefulWidget {
  const TurnoScreen({super.key});

  /// Cuánto queda la flecha por encima del panel de abajo, en navegación.
  static const double flechaSobreElPanel = 110;

  /// Alto de los controles del panel de abajo: cómodos de tocar manejando,
  /// en una sola fila.
  static const double altoControles = 48;

  @override
  State<TurnoScreen> createState() => _TurnoScreenState();
}

class _TurnoScreenState extends State<TurnoScreen> {
  final _turno = TurnoService.instance;
  final _auth = AuthService.instance;
  final _recorridos = RecorridosService.instance;
  final _prefs = PreferencesService.instance;
  final _nav = MainNavigationController.instance;
  final _mapController = AppMapController();

  /// Si la cámara sigue a la flecha. Un gesto sobre el mapa la suelta y
  /// "Volver a centrar" la retoma.
  bool _siguiendo = true;
  bool _estabaEnTurno = false;

  /// En turno, la vista de navegación (inclinada, girando con el sentido de
  /// marcha) o la plana con el norte arriba. El botón 2D/3D la cambia; cada
  /// turno empieza en navegación.
  bool _vista3d = true;

  /// Zoom de la navegación ([zoomParaVelocidad]) y cuándo cambió por última
  /// vez: cambia como mucho cada [_esperaZoom], porque cada cambio suelta y
  /// retoma el seguimiento de la cámara.
  double _zoomNavegacion = kZoomsNavegacion.first;
  DateTime _cambioZoom = DateTime.fromMillisecondsSinceEpoch(0);
  static const _esperaZoom = Duration(seconds: 8);

  /// El alto del panel de abajo, para dejar la flecha justo encima.
  final _panelKey = GlobalKey();
  double _altoPanel = 0;

  bool _pantallaEncendida = false;

  @override
  void initState() {
    super.initState();
    _estabaEnTurno = _turno.enTurno;
    _turno.addListener(_onChanged);
    _auth.addListener(_onChanged);
    _prefs.addListener(_onChanged);
    _nav.addListener(_onChanged);
    _recorridos.addListener(_onRecorridosChanged);
    _actualizarPantalla();
  }

  @override
  void dispose() {
    _turno.removeListener(_onChanged);
    _auth.removeListener(_onChanged);
    _prefs.removeListener(_onChanged);
    _nav.removeListener(_onChanged);
    _recorridos.removeListener(_onRecorridosChanged);
    if (_pantallaEncendida) unawaited(_encenderPantalla(false));
    super.dispose();
  }

  void _onChanged() {
    final enTurno = _turno.enTurno;
    if (enTurno != _estabaEnTurno) {
      _estabaEnTurno = enTurno;
      // Al iniciar o terminar el turno la cámara vuelve a la flecha: en
      // navegación, o en la vista de siempre.
      _siguiendo = true;
      _vista3d = true;
    }
    _actualizarPantalla();
    if (mounted) setState(() {});
  }

  /// Una línea elegida en la pestaña Líneas se muestra entera; para volver a
  /// la flecha está "Volver a centrar".
  void _onRecorridosChanged() {
    final linea = _recorridos.selected;
    if (linea != null && _recorridos.tomarEncuadre()) {
      _siguiendo = false;
      unawaited(_encuadrar(linea));
    }
    _onChanged();
  }

  Future<void> _encuadrar(Recorrido linea) async {
    final puntos = [for (final (_, t) in linea.trayectos) ...t.trazado];
    if (puntos.isEmpty || !mounted) return;
    final size = MediaQuery.sizeOf(context);
    final vista = encuadre(
      puntos,
      ancho: size.width,
      alto: size.height * 0.55,
      zoomMaximo: kStreetZoom,
    );
    await _mapController.animateToOverview(vista.centro, zoom: vista.zoom);
  }

  /// La pantalla queda encendida durante el turno, mientras se ve esta
  /// pestaña. Al salir de la app Android la suelta solo.
  void _actualizarPantalla() {
    final encender = _turno.enTurno && _nav.destination == AppDestination.turno;
    if (encender == _pantallaEncendida) return;
    _pantallaEncendida = encender;
    unawaited(_encenderPantalla(encender));
  }

  static Future<void> _encenderPantalla(bool encender) async {
    try {
      await WakelockPlus.toggle(enable: encender);
    } catch (e) {
      // Sin el plugin (pruebas, escritorio) la pantalla sigue su curso.
      debugPrint('TurnoScreen: no se pudo cambiar el bloqueo de pantalla: $e');
    }
  }

  /// Si el chofer ya aceptó compartir su ubicación durante el turno.
  static const _claveConsentimiento = 'turno_consentimiento_aceptado';

  /// El aviso de la Ley 19.628 antes del primer turno: qué se comparte, con
  /// quién y hasta cuándo. Antes iba siempre a la vista en el panel; ahora se
  /// acepta una vez y queda en el botón (i).
  Future<bool> _aceptarConsentimiento(AppLocalizations l10n) async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool(_claveConsentimiento) == true) return true;
    } catch (_) {}
    if (!mounted) return false;
    final acepta = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.privacy_tip_outlined),
        title: Text(l10n.turnoConsentTitle),
        content: Text(l10n.turnoConsent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.turnoStart),
          ),
        ],
      ),
    );
    if (acepta != true) return false;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_claveConsentimiento, true);
    } catch (_) {}
    return true;
  }

  Future<void> _mostrarConsentimiento(AppLocalizations l10n) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.privacy_tip_outlined),
          title: Text(l10n.turnoConsentTitle),
          content: Text(l10n.turnoConsent),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      );

  /// Antes de transmitir: el consentimiento la primera vez, y lo que el turno
  /// necesita para seguir con la pantalla bloqueada o en otra app (ver
  /// [SegundoPlano]). En las marcas que cortan a las apps por su cuenta,
  /// además, los pasos para evitarlo, una sola vez.
  Future<void> _iniciarTurno() async {
    final l10n = AppLocalizations.of(context)!;
    final mensajes = ScaffoldMessenger.of(context);
    final correo = await AuthService.instance.cerrarSiCambioElCorreo();
    if (correo != null) {
      mensajes.showSnackBar(
        SnackBar(
          content: Text(l10n.addEmailConfirmed(correo)),
          duration: const Duration(seconds: 10),
        ),
      );
      return;
    }
    if (!mounted || !await _aceptarConsentimiento(l10n)) return;
    final marca = await SegundoPlano.preparar();
    if (!mounted) return;
    await _turno.iniciarTurno();
    if (!mounted || marca == null || !_turno.enTurno) return;
    await SegundoPlano.marcarGuiaMostrada();
    if (mounted) await _mostrarGuia(marca);
  }

  /// Los pasos para que el teléfono no corte el turno, según su marca.
  Future<void> _mostrarGuia(MarcaConRestricciones? marca) async {
    final l10n = AppLocalizations.of(context)!;
    final pasos = switch (marca) {
      MarcaConRestricciones.xiaomi => l10n.turnoGuideXiaomi,
      MarcaConRestricciones.samsung => l10n.turnoGuideSamsung,
      MarcaConRestricciones.huawei => l10n.turnoGuideHuawei,
      MarcaConRestricciones.oppo => l10n.turnoGuideOppo,
      MarcaConRestricciones.vivo => l10n.turnoGuideVivo,
      MarcaConRestricciones.motorola => l10n.turnoGuideMotorola,
      null => l10n.turnoGuideGeneral,
    };
    final abrir = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.battery_alert_outlined),
        title: Text(l10n.turnoGuideTitle),
        scrollable: true,
        content: Text(
          '${l10n.turnoGuideIntro}\n\n$pasos\n\n${l10n.turnoGuideNote}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.turnoGuideLater),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.turnoGuideOpen),
          ),
        ],
      ),
    );
    if (abrir == true) await SegundoPlano.abrirAjustes();
  }

  double _zoomPara(double? metrosPorSegundo) {
    final ahora = DateTime.now();
    if (ahora.difference(_cambioZoom) < _esperaZoom) return _zoomNavegacion;
    final zoom = zoomParaVelocidad(
      metrosPorSegundo == null ? null : metrosPorSegundo * 3.6,
      _zoomNavegacion,
    );
    if (zoom != _zoomNavegacion) {
      _zoomNavegacion = zoom;
      _cambioZoom = ahora;
    }
    return _zoomNavegacion;
  }

  void _medirPanel() {
    final alto = _panelKey.currentContext?.size?.height;
    if (alto == null || !mounted) return;
    // Redondeado: un píxel de diferencia no justifica mover la cámara.
    final redondeado = (alto / 8).round() * 8.0;
    if (redondeado != _altoPanel) setState(() => _altoPanel = redondeado);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = _auth.profile;

    if (profile == null || profile.rol != UserRole.colectivero) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.turnoTitle),
          leading: IconButton(
            icon: const Icon(Icons.menu),
            tooltip: l10n.openMenu,
            onPressed: _nav.openDrawer,
          ),
        ),
        body: StatusMessageView(
          icon: Icons.local_taxi_outlined,
          title: l10n.turnoTitle,
          message: l10n.turnoOnlyDrivers,
        ),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _medirPanel());
    final enTurno = _turno.enTurno;
    final abajoSeguro = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          // La cámara de navegación se centra entre los márgenes: abajo, el
          // panel; arriba, lo justo para que la flecha quede a
          // [TurnoScreen.flechaSobreElPanel] del panel y se vea el camino.
          final abajo = _altoPanel + AppSpacing.lg + abajoSeguro;
          final arriba = math.max(
            0.0,
            constraints.maxHeight - abajo - 2 * TurnoScreen.flechaSobreElPanel,
          );
          return Stack(
            children: [
              _MapaTurno(
                controller: _mapController,
                style: MapStyle.fromPref(_prefs.mapType),
                follow: !_siguiendo
                    ? MapFollow.none
                    : enTurno && _vista3d
                    ? MapFollow.navigation
                    : MapFollow.position,
                insets: EdgeInsets.only(top: arriba, bottom: abajo),
                zoomPara: _zoomPara,
                // Los demás colectivos se deslizan sólo mientras se ve esta
                // pestaña, y con "Animaciones" encendidas.
                animarColectivos:
                    _prefs.animationsEnabled &&
                    _nav.destination == AppDestination.turno,
                onUserGesture: () {
                  if (_siguiendo) setState(() => _siguiendo = false);
                },
              ),
              Positioned.fill(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // La píldora de estado y, a su lado, los botones
                        // del mapa: una sola franja arriba.
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _barraEstado(l10n)),
                            const SizedBox(width: AppSpacing.sm),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FloatingActionButton.small(
                                  heroTag: 'turno_capas',
                                  tooltip: l10n.mapLayers,
                                  onPressed: () => showMapStyleSheet(context),
                                  child: const Icon(Icons.layers_outlined),
                                ),
                                if (enTurno) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  FloatingActionButton.small(
                                    heroTag: 'turno_vista',
                                    tooltip: _vista3d
                                        ? l10n.turnoView2d
                                        : l10n.turnoView3d,
                                    // Cambiar de vista también vuelve a la
                                    // flecha, como en Google Maps.
                                    onPressed: () => setState(() {
                                      _vista3d = !_vista3d;
                                      _siguiendo = true;
                                    }),
                                    child: Text(
                                      _vista3d ? '2D' : '3D',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            // En horizontal el panel puede no caber entero.
                            child: SingleChildScrollView(
                              reverse: true,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: Breakpoints.maxContentWidth,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!_siguiendo) ...[
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: _BotonRecentrar(
                                          label: l10n.turnoRecenter,
                                          onPressed: () =>
                                              setState(() => _siguiendo = true),
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.md),
                                    ],
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: MapCredit(
                                        style: MapStyle.fromPref(
                                          _prefs.mapType,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    ..._tarjetaLinea(l10n),
                                    KeyedSubtree(
                                      key: _panelKey,
                                      child: enTurno
                                          ? _panelEnTurno(l10n)
                                          : _panelFueraDeTurno(l10n),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Arriba, siempre a la vista: el menú y si se está transmitiendo. Desde el
  /// asiento del conductor tiene que leerse de un vistazo, sin tapar el mapa.
  Widget _barraEstado(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);
    final activo = _turno.enTurno;

    return MapOverlayCard(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.menu),
                tooltip: l10n.openMenu,
                onPressed: _nav.openDrawer,
              ),
              Expanded(
                child: _SegunSenal(
                  builder: (context, corte) {
                    // "En servicio" sólo si de verdad se está transmitiendo.
                    final cortado = activo && corte != null;
                    return Row(
                      children: [
                        Icon(
                          cortado ? Icons.error : Icons.circle,
                          size: cortado ? 16 : 10,
                          color: cortado
                              ? scheme.error
                              : activo
                              ? status.disponible
                              : scheme.outline,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            cortado
                                ? l10n.turnoNotSending
                                : activo
                                ? l10n.turnoOn
                                : l10n.turnoOff,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          if (activo) const _AvisoSinSenal(),
        ],
      ),
    );
  }

  /// La línea que se está viendo, si se eligió otra en la pestaña Líneas. La X
  /// vuelve a la línea del turno.
  List<Widget> _tarjetaLinea(AppLocalizations l10n) {
    final linea = _recorridos.selected;
    if (linea == null) return const [];
    return [
      MapOverlayCard(
        padding: const EdgeInsets.only(left: AppSpacing.md),
        child: Row(
          children: [
            Icon(
              Icons.circle,
              size: 10,
              color: LineColors.of(context, linea).color,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                l10n.lineOnMap(linea.nombre),
                style: Theme.of(context).textTheme.labelLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: l10n.clearLine,
              visualDensity: VisualDensity.compact,
              onPressed: _recorridos.clearSelection,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
    ];
  }

  /// Fuera de turno: el recorrido a cubrir y, debajo, "Iniciar turno" y el
  /// botón que explica qué se comparte.
  Widget _panelFueraDeTurno(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final issue = _issueMessage(l10n);
    final cortado = _turno.interrumpido;
    if (cortado != null) {
      return _TarjetaInferior(
        aviso: issue,
        child: _TurnoCortado(
          turno: cortado,
          ocupado: _turno.busy,
          onContinuar: _iniciarTurno,
          onTerminar: _turno.descartarInterrumpido,
          onAyuda: () async {
            final telefono = await SegundoPlano.telefono();
            if (!mounted) return;
            await _mostrarGuia(
              MarcaConRestricciones.deFabricante(
                telefono['fabricante'] as String?,
              ),
            );
          },
        ),
      );
    }

    return _TarjetaInferior(
      aviso: issue,
      recorrido: _botonRecorrido(l10n),
      pie: const _AvisoSinCorreo(),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _turno.busy ? null : _iniciarTurno,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, TurnoScreen.altoControles),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                textStyle: theme.textTheme.titleSmall,
              ),
              icon: _turno.busy
                  ? const _Girando()
                  : const Icon(Icons.navigation, size: 20),
              label: Text(l10n.turnoStart),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: l10n.turnoConsentTitle,
            onPressed: () => _mostrarConsentimiento(l10n),
          ),
        ],
      ),
    );
  }

  /// En turno: el recorrido asignado y el botón para terminar el turno (con
  /// confirmación previa para evitar cierres accidentales).
  Widget _panelEnTurno(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final issue = _issueMessage(l10n);

    return _TarjetaInferior(
      aviso: issue,
      recorrido: _botonRecorrido(l10n),
      child: FilledButton.icon(
        onPressed: _turno.busy ? null : () => _confirmarFin(l10n),
        style: FilledButton.styleFrom(
          backgroundColor: scheme.errorContainer,
          foregroundColor: scheme.onErrorContainer,
          minimumSize: const Size(0, TurnoScreen.altoControles),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          textStyle: theme.textTheme.titleSmall,
        ),
        icon: _turno.busy
            ? const _Girando()
            : const Icon(Icons.stop_rounded, size: 22),
        label: Text(l10n.turnoEnd),
      ),
    );
  }

  Future<void> _confirmarFin(AppLocalizations l10n) async {
    final scheme = Theme.of(context).colorScheme;
    final terminar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.turnoEndConfirmTitle),
        content: Text(l10n.turnoEndConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: Text(l10n.turnoEnd),
          ),
        ],
      ),
    );
    if (terminar == true) await _turno.terminarTurno();
  }

  Widget _botonRecorrido(AppLocalizations l10n) => _BotonRecorrido(
    recorrido: _turno.recorridoAsignado,
    onTap: _turno.recorridosDisponibles.isEmpty
        ? null
        : () => _pickRecorrido(l10n),
  );

  Future<void> _pickRecorrido(AppLocalizations l10n) async {
    final elegido = await showModalBottomSheet<_RecorridoChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _ListaDeRecorridos(
        recorridos: _turno.recorridosDisponibles,
        actual: _turno.recorridoAsignado,
      ),
    );

    if (elegido == null) return;
    await _turno.setRecorridoAsignado(elegido.recorrido);
  }

  String? _issueMessage(AppLocalizations l10n) => switch (_turno.issue) {
    TurnoIssue.none => null,
    TurnoIssue.trackingDisabled => l10n.turnoIssueTracking,
    TurnoIssue.cuentaInactiva => l10n.turnoIssueInactive,
    TurnoIssue.ubicacionNoDisponible => l10n.turnoIssueLocation,
  };
}

/// Qué recorrido cubre el chofer y cómo cambiarlo. Ocupa todo el ancho y se
/// toca en cualquier parte: antes era una píldora chica con el nombre cortado, y
/// los choferes no la distinguían como un botón.
class _BotonRecorrido extends StatelessWidget {
  const _BotonRecorrido({required this.recorrido, required this.onTap});

  final Recorrido? recorrido;

  /// `null` si la garita no tiene recorridos para elegir.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final recorrido = this.recorrido;
    // Con la letra grande no caben lado a lado en un teléfono angosto.
    final letraGrande = MediaQuery.textScalerOf(context).scale(16) > 21;
    // Un botón a la vista, pero no otro que tocar: toda la tarjeta hace lo
    // mismo.
    final accion = onTap == null
        ? null
        : DecoratedBox(
            decoration: ShapeDecoration(
              color: scheme.primaryContainer,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                recorrido == null
                    ? l10n.turnoRouteChoose
                    : l10n.turnoRouteChange,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );

    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: Material(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    if (recorrido != null) ...[
                      InsigniaLinea(recorrido, grande: true),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.turnoRoute,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            recorrido?.nombre ??
                                (onTap == null
                                    ? l10n.turnoRouteEmpty
                                    : l10n.turnoRouteNone),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (accion != null && letraGrande) ...[
                            const SizedBox(height: AppSpacing.xs),
                            accion,
                          ],
                        ],
                      ),
                    ),
                    if (accion != null && !letraGrande) ...[
                      const SizedBox(width: AppSpacing.sm),
                      accion,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La hoja para elegir recorrido: filas altas, con la misma insignia del mapa y
/// hacia dónde va, para acertar de un toque desde el auto.
class _ListaDeRecorridos extends StatelessWidget {
  const _ListaDeRecorridos({required this.recorridos, required this.actual});

  final List<Recorrido> recorridos;
  final Recorrido? actual;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    Widget fila({
      required Widget icono,
      required String titulo,
      required bool elegido,
      required Recorrido? recorrido,
      String? detalle,
    }) => ListTile(
      minTileHeight: 68,
      leading: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 72),
        child: Align(widthFactor: 1, child: icono),
      ),
      title: Text(titulo, style: theme.textTheme.titleMedium),
      subtitle: detalle == null ? null : Text(detalle),
      trailing: elegido
          ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
          : null,
      selected: elegido,
      selectedTileColor: theme.colorScheme.primaryContainer.withValues(
        alpha: 0.35,
      ),
      selectedColor: theme.colorScheme.onSurface,
      onTap: () => Navigator.pop(context, _RecorridoChoice(recorrido)),
    );

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Text(l10n.turnoRoutePick, style: theme.textTheme.titleLarge),
        ),
        for (final r in recorridos)
          fila(
            icono: InsigniaLinea(r, grande: true),
            titulo: r.nombre,
            detalle: switch (PuntosDeSena.destino(r, Sentido.ida)) {
              null => null,
              DestinoSena(esCentro: true) => l10n.hailTowardCenter,
              DestinoSena(:final lugar) => l10n.hailToward(lugar!),
            },
            elegido: actual?.id == r.id,
            recorrido: r,
          ),
        // Al final: casi siempre se viene a elegir uno.
        fila(
          icono: const Icon(Icons.block),
          titulo: l10n.turnoRouteNone,
          elegido: actual == null,
          recorrido: null,
        ),
      ],
    );
  }
}

/// La tarjeta de abajo del chofer: flota sobre el mapa con poco margen, para
/// tapar lo menos posible. Un aviso (GPS, cuenta deshabilitada) va encima de
/// sus controles.
class _TarjetaInferior extends StatelessWidget {
  const _TarjetaInferior({
    required this.child,
    this.aviso,
    this.recorrido,
    this.pie,
  });

  /// Su control principal: iniciar o terminar el turno.
  final Widget child;
  final String? aviso;

  /// El botón del recorrido, encima de [child].
  final Widget? recorrido;

  /// Algo que puede esperar, al final.
  final Widget? pie;

  @override
  Widget build(BuildContext context) {
    final aviso = this.aviso;
    final recorrido = this.recorrido;
    // Con el teléfono acostado no sobra alto: los dos van lado a lado.
    final acostado = MediaQuery.sizeOf(context).height < 480;
    return MapOverlayCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (aviso != null) ...[
            InlineNotice(
              icon: Icons.warning_amber_outlined,
              message: aviso,
              tone: StatusTone.warning,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (recorrido == null)
            child
          else if (acostado)
            Row(
              children: [
                Expanded(flex: 3, child: recorrido),
                const SizedBox(width: AppSpacing.sm),
                Expanded(flex: 2, child: child),
              ],
            )
          else ...[
            recorrido,
            const SizedBox(height: AppSpacing.sm),
            child,
          ],
          ?pie,
        ],
      ),
    );
  }
}

/// Le recuerda a un chofer que entra con su patente que puede agregar un correo.
/// Al cerrarlo no vuelve por una semana; en el menú queda siempre.
class _AvisoSinCorreo extends StatefulWidget {
  const _AvisoSinCorreo();

  static const _keyCerrado = 'aviso_correo_cerrado_ts';
  static const _descanso = Duration(days: 7);

  @override
  State<_AvisoSinCorreo> createState() => _AvisoSinCorreoState();
}

class _AvisoSinCorreoState extends State<_AvisoSinCorreo> {
  /// Hasta leer la preferencia, no se muestra: aparecer tarde es mejor que
  /// parpadear.
  bool _mostrar = false;

  @override
  void initState() {
    super.initState();
    if (AuthService.instance.sinCorreo) unawaited(_leer());
  }

  Future<void> _leer() async {
    final sp = await SharedPreferences.getInstance();
    final ts = sp.getInt(_AvisoSinCorreo._keyCerrado) ?? 0;
    final cerrado = DateTime.fromMillisecondsSinceEpoch(ts);
    if (mounted &&
        DateTime.now().difference(cerrado) > _AvisoSinCorreo._descanso) {
      setState(() => _mostrar = true);
    }
  }

  Future<void> _cerrar() async {
    setState(() => _mostrar = false);
    final sp = await SharedPreferences.getInstance();
    await sp.setInt(
      _AvisoSinCorreo._keyCerrado,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_mostrar || !AuthService.instance.sinCorreo) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: TextButton.icon(
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              minimumSize: const Size(0, AppSpacing.minTapTarget),
              textStyle: theme.textTheme.bodyMedium,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AgregarCorreoScreen(),
              ),
            ),
            icon: const Icon(Icons.mark_email_unread_outlined, size: 20),
            label: Text(l10n.addEmailReminder),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 20),
          tooltip: l10n.addEmailDismiss,
          onPressed: _cerrar,
        ),
      ],
    );
  }
}

/// "Volver a centrar": una píldora chica, flotando sobre el mapa como sus
/// demás controles.
class _BotonRecentrar extends StatelessWidget {
  const _BotonRecentrar({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ElevatedButton.icon(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        visualDensity: VisualDensity.compact,
        textStyle: theme.textTheme.labelLarge,
        backgroundColor: theme.colorScheme.mapControl,
        foregroundColor: theme.colorScheme.onSurface,
        elevation: 4,
      ),
      icon: const Icon(Icons.navigation, size: 18),
      label: Text(label),
    );
  }
}

class _Girando extends StatelessWidget {
  const _Girando();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// El mapa del chofer. Escucha por su cuenta lo que cambia a cada rato (el
/// GPS, una vez por segundo en turno, y la flota en vivo), para no reconstruir
/// los controles de encima con cada arreglo.
class _MapaTurno extends StatelessWidget {
  const _MapaTurno({
    required this.controller,
    required this.style,
    required this.follow,
    required this.insets,
    required this.zoomPara,
    required this.animarColectivos,
    required this.onUserGesture,
  });

  final AppMapController controller;
  final MapStyle style;
  final MapFollow follow;
  final EdgeInsets insets;

  /// El zoom de navegación para una velocidad en m/s.
  final double Function(double? metrosPorSegundo) zoomPara;

  /// Si los demás colectivos se deslizan de una posición a la siguiente.
  final bool animarColectivos;
  final VoidCallback onUserGesture;

  static final _sinHora = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Widget build(BuildContext context) {
    final location = LocationService.instance;
    final telemetria = FirebaseTelemetriaService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([location, telemetria.state]),
      builder: (context, _) {
        final auth = AuthService.instance;
        final turno = TurnoService.instance;
        final recorridos = RecorridosService.instance;
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final position = location.position;
        final ahora = telemetria.serverNow();

        // El chofer es la flecha: su propio colectivo no se dibuja encima.
        final otros = colectivosVisibles(
          telemetria.state.value.colectivos,
        ).where((c) => c.uid != auth.uid);
        final oscuro = mapaOscuro(context, style);
        final elegida = recorridos.selected ?? turno.recorridoAsignado;

        return AppMap(
          controller: controller,
          initialCenter: position ?? kQuilpueCenter,
          initialZoom: position == null ? kInitialZoom : kStreetZoom,
          style: style,
          attributionAlignment: null,
          onUserGesture: onUserGesture,
          navigation: MapNavigation(
            fix: position == null
                ? null
                : MapUserFix(
                    point: position,
                    time: location.timestamp ?? _sinHora,
                    heading: location.heading,
                    speed: location.speed,
                    accuracy: location.accuracy,
                  ),
            follow: follow,
            zoom: turno.enTurno ? zoomPara(location.speed) : kStreetZoom,
            insets: insets,
          ),
          // Sólo su línea: las demás, o sus puntos de seña, son ruido para
          // quien maneja.
          lines: [
            if (elegida != null)
              ...recorridoLines(
                elegida,
                oscuro: oscuro,
                sentido: recorridos.selected != null
                    ? recorridos.selectedSentido
                    : null,
                badge: true,
                arrows: true,
              ),
          ],
          // Sin toque: manejando, una ficha que se abre es una distracción.
          // La etiqueta dice quién es y qué recorrido cubre.
          animateVehicles: animarColectivos,
          vehicles: [
            for (final c in otros)
              colectivoMarker(
                c,
                isMe: false,
                offline: c.seemsOffline(ahora),
                primary: scheme.primary,
                l10n: l10n,
                oscuro: oscuro,
                linea: lineaDeColectivo(c),
                conPatente: true,
              ),
          ],
        );
      },
    );
  }
}

/// Lo que devuelve la hoja de recorridos. Envolverlo distingue "eligió Sin
/// recorrido" (`recorrido` nulo) de "cerró la hoja" (la hoja devuelve `null`).
class _RecorridoChoice {
  const _RecorridoChoice(this.recorrido);
  final Recorrido? recorrido;
}

/// Por qué los pasajeros no están viendo moverse al colectivo.
enum _Corte { gps, gpsApagado, red }

/// Se redibuja al perder o recuperar el GPS o la conexión, sin redibujar toda
/// la pantalla.
class _SegunSenal extends StatelessWidget {
  const _SegunSenal({required this.builder});

  final Widget Function(BuildContext context, _Corte? corte) builder;

  @override
  Widget build(BuildContext context) {
    final location = LocationService.instance;
    final conectado = TurnoService.instance.conectado;
    return ListenableBuilder(
      listenable: Listenable.merge([location, conectado]),
      builder: (context, _) => builder(
        context,
        // El GPS primero: es lo que el chofer puede arreglar.
        location.gpsPerdido
            ? location.issue == LocationIssue.serviceDisabled
                  ? _Corte.gpsApagado
                  : _Corte.gps
            : conectado.value
            ? null
            : _Corte.red,
      ),
    );
  }
}

/// En turno, por qué no se está transmitiendo. Sin esto el chofer seguía
/// leyendo "En servicio" mientras los pasajeros no lo veían.
class _AvisoSinSenal extends StatelessWidget {
  const _AvisoSinSenal();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _SegunSenal(
      builder: (context, corte) {
        if (corte == null) return const SizedBox.shrink();
        final (icono, mensaje) = switch (corte) {
          _Corte.gps => (Icons.gps_not_fixed, l10n.turnoNoGps),
          _Corte.gpsApagado => (Icons.gps_off, l10n.turnoGpsOff),
          _Corte.red => (
            Icons.signal_cellular_connected_no_internet_0_bar,
            l10n.turnoOffline,
          ),
        };
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            0,
            0,
            AppSpacing.sm,
          ),
          child: Semantics(
            liveRegion: true,
            child: InlineNotice(icon: icono, message: mensaje),
          ),
        );
      },
    );
  }
}

/// La app se cerró en pleno turno: cuándo, por qué si se sabe, y si se quiere
/// seguir transmitiendo.
class _TurnoCortado extends StatelessWidget {
  const _TurnoCortado({
    required this.turno,
    required this.ocupado,
    required this.onContinuar,
    required this.onTerminar,
    required this.onAyuda,
  });

  final TurnoInterrumpido turno;
  final bool ocupado;
  final VoidCallback onContinuar;
  final VoidCallback onTerminar;
  final VoidCallback onAyuda;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final hora = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(turno.fin),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final motivo = switch (turno.motivo) {
      'LOW_MEMORY' => l10n.turnoCutMemory,
      'CRASH' || 'CRASH_NATIVE' || 'ANR' => l10n.turnoCutCrash,
      'USER_REQUESTED' || 'USER_STOPPED' => l10n.turnoCutClosed,
      _ => null,
    };

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.turnoCutTitle(hora), style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            motivo == null ? l10n.turnoCutBody : '$motivo ${l10n.turnoCutBody}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: ocupado ? null : onContinuar,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, TurnoScreen.altoControles),
            ),
            icon: ocupado
                ? const _Girando()
                : const Icon(Icons.navigation, size: 20),
            label: Text(l10n.turnoCutContinue),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(onPressed: onAyuda, child: Text(l10n.turnoCutHelp)),
              TextButton(
                onPressed: ocupado ? null : onTerminar,
                child: Text(l10n.turnoCutEnd),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
