package com.example.taxi1

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Lo que el turno necesita para seguir transmitiendo con la pantalla bloqueada
 * o en otra app (ver `lib/services/segundo_plano.dart`): el servicio en primer
 * plano, que se vea su notificación y quedar fuera del ahorro de batería. Los
 * permisos se piden con los diálogos del sistema; la respuesta vuelve a Dart
 * cuando el usuario los cierra.
 *
 * Trabaja con el contexto de la aplicación: en turno sigue atendiendo a Dart
 * aunque no haya pantalla. Sólo los diálogos necesitan la [actividad].
 */
internal class SegundoPlanoCanal(contexto: Context) : MethodChannel.MethodCallHandler {
    private val app: Context = contexto.applicationContext

    /** La pantalla a la vista, o `null` si se cerró en pleno turno. */
    var actividad: Activity? = null

    private var pendienteNotificaciones: MethodChannel.Result? = null
    private var pendienteBateria: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "estado" -> result.success(
                mapOf(
                    "notificaciones" to notificacionesPermitidas(),
                    "bateria" to sinAhorroDeBateria(),
                    "fabricante" to Build.MANUFACTURER.lowercase(Locale.ROOT),
                    "modelo" to Build.MODEL,
                    "android" to Build.VERSION.SDK_INT,
                    "servicio" to TurnoForegroundService.activo,
                )
            )
            "pedirNotificaciones" -> pedirNotificaciones(result)
            "pedirSinAhorroDeBateria" -> pedirSinAhorroDeBateria(result)
            "abrirAjustes" -> {
                abrirAjustesDeLaApp()
                result.success(null)
            }
            "iniciarServicio" -> TurnoForegroundService.iniciar(
                app,
                call.argument<String>("titulo").orEmpty(),
                call.argument<String>("texto").orEmpty(),
            ) { encendido -> result.success(encendido) }
            "actualizarServicio" -> {
                TurnoForegroundService.actualizar(app, call.argument<String>("texto").orEmpty())
                result.success(null)
            }
            "detenerServicio" -> {
                TurnoForegroundService.detener(app)
                result.success(null)
            }
            "ultimaSalida" -> result.success(ultimaSalida())
            else -> result.notImplemented()
        }
    }

    fun alResponderPermisos(requestCode: Int) {
        if (requestCode != PEDIR_NOTIFICACIONES) return
        pendienteNotificaciones?.success(notificacionesPermitidas())
        pendienteNotificaciones = null
    }

    fun alVolverDeOtraPantalla(requestCode: Int) {
        if (requestCode != PEDIR_BATERIA) return
        pendienteBateria?.success(sinAhorroDeBateria())
        pendienteBateria = null
    }

    /** La pantalla se cierra: nadie va a responder los diálogos abiertos. */
    fun soltarActividad() {
        actividad = null
        pendienteNotificaciones?.success(false)
        pendienteNotificaciones = null
        pendienteBateria?.success(false)
        pendienteBateria = null
    }

    private fun notificacionesPermitidas(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            app.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        return app.getSystemService(NotificationManager::class.java)
            ?.areNotificationsEnabled() ?: true
    }

    private fun pedirNotificaciones(result: MethodChannel.Result) {
        val pantalla = actividad
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            pantalla == null ||
            notificacionesPermitidas()
        ) {
            result.success(notificacionesPermitidas())
            return
        }
        pendienteNotificaciones?.success(false)
        pendienteNotificaciones = result
        pantalla.requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            PEDIR_NOTIFICACIONES,
        )
    }

    private fun sinAhorroDeBateria(): Boolean =
        app.getSystemService(PowerManager::class.java)
            ?.isIgnoringBatteryOptimizations(app.packageName) ?: true

    /**
     * El diálogo del sistema "¿Permitir que la app se ejecute siempre en segundo
     * plano?". Es para apps cuya función principal lo necesita, como transmitir
     * la posición del chofer durante su turno.
     */
    @SuppressLint("BatteryLife")
    private fun pedirSinAhorroDeBateria(result: MethodChannel.Result) {
        val pantalla = actividad
        if (pantalla == null || sinAhorroDeBateria()) {
            result.success(sinAhorroDeBateria())
            return
        }
        pendienteBateria?.success(false)
        pendienteBateria = result
        try {
            @Suppress("DEPRECATION")
            pantalla.startActivityForResult(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:${app.packageName}"),
                ),
                PEDIR_BATERIA,
            )
        } catch (e: Exception) {
            pendienteBateria = null
            result.success(false)
        }
    }

    /** La ficha de la app en los ajustes: ahí están el ahorro de batería y, en
     *  varias marcas, el inicio automático. */
    private fun abrirAjustesDeLaApp() {
        try {
            app.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${app.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Exception) {
        }
    }

    /**
     * Por qué terminó el proceso la última vez, según Android (11 o más
     * nuevo). Es lo que explica un turno cortado: falta de memoria, un cierre
     * forzado, el ahorro de batería de la marca o una falla de la app.
     */
    private fun ultimaSalida(): Map<String, Any?>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val salida = try {
            app.getSystemService(ActivityManager::class.java)
                ?.getHistoricalProcessExitReasons(null, 0, 10)
                ?.firstOrNull { it.processName == app.packageName }
        } catch (_: Exception) {
            null
        } ?: return null
        return mapOf(
            "motivo" to motivo(salida.reason),
            "detalle" to salida.description?.take(200),
            "ts" to salida.timestamp,
            "importancia" to salida.importance,
        )
    }

    private fun motivo(codigo: Int): String = when (codigo) {
        ApplicationExitInfo.REASON_ANR -> "ANR"
        ApplicationExitInfo.REASON_CRASH -> "CRASH"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "DEPENDENCY_DIED"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE_USAGE"
        ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INITIALIZATION_FAILURE"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
        ApplicationExitInfo.REASON_OTHER -> "OTHER"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "PERMISSION_CHANGE"
        ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
        ApplicationExitInfo.REASON_USER_STOPPED -> "USER_STOPPED"
        else -> "CODIGO_$codigo"
    }

    companion object {
        const val NOMBRE = "cl.coletotal/segundo_plano"
        private const val PEDIR_NOTIFICACIONES = 7301
        private const val PEDIR_BATERIA = 7302
    }
}
