package com.safereenzone.safereen_hub.alarm

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.net.Uri
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Alarmes no Android de verdade (emulador). Rodado por tool/test_android.sh. */
@RunWith(AndroidJUnit4::class)
class AlarmDeviceTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
    private val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun inHours(hours: Int) = System.currentTimeMillis() + hours * 3_600_000L

    private fun nextIs(at: Long) = manager.nextAlarmClock?.triggerTime == at

    /** O AlarmManager atualiza o "próximo alarme" com um pequeno atraso. */
    private fun waitUntil(message: String, condition: () -> Boolean) {
        repeat(50) {
            if (condition()) return
            Thread.sleep(100)
        }
        throw AssertionError(message)
    }

    @Before
    @After
    fun clean() {
        AlarmScheduler.cancelAll(context)
        AlarmSound.clearCustom(context)
    }

    @Test
    fun oldAlarmsSurviveTheUpdate() {
        // Como as versões até a 1.7.0 gravavam: no armazenamento normal.
        val old = StoredAlarm(5, "Acordar", inHours(8), weekly = true)
        context.getSharedPreferences("safereen_alarms", Context.MODE_PRIVATE)
            .edit().putString("5", old.toJson()).commit()

        AlarmScheduler.rescheduleAll(context) // o que MY_PACKAGE_REPLACED chama

        assertEquals(old, AlarmStore.get(context, 5))
        waitUntil("alarme antigo não foi reagendado") { nextIs(old.triggerAt) }
        assertFalse(File(context.dataDir, "shared_prefs/safereen_alarms.xml").exists())
    }

    @Test
    fun oldCustomSoundSurvivesTheUpdate() {
        val bytes = byteArrayOf(1, 2, 3)
        val old = File(context.filesDir, "alarm_custom_sound").apply { writeBytes(bytes) }
        context.getSharedPreferences("safereen_alarm_sound", Context.MODE_PRIVATE)
            .edit().putString("custom_name", "musica.mp3").commit()

        assertEquals("musica.mp3", AlarmSound.customName(context))
        val moved = File(context.createDeviceProtectedStorageContext().filesDir, "alarm_custom_sound")
        assertArrayEquals(bytes, moved.readBytes())
        assertEquals(Uri.fromFile(moved), AlarmSound.candidates(context).first())
        assertFalse(old.exists())
    }

    @Test
    fun upcomingAlarmShowsOnThePhone() {
        val notifications = context.getSystemService(NotificationManager::class.java)
        fun shown() = notifications.activeNotifications.firstOrNull {
            it.notification.channelId == "safereen_alarm_upcoming_v2"
        }
        AlarmScheduler.schedule(context, StoredAlarm(11, "Dentista", inHours(1), weekly = false))
        waitUntil("o aviso não apareceu") { shown() != null }

        val channel = notifications.getNotificationChannel("safereen_alarm_upcoming_v2")
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channel.importance)
        assertNull(channel.sound)
        assertEquals("Dentista", shown()!!.notification.extras.getString(Notification.EXTRA_TEXT))

        AlarmScheduler.cancel(context, 11)
        waitUntil("o aviso ficou depois de cancelar") { shown() == null }
    }

    @Test
    fun signingOutCancelsEverything() {
        val alarm = StoredAlarm(7, "Alarme", inHours(2), weekly = true)
        val snooze = StoredAlarm(AlarmRingingService.snoozeId(7), "Soneca", inHours(1), weekly = false)
        AlarmScheduler.schedule(context, alarm)
        AlarmScheduler.schedule(context, snooze)
        waitUntil("não agendou") { nextIs(snooze.triggerAt) }

        AlarmScheduler.cancelAll(context)

        assertTrue(AlarmStore.all(context).isEmpty())
        waitUntil("ainda há alarme no Android") { !nextIs(alarm.triggerAt) && !nextIs(snooze.triggerAt) }
    }

    @Test
    fun skippedWeeklyAlarmGoesToNextWeek() {
        val alarm = StoredAlarm(9, "Semanal", inHours(3), weekly = true)
        AlarmScheduler.schedule(context, alarm)
        AlarmUpcoming.skip(context, 9)
        val next = AlarmScheduler.nextWeekly(alarm.triggerAt)
        assertEquals(next, AlarmStore.get(context, 9)?.triggerAt)
        // Sincronizar com a conta antes de registrar o "pular" não o desfaz.
        AlarmScheduler.schedule(context, alarm)
        assertEquals(next, AlarmStore.get(context, 9)?.triggerAt)
    }

    @Test
    fun skippedSingleAlarmIsRemoved() {
        AlarmScheduler.schedule(context, StoredAlarm(11, "Único", inHours(3), weekly = false))
        AlarmUpcoming.skip(context, 11)
        assertNull(AlarmStore.get(context, 11))
    }
}
