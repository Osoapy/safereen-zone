package com.safereenzone.safereen_hub.calls

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallRulesTest {
    private val on = CallConfig(enabled = true)

    private fun reason(config: CallConfig, number: String?, failed: Boolean = false, last: Long? = null, now: Long = 0) =
        CallRules.reason(config, number, failed, last, now)

    @Test
    fun numbersInAnyFormat() {
        for (raw in listOf("+55 11 98765-4321", "5511987654321", "011987654321", "(11) 98765-4321", "005511987654321")) {
            assertEquals(raw, "11987654321", CallRules.normalize(raw))
        }
        // DDD 55 não é o código do Brasil.
        assertEquals("55987654321", CallRules.normalize("55987654321"))
        assertEquals("55987654321", CallRules.normalize("+5555987654321"))
        assertEquals("+12025550123", CallRules.normalize("+1 202 555-0123"))
        assertTrue(CallRules.same("98765-4321", "+5511987654321"))
        assertFalse(CallRules.same("+12025550123", "12025550123"))
        assertFalse(CallRules.same("", ""))
    }

    @Test
    fun telemarketingPrefix() {
        for (number in listOf("03031234567", "+5503031234567", "+553031234567", "3031234567")) {
            assertEquals(number, "Começa com 0303", reason(on, number))
        }
        assertNull(reason(on, "+5511930312345"))
    }

    @Test
    fun hiddenAndFakeOrigin() {
        assertEquals("Número oculto", reason(on, null))
        assertNull(reason(on.copy(hidden = false), null))
        assertEquals("Origem falsa", reason(on, "11987654321", failed = true))
        assertNull(reason(on.copy(unverified = false), "11987654321", failed = true))
        assertEquals("Do exterior", reason(on.copy(international = true), "+12025550123"))
        assertNull(reason(on.copy(international = true), "+5511987654321"))
    }

    @Test
    fun listsOfThePerson() {
        val config = on.copy(unknown = true, blocked = listOf("1133334444"), allowed = listOf("0303 123 4567"))
        assertEquals("Bloqueado por você", reason(config, "+551133334444", last = 0, now = 1))
        assertNull("liberado vence o prefixo", reason(config, "03031234567"))
    }

    @Test
    fun unknownThatInsistsGetsThrough() {
        val config = on.copy(unknown = true)
        assertEquals(CallRules.UNKNOWN, reason(config, "11987654321"))
        assertNull(reason(config, "11987654321", last = 1_000, now = 60_000))
        assertEquals(CallRules.UNKNOWN, reason(config, "11987654321", last = 0, now = CallRules.REPEAT_WINDOW_MS + 1))
        assertEquals(CallRules.UNKNOWN, reason(config.copy(allowRepeat = false), "11987654321", last = 0, now = 1))
    }

    @Test
    fun offAndEmergencyNeverBlock() {
        assertNull(reason(CallConfig(), "03031234567"))
        for (number in listOf("190", "192", "193")) assertNull(reason(on.copy(unknown = true), number))
    }
}
