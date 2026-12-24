package com.safereenzone.safereen_hub.launcher

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** Notificação fixa do modo banco no Android de verdade (emulador). */
@RunWith(AndroidJUnit4::class)
class BankNotificationTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
    private val prefs = context.getSharedPreferences("safereen_gestures", Context.MODE_PRIVATE)

    private fun shown() = context.getSystemService(NotificationManager::class.java)
        .activeNotifications.firstOrNull { it.id == BankMode.NOTIFICATION_ID }

    private fun waitUntil(message: String, condition: () -> Boolean) {
        repeat(80) {
            if (condition()) return
            Thread.sleep(100)
        }
        throw AssertionError(message)
    }

    @Before
    fun clean() {
        prefs.edit().clear().commit()
        BankMode.refresh(context)
        waitUntil("sobrou notificação") { shown() == null }
    }

    @After
    fun finish() = clean()

    @Test
    fun offByDefaultOutsideHyperOs() {
        prefs.edit().putBoolean("bankMode", true).commit()
        assertFalse(BankMode.showsNotification(context))
        assertFalse(BankMode.wantsNotification(context))
    }

    @Test
    fun checkboxPinsAndRemoves() {
        prefs.edit().putBoolean("bankMode", true).commit()
        BankMode.setNotification(context, true)
        waitUntil("não ficou fixa pelo serviço") {
            shown()?.let { it.isOngoing && it.notification.flags and Notification.FLAG_FOREGROUND_SERVICE != 0 } == true
        }
        assertTrue(shown()!!.notification.deleteIntent != null)

        BankMode.setNotification(context, false)
        waitUntil("não saiu ao desmarcar") { shown() == null }
    }
}
