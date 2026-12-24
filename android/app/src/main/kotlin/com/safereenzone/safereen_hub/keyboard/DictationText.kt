package com.safereenzone.safereen_hub.keyboard

/**
 * Arruma o texto do ditado: pontuação falada ("vírgula", "ponto final"),
 * espaços, maiúsculas e, quando o reconhecedor não pontua, uma pontuação
 * básica por regras. Sem Android, para poder ser testado.
 */
object DictationText {
    /** [eat]: quantos caracteres antes do cursor saem. */
    data class Result(val text: String, val eat: Int = 0, val autoPeriod: Boolean = false)

    private val commands = mapOf(
        "pt" to listOf(
            "ponto e vírgula" to ";",
            "ponto de interrogação" to "?",
            "ponto de exclamação" to "!",
            "ponto final" to ".",
            "dois pontos" to ":",
            "novo parágrafo" to "\n\n",
            "nova linha" to "\n",
            "quebra de linha" to "\n",
            "abre aspas" to "“",
            "abrir aspas" to "“",
            "fecha aspas" to "”",
            "fechar aspas" to "”",
            "abre parênteses" to "(",
            "abrir parênteses" to "(",
            "fecha parênteses" to ")",
            "fechar parênteses" to ")",
            "reticências" to "…",
            "interrogação" to "?",
            "exclamação" to "!",
            "vírgula" to ",",
        ),
        "en" to listOf(
            "question mark" to "?",
            "exclamation mark" to "!",
            "exclamation point" to "!",
            "new paragraph" to "\n\n",
            "new line" to "\n",
            "full stop" to ".",
            "open quotes" to "“",
            "close quotes" to "”",
            "open parenthesis" to "(",
            "close parenthesis" to ")",
            "semicolon" to ";",
            "comma" to ",",
            "period" to ".",
        ),
        "es" to listOf(
            "punto y coma" to ";",
            "punto y aparte" to ".\n",
            "punto y seguido" to ".",
            "punto final" to ".",
            "dos puntos" to ":",
            "signo de interrogación" to "?",
            "signo de exclamación" to "!",
            "nuevo párrafo" to "\n\n",
            "nueva línea" to "\n",
            "abrir comillas" to "“",
            "cerrar comillas" to "”",
            "abrir paréntesis" to "(",
            "cerrar paréntesis" to ")",
            "puntos suspensivos" to "…",
            "coma" to ",",
        ),
    )

    /** Antes destas palavras quase sempre vai vírgula. */
    private val commaBefore = mapOf(
        "pt" to listOf("mas", "porém", "contudo", "todavia", "entretanto"),
        "en" to listOf("but"),
        "es" to listOf("pero", "sino"),
    )

    /** Frase que começa assim é pergunta. */
    private val questionStart = mapOf(
        "pt" to listOf(
            "quem", "quando", "onde", "aonde", "qual", "quais", "quanto", "quanta", "quantos", "quantas",
            "por que", "o que", "que horas", "cadê", "será que", "você pode", "você quer", "você vai", "como é que",
        ),
        "en" to listOf(
            "who", "when", "where", "what", "which", "why", "how", "do you", "are you", "can you", "is it",
        ),
        "es" to listOf("quién", "cuándo", "dónde", "cuál", "cuáles", "cuánto", "por qué", "qué", "cómo"),
    )

    /** Depois de uma pausa, estas palavras continuam a frase anterior. */
    private val continues = mapOf(
        "pt" to setOf(
            "e", "ou", "que", "porque", "de", "do", "da", "dos", "das", "com", "para", "pra", "em", "no", "na",
            "nos", "nas", "mas", "porém",
        ),
        "en" to setOf("and", "or", "that", "because", "of", "with", "to", "in", "on", "at", "but"),
        "es" to setOf("y", "o", "que", "porque", "de", "del", "con", "para", "en", "pero"),
    )

    private const val CLOSING = ".,!?;:…)”\n"
    private const val OPENING = "(“\n"
    private const val SENTENCE_END = ".!?…\n"
    private const val MIN_WORDS_FOR_PERIOD = 3

