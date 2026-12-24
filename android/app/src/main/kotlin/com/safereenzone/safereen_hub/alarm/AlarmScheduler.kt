package com.safereenzone.safereen_hub.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.safereenzone.safereen_hub.MainActivity
import java.util.Calendar

/**
 * Agenda com AlarmManager.setAlarmClock(): é exato, funciona no modo Doze e
 * aparece para o sistema como um alarme de verdade (ícone de relógio na barra).
 */
object AlarmScheduler {
    private const val WEEK_DAYS = 7

    fun canScheduleExact(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarmManager(context).canScheduleExactAlarms()

    fun schedule(context: Context, requested: StoredAlarm) {
        var alarm = requested
        // Ocorrência pulada pelo botão "Desativar" e ainda não registrada na
        // conta: não volta a ser agendada.
        if (AlarmUpcoming.skippedAt(context, alarm.id) == alarm.triggerAt) {
            if (!alarm.weekly) {
                cancel(context, alarm.id)
                return
            }
            alarm = alarm.copy(triggerAt = nextWeekly(alarm.triggerAt))
        }
        val showIntent = PendingIntent.getActivity(
            context,
            alarm.id,
            Intent(context, MainActivity::class.java)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager(context).setAlarmClock(
            AlarmManager.AlarmClockInfo(alarm.triggerAt, showIntent),
            firePendingIntent(context, alarm.id),
        )
        AlarmStore.save(context, alarm)
        AlarmUpcoming.plan(context, alarm)
    }

    fun cancel(context: Context, id: Int) {
        alarmManager(context).cancel(firePendingIntent(context, id))
        AlarmStore.remove(context, id)
        AlarmUpcoming.unplan(context, id)
    }

    /** Tira tudo do aparelho (saiu da conta), inclusive adiamentos. */
    fun cancelAll(context: Context) {
        for (alarm in AlarmStore.all(context)) cancel(context, alarm.id)
        AlarmUpcoming.clearSkips(context)
    }

    /** Chamado no boot, ao atualizar o app ou mudar hora/fuso. */
    fun rescheduleAll(context: Context) {
        if (!canScheduleExact(context)) return
        val now = System.currentTimeMillis()
        for (alarm in AlarmStore.all(context)) {
            when {
                alarm.triggerAt > now -> schedule(context, alarm)
                alarm.weekly -> schedule(context, alarm.copy(triggerAt = nextWeekly(alarm.triggerAt, now)))
                else -> AlarmStore.remove(context, alarm.id)
            }
        }
    }

    /** Próxima ocorrência semanal após [after], mantendo a hora local (respeita horário de verão). */
    fun nextWeekly(triggerAt: Long, after: Long = System.currentTimeMillis()): Long {
        val calendar = Calendar.getInstance().apply { timeInMillis = triggerAt }
        do {
            calendar.add(Calendar.DAY_OF_YEAR, WEEK_DAYS)
        } while (calendar.timeInMillis <= after)
        return calendar.timeInMillis
    }

    private fun firePendingIntent(context: Context, id: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            id,
            Intent(context, AlarmReceiver::class.java)
                .setAction(AlarmReceiver.ACTION_FIRE)
                .putExtra(AlarmReceiver.EXTRA_ID, id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun alarmManager(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
}
