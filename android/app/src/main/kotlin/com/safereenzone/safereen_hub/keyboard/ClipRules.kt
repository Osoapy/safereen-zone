package com.safereenzone.safereen_hub.keyboard

/** Texto copiado, guardado no histórico do teclado. */
data class Clip(val text: String, val at: Long, val pinned: Boolean = false)

/** Regras do histórico da área de transferência, sem Android. */
object ClipRules {
    const val MAX_ITEMS = 20
    const val MAX_LENGTH = 5_000
    const val MAX_AGE_MS = 24 * 60 * 60 * 1000L

    /**
     * Parece senha: uma palavra só, misturando maiúscula, minúscula, número e
     * símbolo. Serve para gerenciadores que não marcam a cópia como sensível.
     */
    fun looksSecret(text: String): Boolean {
        val value = text.trim()
        if (value.length !in 8..64 || value.any { it.isWhitespace() }) return false
        if ("://" in value || value.startsWith("www.") || Regex("""^[^@\s]+@[^@\s]+\.\w+$""").matches(value)) return false
        return value.any { it.isUpperCase() } && value.any { it.isLowerCase() } &&
            value.any { it.isDigit() } && value.any { !it.isLetterOrDigit() }
    }

    /** O novo vai para o começo; copiar de novo não repete nem desafixa. */
    fun add(list: List<Clip>, text: String, now: Long): List<Clip> {
        if (text.isBlank() || text.length > MAX_LENGTH || looksSecret(text)) return prune(list, now)
        val pinned = list.any { it.text == text && it.pinned }
        return prune(listOf(Clip(text, now, pinned)) + list.filter { it.text != text }, now)
    }

    /** Fixados ficam; o resto some depois de um dia ou passando do limite. */
    fun prune(list: List<Clip>, now: Long): List<Clip> {
        var loose = 0
        return list.filter { it.pinned || (now - it.at < MAX_AGE_MS && ++loose <= MAX_ITEMS) }
    }
}