    /**
     * [before]: o que há antes do cursor. [final]: a fala terminou (os
     * resultados parciais não ganham pontuação automática). [afterAutoPeriod]:
     * o ponto antes do cursor foi posto por nós na pausa anterior.
     */
    fun format(
        raw: String,
        language: String,
        before: String,
        caps: Boolean = true,
        final: Boolean = true,
        auto: Boolean = true,
        afterAutoPeriod: Boolean = false,
    ): Result {
        var text = raw.trim().replace(Regex("[ \\t]+"), " ")
        if (text.isEmpty()) return Result("")
        val punctuated = text.any { it in ".,!?;:…" }
        text = applyCommands(text, language)

        var eat = 0
        var context = before
        val first = text.trimStart()
        if (afterAutoPeriod && before.endsWith('.')) {
            val word = first.takeWhile { it.isLetter() }.lowercase()
            if (first.firstOrNull()?.let { it in ".,!?;:…" } == true) {
                // Disse a pontuação depois da pausa: ela substitui o ponto.
                eat = 1
            } else if (word in continues[language].orEmpty()) {
                eat = 1
                text = first.replaceFirstChar { it.lowercase() }
                if (word in commaBefore[language].orEmpty()) text = ", $text"
            }
            if (eat == 1) context = before.dropLast(1)
        }

        var period = false
        if (auto && final && !punctuated) {
            text = commas(text, language)
            val last = text.trimEnd(' ').lastOrNull()
            if (last != null && last !in CLOSING && last !in OPENING) {
                val sentence = text.substringAfterLast('\n').split('.', '!', '?', '…').last().trim()
                val asks = questionStart[language].orEmpty().any { start ->
                    sentence.lowercase().let { it == start || it.startsWith("$start ") }
                }
                val words = sentence.split(' ').count { word -> word.any { it.isLetterOrDigit() } }
                if (asks && words > 1) {
                    text += "?"
                } else if (words >= MIN_WORDS_FOR_PERIOD) {
                    text += "."
                    period = true
                }
            }
        }

        text = spaces(text)
        if (caps) text = capitals(text, context)
        val glue = context.isNotEmpty() && !context.last().isWhitespace() && context.last() !in OPENING &&
            text.first() !in CLOSING
        return Result(if (glue) " $text" else text, eat, period)
    }

    private fun wordRegex(phrase: String) =
        Regex("(?<![\\p{L}\\p{N}])${Regex.escape(phrase)}(?![\\p{L}\\p{N}])", RegexOption.IGNORE_CASE)

    private val compiled = commands.mapValues { (_, list) -> list.map { (said, mark) -> wordRegex(said) to mark } }

    private fun applyCommands(text: String, language: String): String {
        var out = text
        for ((pattern, mark) in compiled[language].orEmpty()) {
            out = pattern.replace(out) { Regex.escapeReplacement(mark).replace("\\", "") }
        }
        // "vírgula," quando o reconhecedor também pontuou.
        return out.replace(Regex("([.,!?;:…])(?:\\s*[.,])+"), "$1")
    }

    private fun commas(text: String, language: String): String {
        var out = text
        for (word in commaBefore[language].orEmpty()) {
            out = Regex("(?<=[\\p{L}\\p{N}]) (?=${Regex.escape(word)} )", RegexOption.IGNORE_CASE).replace(out, ", ")
        }
        return out
    }

    private fun spaces(text: String): String = text
        .replace(Regex(" +([.,!?;:…)”])"), "$1")
        .replace(Regex("([(“]) +"), "$1")
        .replace(Regex(" *\n *"), "\n")
        .replace(Regex("([,;:!?…)”])(?=[\\p{L}“(])"), "$1 ")
        .replace(Regex("(?<=\\p{L})\\.(?=\\p{Lu})"), ". ")
        .trim(' ')

    /** Maiúscula no começo e depois de ponto, interrogação ou linha nova. */
    private fun capitals(text: String, before: String): String {
        val previous = before.trimEnd(' ', '“', '(').lastOrNull()
        var start = previous == null || previous in SENTENCE_END
        val out = StringBuilder(text.length)
        for ((index, char) in text.withIndex()) {
            when {
                char.isLetterOrDigit() -> {
                    out.append(if (start) char.uppercaseChar() else char)
                    start = false
                }
                char == '\n' || char in "!?…" -> {
                    out.append(char)
                    start = true
                }
                // "3.5" e "site.com" não começam frase.
                char == '.' -> {
                    out.append(char)
                    start = text.getOrNull(index + 1)?.isLetterOrDigit() != true
                }
                else -> out.append(char)
            }
        }
        return out.toString()
    }
}
