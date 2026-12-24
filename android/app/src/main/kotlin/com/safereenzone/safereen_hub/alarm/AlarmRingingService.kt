package com.safereenzone.safereen_hub.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.safereenzone.safereen_hub.R

/**
 * Toca o alarme em primeiro plano.
 *
 * O som usa USAGE_ALARM + CONTENT_TYPE_SONIFICATION, ou seja, sai pelo stream
 * de ALARME: só o volume de alarme do Android controla, o modo silencioso/vibrar
 * e o volume de mídia não afetam, e o Não Perturbe em "somente alarmes" deixa
 * tocar. O som fica em loop até o usuário dispensar (ou adiar).
 */
class AlarmRingingService : Service() {
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var focusRequest: AudioFocusRequest? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_DISMISS -> stopRinging()
            ACTION_SNOOZE -> {
                current?.let { AlarmScheduler.schedule(this, it.snoozed()) }
                stopRinging()
            }
            ACTION_RING -> {
                val alarm = StoredAlarm.from(intent) ?: StoredAlarm(0, "Alarme", 0, false)
                // Outro alarme por cima não serve para escapar do desafio.
                startRinging(alarm.copy(challenge = alarm.challenge || current?.challenge == true))
            }
            else -> if (current == null) stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startRinging(alarm: StoredAlarm) {
        current = alarm
        ServiceCompat.startForeground(
            this,
            NOTIFICATION_ID,
            buildNotification(alarm),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            } else {
                0
            },
        )
        acquireWakeLock()
        if (player == null) {
            startSound()
            if (alarm.gradual && player != null) startRamp() else startVibration()
        } else if (!alarm.gradual) {
            // Um alarme normal começou enquanto o volume do outro ainda subia.
            finishRamp()
        }
        AlarmBus.ringing(alarm.id, alarm.title)
        // Com o celular desbloqueado o Android mostra só um aviso no topo.
        // Abrimos a tela do alarme direto quando é permitido: app visível ou
        // permissão "Sobrepor a outros apps" concedida.
        if (AlarmBus.appVisible || canOverlay(this)) {
            try {
                startActivity(AlarmActivity.intent(this, alarm))
            } catch (_: Exception) {
            }
        }
    }

    /** O volume sobe em 30 s; a vibração só entra no fim. */
    private fun startRamp() {
        val start = SystemClock.elapsedRealtime()
        val step = object : Runnable {
            override fun run() {
                val part = (SystemClock.elapsedRealtime() - start) / RAMP_MS.toFloat()
                if (part >= 1f) return finishRamp()
                val volume = rampVolume(part)
                player?.runCatching { setVolume(volume, volume) }
                handler.postDelayed(this, 250)
            }
        }
        step.run()
    }

    private fun finishRamp() {
        handler.removeCallbacksAndMessages(null)
        player?.runCatching { setVolume(1f, 1f) }
        if (vibrator == null) startVibration()
    }

    private fun stopRinging() {
        current = null
        handler.removeCallbacksAndMessages(null)
        player?.runCatching { stop(); release() }
        player = null
        vibrator?.cancel()
        vibrator = null
        abandonFocus()
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
        AlarmBus.stopped()
    }

    override fun onDestroy() {
        if (player != null || vibrator != null) stopRinging()
        super.onDestroy()
    }

    private fun startSound() {
        val attributes = alarmAudioAttributes()
        requestFocus(attributes)
        for (uri in AlarmSound.candidates(this)) {
            try {
                player = MediaPlayer().apply {
                    setAudioAttributes(attributes)
                    setWakeMode(this@AlarmRingingService, PowerManager.PARTIAL_WAKE_LOCK)
                    setDataSource(this@AlarmRingingService, uri)
                    isLooping = true
                    prepare()
                    start()
                }
                return
            } catch (_: Exception) {
                player?.release()
                player = null
            }
        }
    }

    private fun startVibration() {
        val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vib.hasVibrator()) return
        vibrator = vib
        val pattern = longArrayOf(0, 700, 500, 700, 1200)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vib.vibrate(
                VibrationEffect.createWaveform(pattern, 0),
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            vib.vibrate(VibrationEffect.createWaveform(pattern, 0), alarmAudioAttributes())
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(pattern, 0)
        }
    }

    private fun requestFocus(attributes: AudioAttributes) {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener { /* alarme não pausa por foco */ }
                .build()
                .also { audio.requestAudioFocus(it) }
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        }
    }

    private fun abandonFocus() {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audio.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
        focusRequest = null
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "safereen:alarm").apply {
            setReferenceCounted(false)
            acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    private fun buildNotification(alarm: StoredAlarm): Notification {
        ensureChannel(this)
        val fullScreen = PendingIntent.getActivity(
            this,
            alarm.id,
            AlarmActivity.intent(this, alarm),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val dismiss = serviceIntent(ACTION_DISMISS, 1)
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setColor(0xFFFA7B32.toInt())
            .setContentTitle(alarm.title)
            .setContentText("Toque para abrir o alarme")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setSilent(true) // o som vem do serviço, no stream de alarme
            .setFullScreenIntent(fullScreen, true)
            .setContentIntent(fullScreen)
            // Com desafio, arrastar a notificação só faz ela voltar.
            .setDeleteIntent(if (alarm.challenge) serviceIntent(ACTION_RING, 3, alarm) else dismiss)
        if (alarm.snoozeMinutes > 0) {
            builder.addAction(0, "Adiar ${alarm.snoozeMinutes} min", serviceIntent(ACTION_SNOOZE, 2))
        }
        return builder.addAction(0, "Dispensar", if (alarm.challenge) fullScreen else dismiss).build()
    }

    private fun serviceIntent(action: String, requestCode: Int, alarm: StoredAlarm? = null): PendingIntent =
        PendingIntent.getService(
            this,
            requestCode,
            Intent(this, AlarmRingingService::class.java).setAction(action).also { alarm?.putIn(it) },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    companion object {
        const val ACTION_RING = "com.safereenzone.safereen_hub.ALARM_RING"
        const val ACTION_DISMISS = "com.safereenzone.safereen_hub.ALARM_DISMISS"
        const val ACTION_SNOOZE = "com.safereenzone.safereen_hub.ALARM_SNOOZE"
        const val ACTION_SHOW_ALARM = "com.safereenzone.safereen_hub.ALARM_SHOW"
        const val CHANNEL_ID = "safereen_alarm_ringing_v3"
        private const val NOTIFICATION_ID = 7_331
        private const val RAMP_MS = 30_000L
        private const val WAKE_LOCK_TIMEOUT_MS = 60 * 60 * 1000L

        /** O ouvido percebe volume em escala logarítmica: começa bem baixo. */
        fun rampVolume(part: Float): Float = 0.03f + 0.97f * part * part

        /** Alarme tocando agora, ou null. */
        @Volatile
        var current: StoredAlarm? = null
            private set

        /** Ids de soneca são negativos para não colidir com os alarmes do Firestore. */
        fun snoozeId(id: Int): Int = if (id > 0) -id else id

        fun alarmAudioAttributes(): AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        fun canOverlay(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                android.provider.Settings.canDrawOverlays(context)

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(CHANNEL_ID, "Alarmes tocando", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Tela cheia e controles do alarme. O som toca pelo volume de alarme."
                // O som NÃO sai da notificação: o serviço toca em loop no stream
                // de alarme (USAGE_ALARM). Som no canal tocaria em dobro e só uma vez.
                setSound(null, null)
                enableVibration(false)
                setBypassDnd(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
            // Canais antigos (som de notificação) não são mais usados.
            manager.deleteNotificationChannel("safereen_alarm_channel_v2")
            manager.deleteNotificationChannel("safereen_alarm_default_channel")
        }

        /**
         * Para o alarme. Zera [current] na hora para a tela anterior não
         * reabrir o alarme enquanto o serviço ainda processa o pedido.
         */
        fun dismiss(context: Context) {
            current = null
            context.startService(
                Intent(context, AlarmRingingService::class.java).setAction(ACTION_DISMISS),
            )
        }

        fun snooze(context: Context) {
            current?.let { AlarmScheduler.schedule(context, it.snoozed()) }
            dismiss(context)
        }
    }
}

/** Avisa as telas abertas que um alarme começou ou parou. */
object AlarmBus {
    private val listeners = mutableSetOf<Listener>()

    /** true enquanto alguma tela do app está visível. */
    @Volatile
    var appVisible = false

    interface Listener {
        fun onRinging(id: Int, title: String)
        fun onStopped()
    }

    @Synchronized fun add(listener: Listener) {
        listeners += listener
    }

    @Synchronized fun remove(listener: Listener) {
        listeners -= listener
    }

    @Synchronized fun ringing(id: Int, title: String) = listeners.toList().forEach { it.onRinging(id, title) }

    @Synchronized fun stopped() = listeners.toList().forEach { it.onStopped() }
}
