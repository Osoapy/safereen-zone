package com.safereenzone.safereen_hub.keyboard

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Corretor do teclado com os dicionários de verdade (sem aparelho). */
class SpellerTest {
    companion object {
        private fun load(language: String) =
            Speller(language, File("src/main/assets/keyboard/$language.txt").readLines().filter { it.isNotEmpty() })

        private val pt by lazy { load("pt") }
        private val en by lazy { load("en") }
        private val es by lazy { load("es") }
    }

    private fun Speller.fix(word: String, firstWord: Boolean = false) = check(word, firstWord).correction

    /** Confere todas de uma vez, para a falha mostrar a lista inteira. */
    private fun expect(speller: Speller, vararg pairs: Pair<String, String?>) {
        val wrong = pairs.mapNotNull { (typed, want) ->
            val got = speller.fix(typed)
            if (got == want) null else "$typed: esperado $want, veio $got ${speller.check(typed, false).suggestions}"
        }
        assertTrue(wrong.joinToString("\n"), wrong.isEmpty())
    }

    @Test
    fun slangIsNeverCorrected() {
        val words = "pqp wtf rt dd prc pprt fdp mn vc tb tmj blz vlw kkkk kkkkkkk hahaha rsrs muitooo siiim".split(' ')
        for (speller in listOf(pt, en, es)) for (word in words) {
            for (form in listOf(word, word.uppercase(), word.replaceFirstChar { it.uppercase() })) {
                assertTrue("$form em ${speller.language}", speller.isKnown(form))
                assertNull("$form em ${speller.language}", speller.fix(form))
            }
        }
    }

    @Test
    fun accentsComeBack() = expect(
        pt,
        "nao" to "não", "voce" to "você", "ja" to "já", "so" to "só", "tambem" to "também", "amanha" to "amanhã",
        "coracao" to "coração", "cabeca" to "cabeça", "ninguem" to "ninguém", "video" to "vídeo", "familia" to "família",
    )

    @Test
    fun typosInPortuguese() = expect(
        pt,
        "qeu" to "que", "muto" to "muito", "vose" to "você", "obrigafo" to "obrigado", "trabalgo" to "trabalho",
        "cachoro" to "cachorro", "probelma" to "problema", "conversra" to "conversar", "amnaha" to "amanhã",
        "felis" to "feliz", "escrveer" to "escrever", "tabmém" to "também", "coisaa" to "coisa",
        "concerteza" to "com certeza", "derrepente" to "de repente", "excessão" to "exceção", "pesoa" to "pessoa",
        "depios" to "depois", "entap" to "então", "brigadp" to "brigado",
    )

    @Test
    fun rightWordsStay() = expect(
        pt,
        *"esta está casa caso pais país sabia você mas mais gente fazendo pra legal ir de o a e é celular whatsapp pix"
            .split(' ').map { it to null }.toTypedArray(),
    )

    @Test
    fun otherLanguages() {
        expect(en, "teh" to "the", "dont" to "don't", "im" to "I'm", "i" to "I", "I" to null, "becuase" to "because",
            "recieve" to "receive", "don't" to null, "mother's" to null)
        expect(es, "manana" to "mañana", "tambien" to "también", "esta" to null, "grasias" to "gracias")
    }

    @Test
    fun caseFollowsWhatWasTyped() {
        assertEquals("Não", pt.fix("Nao", firstWord = true))
        assertEquals("NÃO", pt.fix("NAO"))
        assertEquals("Obrigado", pt.fix("Obrigafo", firstWord = true))
    }

    @Test
    fun namesAndUnknownWordsStay() {
        assertNull(pt.fix("Kauane"))
        assertNull(pt.fix("Safereen"))
        assertNull(pt.fix("INSS"))
        assertNull(pt.fix("xyzw"))
    }

    @Test
    fun taughtWordsStayAndAreSuggested() {
        assertEquals("trabalho", pt.fix("trabalgo"))
        assertNull(pt.check("trabalgo", false, setOf("trabalgo")).correction)
        assertTrue("safereen" in pt.check("safe", false, setOf("safereen")).suggestions)
    }

    @Test
    fun englishWordsInPortugueseText() {
        val mixed = Speller("pt", listOf("vídeo", "casa"), setOf("video", "feedback"))
        assertTrue(mixed.isKnown("feedback"))
        assertEquals("vídeo", mixed.fix("video"))
    }

    @Test
    fun suggestions() {
        assertTrue("está" in pt.check("esta", false).suggestions)
        val half = pt.check("obrig", false).suggestions
        assertTrue("$half", half.any { it.startsWith("obrigad") })
        val wrong = pt.check("trabalgo", false)
        assertFalse(wrong.known)
        assertEquals("trabalho", wrong.suggestions.first())
        assertTrue(wrong.suggestions.size <= 3)
    }

    @Test
    fun fastEnoughForEveryKey() {
        val words = listOf("trabalgo", "obrigafo", "desenvolvimnto", "xyzwkjh", "cachoro")
        repeat(20) { words.forEach { pt.check(it, false) } }
        val start = System.nanoTime()
        repeat(20) { words.forEach { pt.check(it, false) } }
        val ms = (System.nanoTime() - start) / 1e6 / 100
        println("corretor: $ms ms por palavra")
        assertTrue("$ms ms por palavra", ms < 8)
    }
}
