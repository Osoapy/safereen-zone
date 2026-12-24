package com.safereenzone.safereen_hub.alarm

import kotlin.random.Random

/** Conta que precisa ser resolvida para desligar o alarme. */
data class AlarmChallenge(val text: String, val answer: Int) {
    companion object {
        fun next(random: Random = Random.Default): AlarmChallenge {
            val a = random.nextInt(3, 10)
            val b = random.nextInt(3, 10)
            val c = random.nextInt(11, 40)
            return AlarmChallenge("$a × $b + $c", a * b + c)
        }
    }
}
