package com.safereenzone.safereen_hub.keyboard

import android.content.Context
import android.content.SharedPreferences

/**
 * Preferências do teclado. Gravadas pelo app (processo principal) e lidas
 * pelo teclado (processo ":teclado") a cada campo aberto.
 */
object KeyboardPrefs {
    const val LANGUAGE = "language" // pt | en | es
    const val VIBRATE = "vibrate"
    const val VIBRATE_STRENGTH = "vibrateStrength" // light | medium | strong
    const val SOUND = "sound"
    const val AUTO_CAPS = "autoCaps"
    const val DOUBLE_SPACE = "doubleSpacePeriod"
    const val AUTO_CORRECT = "autoCorrect"
    const val SUGGESTIONS = "suggestions"
    const val NUMBER_HINTS = "numberHints"

    const val SYMBOL_HINTS = "symbolHints"
    const val KEY_PREVIEW = "keyPreview"
    const val CEDILLA_KEY = "cedillaKey"
    const val GIPHY_KEY = "giphyKey"
    const val CLIPBOARD = "clipboard"
    const val AUTO_PUNCTUATION = "autoPunctuation"

    val languages = listOf("pt", "en", "es")

    @Suppress("DEPRECATION")
    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences("safereen_keyboard", Context.MODE_MULTI_PROCESS)

    fun language(context: Context): String =
        prefs(context).getString(LANGUAGE, null)?.takeIf { it in languages } ?: "pt"

    fun all(context: Context): Map<String, Any> {
        val p = prefs(context)
        return mapOf(
            LANGUAGE to language(context),
            VIBRATE to p.getBoolean(VIBRATE, true),
            VIBRATE_STRENGTH to (p.getString(VIBRATE_STRENGTH, null) ?: "light"),
            SOUND to p.getBoolean(SOUND, true),
            AUTO_CAPS to p.getBoolean(AUTO_CAPS, true),
            DOUBLE_SPACE to p.getBoolean(DOUBLE_SPACE, true),
            AUTO_CORRECT to p.getBoolean(AUTO_CORRECT, true),
            SUGGESTIONS to p.getBoolean(SUGGESTIONS, true),
            NUMBER_HINTS to p.getBoolean(NUMBER_HINTS, true),
            SYMBOL_HINTS to p.getBoolean(SYMBOL_HINTS, true),
            KEY_PREVIEW to p.getBoolean(KEY_PREVIEW, true),
            CEDILLA_KEY to p.getBoolean(CEDILLA_KEY, false),
            CLIPBOARD to p.getBoolean(CLIPBOARD, true),
            AUTO_PUNCTUATION to p.getBoolean(AUTO_PUNCTUATION, true),
            GIPHY_KEY to (p.getString(GIPHY_KEY, null) ?: ""),
        )
    }

    fun save(context: Context, values: Map<*, *>) {
        prefs(context).edit().apply {
            for ((key, value) in values) {
                val k = key as? String ?: continue
                when (value) {
                    is Boolean -> putBoolean(k, value)
                    is String -> putString(k, value)
                }
            }
        }.commit()
    }
}
