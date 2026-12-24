package com.safereenzone.safereen_hub.launcher

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.safereenzone.safereen_hub.MainActivity
import com.safereenzone.safereen_hub.R

/**
 * Modo banco: desliga de verdade o serviço de acessibilidade do Safereen
 * (gestos e toque duplo) enquanto o usuário usa um app que não aceita
 * serviços de acessibilidade ativos. Nada fica rodando escondido: sem o
 * serviço, os gestos param e os 3 botões do sistema voltam.
 *
 * Só muda por ação do usuário (notificação ou menu do app).
 *
 * A notificação já vem ligada só no HyperOS, o único que precisa dos gestos do
 * Safereen; nos outros celulares ela depende do checkbox no app.
 */
object BankMode {
    private const val PREFS = "safereen_gestures"
    private const val KEY = "bankMode"
    private const val KEY_NOTIFICATION = "bankNotification"
    // O canal antigo tinha importância baixa e ficava no fim da lista.
    private const val CHANNEL_ID = "safereen_bank_mode_v2"
    private const val OLD_CHANNEL_ID = "safereen_bank_mode"
    const val NOTIFICATION_ID = 0x2B000001

    @Suppress("DEPRECATION")
    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_MULTI_PROCESS)

    fun isOn(context: Context): Boolean = prefs(context).getBoolean(KEY, false)

    fun showsNotification(context: Context): Boolean =
        prefs(context).getBoolean(KEY_NOTIFICATION, Xiaomi.isHyperOs())

    /** A notificação deve estar na tela agora? */
    fun wantsNotification(context: Context): Boolean =
        showsNotification(context) && (isOn(context) || NavGestures.isOn(context))

    fun setNotification(context: Context, on: Boolean) {
        prefs(context).edit().putBoolean(KEY_NOTIFICATION, on).commit()
        refresh(context)
    }

    /** Devolve false quando falta o usuário religar o serviço nas Configurações. */
    fun set(context: Context, on: Boolean): Boolean {
        val done = if (on) pause(context) else resume(context)
        refresh(context)
        return done
    }

    private fun pause(context: Context): Boolean {
        prefs(context).edit().putBoolean(KEY, true).commit()
        if (!writeService(context, enabled = false)) LockService.send(context, "disable")
        // O serviço devolve os botões ao parar; isto cobre o caso de ele já estar morto.
        val app = context.applicationContext
        Handler(Looper.getMainLooper()).postDelayed({
            if (isOn(app)) NavGestures.hideSystemButtons(app, false)
        }, 500)
        return true
    }

    private fun resume(context: Context): Boolean {
        if (!writeService(context, enabled = true)) return false
        prefs(context).edit().putBoolean(KEY, false).commit()
        return true
    }

    /** O usuário religou o serviço nas Configurações do Android. */
    fun onServiceConnected(context: Context) {
        if (isOn(context)) prefs(context).edit().putBoolean(KEY, false).commit()
        refresh(context)
    }

    /** Põe ou tira só o nosso serviço da lista, mantendo os outros. */
    private fun writeService(context: Context, enabled: Boolean): Boolean {
        if (!Xiaomi.canWrite(context)) return false
        val key = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        val resolver = context.contentResolver
        val full = LockService.component(context).flattenToString()
        val short = LockService.component(context).flattenToShortString()
        return try {
            val others = Settings.Secure.getString(resolver, key).orEmpty().split(':').filter {
                it.isNotBlank() && !it.equals(full, true) && !it.equals(short, true)
            }
            val next = if (enabled) others + full else others
            Settings.Secure.putString(resolver, key, next.joinToString(":"))
            if (enabled) Settings.Secure.putInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    /** Mostra, atualiza ou tira a notificação fixa. */
    fun refresh(context: Context) {
        if (!wantsNotification(context)) {
            BankNotificationService.stop(context)
            NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
            return
        }
        // O serviço mantém a notificação presa no topo. Se o Android não deixar
        // iniciá-lo agora (app em segundo plano), ela aparece sem ele.
        if (!BankNotificationService.start(context)) post(context)
    }

    /** Publica (ou devolve) a notificação sem depender do serviço. */
    fun post(context: Context) {
        if (!wantsNotification(context)) return
        runCatching { // sem permissão de notificar
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification(context))
        }
    }

    fun notification(context: Context): Notification {
        val paused = isOn(context)
        val manager = NotificationManagerCompat.from(context)
        manager.createNotificationChannel(
            NotificationChannelCompat.Builder(CHANNEL_ID, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                .setName("Modo banco")
                .setDescription("Botão rápido para desligar e religar os gestos")
                .setShowBadge(false)
                .setSound(null, null)
                .setVibrationEnabled(false)
                .build(),
        )
        manager.deleteNotificationChannel(OLD_CHANNEL_ID)
        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val action = if (paused && !Xiaomi.canWrite(context)) {
            // Sem a permissão do ADB, só o usuário pode religar o serviço.
            PendingIntent.getActivity(
                context,
                1,
                Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        } else {
            PendingIntent.getBroadcast(
                context,
                if (paused) 2 else 3,
                Intent(context, BankModeReceiver::class.java).putExtra("on", !paused),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
        // Do Android 14 em diante dá para deslizar até as notificações fixas;
        // quando isso acontece, ela volta na hora.
        val restore = PendingIntent.getBroadcast(
            context,
            4,
            Intent(context, BankModeReceiver::class.java).setAction(BankModeReceiver.ACTION_RESTORE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_bank_mode)
            .setContentTitle(if (paused) "Modo banco ligado" else "Gestos do Safereen ligados")
            .setContentText(
                if (paused) "Os gestos estão desligados. Religue quando terminar."
                else "Desligue antes de abrir o app do banco.",
            )
            .setContentIntent(open)
            .addAction(0, if (paused) "Religar gestos" else "Ligar modo banco", action)
            .setDeleteIntent(restore)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            // Colorida + serviço em primeiro plano: o Android a põe acima das outras.
            .setColor(0xFF8A67A6.toInt())
            .setColorized(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }
}

class BankModeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_RESTORE) {
            BankMode.post(context)
        } else {
            BankMode.set(context, intent.getBooleanExtra("on", false))
        }
    }

    companion object {
        const val ACTION_RESTORE = "com.safereenzone.safereen_hub.BANK_RESTORE"
    }
}

/** Só segura a notificação do modo banco no topo; não faz mais nada. */
class BankNotificationService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Obrigatório logo após startForegroundService, mesmo que vá parar.
        val started = runCatching {
            ServiceCompat.startForeground(
                this,
                BankMode.NOTIFICATION_ID,
                BankMode.notification(this),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                } else {
                    0
                },
            )
        }.isSuccess
        starting = false
        if (!started || !BankMode.wantsNotification(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    companion object {
        /** Entre o pedido de início e o onStartCommand, parar derrubaria o app. */
        @Volatile
        private var starting = false

        fun start(context: Context): Boolean = try {
            starting = true
            ContextCompat.startForegroundService(context, Intent(context, BankNotificationService::class.java))
            true
        } catch (_: IllegalStateException) {
            starting = false
            false
        }

        fun stop(context: Context) {
            // Se ainda está iniciando, ele mesmo confere e para.
            if (!starting) context.stopService(Intent(context, BankNotificationService::class.java))
        }
    }
}
