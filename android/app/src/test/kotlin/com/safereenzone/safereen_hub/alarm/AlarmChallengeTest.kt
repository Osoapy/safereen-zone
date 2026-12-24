package com.safereenzone.safereen_hub.alarm

import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AlarmChallengeTest {
    @Test
    fun answersMatchTheQuestion() {
        for (seed in 1..200) {
            val question = AlarmChallenge.next(Random(seed))
            val (a, b, c) = Regex("""(\d+) × (\d+) \+ (\d+)""").matchEntire(question.text)!!.destructured
            assertEquals(a.toInt() * b.toInt() + c.toInt(), question.answer)
        }
    }

    @Test
    fun volumeRisesFromLowToFull() {
        val levels = (0..10).map { AlarmRingingService.rampVolume(it / 10f) }
        assertTrue(levels.first() < .05f)
        assertEquals(1f, levels.last(), .001f)
        assertEquals(levels.sorted(), levels)
    }
}
