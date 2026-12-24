package com.safereenzone.safereen_hub.keyboard

import android.Manifest
import android.app.KeyguardManager
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.os.Build
import android.text.InputType
import android.text.TextUtils
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.view.inputmethod.InputMethodSubtype
import android.widget.Toast
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.inputmethod.EditorInfoCompat
import androidx.core.view.inputmethod.InputConnectionCompat
import androidx.core.view.inputmethod.InputContentInfoCompat
import com.safereenzone.safereen_hub.launcher.BankMode
import com.safereenzone.safereen_hub.launcher.NavGestures
import java.util.concurrent.Executors

/**
 * Teclado Safereen: um método de entrada nativo e leve (roda no processo
 * ":teclado", sem Flutter). Layout ABNT/QWERTY com acentos ao segurar,
 * shift e caps, símbolos, teclado numérico e cursor deslizando no espaço.
 */
class SafereenKeyboard : InputMethodService(), KeyboardView.Listener, KeyboardRoot.Listener,
    Dictation.Listener {
    private var view: KeyboardView? = null
    private var root: KeyboardRoot? = null
    private var shift = Shift.OFF
    private var lastSpaceAt = 0L
    private var enterAction = EditorInfo.IME_ACTION_NONE
    private var autoCaps = true
    private var autoCapsPref = true
    private var doubleSpace = true
    private var vibrate = true
    private var strength = "light"
    private var sound = false
    private var language = "pt"

    // Corretor
    private var autoCorrectPref = true
    private var suggestionsPref = true
    private var clipboardPref = true
    private var autoPunctuationPref = true
    private var passwordField = false
    private val clipListener = ClipboardManager.OnPrimaryClipChangedListener { captureClip() }
    private var fieldSuggests = false
    private var fieldCorrects = false
    private var fieldLearns = false
    private val spellerThread by lazy { Executors.newSingleThreadExecutor() }
    private var spellRequest = 0

    /** Última correção automática, para o apagar trazer de volta o digitado. */
    private class Undo(val typed: String, val fixed: String, val after: String)

    private var undo: Undo? = null

    /** Palavra que a pessoa trouxe de volta: não corrige de novo. */
    private var rejected: String? = null

    /** O espaço antes do cursor veio de uma sugestão tocada. */
    private var autoSpace = false

    private val vibrator: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }
    private val audio by lazy { getSystemService(Context.AUDIO_SERVICE) as AudioManager }

    override fun onCreate() {
        super.onCreate()
        clipboardPref = KeyboardPrefs.all(this)[KeyboardPrefs.CLIPBOARD] as Boolean
        getSystemService(ClipboardManager::class.java)?.addPrimaryClipChangedListener(clipListener)
        // Deixa os três idiomas ativos, para o corretor e o seletor do sistema.
        runCatching {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            val info = imm.inputMethodList.firstOrNull { it.packageName == packageName } ?: return@runCatching
            val codes = IntArray(info.subtypeCount) { info.getSubtypeAt(it).hashCode() }
            imm.setExplicitlyEnabledInputMethodSubtypes(info.id, codes)
        }
    }

    private fun loadPrefs() {
        val all = KeyboardPrefs.all(this)
        language = all[KeyboardPrefs.LANGUAGE] as String
        vibrate = all[KeyboardPrefs.VIBRATE] as Boolean
        strength = all[KeyboardPrefs.VIBRATE_STRENGTH] as String
        sound = all[KeyboardPrefs.SOUND] as Boolean
        autoCapsPref = all[KeyboardPrefs.AUTO_CAPS] as Boolean
        doubleSpace = all[KeyboardPrefs.DOUBLE_SPACE] as Boolean
        autoCorrectPref = all[KeyboardPrefs.AUTO_CORRECT] as Boolean
        suggestionsPref = all[KeyboardPrefs.SUGGESTIONS] as Boolean
        clipboardPref = all[KeyboardPrefs.CLIPBOARD] as Boolean
        autoPunctuationPref = all[KeyboardPrefs.AUTO_PUNCTUATION] as Boolean
        view?.numberHints = all[KeyboardPrefs.NUMBER_HINTS] as Boolean
        view?.symbolHints = all[KeyboardPrefs.SYMBOL_HINTS] as Boolean
        view?.keyPreview = all[KeyboardPrefs.KEY_PREVIEW] as Boolean
        view?.cedillaKey = all[KeyboardPrefs.CEDILLA_KEY] as Boolean
        view?.language = language
        root?.language = language
        syncSubtype()
    }

    private fun tagOf(subtype: InputMethodSubtype?): String {
        if (subtype == null) return ""
        val tag = subtype.languageTag.ifEmpty {
            @Suppress("DEPRECATION")
            subtype.locale
        }
        return tag.take(2).lowercase()
    }

    /** Mantém o idioma do sistema (corretor ortográfico) igual ao escolhido. */
    private fun syncSubtype() {
        runCatching {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            if (tagOf(imm.currentInputMethodSubtype) == language) return@runCatching
            val info = imm.inputMethodList.firstOrNull { it.packageName == packageName } ?: return@runCatching
            val target = (0 until info.subtypeCount).map { info.getSubtypeAt(it) }
                .firstOrNull { tagOf(it) == language } ?: return@runCatching
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) switchInputMethod(info.id, target)
        }
    }

    override fun onCurrentInputMethodSubtypeChanged(newSubtype: InputMethodSubtype?) {
        super.onCurrentInputMethodSubtypeChanged(newSubtype)
        // Trocou o idioma pelo seletor do sistema: o app passa a mostrar o mesmo.
        val tag = tagOf(newSubtype)
        if (tag in KeyboardPrefs.languages && tag != language) {
            language = tag
            KeyboardPrefs.save(this, mapOf(KeyboardPrefs.LANGUAGE to tag))
            view?.language = tag
            root?.language = tag
            prepareSpeller()
        }
    }

    enum class Shift { OFF, ONCE, LOCK }

    override fun onCreateInputView(): View {
        val keys = KeyboardView(this, this)
        view = keys
        return KeyboardRoot(this, keys, this).also { root = it }
    }

    /**
     * Tira a faixa do sistema embaixo do teclado (seta de fechar e globo): o
     * teclado já tem o próprio botão de fechar, e segurar o espaço troca de
     * teclado. Onde o Android não deixa tirar, ela fica na cor do teclado.
     */
    private fun styleSystemStrip() {
        val w = window.window ?: return
        val keys = view ?: return
        w.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        @Suppress("DEPRECATION")
        w.navigationBarColor = keys.background
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) w.isNavigationBarContrastEnforced = false
        WindowCompat.getInsetsController(w, w.decorView).isAppearanceLightNavigationBars = !keys.dark
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            w.insetsController?.hide(WindowInsets.Type.captionBar())
        }
    }

    override fun onWindowShown() {
        super.onWindowShown()
        styleSystemStrip()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        cancelDictation()
        spellRequest++
        undo = null
        autoSpace = false
        view?.showSuggestions(emptyList(), -1)
        root?.showKeys()
    }

    override fun onEvaluateFullscreenMode(): Boolean = false

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        cancelDictation()
        loadPrefs()
        root?.showKeys()
        // Os gestos do Safereen usam a borda de baixo: as teclas ficam acima dela.
        root?.extraBottom = if (NavGestures.isOn(this) && !BankMode.isOn(this)) NavGestures.bottomHeight() else 0
        styleSystemStrip()
        val klass = info.inputType and InputType.TYPE_MASK_CLASS
        val variation = info.inputType and InputType.TYPE_MASK_VARIATION
        val numeric = klass == InputType.TYPE_CLASS_NUMBER || klass == InputType.TYPE_CLASS_PHONE ||
            klass == InputType.TYPE_CLASS_DATETIME
        val noCaps = klass != InputType.TYPE_CLASS_TEXT ||
            variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS ||
            variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS ||
            variation == InputType.TYPE_TEXT_VARIATION_URI ||
            variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
            variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
            variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
        passwordField = (klass == InputType.TYPE_CLASS_TEXT && variation in setOf(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
        )) || (klass == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD)
        // O teclado pode ter sido aberto depois da cópia.
        captureClip()
        autoCaps = !noCaps && autoCapsPref
        enterAction = if (info.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0) {
            EditorInfo.IME_ACTION_NONE
        } else {
            info.imeOptions and EditorInfo.IME_MASK_ACTION
        }
        val multiLine = info.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        view?.apply {
            page = if (numeric) Page.NUMBERS else Page.LETTERS
            enterIcon = enterIcon(if (multiLine) EditorInfo.IME_ACTION_NONE else enterAction)
            emailKeys = variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS ||
                variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS
        }
        shift = Shift.OFF
        updateAutoShift()

        // Senha, e-mail, endereço e campos que pedem para não sugerir ficam de fora.
        fieldSuggests = !noCaps && variation != InputType.TYPE_TEXT_VARIATION_FILTER &&
            info.inputType and InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS == 0
        // Trocar sozinho: só em texto corrido ou onde o app pede correção.
        fieldCorrects = fieldSuggests &&
            info.inputType and (InputType.TYPE_TEXT_FLAG_AUTO_CORRECT or InputType.TYPE_TEXT_FLAG_MULTI_LINE) != 0
        fieldLearns = fieldSuggests && info.imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING == 0
        undo = null
        rejected = null
        autoSpace = false
        if (fieldSuggests) prepareSpeller()
        updateSuggestions()
    }

    /** Lê o dicionário do idioma fora da thread da tela. */
    private fun prepareSpeller() {
        val wanted = language
        spellerThread.execute {
            PersonalWords.load(this)
            runCatching { SpellerStore.load(this, wanted) }
            mainHandler.post { updateSuggestions() }
        }
    }

    private val speller get() = SpellerStore.ready(language)

    private class Typing(val word: String, val firstWord: Boolean)

    /** A palavra logo antes do cursor, quando faz sentido corrigi-la. */
    private fun typing(): Typing? {
        val ic = currentInputConnection ?: return null
        val before = ic.getTextBeforeCursor(80, 0)?.toString().orEmpty()
        var start = before.length
        while (start > 0 && (before[start - 1].isLetter() || before[start - 1] == '\'' || before[start - 1] == '’')) start--
        while (start < before.length && !before[start].isLetter()) start++
        if (start == before.length || before.length - start > Speller.MAX_LENGTH) return null
        // Parte de um @nome, link, número ou palavra com hífen: não mexe.
        val previous = before.getOrNull(start - 1)
        if (previous != null && (previous.isDigit() || previous in "@#/\\._-:&=+%$~")) return null
        // Cursor no meio de uma palavra.
        if (ic.getTextAfterCursor(1, 0)?.firstOrNull()?.isLetter() == true) return null
        val sentence = before.substring(0, start).trimEnd(' ', '"', '“', '(', '¿', '¡').lastOrNull()
        return Typing(before.substring(start), sentence == null || sentence in ".!?…\n")
    }

    private fun updateSuggestions() {
        val request = ++spellRequest
        val keys = view ?: return
        val now = speller
        if (now == null || !fieldSuggests || !suggestionsPref || searchingGif) {
            keys.showSuggestions(emptyList(), -1)
            return
        }
        val typing = typing()
        if (typing == null) {
            keys.showSuggestions(emptyList(), -1)
            return
        }
        spellerThread.execute {
            // Já veio outra letra: esta conta não serve mais.
            if (request != spellRequest) return@execute
            val result = now.check(typing.word, typing.firstWord, PersonalWords.all)
            mainHandler.post { if (request == spellRequest) show(result) }
        }
    }

    private fun show(result: Speller.Result) {
        val corrects = fieldCorrects && autoCorrectPref && result.correction != null && result.typed != rejected
        // Palavra desconhecida aparece primeiro: tocar nela ensina o teclado.
        val words = if (result.known) result.suggestions else (listOf(result.typed) + result.suggestions).take(3)
        view?.showSuggestions(words, if (corrects) 1 else -1)
    }

    /** Troca a palavra antes do cursor pela correção e escreve [after]. */
    private fun autoCorrect(after: String): Boolean {
        val now = speller ?: return false
        if (!fieldCorrects || !autoCorrectPref) return false
        val typing = typing() ?: return false
        if (typing.word == rejected) {
            // Trouxe de volta e seguiu em frente: é assim mesmo que se escreve.
            if (fieldLearns) PersonalWords.add(this, typing.word)
            return false
        }
        val fixed = now.check(typing.word, typing.firstWord, PersonalWords.all).correction ?: return false
        replaceWord(typing.word, fixed + after)
        undo = Undo(typing.word, fixed, after)
        return true
    }

    private fun replaceWord(word: String, text: String) {
        val ic = currentInputConnection ?: return
        ic.beginBatchEdit()
        ic.deleteSurroundingText(word.length, 0)
        ic.commitText(text, 1)
        ic.endBatchEdit()
    }

    override fun onSuggestion(word: String) {
        val typing = typing() ?: return
        if (word == typing.word && fieldLearns && speller?.isKnown(word) == false) PersonalWords.add(this, word)
        replaceWord(typing.word, "$word ")
        undo = null
        autoSpace = true
        lastSpaceAt = 0
        updateAutoShift()
        updateSuggestions()
    }

    override fun onDestroy() {
        cancelDictation()
        getSystemService(ClipboardManager::class.java)?.removePrimaryClipChangedListener(clipListener)
        spellerThread.shutdown()
        super.onDestroy()
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        SpellerStore.trim(language)
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        if (shift != Shift.LOCK) updateAutoShift()
        updateSuggestions()
    }

    private val searchingGif get() = root?.mode == KeyboardRoot.Mode.GIF_SEARCH

    private fun updateAutoShift() {
        if (shift == Shift.LOCK) return
        if (searchingGif) {
            shift = Shift.OFF
            view?.shift = shift
            return
        }
        val ic = currentInputConnection
        val info = currentInputEditorInfo
        val caps = autoCaps && ic != null && info != null &&
            ic.getCursorCapsMode(info.inputType) != 0
        shift = if (caps) Shift.ONCE else Shift.OFF
        view?.shift = shift
    }

    private fun enterIcon(action: Int): KeyIcon = when (action) {
        EditorInfo.IME_ACTION_GO, EditorInfo.IME_ACTION_NEXT -> KeyIcon.FORWARD
        EditorInfo.IME_ACTION_SEARCH -> KeyIcon.SEARCH
        EditorInfo.IME_ACTION_SEND -> KeyIcon.SEND
        EditorInfo.IME_ACTION_DONE -> KeyIcon.DONE
        EditorInfo.IME_ACTION_PREVIOUS -> KeyIcon.BACK
        else -> KeyIcon.RETURN
    }

    // KeyboardView.Listener

    override fun onText(text: String) {
        if (searchingGif) {
            root?.typeQuery(text.lowercase())
            return
        }
        val ic = currentInputConnection ?: return
        val out = if (shift != Shift.OFF && text.length == 1) text.uppercase() else text
        undo = null
        val hadAutoSpace = autoSpace
        autoSpace = false
        val punctuation = text.length == 1 && text[0] in ".,!?;:)…"
        if (punctuation && hadAutoSpace && ic.getTextBeforeCursor(1, 0)?.toString() == " ") {
            // "casa " + "," vira "casa,".
            ic.deleteSurroundingText(1, 0)
        }
        // Espaço duplo vira ". " (como no Gboard).
        if (text == " ") {
            val now = System.currentTimeMillis()
            val before = ic.getTextBeforeCursor(2, 0)?.toString().orEmpty()
            if (doubleSpace && now - lastSpaceAt < 450 && before.length == 2 && before[1] == ' ' &&
                before[0].isLetterOrDigit()
            ) {
                ic.deleteSurroundingText(1, 0)
                ic.commitText(". ", 1)
                lastSpaceAt = 0
                return
            }
            lastSpaceAt = now
        } else {
            lastSpaceAt = 0
        }
        val corrected = (text == " " || punctuation) && autoCorrect(out)
        if (!corrected) ic.commitText(out, 1)
        if (shift == Shift.ONCE) {
            shift = Shift.OFF
            view?.shift = shift
        }
        updateAutoShift()
    }

    override fun onDelete() {
        if (searchingGif) {
            root?.deleteQuery(word = false)
            return
        }
        val ic = currentInputConnection ?: return
        autoSpace = false
        val last = undo
        undo = null
        if (last != null) {
            // Apagar logo depois da correção traz de volta o que foi digitado.
            val written = last.fixed + last.after
            if (ic.getTextBeforeCursor(written.length, 0)?.toString() == written) {
                rejected = last.typed
                replaceWord(written, last.typed)
                lastSpaceAt = 0
                return
            }
        }
        val selected = ic.getSelectedText(0)
        if (!TextUtils.isEmpty(selected)) {
            ic.commitText("", 1)
        } else {
            sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
        }
        lastSpaceAt = 0
    }

    override fun onDeleteWord() {
        if (searchingGif) {
            root?.deleteQuery(word = true)
            return
        }
        val ic = currentInputConnection ?: return
        val before = ic.getTextBeforeCursor(64, 0)?.toString().orEmpty()
        if (before.isEmpty()) return
        var i = before.length
        while (i > 0 && before[i - 1].isWhitespace()) i--
        while (i > 0 && !before[i - 1].isWhitespace()) i--
        ic.deleteSurroundingText(before.length - i, 0)
    }

    override fun onEnter() {
        if (searchingGif) {
            root?.submitQuery()
            return
        }
        val ic = currentInputConnection ?: return
        val multiLine = (currentInputEditorInfo?.inputType ?: 0) and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        if (!multiLine && enterAction != EditorInfo.IME_ACTION_NONE &&
            enterAction != EditorInfo.IME_ACTION_UNSPECIFIED
        ) {
            ic.performEditorAction(enterAction)
        } else {
            sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER)
        }
    }

    /** 1º toque: uma maiúscula. 2º toque: Caps Lock fixo. 3º toque: desliga. */
    override fun onShift() {
        shift = when (shift) {
            Shift.OFF -> Shift.ONCE
            Shift.ONCE -> Shift.LOCK
            Shift.LOCK -> Shift.OFF
        }
        view?.shift = shift
    }

    override fun onMoveCursor(steps: Int) {
        if (searchingGif) return
        val code = if (steps < 0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT
        repeat(kotlin.math.abs(steps)) { sendDownUpKeyEvents(code) }
    }

    override fun onKeyFeedback(kind: KeyFeedback) {
        if (vibrate) {
            val v = vibrator
            if (v != null && v.hasVibrator()) {
                val (ms, amp) = when (strength) {
                    "strong" -> 32L to 255
                    "medium" -> 18L to 150
                    else -> 9L to 70
                }
                runCatching {
                    v.vibrate(
                        VibrationEffect.createOneShot(
                            ms,
                            if (v.hasAmplitudeControl()) amp else VibrationEffect.DEFAULT_AMPLITUDE,
                        ),
                    )
                }
            }
        }
        if (sound) {
            val effect = when (kind) {
                KeyFeedback.DELETE -> AudioManager.FX_KEYPRESS_DELETE
                KeyFeedback.SPACE -> AudioManager.FX_KEYPRESS_SPACEBAR
                KeyFeedback.ENTER -> AudioManager.FX_KEYPRESS_RETURN
                KeyFeedback.KEY -> AudioManager.FX_KEYPRESS_STANDARD
            }
            audio.playSoundEffect(effect, -1f)
        }
    }

    override fun onSettings() {
        requestHideSelf(0)
        startActivity(
            Intent(this, KeyboardSettingsActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        )
    }

    override fun onSettingsTap() {
        Toast.makeText(this, "Segure para abrir as configurações do teclado", Toast.LENGTH_SHORT).show()
    }

    override fun onEmoji() {
        root?.showEmoji()
    }

    override fun onGif() {
        root?.showGif()
    }

    /** Com o histórico desligado (ou a tela bloqueada), só cola o último. */
    override fun onPaste() {
        val locked = getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true
        if (clipboardPref && !locked) {
            captureClip()
            root?.showClipboard()
        } else {
            currentInputConnection?.performContextMenuAction(android.R.id.paste)
        }
    }

    override fun onClipPicked(text: String) {
        currentInputConnection?.commitText(text, 1)
        root?.showKeys()
    }

    private fun captureClip() {
        // Copiado dentro de um campo de senha não entra no histórico.
        if (clipboardPref && !passwordField) runCatching { ClipHistory.capture(this) }
    }

    // Ditado

    private var dictation: Dictation? = null
    private var dictationBefore = ""
    private var autoPeriod = false

    override fun onMic() {
        if (passwordField) return toast("O ditado não funciona em campos de senha")
        if (!Dictation.isAvailable(this)) return toast("Este celular não tem reconhecimento de voz")
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            startActivity(
                Intent(this, MicPermissionActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            return
        }
        autoPeriod = false
        beginUtterance()
        root?.showVoice()
        (dictation ?: Dictation(this, this).also { dictation = it }).start(language)
    }

    override fun onStopDictation() {
        dictation?.stop()
    }

    private fun toast(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    private fun beginUtterance() {
        dictationBefore = currentInputConnection?.getTextBeforeCursor(80, 0)?.toString().orEmpty()
    }

    private fun formatSpeech(text: String, final: Boolean) = DictationText.format(
        text,
        language,
        dictationBefore,
        caps = autoCaps,
        final = final,
        auto = autoPunctuationPref && fieldSuggests,
        afterAutoPeriod = autoPeriod,
    )

    override fun onSpeechPartial(text: String) {
        currentInputConnection?.setComposingText(formatSpeech(text, final = false).text, 1)
    }

    override fun onSpeechFinal(text: String) {
        val ic = currentInputConnection ?: return
        val result = formatSpeech(text, final = true)
        ic.beginBatchEdit()
        ic.setComposingText("", 1)
        if (result.eat > 0) ic.deleteSurroundingText(result.eat, 0)
        ic.commitText(result.text, 1)
        ic.endBatchEdit()
        autoPeriod = result.autoPeriod
        // A próxima fala continua daqui, mesmo que o app demore a atualizar.
        dictationBefore = (dictationBefore.dropLast(result.eat) + result.text).takeLast(80)
    }

    override fun onSpeechLevel(level: Float) {
        root?.voiceLevel(level)
    }

    override fun onSpeechEnd(error: String?) {
        currentInputConnection?.finishComposingText()
        if (root?.mode == KeyboardRoot.Mode.VOICE) root?.showKeys()
        updateAutoShift()
        updateSuggestions()
        if (error != null) toast(error)
    }

    private fun cancelDictation() {
        if (dictation?.active != true) return
        dictation?.cancel()
        currentInputConnection?.finishComposingText()
    }

    // KeyboardRoot.Listener

    override fun onEmojiPicked(emoji: String) {
        onKeyFeedback(KeyFeedback.KEY)
        currentInputConnection?.commitText(emoji, 1)
    }

    override fun onPanelDelete() = onDelete()

    override fun onGifKeyMissing() = onSettings()

    /** Envia o GIF ao app aberto; onde ele não aceita imagem, cola o link. */
    override fun onGifPicked(gif: Gif) {
        val info = currentInputEditorInfo ?: return
        val field = info.fieldId to info.packageName
        val accepts = EditorInfoCompat.getContentMimeTypes(info)
            .any { ClipDescription.compareMimeTypes("image/gif", it) }
        if (!accepts) {
            currentInputConnection?.commitText("https://giphy.com/gifs/${gif.id}", 1)
            Toast.makeText(this, "Este campo não aceita GIF: colei o link", Toast.LENGTH_SHORT).show()
            return
        }
        KeyboardRoot.executor.execute {
            val uri = runCatching {
                val file = Giphy.file(this, gif.full)
                FileProvider.getUriForFile(this, "$packageName.keyboard.media", file)
            }.getOrNull()
            mainHandler.post {
                val now = currentInputEditorInfo
                val ic = currentInputConnection
                // Só envia se o campo ainda for o mesmo de quando o GIF foi tocado.
                if (now == null || ic == null || field != (now.fieldId to now.packageName)) return@post
                val sent = uri != null && InputConnectionCompat.commitContent(
                    ic,
                    now,
                    InputContentInfoCompat(uri, ClipDescription(gif.title, arrayOf("image/gif")), null),
                    InputConnectionCompat.INPUT_CONTENT_GRANT_READ_URI_PERMISSION,
                    null,
                )
                if (!sent) Toast.makeText(this, "Não deu para enviar o GIF", Toast.LENGTH_SHORT).show()
            }
            runCatching { Giphy.trimCache(this) }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onPickKeyboard() {
        (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
    }

    override fun onHide() {
        requestHideSelf(0)
    }

    companion object {
        fun id(context: Context) =
            "${context.packageName}/${SafereenKeyboard::class.java.name}"

        fun isEnabled(context: Context): Boolean {
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            return imm.enabledInputMethodList.any { it.packageName == context.packageName }
        }

        fun isSelected(context: Context): Boolean {
            val current = android.provider.Settings.Secure.getString(
                context.contentResolver,
                android.provider.Settings.Secure.DEFAULT_INPUT_METHOD,
            ).orEmpty()
            return current.startsWith(context.packageName + "/")
        }

        @Suppress("unused")
        val supportsHaptics = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
    }
}
