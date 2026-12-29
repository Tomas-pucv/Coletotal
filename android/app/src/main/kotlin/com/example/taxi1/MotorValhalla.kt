package com.example.taxi1

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.valhalla.valhalla.Valhalla
import com.valhalla.valhalla.ValhallaException
import com.valhalla.valhalla.config.ValhallaConfigFactory
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Motor Valhalla embebido en el dispositivo: calcula rutas peatonales y
 * trazados vehiculares de las líneas sin conexión a partir de las teselas
 * empaquetadas en el APK (`assets/map/ruteo_valparaiso.tar`, extraídas por
 * `BasemapService`).
 *
 * Recibe peticiones en el formato JSON estándar de Valhalla
 * (`lib/services/valhalla_client.dart`) y las procesa secuencialmente en un
 * hilo dedicado para no bloquear el hilo principal de la interfaz.
 *
 * Es del proceso y no de la pantalla: durante el turno la app sigue viva
 * aunque su pantalla se cierre (ver [MainActivity]).
 */
internal object MotorValhalla {
    private val principal = Handler(Looper.getMainLooper())
    private var hilo: ExecutorService? = null

    // Sólo se tocan desde [hilo].
    private var valhalla: Valhalla? = null
    private var teselasAbiertas: String? = null

    fun ruta(contexto: Context, teselas: String, consulta: String, result: MethodChannel.Result) {
        val app = contexto.applicationContext
        val ejecutor = hilo ?: Executors.newSingleThreadExecutor().also { hilo = it }
        ejecutor.execute {
            try {
                val respuesta = motor(app, teselas).routeRaw(consulta)
                principal.post { result.success(respuesta) }
            } catch (e: ValhallaException) {
                // Sin ruta entre esos puntos, o fuera de los datos de la
                // región: la app le pregunta al servidor.
                principal.post { result.error("SIN_RUTA", e.message, null) }
            } catch (e: Exception) {
                principal.post { result.error("VALHALLA", e.toString(), null) }
            }
        }
    }

    /** Libera el motor al cerrarse la app de verdad. */
    fun cerrar() {
        val ejecutor = hilo ?: return
        hilo = null
        ejecutor.execute {
            valhalla?.close()
            valhalla = null
            teselasAbiertas = null
        }
        ejecutor.shutdown()
    }

    /** Un solo motor, que se rehace sólo si cambian los datos de ruteo. */
    private fun motor(app: Context, teselas: String): Valhalla {
        val actual = valhalla
        if (actual != null && teselasAbiertas == teselas) return actual
        actual?.close()
        val nuevo = Valhalla(app, ValhallaConfigFactory.usingTileExtract(teselas))
        valhalla = nuevo
        teselasAbiertas = teselas
        return nuevo
    }
}
