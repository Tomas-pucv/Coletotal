import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Marcas que cortan a las apps en segundo plano con ajustes propios, además
/// del ahorro de batería de Android. Cada una tiene sus pasos en la app.
enum MarcaConRestricciones {
  xiaomi({'xiaomi', 'redmi', 'poco'}),
  samsung({'samsung'}),
  huawei({'huawei', 'honor'}),
  oppo({'oppo', 'realme', 'oneplus'}),
  vivo({'vivo', 'iqoo'}),
  motorola({'motorola'});

  const MarcaConRestricciones(this.fabricantes);

  /// Como los informa Android, en minúsculas.
  final Set<String> fabricantes;

  static MarcaConRestricciones? deFabricante(String? fabricante) {
    final f = fabricante?.trim().toLowerCase();
    if (f == null || f.isEmpty) return null;
    for (final marca in values) {
      if (marca.fabricantes.contains(f)) return marca;
    }
    return null;
  }
}

/// Lo que necesita el turno para seguir transmitiendo con la pantalla
/// bloqueada o en otra app.
///
/// Durante el turno corre un servicio en primer plano propio
/// (`TurnoForegroundService.kt`), que mantiene viva la app y su acceso al GPS.
/// El teléfono puede frenarla igual: desde Android 13 la notificación del
/// servicio no se muestra sin permiso, y el ahorro de batería —en varias
/// marcas, además, uno propio por app— corta la red con la pantalla bloqueada.
///
/// El lado nativo está en `SegundoPlanoCanal.kt` (canal
/// `cl.coletotal/segundo_plano`).
abstract final class SegundoPlano {
  static const _canal = MethodChannel('cl.coletotal/segundo_plano');

  /// Cuándo se pidió por última vez salir del ahorro de batería.
  static const _claveUltimoPedido = 'segundo_plano_ultimo_pedido';

  /// Si ya se mostraron los pasos de la marca del teléfono.
  static const _claveGuia = 'segundo_plano_guia_mostrada';

  /// Antes se pedía una sola vez en la vida: quien decía que no por apuro se
  /// quedaba para siempre con turnos que se cortaban. Una vez al día recuerda
  /// sin cansar.
  static const Duration esperaEntrePedidos = Duration(days: 1);

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Si toca volver a pedir los permisos, dado cuándo se pidieron por
  /// [ultimaVez].
  @visibleForTesting
  static bool tocaPedir(DateTime? ultimaVez, DateTime ahora) =>
      ultimaVez == null ||
      ahora.difference(ultimaVez) >= esperaEntrePedidos ||
      // El reloj del teléfono retrocedió: mejor pedir que no pedir nunca más.
      ahora.isBefore(ultimaVez);

  /// Al iniciar un turno: pide el permiso de notificaciones y quedar fuera del
  /// ahorro de batería si falta alguno, con los diálogos del sistema y como
  /// mucho una vez al día. Vuelve cuando el usuario los cerró, así el turno
  /// arranca con la app otra vez al frente.
  ///
  /// Devuelve la marca del teléfono si hay que mostrar sus pasos: una sola vez.
  static Future<MarcaConRestricciones?> preparar() async {
    if (!_android) return null;
    try {
      final sp = await SharedPreferences.getInstance();
      final estado = await _canal.invokeMapMethod<String, Object?>('estado');
      if (estado == null) return null;

      final faltaAvisar = estado['notificaciones'] == false;
      final faltaBateria = estado['bateria'] == false;
      if (faltaAvisar || faltaBateria) {
        final ms = sp.getInt(_claveUltimoPedido);
        final ahora = DateTime.now();
        final ultima = ms == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(ms);
        if (tocaPedir(ultima, ahora)) {
          await sp.setInt(_claveUltimoPedido, ahora.millisecondsSinceEpoch);
          if (faltaAvisar) {
            await _canal.invokeMethod<bool>('pedirNotificaciones');
          }
          if (faltaBateria) {
            await _canal.invokeMethod<bool>('pedirSinAhorroDeBateria');
          }
        }
      }

      if (sp.getBool(_claveGuia) == true) return null;
      return MarcaConRestricciones.deFabricante(
        estado['fabricante'] as String?,
      );
    } catch (e) {
      // Sin el canal (pruebas, otra plataforma): el turno arranca igual.
      debugPrint('SegundoPlano: no se pudo preparar: $e');
      return null;
    }
  }

  /// Los pasos de la marca ya se mostraron: no se repiten.
  static Future<void> marcarGuiaMostrada() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_claveGuia, true);
    } catch (_) {}
  }

  /// La ficha de la app en los ajustes del teléfono.
  static Future<void> abrirAjustes() async {
    if (!_android) return;
    try {
      await _canal.invokeMethod<void>('abrirAjustes');
    } catch (e) {
      debugPrint('SegundoPlano: no se pudieron abrir los ajustes: $e');
    }
  }

  // --- Servicio del turno ----------------------------------------------------

  /// [reabrir] se llama cuando la pantalla se cerró en pleno turno: Android
  /// cortó el GPS con ella, y hay que volver a pedirlo (`GpsSinPantalla.kt`).
  static void alPerderLaPantalla(void Function() reabrir) {
    if (!_android) return;
    _canal.setMethodCallHandler((llamada) async {
      if (llamada.method == 'gpsRepuesto') reabrir();
    });
  }

  /// Enciende el servicio en primer plano del turno. Sólo funciona con la app
  /// a la vista: Android no deja encenderlo desde el fondo.
  static Future<bool> iniciarServicio({
    required String titulo,
    required String texto,
  }) async {
    if (!_android) return false;
    try {
      return await _canal.invokeMethod<bool>('iniciarServicio', {
            'titulo': titulo,
            'texto': texto,
          }) ??
          false;
    } catch (e) {
      debugPrint('SegundoPlano: no se pudo iniciar el servicio: $e');
      return false;
    }
  }

  /// Cambia el texto de la notificación del turno.
  static Future<void> actualizarServicio(String texto) async {
    if (!_android) return;
    try {
      await _canal.invokeMethod<void>('actualizarServicio', {'texto': texto});
    } catch (_) {}
  }

  static Future<void> detenerServicio() async {
    if (!_android) return;
    try {
      await _canal.invokeMethod<void>('detenerServicio');
    } catch (e) {
      debugPrint('SegundoPlano: no se pudo detener el servicio: $e');
    }
  }

  // --- Diagnóstico -----------------------------------------------------------

  /// Datos del teléfono que explican un turno cortado: marca, modelo, versión
  /// de Android y si la app está fuera del ahorro de batería.
  static Future<Map<String, Object?>> telefono() async {
    if (!_android) return const {};
    try {
      return await _canal.invokeMapMethod<String, Object?>('estado') ??
          const {};
    } catch (_) {
      return const {};
    }
  }

  /// Por qué Android terminó la app la última vez (`motivo`, `detalle`, `ts`,
  /// `importancia`), o `null` si no lo informa (antes de Android 11).
  static Future<Map<String, Object?>?> ultimaSalida() async {
    if (!_android) return null;
    try {
      return await _canal.invokeMapMethod<String, Object?>('ultimaSalida');
    } catch (_) {
      return null;
    }
  }
}
