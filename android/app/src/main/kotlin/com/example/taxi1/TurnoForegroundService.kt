package com.example.taxi1

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log

/**
 * Mantiene vivo el turno del chofer: mientras corre, Android trata a la app
 * como en uso aunque la pantalla esté bloqueada, se use otra app o se la cierre
 * desde "recientes", y le sigue entregando la ubicación.
 *
 * Es propio y no el de geolocator porque aquel se apaga cada vez que se reabre
 * el stream del GPS. Reabrirlo es justo lo que hay que hacer cuando el GPS se
 * cae, y desde Android 12 un servicio en primer plano no se puede volver a
 * encender con la app en segundo plano: el reintento habría cortado el turno.
 *
 * No hace trabajo propio: la posición la publica Dart
 * (`lib/services/location_service.dart` lo enciende y lo apaga).
 */
class TurnoForegroundService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val titulo = intent?.getStringExtra(TITULO)
        val texto = intent?.getStringExtra(TEXTO)
        if (titulo == null || texto == null) {
            responder(false)
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            val aviso = notificacion(this, titulo, texto)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(AVISO_ID, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            } else {
                startForeground(AVISO_ID, aviso)
            }
            activo = true
            tituloActual = titulo
            tomarWakeLock()
            responder(true)
        } catch (e: Exception) {
            // Sin permiso de ubicación, o Android no lo dejó pasar a primer
            // plano: el turno sigue sólo mientras la app esté a la vista. Dart
            // lo vuelve a intentar cuando el chofer regresa a la app.
            Log.e(TAG, "No se pudo pasar a primer plano", e)
            responder(false)
            stopSelf()
        }
        // Si Android mata el proceso, revivir sólo el servicio no sirve: quien
        // transmite es Dart. Al abrir la app se ofrece continuar el turno.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        activo = false
        tituloActual = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    /** Sin esto el procesador se duerme con la pantalla bloqueada y las
     *  posiciones llegan de a montones o no llegan. */
    @SuppressLint("WakelockTimeout")
    private fun tomarWakeLock() {
        if (wakeLock?.isHeld == true) return
        wakeLock = getSystemService(PowerManager::class.java)
            ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ColeTotal:turno")
            ?.apply {
                setReferenceCounted(false)
                acquire()
            }
    }

    companion object {
        private const val TAG = "TurnoService"
        private const val CANAL_ID = "turno"
        private const val AVISO_ID = 7310
        private const val TITULO = "titulo"
        private const val TEXTO = "texto"
        private const val ESPERA_MS = 5_000L

        /** Si hay un turno transmitiendo. Sólo se toca desde el hilo principal. */
        var activo = false
            private set
        private var tituloActual: String? = null

        /** Quién espera saber si el servicio quedó encendido. */
        private var alIniciar: ((Boolean) -> Unit)? = null

        private fun responder(encendido: Boolean) {
            val espera = alIniciar ?: return
            alIniciar = null
            espera(encendido)
        }

        /**
         * Enciende el servicio. Hay que llamarlo con la app a la vista.
         *
         * Contesta por [alTerminar] cuando de verdad pasó a primer plano, o no:
         * que Android acepte el pedido no lo asegura, porque eso ocurre después
         * y falla si el chofer justo bloqueó el teléfono.
         *
         * Con `startService` y no `startForegroundService`: este último cierra
         * la app a la fuerza si el paso a primer plano falla.
         */
        fun iniciar(
            contexto: Context,
            titulo: String,
            texto: String,
            alTerminar: (Boolean) -> Unit,
        ) {
            responder(false) // A uno anterior que siga esperando.
            alIniciar = alTerminar
            val aceptado = try {
                contexto.startService(
                    Intent(contexto, TurnoForegroundService::class.java)
                        .putExtra(TITULO, titulo)
                        .putExtra(TEXTO, texto)
                ) != null
            } catch (e: Exception) {
                Log.e(TAG, "No se pudo iniciar el servicio", e)
                false
            }
            if (!aceptado) {
                responder(false)
                return
            }
            // Por si Android nunca lo llega a crear: Dart no puede quedar
            // esperando con el turno a medio iniciar.
            Handler(Looper.getMainLooper()).postDelayed({
                if (alIniciar === alTerminar) responder(activo)
            }, ESPERA_MS)
        }

        /** Cambia el texto de la notificación, p. ej. al perder el GPS. */
        fun actualizar(contexto: Context, texto: String) {
            val titulo = tituloActual ?: return
            if (!activo) return
            contexto.getSystemService(NotificationManager::class.java)
                ?.notify(AVISO_ID, notificacion(contexto, titulo, texto))
        }

        fun detener(contexto: Context) {
            contexto.stopService(Intent(contexto, TurnoForegroundService::class.java))
        }

        private fun notificacion(contexto: Context, titulo: String, texto: String): Notification {
            val constructor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                contexto.getSystemService(NotificationManager::class.java)
                    ?.createNotificationChannel(
                        // Baja: se ve siempre, pero no suena ni vibra.
                        NotificationChannel(
                            CANAL_ID,
                            contexto.getString(R.string.canal_turno),
                            NotificationManager.IMPORTANCE_LOW,
                        )
                    )
                Notification.Builder(contexto, CANAL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(contexto).setPriority(Notification.PRIORITY_LOW)
            }
            val abrir = contexto.packageManager.getLaunchIntentForPackage(contexto.packageName)
            if (abrir != null) {
                constructor.setContentIntent(
                    PendingIntent.getActivity(contexto, 0, abrir, PendingIntent.FLAG_IMMUTABLE)
                )
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                constructor.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return constructor
                .setSmallIcon(R.drawable.ic_turno)
                .setContentTitle(titulo)
                .setContentText(texto)
                .setStyle(Notification.BigTextStyle().bigText(texto))
                .setCategory(Notification.CATEGORY_SERVICE)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .build()
        }
    }
}
