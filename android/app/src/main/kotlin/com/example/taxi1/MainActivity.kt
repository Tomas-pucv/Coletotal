package com.example.taxi1

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * La única pantalla nativa de la app.
 *
 * Durante el turno, cerrarla no puede cortar la transmisión. Por omisión
 * Flutter destruye su motor junto con la pantalla, y con él se iban el GPS y la
 * telemetría: bastaba deslizar la app fuera de "recientes" o, en los Android
 * que terminan la pantalla con "atrás", salir con ese botón. Mientras corre
 * [TurnoForegroundService] el motor se conserva, y la próxima pantalla lo
 * retoma con el turno andando.
 */
class MainActivity : FlutterActivity() {

    private var segundoPlano: SegundoPlanoCanal? = null

    /**
     * El motor del turno en curso, o `null` para que Flutter arme uno nuevo.
     *
     * También con otra pantalla todavía abierta: Android puede crear la nueva
     * antes de destruir la anterior, y un segundo motor dejaría al primero
     * transmitiendo sin que nadie lo vea. Flutter se lo quita a la anterior.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        motor.takeIf { TurnoForegroundService.activo || pantallas == 0 }

    override fun shouldDestroyEngineWithHost(): Boolean =
        !TurnoForegroundService.activo || flutterEngine !== motor

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        motor = flutterEngine
        pantallas++
        val mensajero = flutterEngine.dartExecutor.binaryMessenger
        val app = applicationContext
        MethodChannel(mensajero, "cl.coletotal/valhalla").setMethodCallHandler { call, result ->
            if (call.method != "route") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val teselas = call.argument<String>("tiles")
            val consulta = call.argument<String>("request")
            if (teselas == null || consulta == null) {
                result.error("ARGUMENTOS", "Faltan tiles o request", null)
            } else {
                MotorValhalla.ruta(app, teselas, consulta, result)
            }
        }
        val canal = SegundoPlanoCanal(app).also { it.actividad = this }
        segundoPlano = canal
        MethodChannel(mensajero, SegundoPlanoCanal.NOMBRE).setMethodCallHandler(canal)
        if (!flutterEngine.plugins.has(GpsSinPantalla::class.java)) {
            flutterEngine.plugins.add(GpsSinPantalla(flutterEngine))
        }
    }

    /** "Atrás" en la pantalla principal: en turno la app se va al fondo, como
     *  con el botón de inicio, en vez de terminar. */
    override fun popSystemNavigator(): Boolean {
        if (!TurnoForegroundService.activo) return super.popSystemNavigator()
        return moveTaskToBack(true)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        segundoPlano?.alResponderPermisos(requestCode)
    }

    @Deprecated("Activity#onActivityResult; FlutterActivity no ofrece otra vía")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        segundoPlano?.alVolverDeOtraPantalla(requestCode)
    }

    override fun onDestroy() {
        segundoPlano?.soltarActividad()
        segundoPlano = null
        pantallas--
        if (pantallas == 0 && !TurnoForegroundService.activo) {
            motor = null
            MotorValhalla.cerrar()
        }
        super.onDestroy()
    }

    private companion object {
        /** El motor de Flutter en uso. En turno sobrevive a la pantalla, sin
         *  retenerla: sus canales usan el contexto de la app. */
        var motor: FlutterEngine? = null

        /** Pantallas vivas: normalmente una, y ninguna si se cerró en turno. */
        var pantallas = 0
    }
}
