package com.safereenzone.safereen_hub.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.os.Build
import android.os.UserManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.safereenzone.safereen_hub.R

/** Disparo do AlarmManager: inicia o serviço que toca e reagenda se for semanal. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_FIRE -> fire(context, intent.getIntExtra(EXTRA_ID, 0))
            ACTION_FALLBACK_DISMISS -> AlarmFallback.cancel(context)
            ACTION_UPCOMING -> AlarmUpcoming.onDue(context, intent.getIntExtra(EXTRA_ID, 0))
            ACTION_SKIP -> {
                AlarmUpcoming.skip(context, intent.getIntExtra(EXTRA_ID, 0))
                AlarmUpcoming.listener?.invoke()
            }
            ACTION_FALLBACK_SNOOZE -> {
                val id = intent.getIntExtra(EXTRA_ID, 0)
                AlarmScheduler.schedule(
                    context,
                    StoredAlarm(
                        id = AlarmRingingService.snoozeId(id),
                        title = intent.getStringExtra(EXTRA_TITLE) ?: "Alarme",
                        triggerAt = System.currentTimeMillis() + 10 * 60_000L,
                        weekly = false,
                    ),
                )
                AlarmFallback.cancel(context)
            }
        }
    }

    private fun fire(context: Context, id: Int) {
        val alarm = AlarmStore.get(context, id) ?: return
        AlarmUpcoming.cancelNotification(context, id)

        if (alarm.weekly) {
            AlarmScheduler.schedule(context, alarm.copy(triggerAt = AlarmScheduler.nextWeekly(alarm.triggerAt)))
        } else {
            AlarmStore.remove(context, id)
        }

        try {
            ContextCompat.startForegroundService(
                context,
                Intent(context, AlarmRingingService::class.java)
                    .setAction(AlarmRingingService.ACTION_RING)
                    .putExtra(EXTRA_ID, alarm.id)
                    .putExtra(EXTRA_TITLE, alarm.title),
            )
        } catch (_: IllegalStateException) {
            // O Android dá ~10 s para iniciar o serviço após o disparo. Se o
            // aparelho demorou (processo frio, sistema ocupado), o alarme toca
            // pela notificação insistente no canal de alarme.
            AlarmFallback.post(context, alarm.id, alarm.title)
        }
    }

    companion object {
        const val ACTION_FIRE = "com.safereenzone.safereen_hub.ALARM_FIRE"
        const val ACTION_UPCOMING = "com.safereenzone.safereen_hub.ALARM_UPCOMING"
        const val ACTION_SKIP = "com.safereenzone.safereen_hub.ALARM_SKIP"
        const val ACTION_FALLBACK_DISMISS = "com.safereenzone.safereen_hub.ALARM_FALLBACK_DISMISS"
        const val ACTION_FALLBACK_SNOOZE = "com.safereenzone.safereen_hub.ALARM_FALLBACK_SNOOZE"
        const val EXTRA_ID = "alarm_id"
        const val EXTRA_TITLE = "alarm_title"
        const val EXTRA_FALLBACK = "alarm_fallback"
    }
}

/**
 * Plano B: notificação em tela cheia cujo próprio som (canal com USAGE_ALARM,
 * FLAG_INSISTENT) repete até o usuário abrir ou dispensar. Ao abrir, a
 * AlarmActivity assume e inicia o serviço normal.
 */
object AlarmFallback {
    private const val CHANNEL_ID = "safereen_alarm_sound_v4"
    const val NOTIFICATION_ID = 7_332

    fun post(context: Context, id: Int, title: String) {
        ensureChannel(context)
        val open = PendingIntent.getActivity(
            context,
            id,
            AlarmActivity.intent(context, id, title, fallback = true),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setColor(0xFFFA7B32.toInt())
            .setContentTitle(title)
            .setContentText("Toque para abrir o alarme")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setFullScreenIntent(open, true)
            .setContentIntent(open)
            .addAction(0, "Adiar 10 min", receiverIntent(context, AlarmReceiver.ACTION_FALLBACK_SNOOZE, id, title))
            .addAction(0, "Dispensar", receiverIntent(context, AlarmReceiver.ACTION_FALLBACK_DISMISS, id, title))
            .setDeleteIntent(receiverIntent(context, AlarmReceiver.ACTION_FALLBACK_DISMISS, id, title))
            .build()
            .apply { flags = flags or Notification.FLAG_INSISTENT }
        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Sem permissão de notificação não há o que fazer.
        }
    }

    fun cancel(context: Context) {
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    private fun receiverIntent(context: Context, action: String, id: Int, title: String) =
        PendingIntent.getBroadcast(
            context,
            action.hashCode(),
            Intent(context, AlarmReceiver::class.java)
                .setAction(action)
                .putExtra(AlarmReceiver.EXTRA_ID, id)
                .putExtra(AlarmReceiver.EXTRA_TITLE, title),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Alarmes (som de alarme)", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Usado quando o Android atrasa o alarme. Toca pelo volume de alarme."
                // Som de canal é fixo: usa o alarme do sistema (vale para todas as contas).
                setSound(
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                    AlarmRingingService.alarmAudioAttributes(),
                )
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 700, 500, 700, 1200)
                setBypassDnd(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        manager.deleteNotificationChannel("safereen_alarm_sound_v3")
    }
}

/**
 * Reagenda tudo após reiniciar (já na tela de bloqueio, antes do primeiro
 * desbloqueio), atualizar o app ou mudar hora/fuso.
 */
class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AlarmUpcoming.forgetShown(context)
        AlarmScheduler.rescheduleAll(context)
        // As preferências do modo banco só abrem depois do desbloqueio; aí o
        // Android envia BOOT_COMPLETED e este receptor roda de novo.
        if (context.getSystemService(UserManager::class.java)?.isUserUnlocked != false) {
            com.safereenzone.safereen_hub.launcher.BankMode.refresh(context)
        }
    }
}
