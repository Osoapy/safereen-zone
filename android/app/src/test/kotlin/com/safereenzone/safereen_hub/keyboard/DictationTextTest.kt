package com.safereenzone.safereen_hub.keyboard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DictationTextTest {
    private fun pt(raw: String, before: String = "", afterAuto: Boolean = false) =
        DictationText.format(raw, "pt", before, afterAutoPeriod = afterAuto)

    @Test
    fun spokenPunctuation() {
        assertEquals("Oi, tudo bem?", pt("oi vírgula tudo bem ponto de interrogação").text)
        assertEquals("Cheguei. Vou subir!", pt("cheguei ponto final vou subir exclamação").text)
        assertEquals("Lista:\nPão;\nLeite", pt("lista dois pontos nova linha pão ponto e vírgula nova linha leite").text)
        assertEquals("Ele disse “oi” (baixo)", pt("ele disse abre aspas oi fecha aspas abre parênteses baixo fecha parênteses").text)
        assertEquals("Hi, are you there?", DictationText.format("hi comma are you there question mark", "en", "").text)
        assertEquals("Hola, amigo.", DictationText.format("hola coma amigo punto final", "es", "").text)
    }

    @Test
    fun automaticPunctuation() {
        assertEquals("Eu queria ir, mas está chovendo.", pt("eu queria ir mas está chovendo").text)
        assertEquals("Onde você está?", pt("onde você está").text)
        assertEquals("Beleza", pt("beleza").text)
        // O que o reconhecedor já pontuou fica como está.
        assertEquals("Olá, Maria. Cheguei", pt("Olá, Maria. Cheguei").text)
        assertEquals("eu vou agora", DictationText.format("eu vou agora", "pt", "", caps = false, auto = false).text)
        assertEquals("Eu vou agora", DictationText.format("eu vou agora", "pt", "", final = false).text)
    }

    @Test
    fun joinsWithWhatIsAlreadyWritten() {
        assertEquals(" que bom", DictationText.format("que bom", "pt", "acho", auto = false).text)
        assertEquals("Que bom", DictationText.format("que bom", "pt", "Fim. ", auto = false).text)
        assertEquals(" Que bom", DictationText.format("que bom", "pt", "Fim.", auto = false).text)
        assertEquals("?", pt("interrogação", "tudo bem").text)
    }

    @Test
    fun pauseInTheMiddleOfASentence() {
        val first = pt("comprei pão e leite")
        assertEquals("Comprei pão e leite.", first.text)
        assertTrue(first.autoPeriod)
        assertEquals(
            DictationText.Result(" e também café", 1, false),
            pt("e também café", first.text, afterAuto = true).copy(text = " e também café", autoPeriod = false),
        )
        assertEquals(", mas esqueci o café.", pt("mas esqueci o café", first.text, afterAuto = true).text)
        val mark = pt("ponto de exclamação", first.text, afterAuto = true)
        assertEquals("!" to 1, mark.text to mark.eat)
        // Ponto escrito pela pessoa não é mexido.
        assertEquals(0, pt("e agora vamos", "Fim.").eat)
    }

    @Test
    fun numbersAndSitesAreKept() {
        assertEquals("Custa 3.5 no site.com", pt("custa 3.5 no site.com").text)
        assertEquals("São 10:30", pt("são 10:30").text)
    }

    @Test
    fun clipboardSkipsPasswords() {
        assertTrue(ClipRules.looksSecret("Xk9#mPq2!z"))
        for (text in listOf("https://Site.com/A1?x=2", "Joao.Silva1@mail.com", "olá Mundo 1!", "12345678", "Rua-do-Sol")) {
            assertFalse(text, ClipRules.looksSecret(text))
        }
        assertTrue(ClipRules.add(emptyList(), "Xk9#mPq2!z", 0).isEmpty())
    }

    @Test
    fun clipboardLimits() {
        var list = listOf(Clip("fixo", 0, pinned = true))
        for (i in 1..30) list = ClipRules.add(list, "item $i", i.toLong())
        assertEquals(ClipRules.MAX_ITEMS + 1, list.size)
        assertEquals("item 30", list.first().text)
        list = ClipRules.add(list, "item 20", 31)
        assertEquals(1, list.count { it.text == "item 20" })
        assertEquals(listOf("fixo"), ClipRules.prune(list, ClipRules.MAX_AGE_MS + 100).map { it.text })
    }
}
