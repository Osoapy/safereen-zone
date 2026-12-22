package com.safereenzone.safereen_hub.launcher

import android.app.Notification
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.safereenzone.safereen_hub.MainActivity
import com.safereenzone.safereen_hub.R

/**
 * Modo banco: desliga de verdade o serviço de acessibilidade do Safereen
 * (gestos e toque duplo) enquanto o usuário usa um app que não aceita
 * serviços de acessibilidade ativos. Nada fica rodando escondido: sem o
 * serviço, os gestos param e os 3 botões do sistema voltam.
 *
 * Só muda por ação do usuário (notificação ou menu do app).
 */
object BankMode {
    private const val PREFS = "safereen_gestures"
    private const val KEY = "bankMode"
    private const val KEY_NOTIFICATION = "bankNotification"
    private const val CHANNEL_ID = "safereen_bank_mode"
    private const val NOTIFICATION_ID = 0x2B000001

    @Suppress("DEPRECATION")
    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_MULTI_PROCESS)

    fun isOn(context: Context): Boolean = prefs(context).getBoolean(KEY, false)

    fun showsNotification(context: Context): Boolean =
        prefs(context).getBoolean(KEY_NOTIFICATION, true)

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
        val manager = NotificationManagerCompat.from(context)
        val paused = isOn(context)
        if (!showsNotification(context) || !(paused || NavGestures.isOn(context))) {
            manager.cancel(NOTIFICATION_ID)
            return
        }
        manager.createNotificationChannel(
            NotificationChannelCompat.Builder(CHANNEL_ID, NotificationManagerCompat.IMPORTANCE_LOW)
                .setName("Modo banco")
                .setDescription("Botão rápido para desligar e religar os gestos")
                .setShowBadge(false)
                .build(),
        )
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
        val notification: Notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_bank_mode)
            .setContentTitle(if (paused) "Modo banco ligado" else "Gestos do Safereen ligados")
            .setContentText(
                if (paused) "Os gestos estão desligados. Religue quando terminar."
                else "Desligue antes de abrir o app do banco.",
            )
            .setContentIntent(open)
            .addAction(0, if (paused) "Religar gestos" else "Ligar modo banco", action)
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
        runCatching { manager.notify(NOTIFICATION_ID, notification) } // sem permissão de notificar
    }
}

class BankModeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        BankMode.set(context, intent.getBooleanExtra("on", false))
    }
}
