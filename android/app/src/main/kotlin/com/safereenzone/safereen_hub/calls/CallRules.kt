package com.safereenzone.safereen_hub.calls

/** O que a pessoa escolheu bloquear. */
data class CallConfig(
    val enabled: Boolean = false,
    /** Todos fora dos contatos, menos quem ligar de novo em seguida. */
    val unknown: Boolean = false,
    val hidden: Boolean = true,
    /** A operadora conferiu a origem e ela é falsa. */
    val unverified: Boolean = true,
    val international: Boolean = false,
    val allowRepeat: Boolean = true,
    /** Só tira o som, sem recusar. */
    val silence: Boolean = false,
    val prefixes: List<String> = listOf("0303"),
    val blocked: List<String> = emptyList(),
    val allowed: List<String> = emptyList(),
)

/**
 * Regras do filtro, sem Android. O sistema não manda para cá as chamadas de
 * quem está nos contatos (o app não pede acesso a eles).
 */
object CallRules {
    const val REPEAT_WINDOW_MS = 5 * 60 * 1000L

    /** Sem o que muda de uma operadora para outra: +55, zeros e sinais. */
    fun normalize(raw: String): String {
        val text = raw.trim()
        val digits = text.filter { it in '0'..'9' }
        val abroad = (text.startsWith("+") && !digits.startsWith("55")) ||
            (digits.startsWith("00") && !digits.startsWith("0055"))
        if (abroad) return "+" + digits.trimStart('0')
        val national = digits.trimStart('0')
        // 55 também é DDD: com 10 ou 11 dígitos é número do Rio Grande do Sul.
        val withCountry = text.startsWith("+") || digits.startsWith("0055") || national.length in 12..13
        return (if (withCountry) national.removePrefix("55") else national).trimStart('0')
    }

    /** Mesmo número, ainda que um dos dois esteja sem DDD. */
    fun same(a: String, b: String): Boolean {
        val x = normalize(a)
        val y = normalize(b)
        if (x == y) return x.isNotEmpty()
        if (x.startsWith("+") || y.startsWith("+")) return false
        val (short, long) = if (x.length < y.length) x to y else y to x
        return short.length in 8..9 && long.length - short.length == 2 && long.endsWith(short)
    }

    /**
     * Motivo do bloqueio, ou null para deixar tocar. [lastAttempt]: quando este
     * número foi bloqueado por ser desconhecido.
     */
    fun reason(
        config: CallConfig,
        number: String?,
        verificationFailed: Boolean,
        lastAttempt: Long?,
        now: Long,
    ): String? {
        if (!config.enabled) return null
        val value = number?.let(::normalize).orEmpty()
        if (value.isEmpty()) return if (config.hidden || config.unknown) "Número oculto" else null
        // 190, 192, 193 e outros serviços curtos nunca são bloqueados.
        if (value.length <= 3) return null
        if (config.allowed.any { same(it, value) }) return null
        if (config.blocked.any { same(it, value) }) return "Bloqueado por você"
        val prefix = config.prefixes.firstOrNull {
            val start = normalize(it)
            start.isNotEmpty() && value.startsWith(start)
        }
        if (prefix != null) return "Começa com $prefix"
        if (config.unverified && verificationFailed) return "Origem falsa"
        if (config.international && value.startsWith("+")) return "Do exterior"
        if (config.unknown) {
            val insisted = config.allowRepeat && lastAttempt != null && now - lastAttempt in 0..REPEAT_WINDOW_MS
            if (!insisted) return UNKNOWN
        }
        return null
    }

    const val UNKNOWN = "Fora dos contatos"
}
