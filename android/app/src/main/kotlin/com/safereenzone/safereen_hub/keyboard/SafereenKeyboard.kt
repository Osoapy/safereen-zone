package com.safereenzone.safereen_hub.keyboard

import android.content.Context
import android.content.Intent
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.os.Build
import android.text.InputType
import android.text.TextUtils
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.view.inputmethod.InputMethodSubtype

/**
 * Teclado Safereen: um método de entrada nativo e leve (roda no processo
 * ":teclado", sem Flutter). Layout ABNT/QWERTY com acentos ao segurar,
 * shift e caps, símbolos, teclado numérico e cursor deslizando no espaço.
 */
class SafereenKeyboard : InputMethodService(), KeyboardView.Listener {
    private var view: KeyboardView? = null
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
        view?.numberHints = all[KeyboardPrefs.NUMBER_HINTS] as Boolean
        view?.language = language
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
        }
    }

    enum class Shift { OFF, ONCE, LOCK }

    override fun onCreateInputView(): View =
        KeyboardView(this, this).also {
            view = it
            // A faixa do sistema embaixo (fechar e trocar teclado) com a cor do teclado.
            @Suppress("DEPRECATION")
            window.window?.navigationBarColor = it.background
        }

    override fun onEvaluateFullscreenMode(): Boolean = false

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        loadPrefs()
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
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        if (shift != Shift.LOCK) updateAutoShift()
    }

    private fun updateAutoShift() {
        if (shift == Shift.LOCK) return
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
        val ic = currentInputConnection ?: return
        val out = if (shift != Shift.OFF && text.length == 1) text.uppercase() else text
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
        ic.commitText(out, 1)
        if (shift == Shift.ONCE) {
            shift = Shift.OFF
            view?.shift = shift
        }
        updateAutoShift()
    }

    override fun onDelete() {
        val ic = currentInputConnection ?: return
        val selected = ic.getSelectedText(0)
        if (!TextUtils.isEmpty(selected)) {
            ic.commitText("", 1)
        } else {
            sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
        }
        lastSpaceAt = 0
    }

    override fun onDeleteWord() {
        val ic = currentInputConnection ?: return
        val before = ic.getTextBeforeCursor(64, 0)?.toString().orEmpty()
        if (before.isEmpty()) return
        var i = before.length
        while (i > 0 && before[i - 1].isWhitespace()) i--
        while (i > 0 && !before[i - 1].isWhitespace()) i--
        ic.deleteSurroundingText(before.length - i, 0)
    }

    override fun onEnter() {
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
