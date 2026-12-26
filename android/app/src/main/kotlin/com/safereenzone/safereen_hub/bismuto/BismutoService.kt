package com.safereenzone.safereen_hub.bismuto

import android.Manifest
import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import com.safereenzone.safereen_hub.R

/**
 * Mantém o Bismuto vivo com o app minimizado: a chamada (com o microfone), a
 * transmissão da tela e a espera por mensagens.
 */
class BismutoService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        running = this
        starting = false
        show()
        if (!state.needed) stopSelf() // desistiram enquanto ele subia
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (running === this) running = null
        super.onDestroy()
    }

    private fun show() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION, notification(), type())
            } else {
                startForeground(NOTIFICATION, notification())
            }
            if (state.screen) screenReady?.invoke(true)
        } catch (error: Exception) {
            Log.w("Bismuto", "Serviço: ${error.message}")
            // Sem a tela, a chamada que já existia continua.
            if (state.screen) screenReady?.invoke(false) else stopSelf()
        }
        screenReady = null
    }

    private fun type(): Int {
        var type = 0
        if (state.call) {
            type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            // Sem o microfone liberado, a pessoa só ouve.
            val mic = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
            if (mic && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            }
        }
        if (state.screen) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
        if (type != 0) return type
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
        } else {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        }
    }

    private fun notification(): Notification {
        val busy = state.call || state.screen
        val (title, text) = when {
            state.screen -> R.string.bismuto_screen_title to R.string.bismuto_call_text
            state.call -> R.string.bismuto_call_title to R.string.bismuto_call_text
            else -> R.string.bismuto_online_title to R.string.bismuto_online_text
        }
        return BismutoNotices.builder(this, if (busy) BismutoNotices.CALL else BismutoNotices.ONLINE)
            .setSmallIcon(if (state.call) R.drawable.ic_stat_bismuto_call else R.drawable.ic_stat_bismuto)
            .setContentTitle(getString(title))
            .setContentText(getString(text))
            .setCategory(if (busy) Notification.CATEGORY_CALL else Notification.CATEGORY_SERVICE)
            .setOngoing(true)
            .setShowWhen(false)
            .setContentIntent(BismutoNotices.open(this, ""))
            .build()
    }

    data class State(val call: Boolean = false, val screen: Boolean = false, val online: Boolean = false) {
        val needed get() = call || screen || online
    }

    companion object {
        const val NOTIFICATION = 4791
        private var running: BismutoService? = null
        private var starting = false
        private var screenReady: ((Boolean) -> Unit)? = null

        var state = State()
            private set

        /**
         * [ready] diz se o Android aceitou a transmissão: ele só libera a
         * captura depois que o serviço está no ar.
         */
        fun set(context: Context, next: State, ready: ((Boolean) -> Unit)? = null) {
            if (next == state && ready == null) return
            state = next
            screenReady = ready
            val intent = Intent(context, BismutoService::class.java)
            try {
                val service = running
                when {
                    // Parar antes de o serviço aparecer derruba o app.
                    !next.needed -> if (!starting) context.stopService(intent)
                    // Já no ar: trocar por dentro vale também com o app minimizado.
                    service != null -> service.show()
                    starting -> Unit
                    else -> {
                        starting = true
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                        else context.startService(intent)
                    }
                }
            } catch (error: Exception) {
                Log.w("Bismuto", "Serviço: ${error.message}")
                starting = false
                screenReady = null
                ready?.invoke(false)
            }
        }
    }
}
