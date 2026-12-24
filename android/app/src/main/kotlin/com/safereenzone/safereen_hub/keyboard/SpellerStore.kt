package com.safereenzone.safereen_hub.keyboard

import android.content.Context
import java.util.concurrent.ConcurrentHashMap

/** Dicionários do corretor, lidos uma vez por processo (fora da thread da tela). */
object SpellerStore {
    private val loaded = ConcurrentHashMap<String, Speller>()

    /** O corretor do idioma, se já foi carregado. Não espera. */
    fun ready(language: String): Speller? = loaded[language]

    @Synchronized
    fun load(context: Context, language: String): Speller =
        loaded.getOrPut(language) {
            // Palavras em inglês no meio do texto (feedback, meeting) não são erro.
            val foreign = if (language == "en") {
                emptySet()
            } else {
                read(context, "en").take(12000).filterTo(HashSet()) { it.length >= 5 }
            }
            Speller(language, read(context, language), foreign)
        }

    /** Falta memória: fica só o idioma em uso. */
    fun trim(language: String) {
        loaded.keys.retainAll { it == language }
    }

    private fun read(context: Context, language: String): List<String> =
        context.assets.open("keyboard/$language.txt").bufferedReader().useLines { lines ->
            lines.filter { it.isNotEmpty() }.toList()
        }
}

/**
 * Palavras que a pessoa ensinou ao teclado (tocando na palavra digitada ou
 * desfazendo a correção). Ficam só no celular.
 */
object PersonalWords {
    private const val WORDS = "words"
    private const val MOST = 2000

    @Volatile
    var all: Set<String> = emptySet()
        private set

    @Suppress("DEPRECATION")
    private fun prefs(context: Context) =
        context.getSharedPreferences("safereen_keyboard_words", Context.MODE_MULTI_PROCESS)

    fun load(context: Context) {
        all = prefs(context).getStringSet(WORDS, null).orEmpty().toSet()
    }

    fun add(context: Context, word: String) {
        val lower = word.lowercase()
        if (lower.length !in 2..Speller.MAX_LENGTH || lower in all || all.size >= MOST) return
        all = all + lower
        prefs(context).edit().putStringSet(WORDS, all).apply()
    }

    fun clear(context: Context) {
        all = emptySet()
        prefs(context).edit().remove(WORDS).commit()
    }
}
