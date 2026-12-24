package com.safereenzone.safereen_hub.keyboard

import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.provider.Settings
import android.service.textservice.SpellCheckerService
import android.view.textservice.SuggestionsInfo
import android.view.textservice.TextInfo
import android.view.textservice.TextServicesManager

/**
 * Corretor ortográfico do sistema: é ele que desenha o sublinhado vermelho nos
 * apps. Usa o mesmo dicionário do teclado, então as gírias não ficam marcadas.
 */
class SafereenSpellChecker : SpellCheckerService() {
    override fun createSession(): Session = WordSession(this)

    private class WordSession(private val context: Context) : Session() {
        /**
         * O Android manda o idioma do celular; com o teclado do Safereen em uso,
         * vale o idioma escolhido nele.
         */
        private val language: String
            get() = locale.orEmpty().take(2).lowercase()
                .takeIf { it in KeyboardPrefs.languages && !SafereenKeyboard.isSelected(context) }
                ?: KeyboardPrefs.language(context)

        override fun onCreate() = PersonalWords.load(context)

        override fun onGetSuggestions(info: TextInfo, limit: Int): SuggestionsInfo {
            val word = info.text.orEmpty().trim()
            val fine = SuggestionsInfo(SuggestionsInfo.RESULT_ATTR_IN_THE_DICTIONARY, emptyArray())
            if (word.length < 2 || !word.all { it.isLetter() || it == '\'' || it == '’' }) return fine
            val result = SpellerStore.load(context, language).check(word, firstWord = false, PersonalWords.all)
            // Sem uma correção provável, é nome ou palavra rara: não marca.
            if (result.known || result.correction == null) return fine
            return SuggestionsInfo(
                SuggestionsInfo.RESULT_ATTR_LOOKS_LIKE_TYPO or SuggestionsInfo.RESULT_ATTR_HAS_RECOMMENDED_SUGGESTIONS,
                result.suggestions.take(limit.coerceAtLeast(1)).toTypedArray(),
            )
        }
    }

    companion object {
        fun isSelected(context: Context): Boolean = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(TextServicesManager::class.java)
            runCatching { manager.isSpellCheckerEnabled && manager.currentSpellCheckerInfo?.packageName == context.packageName }
                .getOrDefault(false)
        } else {
            runCatching {
                Settings.Secure.getString(context.contentResolver, "selected_spell_checker").orEmpty()
                    .startsWith(context.packageName + "/")
            }.getOrDefault(false)
        }

        /** Escolhe este corretor sozinho; só dá com WRITE_SECURE_SETTINGS. */
        fun select(context: Context): Boolean = runCatching {
            val id = ComponentName(context, SafereenSpellChecker::class.java).flattenToShortString()
            val resolver = context.contentResolver
            Settings.Secure.putString(resolver, "selected_spell_checker", id) &&
                Settings.Secure.putInt(resolver, "selected_spell_checker_subtype", 0) &&
                Settings.Secure.putInt(resolver, "spell_checker_enabled", 1)
        }.getOrDefault(false)
    }
}
