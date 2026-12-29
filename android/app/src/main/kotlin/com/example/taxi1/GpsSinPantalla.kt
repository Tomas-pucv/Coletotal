package com.example.taxi1

import android.os.Handler
import android.os.Looper
import com.baseflow.geolocator.GeolocatorPlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel

/**
 * Devuelve el GPS cuando la pantalla se va y el motor sigue, que es lo que pasa
 * al cerrarla en pleno turno (ver [MainActivity]).
 *
 * Al quedarse sin pantalla, geolocator corta las posiciones y además retira su
 * canal, que sólo vuelve a registrar al unirse a un motor. Con un motor que
 * sobrevive eso no ocurre nunca más: el colectivo quedaba quieto en el mapa
 * hasta terminar el turno, y reabrir el GPS desde Dart fallaba siempre. Aquí se
 * lo vuelve a poner desde cero y se avisa a Dart para que reabra el GPS
 * (`lib/services/location_service.dart`).
 */
internal class GpsSinPantalla(private val motor: FlutterEngine) : FlutterPlugin, ActivityAware {
    private val principal = Handler(Looper.getMainLooper())
    private var canal: MethodChannel? = null

    private val reponer = Runnable {
        motor.plugins.remove(GeolocatorPlugin::class.java)
        motor.plugins.add(GeolocatorPlugin())
        principal.postDelayed(avisar, ESPERA_MS)
    }

    private val avisar = Runnable { canal?.invokeMethod("gpsRepuesto", null) }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        canal = MethodChannel(binding.binaryMessenger, SegundoPlanoCanal.NOMBRE)
    }

    /** El motor se destruye: ya no hay a quién devolverle el GPS. */
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        principal.removeCallbacksAndMessages(null)
        canal = null
    }

    override fun onDetachedFromActivity() = programar()

    override fun onDetachedFromActivityForConfigChanges() = programar()

    override fun onAttachedToActivity(binding: ActivityPluginBinding) = Unit

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = Unit

    /** Después y no ahora: Flutter está recorriendo la lista de plugins, y si no
     *  hay turno viene a continuación la destrucción del motor. */
    private fun programar() {
        principal.removeCallbacksAndMessages(null)
        principal.post(reponer)
    }

    private companion object {
        /** Lo que tarda geolocator en conectarse con su propio servicio. Antes
         *  de eso ignora los pedidos sin avisar. */
        const val ESPERA_MS = 500L
    }
}
