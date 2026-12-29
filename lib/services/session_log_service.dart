import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taxi1/config/app_version.dart';
import 'package:taxi1/services/firestore_writes.dart';
import 'package:taxi1/services/segundo_plano.dart';

/// Evento individual capturado durante el turno de un conductor.
class SessionLogEvent {
  const SessionLogEvent({
    required this.tipo,
    required this.timestamp,
    this.datos = const {},
  });

  /// Tipo de evento: SHIFT_START, SHIFT_END, GPS_LOST, NETWORK_LOST,
  /// NETWORK_FAIL, ROUTE_CHANGED. Los cortes llevan cuánto duraron
  /// (`segundosSinSenal`) y si la app estaba a la vista (`enPantalla`).
  final String tipo;
  final int timestamp;
  final Map<String, dynamic> datos;

  Map<String, dynamic> toMap() => {
    'tipo': tipo,
    'ts': timestamp,
    'datos': datos,
  };

  factory SessionLogEvent.fromMap(Map<String, dynamic> map) => SessionLogEvent(
    tipo: (map['tipo'] as String?) ?? 'UNKNOWN',
    timestamp:
        (map['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    datos: (map['datos'] as Map?)?.cast<String, dynamic>() ?? const {},
  );
}

/// Un turno que no terminó con el botón: la app se cerró a mitad de camino.
@immutable
class TurnoInterrumpido {
  const TurnoInterrumpido({
    required this.uid,
    required this.fin,
    this.recorridoId,
    this.motivo,
  });

  final String? uid;

  /// Lo último que se supo del turno.
  final DateTime fin;
  final String? recorridoId;

  /// Por qué Android cerró la app (`LOW_MEMORY`, `CRASH`…), si lo informó.
  final String? motivo;
}

/// Servicio de auditoría y diagnóstico operacional de turnos en terreno.
///
/// Registra las incidencias del turno activo (pérdidas de GPS y de red,
/// cambios de recorrido asignado) en un búfer local persistido y sube un
/// documento consolidado por jornada al finalizar:
/// `garitas/{garitaId}/auditoria_turnos/{sessionId}`.
class SessionLogService {
  SessionLogService._();
  static final SessionLogService instance = SessionLogService._();

  static const _kCurrentSessionKey = 'coletotal_current_shift_session';
  static const _kPendingSessionsKey = 'coletotal_pending_shift_sessions';

  /// Límite de eventos por turno para mantener el documento muy por debajo del
  /// máximo de 1 MiB de Firestore y de la cota de 500 eventos de las reglas.
  static const int maxEventos = 300;

  /// Tope de turnos guardados a la espera de red.
  static const int maxPendientes = 20;

  /// Fallas repetidas dentro de esta ventana se cuentan en el evento anterior
  /// (`repeticiones`) en vez de agregar uno nuevo.
  static const Duration _ventanaAgrupado = Duration(seconds: 60);

  /// Cada cuánto se guarda en el teléfono la última posición confirmada.
  static const Duration _guardadoDeSenal = Duration(minutes: 1);

  static const _repetibles = {'GPS_LOST', 'NETWORK_LOST', 'NETWORK_FAIL'};
  static const _siempre = {'SHIFT_START', 'SHIFT_END'};

  String? _currentSessionId;
  String? _currentUid;
  String? _currentPatente;
  String? _currentGaritaId;
  String? _currentRecorridoId;
  int? _inicioTs;
  int _descartados = 0;
  int _posicionesEnviadas = 0;
  int? _ultimaSenalTs;
  int? _senalGuardadaTs;
  Map<String, Object?> _telefono = const {};
  bool _syncing = false;
  final List<SessionLogEvent> _eventos = [];
  Timer? _guardadoProgramado;

  bool get hasActiveSession => _currentSessionId != null;
  String? get currentSessionId => _currentSessionId;

  /// Eventos del turno en curso. Sólo para tests.
  @visibleForTesting
  List<SessionLogEvent> get debugEventos => List.unmodifiable(_eventos);

  /// Inicia el registro de una sesión de turno para el colectivero.
  Future<void> iniciarSesionTurno({
    required String uid,
    required String patente,
    required String garitaId,
    String? recorridoId,
    String? recorridoNombre,
    Map<String, Object?> telefono = const {},
  }) async {
    final now = DateTime.now();
    _currentSessionId = 'shift_${patente}_${now.millisecondsSinceEpoch}';
    _currentUid = uid;
    _currentPatente = patente;
    _currentGaritaId = garitaId;
    _currentRecorridoId = recorridoId;
    _inicioTs = now.millisecondsSinceEpoch;
    _telefono = telefono;
    _descartados = 0;
    _posicionesEnviadas = 0;
    _ultimaSenalTs = null;
    _senalGuardadaTs = null;
    _eventos.clear();

    logEvent('SHIFT_START', {
      'uid': uid,
      'patente': patente,
      'garitaId': garitaId,
      'recorridoId': recorridoId,
      'recorridoNombre': recorridoNombre,
      'appVersion': AppVersion.label,
      'plataforma': defaultTargetPlatform.name,
    });

    await _guardarSesionActivaLocal();
  }

  /// El servidor confirmó una posición. Cada tanto se guarda en el teléfono:
  /// si la app muere, es lo que dice hasta cuándo se vio al colectivo.
  void marcarSenal() {
    if (_currentSessionId == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _posicionesEnviadas++;
    _ultimaSenalTs = now;
    if (now - (_senalGuardadaTs ?? 0) >= _guardadoDeSenal.inMilliseconds) {
      _senalGuardadaTs = now;
      _programarGuardado();
    }
  }

  /// Volvió lo que se había perdido: anota en el último corte de [tipo] cuánto
  /// duró. Un corte no necesita un segundo evento para su final.
  void logRecuperado(String tipo) {
    if (_currentSessionId == null) return;
    final i = _eventos.lastIndexWhere((e) => e.tipo == tipo);
    if (i < 0) return;
    final corte = _eventos[i];
    if (corte.datos['recuperadoTs'] != null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final desde = (corte.datos['ultimoTs'] as int?) ?? corte.timestamp;
    _eventos[i] = SessionLogEvent(
      tipo: tipo,
      timestamp: corte.timestamp,
      datos: {
        ...corte.datos,
        'segundosSinSenal':
            ((corte.datos['segundosSinSenal'] as int?) ?? 0) +
            (now - desde) ~/ 1000,
        'recuperadoTs': now,
      },
    );
    _programarGuardado();
  }

  /// Registra un evento operacional del turno en curso.
  void logEvent(String tipo, [Map<String, dynamic> datos = const {}]) {
    if (_currentSessionId == null) return;
    if (tipo == 'ROUTE_CHANGED' && datos.containsKey('recorridoId')) {
      _currentRecorridoId = datos['recorridoId'] as String?;
    }
    final now = DateTime.now().millisecondsSinceEpoch;

    if (_repetibles.contains(tipo) && _eventos.isNotEmpty) {
      final last = _eventos.last;
      final ultimaVez = (last.datos['ultimoTs'] as int?) ?? last.timestamp;
      if (last.tipo == tipo &&
          now - ultimaVez <= _ventanaAgrupado.inMilliseconds) {
        _eventos[_eventos.length - 1] = SessionLogEvent(
          tipo: tipo,
          timestamp: last.timestamp,
          datos: {
            ...last.datos,
            'repeticiones': ((last.datos['repeticiones'] as int?) ?? 1) + 1,
            'ultimoTs': now,
          }..remove('recuperadoTs'),
        );
        _programarGuardado();
        return;
      }
    }

    if (_eventos.length >= maxEventos && !_siempre.contains(tipo)) {
      _descartados++;
      return;
    }

    _eventos.add(
      SessionLogEvent(
        tipo: tipo,
        timestamp: now,
        datos: _repetibles.contains(tipo)
            ? {...datos, 'enPantalla': _enPantalla}
            : datos,
      ),
    );
    debugPrint('[SessionLog] $tipo: $datos');

    if (_siempre.contains(tipo) || tipo == 'GPS_LOST') {
      unawaited(_guardarSesionActivaLocal());
    } else {
      _programarGuardado();
    }
  }

  /// Finaliza el turno y envía el informe consolidado a Firestore.
  ///
  /// Sin red no se queda esperando: tras unos segundos la sesión queda en la
  /// cola local y en la del SDK, y este método termina. Antes esperaba la
  /// confirmación del servidor sin plazo, y con él quedaba colgado el botón
  /// "Terminar turno".
  Future<void> finalizarSesionTurno() async {
    final sessionId = _currentSessionId;
    if (sessionId == null) return;

    final now = DateTime.now();
    logEvent('SHIFT_END', {
      'duracionSegundos': _inicioTs != null
          ? (now.millisecondsSinceEpoch - _inicioTs!) ~/ 1000
          : 0,
      'totalEventos': _eventos.length + 1,
      'eventosDescartados': _descartados,
    });

    final payload = _payload(finTs: now.millisecondsSinceEpoch);
    final garitaId = _currentGaritaId;

    var confirmado = false;
    if (garitaId != null && garitaId.isNotEmpty) {
      try {
        final outcome = await confirmOrQueue(
          _docRef(
            garitaId,
            sessionId,
          ).set({...payload, 'sincronizadoEn': FieldValue.serverTimestamp()}),
          label: 'auditoría $sessionId',
        );
        confirmado = outcome == WriteOutcome.confirmed;
      } catch (e) {
        debugPrint('[SessionLog] No se pudo subir la sesión (se encola): $e');
      }
    }

    // También se encola cuando quedó en la cola del SDK: esa cola es de la
    // sesión de Firebase Auth, y si el chofer cierra sesión antes de recuperar
    // señal, se pierde. Si las dos llegan, la segunda es un `update` que las
    // reglas rechazan y se descarta sin daño.
    if (!confirmado) await _encolarSesionPendiente(payload);

    _guardadoProgramado?.cancel();
    _guardadoProgramado = null;
    _currentSessionId = null;
    _currentUid = null;
    _currentPatente = null;
    _currentGaritaId = null;
    _currentRecorridoId = null;
    _inicioTs = null;
    _telefono = const {};
    _descartados = 0;
    _posicionesEnviadas = 0;
    _ultimaSenalTs = null;
    _eventos.clear();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCurrentSessionKey);
  }

  /// Rescata el turno que quedó a medias si la app se cerró en pleno turno.
  ///
  /// El turno en curso se guarda en el teléfono a medida que avanza. Si Android
  /// mata la app, acá se lo da por terminado, se anota el motivo que informa el
  /// sistema y se lo deja en la cola para subir. Se llama al arrancar, antes de
  /// sincronizar los pendientes; devuelve el turno para poder ofrecer
  /// continuarlo.
  Future<TurnoInterrumpido?> recuperarSesionHuerfana() async {
    if (_currentSessionId != null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCurrentSessionKey);
      if (raw == null) return null;

      TurnoInterrumpido? interrumpido;
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final salida = await _salidaDelTurno(data);
        final finTs = _ultimoMomento(data, salida);
        await _encolarSesionPendiente({
          ...data,
          'finTs': finTs,
          'interrumpida': true,
          'salida': ?salida,
        });
        if (finTs != null) {
          interrumpido = TurnoInterrumpido(
            uid: data['uid'] as String?,
            fin: DateTime.fromMillisecondsSinceEpoch(finTs),
            recorridoId: data['recorridoId'] as String?,
            motivo: salida?['motivo'] as String?,
          );
        }
        debugPrint(
          '[SessionLog] Turno interrumpido ${data['sessionId']} recuperado '
          '(${salida?['motivo'] ?? 'motivo desconocido'}).',
        );
      } catch (e) {
        debugPrint('[SessionLog] Turno interrumpido ilegible, se descarta: $e');
      }
      await prefs.remove(_kCurrentSessionKey);
      return interrumpido;
    } catch (e) {
      debugPrint('[SessionLog] Error al recuperar turno interrumpido: $e');
      return null;
    }
  }

  /// Lo que informa Android sobre el cierre de la app, si corresponde a este
  /// turno: un cierre anterior a su inicio es de otra vez.
  static Future<Map<String, Object?>?> _salidaDelTurno(
    Map<String, dynamic> data,
  ) async {
    final salida = await SegundoPlano.ultimaSalida();
    final ts = (salida?['ts'] as num?)?.toInt();
    final inicio = (data['inicioTs'] as num?)?.toInt();
    if (ts == null || (inicio != null && ts < inicio)) return null;
    return salida;
  }

  /// Lo último que se supo del turno: un evento, una posición confirmada o el
  /// cierre de la app.
  static int? _ultimoMomento(
    Map<String, dynamic> data,
    Map<String, Object?>? salida,
  ) {
    final eventos = (data['eventos'] as List?) ?? const [];
    final ultimo = eventos.isEmpty ? null : eventos.last;
    int? fin;
    for (final ts in [
      data['inicioTs'],
      if (ultimo is Map) ultimo['ts'],
      data['ultimaSenalTs'],
      salida?['ts'],
    ]) {
      if (ts is num && (fin == null || ts > fin)) fin = ts.toInt();
    }
    return fin;
  }

  /// Reintenta subir los turnos guardados localmente que pertenecen a [uid].
  Future<void> sincronizarSesionesPendientes({required String? uid}) async {
    if (uid == null || _syncing) return;
    _syncing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendientes = prefs.getStringList(_kPendingSessionsKey) ?? const [];
      if (pendientes.isEmpty) return;

      final restantes = <String>[];
      for (final raw in pendientes) {
        Map<String, dynamic> data;
        try {
          data = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final garitaId = data['garitaId'] as String?;
        final sessionId = data['sessionId'] as String?;
        if (garitaId == null || garitaId.isEmpty || sessionId == null) continue;

        final owner = data['uid'] as String?;
        if (owner != null && owner != uid) {
          restantes.add(raw);
          continue;
        }

        try {
          final outcome = await confirmOrQueue(
            _docRef(garitaId, sessionId).set({
              ...data,
              'uid': uid,
              'sincronizadoEn': FieldValue.serverTimestamp(),
            }),
            label: 'auditoría pendiente $sessionId',
          );
          if (outcome == WriteOutcome.queuedOffline) restantes.add(raw);
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied') restantes.add(raw);
        } catch (e) {
          restantes.add(raw);
        }
      }

      final recortados = restantes.length > maxPendientes
          ? restantes.sublist(restantes.length - maxPendientes)
          : restantes;
      await prefs.setStringList(_kPendingSessionsKey, recortados);
    } catch (e) {
      debugPrint('[SessionLog] Error en sincronizarSesionesPendientes: $e');
    } finally {
      _syncing = false;
    }
  }

  // --- Interno ---------------------------------------------------------------

  DocumentReference<Map<String, dynamic>> _docRef(
    String garitaId,
    String sessionId,
  ) => FirebaseFirestore.instance
      .collection('garitas')
      .doc(garitaId)
      .collection('auditoria_turnos')
      .doc(sessionId);

  /// Si la app está a la vista: dice si los cortes son con la pantalla
  /// bloqueada o en otra app, o también manejando con ella abierta.
  static bool get _enPantalla =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Map<String, dynamic> _payload({int? finTs}) => {
    'sessionId': _currentSessionId,
    'uid': _currentUid,
    'patente': _currentPatente,
    'garitaId': _currentGaritaId,
    'recorridoId': _currentRecorridoId,
    'inicioTs': _inicioTs,
    'finTs': ?finTs,
    'eventos': _eventos.map((e) => e.toMap()).toList(),
    'eventosDescartados': _descartados,
    'posicionesEnviadas': _posicionesEnviadas,
    'ultimaSenalTs': ?_ultimaSenalTs,
    if (_telefono.isNotEmpty) 'telefono': _telefono,
    'appVersion': AppVersion.label,
    'plataforma': defaultTargetPlatform.name,
  };

  /// Guardar en cada evento serializaba la lista entera una y otra vez; ahora
  /// se agrupa en un guardado cada pocos segundos.
  void _programarGuardado() {
    _guardadoProgramado ??= Timer(const Duration(seconds: 10), () {
      _guardadoProgramado = null;
      unawaited(_guardarSesionActivaLocal());
    });
  }

  Future<void> _guardarSesionActivaLocal() async {
    if (_currentSessionId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCurrentSessionKey, jsonEncode(_payload()));
    } catch (e) {
      debugPrint('[SessionLog] Error guardando sesión activa: $e');
    }
  }

  Future<void> _encolarSesionPendiente(Map<String, dynamic> payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendientes = List<String>.of(
        prefs.getStringList(_kPendingSessionsKey) ?? const [],
      )..add(jsonEncode(payload));
      final recortados = pendientes.length > maxPendientes
          ? pendientes.sublist(pendientes.length - maxPendientes)
          : pendientes;
      await prefs.setStringList(_kPendingSessionsKey, recortados);
    } catch (e) {
      debugPrint('[SessionLog] Error encolando sesión pendiente: $e');
    }
  }

  /// Devuelve el servicio a su estado inicial. Sólo para tests.
  @visibleForTesting
  void debugReset() {
    _guardadoProgramado?.cancel();
    _guardadoProgramado = null;
    _currentSessionId = null;
    _currentUid = null;
    _currentPatente = null;
    _currentGaritaId = null;
    _currentRecorridoId = null;
    _inicioTs = null;
    _telefono = const {};
    _descartados = 0;
    _posicionesEnviadas = 0;
    _ultimaSenalTs = null;
    _senalGuardadaTs = null;
    _eventos.clear();
  }
}
