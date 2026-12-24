package com.safereenzone.safereen_hub.launcher

import android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME
import android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_RECENTS
import android.os.SystemClock
import android.view.MotionEvent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/** Deslizes na borda de baixo: rápido = início, mais lento = apps abertos. */
@RunWith(AndroidJUnit4::class)
class BottomGestureTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    /** Desliza [dp] para cima em [ms], espera [holdMs] parado e solta. */
    private fun swipe(dp: Float, ms: Long, holdMs: Long = 0): List<Int> {
        val actions = mutableListOf<Int>()
        instrumentation.runOnMainSync {
            val strip = BottomStrip(instrumentation.targetContext) { actions += it }
            val start = SystemClock.uptimeMillis()
            val startY = 2_000f
            val distance = NavGestures.dp(dp)
            fun send(action: Int, at: Long, y: Float) {
                val event = MotionEvent.obtain(start, start + at, action, 300f, y, 0)
                strip.onTouchEvent(event)
                event.recycle()
            }
            send(MotionEvent.ACTION_DOWN, 0, startY)
            for (at in 8L..ms step 8) {
                send(MotionEvent.ACTION_MOVE, at, startY - distance * at / ms)
            }
            send(MotionEvent.ACTION_UP, ms + holdMs, startY - distance)
        }
        return actions
    }

    @Test
    fun fastSwipeGoesHome() {
        assertEquals(listOf(GLOBAL_ACTION_HOME), swipe(dp = 200f, ms = 104))
        assertEquals(listOf(GLOBAL_ACTION_HOME), swipe(dp = 300f, ms = 304))
    }

    @Test
    fun shortFlickGoesHome() =
        assertEquals(listOf(GLOBAL_ACTION_HOME), swipe(dp = 24f, ms = 24))

    @Test
    fun slowerSwipeOpensRecents() {
        assertEquals(listOf(GLOBAL_ACTION_RECENTS), swipe(dp = 200f, ms = 504))
        assertEquals(listOf(GLOBAL_ACTION_RECENTS), swipe(dp = 200f, ms = 1_200))
    }

    @Test
    fun fastSwipeThenHoldOpensRecents() =
        assertEquals(listOf(GLOBAL_ACTION_RECENTS), swipe(dp = 200f, ms = 104, holdMs = 400))

    @Test
    fun slowTinyMoveDoesNothing() =
        assertEquals(emptyList<Int>(), swipe(dp = 20f, ms = 304))
}
