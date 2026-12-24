package com.safereenzone.safereen_hub.alarm

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeNotNull
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Primeira metade do teste de reinício: agenda o alarme que precisa tocar
 * depois, com o celular ainda bloqueado. O resto é feito por
 * tool/test_android.sh, porque um teste não sobrevive ao reinício.
 */
@RunWith(AndroidJUnit4::class)
class RebootPreparation {
    @Test
    fun scheduleAlarm() {
        val seconds = InstrumentationRegistry.getArguments().getString("alarmInSeconds")
        assumeNotNull(seconds)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        AlarmScheduler.cancelAll(context)
        val alarm = StoredAlarm(77, "Teste de reinício", System.currentTimeMillis() + seconds!!.toLong() * 1000, false)
        AlarmScheduler.schedule(context, alarm)
        assertEquals(alarm, AlarmStore.get(context, 77))
        Thread.sleep(1_500) // a gravação em disco é assíncrona
    }
}
