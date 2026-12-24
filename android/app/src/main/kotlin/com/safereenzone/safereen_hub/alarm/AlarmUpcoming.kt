package com.safereenzone.safereen_hub.alarm

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.text.format.DateFormat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.safereenzone.safereen_hub.MainActivity
import com.safereenzone.safereen_hub.R
import java.util.Date

/**
 * Aviso de "alarme próximo": 2 horas antes de tocar aparece uma notificação
 * no topo da tela, sem som, com contagem regressiva e o botão "Desativar", que pula só esta
 * ocorrência (alarme único é desligado; semanal vai para a próxima semana).
 *
 * As ocorrências puladas ficam guardadas até o app passar a informação para a
 * conta (Firestore); enquanto isso, [AlarmScheduler.schedule] não as reagenda.
 */
object AlarmUpcoming {
    const val LEAD_MS = 2 * 60 * 60_000L
    // O canal antigo era discreto demais: o HyperOS escondia o aviso junto das
    // notificações silenciosas. A importância de um canal não muda depois de
    // criado, por isso este é outro.
    private const val CHANNEL_ID = "safereen_alarm_upcoming_v2"
    private const val OLD_CHANNEL_ID = "safereen_alarm_upcoming"
    private const val SHOWN = "safereen_alarm_shown"
    private const val SKIPS = "safereen_alarm_skips"
    private const val REQUEST_BASE = 0x2A000000

    /** Avisa o app aberto que o usuário pulou um alarme pela notificação. */
    @Volatile
    var listener: (() -> Unit)? = null

    fun plan(context: Context, alarm: StoredAlarm) {
        if (alarm.id <= 0) return // adiamentos não ganham aviso
        val now = System.currentTimeMillis()
        if (alarm.triggerAt <= now) return
        val at = alarm.triggerAt - LEAD_MS
        if (at <= now) {
            // O app reagenda tudo ao abrir: não traz de volta o que o usuário
            // já tirou da tela.
            val dismissed = shown(context).getLong(alarm.id.toString(), 0L) == alarm.triggerAt &&
                !isVisible(context, alarm.id)
            if (!dismissed) show(context, alarm)
            return
        }
        cancelNotification(context, alarm.id)
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = pending(context, alarm.id)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        }
    }

    fun unplan(context: Context, id: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        manager.cancel(pending(context, id))
        cancelNotification(context, id)
        shown(context).edit().remove(id.toString()).apply()
    }

    /** O celular reiniciou e perdeu os avisos: podem aparecer de novo. */
    fun forgetShown(context: Context) {
        shown(context).edit().clear().apply()
    }

    private fun shown(context: Context) = AlarmStorage.prefs(context, SHOWN)

    private fun isVisible(context: Context, id: Int): Boolean =
        context.getSystemService(NotificationManager::class.java)
            .activeNotifications.any { it.id == notificationId(id) }

    /** Disparo do aviso agendado por [plan]. */
    fun onDue(context: Context, id: Int) {
        val alarm = AlarmStore.get(context, id) ?: return
        if (alarm.triggerAt > System.currentTimeMillis()) show(context, alarm)
    }

    /** Pula só a próxima ocorrência do alarme [id]. */
    fun skip(context: Context, id: Int): Boolean {
        val alarm = AlarmStore.get(context, id) ?: return false
        prefs(context).edit().putLong(id.toString(), alarm.triggerAt).apply()
        if (alarm.weekly) {
            AlarmScheduler.schedule(context, alarm.copy(triggerAt = AlarmScheduler.nextWeekly(alarm.triggerAt)))
        } else {
            AlarmScheduler.cancel(context, id)
        }
        cancelNotification(context, id)
        return true
    }

    fun skippedAt(context: Context, id: Int): Long? =
        prefs(context).getLong(id.toString(), -1L).takeIf { it > 0 }

    /** Ocorrências puladas que o app ainda não registrou na conta. */
    fun pendingSkips(context: Context): Map<String, Long> {
        val limit = System.currentTimeMillis() - 7 * 24 * 60 * 60_000L
        val editor = prefs(context).edit()
        val result = mutableMapOf<String, Long>()
        for ((key, value) in prefs(context).all) {
            val at = value as? Long ?: continue
            if (at < limit) editor.remove(key) else result[key] = at
        }
        editor.apply()
        return result
    }

    fun clearSkip(context: Context, id: Int) {
        prefs(context).edit().remove(id.toString()).apply()
    }

    fun clearSkips(context: Context) {
        prefs(context).edit().clear().apply()
    }

    /** Próximo alarme agendado (sem contar adiamentos). */
    fun next(context: Context): StoredAlarm? {
        val now = System.currentTimeMillis()
        return AlarmStore.all(context)
            .filter { it.id > 0 && it.triggerAt > now }
            .minByOrNull { it.triggerAt }
    }

    fun cancelNotification(context: Context, id: Int) {
        NotificationManagerCompat.from(context).cancel(notificationId(id))
    }

    private fun show(context: Context, alarm: StoredAlarm) {
        ensureChannel(context)
        val time = DateFormat.getTimeFormat(context).format(Date(alarm.triggerAt))
        val open = PendingIntent.getActivity(
            context,
            REQUEST_BASE + 1,
            Intent(context, MainActivity::class.java)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val skip = PendingIntent.getBroadcast(
            context,
            notificationId(alarm.id),
            Intent(context, AlarmReceiver::class.java)
                .setAction(AlarmReceiver.ACTION_SKIP)
                .putExtra(AlarmReceiver.EXTRA_ID, alarm.id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // Quem inicia um timer já está vendo a contagem: não salta na tela.
        val timer = alarm.title.startsWith("Timer: ")
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setColor(0xFFFA7B32.toInt())
            .setContentTitle(if (timer) "Timer termina às $time" else "Alarme às $time")
            .setContentText(alarm.title)
            .setSubText("Próximo alarme")
            .setWhen(alarm.triggerAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setSilent(timer)
            .setContentIntent(open)
            .addAction(R.drawable.ic_stat_alarm, "Desativar", skip)
            .setTimeoutAfter((alarm.triggerAt - System.currentTimeMillis()).coerceAtLeast(1_000L))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) builder.setChronometerCountDown(true)
        try {
            NotificationManagerCompat.from(context).notify(notificationId(alarm.id), builder.build())
            shown(context).edit().putLong(alarm.id.toString(), alarm.triggerAt).apply()
        } catch (_: SecurityException) {
            // Sem permissão de notificação: o destaque dentro do app continua.
        }
    }

    private fun notificationId(id: Int) = REQUEST_BASE xor id

    private fun pending(context: Context, id: Int) = PendingIntent.getBroadcast(
        context,
        notificationId(id) + 1,
        Intent(context, AlarmReceiver::class.java)
            .setAction(AlarmReceiver.ACTION_UPCOMING)
            .putExtra(AlarmReceiver.EXTRA_ID, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun prefs(context: Context) =
        AlarmStorage.prefs(context, SKIPS)

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Alarme próximo", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Aviso sem som 2 horas antes, com o botão Desativar."
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            },
        )
        manager.deleteNotificationChannel(OLD_CHANNEL_ID)
    }
}
