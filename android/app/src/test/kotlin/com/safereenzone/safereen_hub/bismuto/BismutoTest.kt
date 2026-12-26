package com.safereenzone.safereen_hub.bismuto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BismutoTest {
    @Test
    fun origemIgualAoNavegador() {
        assertEquals(BismutoOrigin.of("https", "A.com", -1), BismutoOrigin.of("https", "a.com", 443))
        assertNotEquals(BismutoOrigin.of("https", "a.com", -1), BismutoOrigin.of("http", "a.com", -1))
        assertNotEquals(BismutoOrigin.of("https", "a.com", -1), BismutoOrigin.of("https", "a.com.b.com", -1))
        assertNotEquals(BismutoOrigin.of("https", "a.com", -1), BismutoOrigin.of("https", "a.com", 8443))
        assertNull(BismutoOrigin.of("about", null, -1))
    }

    @Test
    fun foraDoAparelhoSoHttps() {
        assertTrue(BismutoOrigin.allowed("https", "a.com"))
        assertTrue(BismutoOrigin.allowed("http", "localhost"))
        assertFalse(BismutoOrigin.allowed("http", "a.com"))
        assertFalse(BismutoOrigin.allowed("file", "a.com"))
        assertFalse(BismutoOrigin.allowed("https", null))
    }

    @Test
    fun nomeDeArquivoSemPastas() {
        assertEquals("_.._x_y.png", BismutoDownloads.safeName("/../x/y.png"))
        assertEquals("arquivo", BismutoDownloads.safeName(" .. "))
        assertTrue(BismutoDownloads.safeName("a".repeat(300) + ".pdf").endsWith(".pdf"))
        assertEquals(120, BismutoDownloads.safeName("a".repeat(300)).length)
    }

    @Test
    fun telaCabeNoCodificador() {
        assertEquals(576 to 1280, BismutoScreen.fit(1080, 2400))
        assertEquals(1280 to 576, BismutoScreen.fit(2400, 1080))
        assertEquals(640 to 480, BismutoScreen.fit(640, 480))
    }

    @Test
    fun codecSaiDoVideo() {
        val config = byteArrayOf(0, 0, 0, 1, 0x67, 0x42, 0xC0.toByte(), 0x1F, 1, 2, 0, 0, 0, 1, 0x68, 3)
        assertEquals("avc1.42C01F", BismutoScreen.codecName(config))
        assertNull(BismutoScreen.codecName(byteArrayOf(0, 0, 0, 1, 0x68, 1, 2, 3)))
    }
}
