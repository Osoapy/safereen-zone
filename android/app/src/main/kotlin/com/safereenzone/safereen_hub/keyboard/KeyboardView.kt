package com.safereenzone.safereen_hub.keyboard

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import androidx.core.graphics.PathParser
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

enum class Page { LETTERS, SYMBOLS, MORE, NUMBERS }

enum class KeyFeedback { KEY, DELETE, SPACE, ENTER }

/** Ícones vetoriais (Material Icons, grade 24x24) das teclas especiais. */
enum class KeyIcon(data: String) {
    SHIFT("M12,3L2.5,13H8V21H16V13H21.5ZM12,5.9L17,11H14V19H10V11H7Z"),
    SHIFT_ON("M12,3L2.5,13H8V21H16V13H21.5Z"),
    CAPS_LOCK("M12,3L2.5,12.5H8V17H16V12.5H21.5ZM8,18.5H16V21H8Z"),
    BACKSPACE("M22,3H7c-0.69,0 -1.23,0.35 -1.59,0.88L0,12l5.41,8.11c0.36,0.53 0.9,0.89 1.59,0.89h15c1.1,0 2,-0.9 2,-2V5c0,-1.1 -0.9,-2 -2,-2zM22,19H7.07L2.4,12l4.66,-7H22v14zM10.41,17L14,13.41 17.59,17 19,15.59 15.41,12 19,8.41 17.59,7 14,10.59 10.41,7 9,8.41 12.59,12 9,15.59z"),
    RETURN("M19,7v4H5.83l3.58,-3.59L8,6l-6,6 6,6 1.41,-1.41L5.83,13H21V7z"),
    SEARCH("M15.5,14h-0.79l-0.28,-0.27C15.41,12.59 16,11.11 16,9.5 16,5.91 13.09,3 9.5,3S3,5.91 3,9.5 5.91,16 9.5,16c1.61,0 3.09,-0.59 4.23,-1.57l0.27,0.28v0.79l5,4.99L20.49,19l-4.99,-5zM9.5,14C7.01,14 5,11.99 5,9.5S7.01,5 9.5,5 14,7.01 14,9.5 11.99,14 9.5,14z"),
    SEND("M2.01,21L23,12 2.01,3 2,10l15,2 -15,2z"),
    FORWARD("M12,4l-1.41,1.41L16.17,11H4v2h12.17l-5.58,5.59L12,20l8,-8z"),
    BACK("M20,11H7.83l5.59,-5.59L12,4l-8,8 8,8 1.41,-1.41L7.83,13H20v-2z"),
    DONE("M9,16.17L4.83,12l-1.42,1.41L9,19 21,7l-1.41,-1.41z"),
    EMOJI("M11.99,2C6.47,2 2,6.48 2,12s4.47,10 9.99,10C17.52,22 22,17.52 22,12S17.52,2 11.99,2zM12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8zM15.5,11c0.83,0 1.5,-0.67 1.5,-1.5S16.33,8 15.5,8 14,8.67 14,9.5s0.67,1.5 1.5,1.5zM8.5,11c0.83,0 1.5,-0.67 1.5,-1.5S9.33,8 8.5,8 7,8.67 7,9.5 7.67,11 8.5,11zM12,17.5c2.33,0 4.31,-1.46 5.11,-3.5L6.89,14c0.8,2.04 2.78,3.5 5.11,3.5z"),
    GIF("M11.5,9H13v6h-1.5zM9,9H6c-0.6,0 -1,0.5 -1,1v4c0,0.5 0.4,1 1,1h3c0.6,0 1,-0.5 1,-1v-2H8.5v1.5h-2v-3H10V10C10,9.5 9.6,9 9,9zM19,10.5V9h-4.5v6H16v-2h2v-1.5h-2v-1z"),
    PASTE("M19,2h-4.18C14.4,0.84 13.3,0 12,0c-1.3,0 -2.4,0.84 -2.82,2L5,2c-1.1,0 -2,0.9 -2,2v16c0,1.1 0.9,2 2,2h14c1.1,0 2,-0.9 2,-2L21,4c0,-1.1 -0.9,-2 -2,-2zM12,2c0.55,0 1,0.45 1,1s-0.45,1 -1,1 -1,-0.45 -1,-1 0.45,-1 1,-1zM19,20L5,20L5,4h2v3h10L17,4h2v16z"),
    MIC("M12,14c1.66,0 3,-1.34 3,-3V5c0,-1.66 -1.34,-3 -3,-3S9,3.34 9,5v6C9,12.66 10.34,14 12,14zM17,11c0,2.76 -2.24,5 -5,5s-5,-2.24 -5,-5H5c0,3.53 2.61,6.43 6,6.92V21h2v-3.08c3.39,-0.49 6,-3.39 6,-6.92H17z"),
    PIN("M16,9V4l1,0c0.55,0 1,-0.45 1,-1s-0.45,-1 -1,-1H7C6.45,2 6,2.45 6,3s0.45,1 1,1l1,0v5c0,1.66 -1.34,3 -3,3v2h5.97v7l1,1l1,-1v-7H19v-2C17.34,12 16,10.66 16,9z"),
    CLOSE("M19,6.41L17.59,5 12,10.59 6.41,5 5,6.41 10.59,12 5,17.59 6.41,19 12,13.41 17.59,19 19,17.59 13.41,12z"),
    HIDE("M16.59,8.59L12,13.17 7.41,8.59 6,10l6,6 6,-6z"),
    SPACE("M18,9v4H6V9H4v6h16V9z"),
    SETTINGS("M19.14,12.94c0.04,-0.3 0.06,-0.61 0.06,-0.94c0,-0.32 -0.02,-0.64 -0.07,-0.94l2.03,-1.58c0.18,-0.14 0.23,-0.41 0.12,-0.61l-1.92,-3.32c-0.12,-0.22 -0.37,-0.29 -0.59,-0.22l-2.39,0.96c-0.5,-0.38 -1.03,-0.7 -1.62,-0.94L14.4,2.81c-0.04,-0.24 -0.24,-0.41 -0.48,-0.41h-3.84c-0.24,0 -0.43,0.17 -0.47,0.41L9.25,5.35C8.66,5.59 8.12,5.92 7.63,6.29L5.24,5.33c-0.22,-0.08 -0.47,0 -0.59,0.22L2.74,8.87C2.62,9.08 2.66,9.34 2.86,9.48l2.03,1.58C4.84,11.36 4.8,11.69 4.8,12s0.02,0.64 0.07,0.94l-2.03,1.58c-0.18,0.14 -0.23,0.41 -0.12,0.61l1.92,3.32c0.12,0.22 0.37,0.29 0.59,0.22l2.39,-0.96c0.5,0.38 1.03,0.7 1.62,0.94l0.36,2.54c0.05,0.24 0.24,0.41 0.48,0.41h3.84c0.24,0 0.44,-0.17 0.47,-0.41l0.36,-2.54c0.59,-0.24 1.13,-0.56 1.62,-0.94l2.39,0.96c0.22,0.08 0.47,0 0.59,-0.22l1.92,-3.32c0.12,-0.22 0.07,-0.47 -0.12,-0.61L19.14,12.94zM12,15.6c-1.98,0 -3.6,-1.62 -3.6,-3.6s1.62,-3.6 3.6,-3.6s3.6,1.62 3.6,3.6S13.98,15.6 12,15.6z");

    val path: Path = PathParser.createPathFromPathData(data).apply {
        fillType = Path.FillType.EVEN_ODD
    }
}

/** Tipo de tecla. */
private enum class Kind { CHAR, SHIFT, DELETE, SPACE, ENTER, TO_SYMBOLS, TO_MORE, TO_LETTERS, HIDE, SETTINGS, EMOJI, GIF, PASTE, MIC, SUGGESTION }

private class Key(
    val label: String,
    val kind: Kind = Kind.CHAR,
    val weight: Float = 1f,
    val text: String = label,
) {
    val rect = RectF()
}

/**
 * Desenha o teclado inteiro num só Canvas (rápido, sem uma View por tecla).
 * Segurar uma letra abre as variações (acentos, números); deslizar no
 * espaço move o cursor; segurar o apagar apaga em sequência.
 */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val listener: Listener) : View(context) {
    interface Listener {
        fun onText(text: String)
        fun onDelete()
        fun onDeleteWord()
        fun onEnter()
        fun onShift()
        fun onMoveCursor(steps: Int)
        fun onPickKeyboard()
        fun onHide()
        fun onSettings()
        fun onSettingsTap()
        fun onEmoji()
        fun onGif()
        fun onPaste()
        fun onMic()
        fun onSuggestion(word: String)
        fun onKeyFeedback(kind: KeyFeedback)
    }

    var page = Page.LETTERS
        set(value) {
            field = value
            build()
        }
    var shift = SafereenKeyboard.Shift.OFF
        set(value) {
            field = value
            invalidate()
        }
    var enterIcon = KeyIcon.RETURN
        set(value) {
            field = value
            invalidate()
        }
    var language = "pt"
        set(value) {
            if (field == value) return
            field = value
            build()
        }
    var numberHints = true
        set(value) {
            if (field == value) return
            field = value
            invalidate()
        }
    var symbolHints = true
        set(value) {
            if (field == value) return
            field = value
            invalidate()
        }

    /** Tecla Ç própria no português (sem ela, o ç fica ao segurar o C). */
    var cedillaKey = false
        set(value) {
            if (field == value) return
            field = value
            build()
        }

    /** Balão com a letra acima do dedo. */
    var keyPreview = true

    /** Barra de atalhos acima das letras. */
    var showToolbar = true
        set(value) {
            if (field == value) return
            field = value
            build()
        }

    /** Palavras no lugar dos atalhos enquanto se digita (vazio = atalhos). */
    fun showSuggestions(words: List<String>, strong: Int) {
        if (words == suggestions.map { it.text } && strong == strongSuggestion) return
        suggestions = words.map { Key(it, Kind.SUGGESTION) }
        strongSuggestion = strong
        if (width > 0) layoutKeys()
        invalidate()
    }

    private var suggestions: List<Key> = emptyList()

    /** A que entra ao apertar espaço (-1 = nenhuma). */
    private var strongSuggestion = -1
    var emailKeys = false
        set(value) {
            if (field == value) return
            field = value
            build()
        }

    private val density = resources.displayMetrics.density
    private fun dp(v: Float) = v * density

    val dark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
        Configuration.UI_MODE_NIGHT_YES
    val background = if (dark) 0xFF1C1B21.toInt() else 0xFFE9E5EE.toInt()
    val keyColor = if (dark) 0xFF3A3842.toInt() else Color.WHITE
    private val specialColor = if (dark) 0xFF2B2A31.toInt() else 0xFFD3CDDB.toInt()
    val pressedColor = if (dark) 0xFF55525F.toInt() else 0xFFC6BED2.toInt()
    private val accent = 0xFF8A67A6.toInt()
    val textColor = if (dark) Color.WHITE else 0xFF31313D.toInt()
    val hintColor = if (dark) 0x99FFFFFF.toInt() else 0x8831313D.toInt()

    private val logo = runCatching {
        context.packageManager.getApplicationIcon(context.packageName).mutate()
    }.getOrNull()
    private val keyPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = if (dark) 0x66000000 else 0x22000000
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create("sans-serif", Typeface.NORMAL)
    }
    private val iconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val hintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        color = hintColor
    }

    private val rowHeight = dp(54f)
    private val gap = dp(5f)
    private val sidePad = dp(4f)
    private val toolbarHeight = dp(44f)
    private val topPad get() = if (showToolbar) toolbarHeight else dp(8f)

    private var rows: List<List<Key>> = emptyList()
    private val toolbar = listOf(
        Key("", Kind.SETTINGS), Key("", Kind.GIF), Key("", Kind.PASTE), Key("", Kind.MIC),
        Key("", Kind.HIDE),
    )
    private val topKeys
        get() = when {
            !showToolbar -> emptyList()
            suggestions.isEmpty() -> toolbar
            else -> suggestions + toolbar.last()
        }
    private val allKeys get() = topKeys + rows.flatten()
    private val handler = Handler(Looper.getMainLooper())

    // Toque atual
    private var pressed: Key? = null
    private var downX = 0f
    private var downY = 0f
    private var spaceMoved = 0
    private var preview: Key? = null
    private val clearPreview = Runnable {
        preview = null
        invalidate()
    }
    private var popup: List<String>? = null
    private var popupColumns: List<Int> = emptyList()
    private var popupCols = 1
    private var popupRows = 1
    private var popupKey: Key? = null
    private var popupIndex = 0
    private val popupRect = RectF()
    private var deleting = false
    private var deletedCount = 0

    init {
        build()
    }

    // Layouts

    private fun build() {
        rows = when (page) {
            Page.LETTERS -> listOf(
                "qwertyuiop".map { Key(it.toString()) },
                when (language) {
                    "es" -> "asdfghjklñ"
                    "en" -> "asdfghjkl"
                    else -> if (cedillaKey) "asdfghjklç" else "asdfghjkl"
                }.map { Key(it.toString()) },
                listOf(Key("", Kind.SHIFT, 1.5f)) + "zxcvbnm".map { Key(it.toString()) } +
                    Key("", Kind.DELETE, 1.5f),
                bottomRow("?123", Kind.TO_SYMBOLS),
            )
            Page.SYMBOLS -> listOf(
                "1234567890".map { Key(it.toString()) },
                listOf("@", "#", "$", "_", "&", "-", "+", "(", ")", "/").map { Key(it) },
                listOf(Key("=\\<", Kind.TO_MORE, 1.5f)) +
                    listOf("*", "\"", "'", ":", ";", "!", "?").map { Key(it) } +
                    Key("", Kind.DELETE, 1.5f),
                bottomRow("ABC", Kind.TO_LETTERS),
            )
            Page.MORE -> listOf(
                listOf("~", "`", "|", "•", "√", "π", "÷", "×", "§", "∆").map { Key(it) },
                listOf("£", "€", "¥", "^", "°", "=", "{", "}", "\\", "%").map { Key(it) },
                listOf(Key("?123", Kind.TO_SYMBOLS, 1.5f)) +
                    listOf("©", "®", "™", "[", "]", "<", ">").map { Key(it) } +
                    Key("", Kind.DELETE, 1.5f),
                bottomRow("ABC", Kind.TO_LETTERS),
            )
            Page.NUMBERS -> listOf(
                listOf(Key("1"), Key("2"), Key("3"), Key("-", weight = .8f)),
                listOf(Key("4"), Key("5"), Key("6"), Key("", Kind.SPACE, .8f, " ")),
                listOf(Key("7"), Key("8"), Key("9"), Key("", Kind.DELETE, .8f)),
                listOf(Key(","), Key("0"), Key("."), Key("", Kind.ENTER, .8f)),
            )
        }
        requestLayout()
        invalidate()
    }

    // Mesma ordem do Gboard: ?123, vírgula, emoji, espaço, ponto, enter.
    private fun bottomRow(modeLabel: String, mode: Kind) = listOf(
        Key(modeLabel, mode, 1.5f),
        if (emailKeys) Key("@") else Key(","),
        Key("", Kind.EMOJI),
        Key("", Kind.SPACE, 4f, " "),
        Key("."),
        Key("", Kind.ENTER, 1.5f),
    )

    /** Segurar a vírgula abre as configurações do teclado, como no Gboard. */
    private fun opensSettings(key: Key) =
        key.kind == Kind.SETTINGS || (key.text == "," && page != Page.NUMBERS)

    // Acentos do mais usado para o menos usado em cada idioma: o primeiro é o
    // que sai ao segurar e soltar.
    private val accents = mapOf(
        "pt" to mapOf(
            "a" to "áãàâäåæª", "e" to "éêèëęėē", "i" to "íîìïįī", "o" to "óõôòöœøº",
            "u" to "úüùûū", "c" to "çčć", "n" to "ñń", "s" to "ß", "y" to "ýÿ",
        ),
        "es" to mapOf(
            "a" to "áàäâãåæª", "e" to "éèëêęėē", "i" to "íïìîįī", "o" to "óòöôõøœº",
            "u" to "úüùûū", "c" to "çčć", "n" to "ñń", "s" to "ß", "y" to "ýÿ",
        ),
        "en" to mapOf(
            "a" to "àáâäæãåā", "e" to "éèêëē", "i" to "íîïìī", "o" to "óôöòœøōõ",
            "u" to "úûüùū", "c" to "ç", "n" to "ñ", "s" to "ß", "y" to "ýÿ",
        ),
    )
    private val digits = "qwertyuiop".zip("1234567890").associate { (k, v) -> k.toString() to v.toString() }
    private val symbols = "asdfghjklzxcvbnm".zip("@#\$_&-+()*\"':;!?")
        .associate { (k, v) -> k.toString() to v.toString() }
    private val punctuation = mapOf(
        "." to "?!,:;@/-'\"()#&%+", "-" to "–—_·", "0" to "°ⁿ∅", "?" to "¿", "!" to "¡",
        "\"" to "“”„«»", "'" to "‘’‚‹›", "\$" to "€£¥¢", "%" to "‰", "+" to "±", "*" to "★†",
        "(" to "[{<", ")" to "]}>", "=" to "≠≈∞", "1" to "¹½¼⅓", "2" to "²⅔", "3" to "³¾", "4" to "⁴",
    )

    private fun hintOf(key: Key): String? = when {
        page != Page.LETTERS || key.kind != Kind.CHAR -> null
        numberHints && key.text in digits -> digits[key.text]
        symbolHints -> symbols[key.text]
        else -> null
    }

    /** Variações da tecla, da mais provável para a menos provável. */
    private fun options(key: Key): List<String>? {
        if (page == Page.NUMBERS) return null
        val list = accents[language]?.get(key.text)?.takeIf { page == Page.LETTERS }
            ?.map { it.toString() }.orEmpty().toMutableList()
        hintOf(key)?.let { list.add(min(4, list.size), it) }
        punctuation[key.text]?.forEach { list += it.toString() }
        if (list.isEmpty()) return null
        return list.map { if (shift != SafereenKeyboard.Shift.OFF && it != "ß") it.uppercase() else it }
    }

    // Medidas

    /** Altura com a barra de atalhos e quatro fileiras. */
    fun fullHeight() = (toolbarHeight + 4 * rowHeight + gap).toInt()

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val height = (topPad + rows.size * rowHeight + gap).toInt()
        setMeasuredDimension(width, height)
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        layoutKeys()
    }

    private fun layoutKeys() {
        val width = width.toFloat()
        // Atalhos à esquerda; fechar o teclado no canto direito.
        val slot = dp(52f)
        toolbar.forEachIndexed { i, key ->
            val x = if (key.kind == Kind.HIDE) width - sidePad - slot else sidePad + i * slot
            key.rect.set(x, 0f, x + slot, toolbarHeight)
        }
        if (suggestions.isNotEmpty()) {
            val each = (width - sidePad * 2 - slot) / suggestions.size
            suggestions.forEachIndexed { i, key ->
                key.rect.set(sidePad + i * each, 0f, sidePad + (i + 1) * each, toolbarHeight)
            }
        }
        val unit = rows.maxOf { row -> row.sumOf { it.weight.toDouble() } }.toFloat()
        rows.forEachIndexed { r, row ->
            val total = row.sumOf { it.weight.toDouble() }.toFloat()
            val keyUnit = (width - sidePad * 2) / max(unit, total)
            var x = sidePad + ((width - sidePad * 2) - keyUnit * total) / 2
            val y = topPad + r * rowHeight
            for (key in row) {
                val w = keyUnit * key.weight
                key.rect.set(x + gap / 2, y + gap / 2, x + w - gap / 2, y + rowHeight - gap / 2)
                x += w
            }
        }
    }

    // Desenho

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(background)
        val radius = dp(7f)
        textPaint.textSize = dp(22f)
        hintPaint.textSize = dp(10f)
        val upper = shift != SafereenKeyboard.Shift.OFF
        for (key in topKeys) {
            if (key.kind == Kind.SUGGESTION) {
                drawSuggestion(canvas, key)
                continue
            }
            if (key === pressed) {
                keyPaint.color = pressedColor
                canvas.drawCircle(key.rect.centerX(), key.rect.centerY(), dp(19f), keyPaint)
            }
            iconPaint.color = textColor
            iconPaint.alpha = 190
            val icon = when (key.kind) {
                Kind.SETTINGS -> KeyIcon.SETTINGS
                Kind.GIF -> KeyIcon.GIF
                Kind.PASTE -> KeyIcon.PASTE
                Kind.MIC -> KeyIcon.MIC
                else -> KeyIcon.HIDE
            }
            drawIcon(canvas, icon, key.rect.centerX(), key.rect.centerY(), dp(if (icon == KeyIcon.GIF) 32f else 22f))
        }
        for (row in rows) for (key in row) {
            val special = key.kind != Kind.CHAR && key.kind != Kind.SPACE
            keyPaint.color = when {
                key === pressed && popup == null -> pressedColor
                key.kind == Kind.ENTER -> accent
                key.kind == Kind.SHIFT && shift != SafereenKeyboard.Shift.OFF -> accent
                special -> specialColor
                else -> keyColor
            }
            canvas.drawRoundRect(key.rect.left, key.rect.top + dp(1.2f), key.rect.right, key.rect.bottom + dp(1.2f), radius, radius, shadowPaint)
            canvas.drawRoundRect(key.rect, radius, radius, keyPaint)

            val onAccent = key.kind == Kind.ENTER ||
                (key.kind == Kind.SHIFT && shift != SafereenKeyboard.Shift.OFF)
            val icon = when (key.kind) {
                Kind.ENTER -> enterIcon
                Kind.DELETE -> KeyIcon.BACKSPACE
                Kind.SHIFT -> when (shift) {
                    SafereenKeyboard.Shift.OFF -> KeyIcon.SHIFT
                    SafereenKeyboard.Shift.ONCE -> KeyIcon.SHIFT_ON
                    SafereenKeyboard.Shift.LOCK -> KeyIcon.CAPS_LOCK
                }
                Kind.SPACE -> if (page == Page.NUMBERS) KeyIcon.SPACE else null
                Kind.EMOJI -> KeyIcon.EMOJI
                else -> null
            }
            if (icon != null) {
                iconPaint.color = if (onAccent) Color.WHITE else textColor
                drawIcon(canvas, icon, key.rect.centerX(), key.rect.centerY(), dp(24f))
                continue
            }
            val label = when (key.kind) {
                Kind.CHAR -> if (upper && page == Page.LETTERS) key.label.uppercase() else key.label
                Kind.SPACE -> "Safereen Zone"
                else -> key.label
            }
            textPaint.color = when {
                key.kind == Kind.SPACE -> hintColor
                else -> textColor
            }
            textPaint.textSize = when {
                key.kind == Kind.SPACE && page != Page.NUMBERS -> dp(13f)
                label.length > 2 -> dp(15f)
                else -> dp(22f)
            }
            val cy = key.rect.centerY() - (textPaint.descent() + textPaint.ascent()) / 2
            if (key.kind == Kind.SPACE && logo != null) {
                // Ícone do app ao lado do nome, no espaço.
                val s = dp(16f)
                val gapX = dp(6f)
                val textW = textPaint.measureText(label)
                val left = key.rect.centerX() - (s + gapX + textW) / 2
                logo.setBounds(left.toInt(), (key.rect.centerY() - s / 2).toInt(), (left + s).toInt(), (key.rect.centerY() + s / 2).toInt())
                logo.alpha = 170
                logo.draw(canvas)
                canvas.drawText(label, left + s + gapX + textW / 2, cy, textPaint)
                // Idioma atual no canto do espaço.
                canvas.drawText(language.uppercase(), key.rect.right - dp(16f), key.rect.bottom - dp(8f), hintPaint)
                continue
            }
            canvas.drawText(label, key.rect.centerX(), cy, textPaint)

            // Número ou símbolo pequeno no canto (segurar para digitar).
            if (opensSettings(key)) {
                iconPaint.color = hintColor
                drawIcon(canvas, KeyIcon.SETTINGS, key.rect.right - dp(9f), key.rect.top + dp(10f), dp(11f))
            } else {
                hintOf(key)?.let {
                    canvas.drawText(it, key.rect.right - dp(7f), key.rect.top + dp(13f), hintPaint)
                }
            }
        }
        drawPreview(canvas)
        drawPopup(canvas)
    }

    private fun drawSuggestion(canvas: Canvas, key: Key) {
        val at = suggestions.indexOf(key)
        val strong = at == strongSuggestion
        if (key === pressed) {
            keyPaint.color = pressedColor
            canvas.drawRoundRect(key.rect.left + dp(3f), dp(5f), key.rect.right - dp(3f), toolbarHeight - dp(5f), dp(10f), dp(10f), keyPaint)
        }
        if (at > 0) {
            keyPaint.color = specialColor
            canvas.drawRect(key.rect.left - dp(.5f), dp(13f), key.rect.left + dp(.5f), toolbarHeight - dp(13f), keyPaint)
        }
        textPaint.color = textColor
        textPaint.isFakeBoldText = strong
        textPaint.textSize = dp(17f)
        // Palavra comprida encolhe para caber.
        val room = key.rect.width() - dp(14f)
        val wide = textPaint.measureText(key.label)
        if (wide > room) textPaint.textSize = max(dp(11f), dp(17f) * room / wide)
        val cy = key.rect.centerY() - (textPaint.descent() + textPaint.ascent()) / 2
        canvas.save()
        canvas.clipRect(key.rect)
        canvas.drawText(key.label, key.rect.centerX(), cy, textPaint)
        canvas.restore()
        textPaint.isFakeBoldText = false
    }

    private fun drawIcon(canvas: Canvas, icon: KeyIcon, cx: Float, cy: Float, size: Float) {
        canvas.save()
        canvas.translate(cx - size / 2, cy - size / 2)
        canvas.scale(size / 24f, size / 24f)
        canvas.drawPath(icon.path, iconPaint)
        canvas.restore()
    }

    /** Balão com a letra ampliada acima da tecla tocada. */
    private fun drawPreview(canvas: Canvas) {
        val key = preview?.takeIf { popup == null } ?: return
        val w = max(key.rect.width() + dp(10f), dp(44f))
        val h = dp(54f)
        val left = (key.rect.centerX() - w / 2).coerceIn(dp(1f), width - w - dp(1f))
        val top = max(dp(1f), key.rect.top - h - dp(2f))
        keyPaint.color = if (dark) pressedColor else keyColor
        canvas.drawRoundRect(left, top + dp(2f), left + w, top + h + dp(2f), dp(12f), dp(12f), shadowPaint)
        canvas.drawRoundRect(left, top, left + w, top + h, dp(12f), dp(12f), keyPaint)
        textPaint.color = textColor
        textPaint.textSize = dp(30f)
        val upper = shift != SafereenKeyboard.Shift.OFF && page == Page.LETTERS
        val label = if (upper) key.label.uppercase() else key.label
        val cy = top + h / 2 - (textPaint.descent() + textPaint.ascent()) / 2
        canvas.drawText(label, left + w / 2, cy, textPaint)
    }

    /**
     * Abre as variações com a primeira bem acima do dedo e as outras se
     * alternando para os lados; com muitas, usa duas linhas (a de baixo é a
     * das mais prováveis).
     */
    private fun openPopup(key: Key, items: List<String>) {
        val cell = popupCell
        popupRows = if (items.size > 6) 2 else 1
        popupCols = (items.size + popupRows - 1) / popupRows
        val w = cell * popupCols + popupPad * 2
        val h = popupRowHeight * popupRows + popupPad * 2
        val room = width - dp(4f)
        // Coluna do dedo: a mais central que ainda cabe na tela.
        val fromLeft = ((key.rect.centerX() - cell / 2 - popupPad - dp(2f)) / cell).toInt().coerceAtLeast(0)
        val fromRight = ((room - key.rect.centerX() - cell / 2 - popupPad) / cell).toInt().coerceAtLeast(0)
        var column = (popupCols - 1) / 2
        column = max(column, popupCols - 1 - fromRight)
        column = min(column, fromLeft).coerceIn(0, popupCols - 1)
        val order = mutableListOf(column)
        for (step in 1 until popupCols) {
            if (column + step < popupCols) order += column + step
            if (column - step >= 0) order += column - step
        }
        popupColumns = order
        val left = (key.rect.centerX() - cell / 2 - popupPad - cell * column)
            .coerceIn(dp(2f), max(dp(2f), width - w - dp(2f)))
        val top = max(dp(1f), key.rect.top - h - dp(2f))
        popupRect.set(left, top, left + w, top + h)
        popup = items
        popupKey = key
        popupIndex = 0
    }

    private val popupCell get() = min(dp(40f), (width - dp(16f)) / 8f)
    private val popupRowHeight = dp(46f)
    private val popupPad = dp(4f)

    private fun drawPopup(canvas: Canvas) {
        val items = popup ?: return
        val cell = popupCell
        keyPaint.color = if (dark) pressedColor else keyColor
        canvas.drawRoundRect(popupRect.left, popupRect.top + dp(2f), popupRect.right, popupRect.bottom + dp(2f), dp(12f), dp(12f), shadowPaint)
        canvas.drawRoundRect(popupRect, dp(12f), dp(12f), keyPaint)
        textPaint.textSize = dp(22f)
        items.forEachIndexed { i, item ->
            val cx = popupRect.left + popupPad + cell * popupColumns[i % popupCols] + cell / 2
            val row = i / popupCols
            val middle = popupRect.bottom - popupPad - popupRowHeight * row - popupRowHeight / 2
            if (i == popupIndex) {
                keyPaint.color = accent
                canvas.drawRoundRect(cx - cell / 2 + dp(1f), middle - popupRowHeight / 2 + dp(2f), cx + cell / 2 - dp(1f), middle + popupRowHeight / 2 - dp(2f), dp(9f), dp(9f), keyPaint)
            }
            textPaint.color = if (i == popupIndex) Color.WHITE else textColor
            canvas.drawText(item, cx, middle - (textPaint.descent() + textPaint.ascent()) / 2, textPaint)
        }
    }

    private fun popupIndexAt(x: Float, y: Float, items: List<String>): Int {
        val column = ((x - popupRect.left - popupPad) / popupCell).toInt().coerceIn(0, popupCols - 1)
        val row = if (popupRows == 2 && y < popupRect.centerY()) 1 else 0
        return min(row * popupCols + popupColumns.indexOf(column), items.size - 1)
    }

    // Toque

    private fun keyAt(x: Float, y: Float): Key? {
        var best: Key? = null
        var bestDist = Float.MAX_VALUE
        for (key in allKeys) {
            // Toque entre teclas vai para a mais próxima.
            val dx = max(0f, max(key.rect.left - x, x - key.rect.right))
            val dy = max(0f, max(key.rect.top - y, y - key.rect.bottom))
            val d = dx * dx + dy * dy
            if (d < bestDist) {
                bestDist = d
                best = key
            }
        }
        return if (bestDist < dp(20f) * dp(20f)) best else null
    }

    private val longPress = Runnable {
        val key = pressed ?: return@Runnable
        if (opensSettings(key)) {
            pressed = null
            preview = null
            listener.onKeyFeedback(KeyFeedback.KEY)
            invalidate()
            listener.onSettings()
            return@Runnable
        }
        when (key.kind) {
            Kind.CHAR -> options(key)?.let {
                openPopup(key, it)
                listener.onKeyFeedback(KeyFeedback.KEY)
                invalidate()
            }
            Kind.SPACE -> if (spaceMoved == 0) {
                pressed = null
                invalidate()
                listener.onPickKeyboard()
            }
            Kind.ENTER -> {
                pressed = null
                invalidate()
                listener.onHide()
            }
            else -> Unit
        }
    }

    private val repeatDelete = object : Runnable {
        override fun run() {
            if (!deleting) return
            deletedCount++
            // Depois de um tempo segurando, apaga palavra por palavra.
            if (deletedCount > 14) listener.onDeleteWord() else listener.onDelete()
            handler.postDelayed(this, if (deletedCount > 14) 160 else 55)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                // Digitação rápida: o segundo dedo confirma a tecla do primeiro.
                if (event.actionMasked == MotionEvent.ACTION_POINTER_DOWN) release(commit = true)
                val i = event.actionIndex
                downX = event.getX(i)
                downY = event.getY(i)
                val key = keyAt(downX, downY) ?: return true
                pressed = key
                spaceMoved = 0
                handler.removeCallbacks(clearPreview)
                preview = key.takeIf { keyPreview && it.kind == Kind.CHAR && page != Page.NUMBERS }
                listener.onKeyFeedback(
                    when (key.kind) {
                        Kind.DELETE -> KeyFeedback.DELETE
                        Kind.SPACE -> KeyFeedback.SPACE
                        Kind.ENTER -> KeyFeedback.ENTER
                        else -> KeyFeedback.KEY
                    },
                )
                handler.removeCallbacks(longPress)
                when (key.kind) {
                    Kind.DELETE -> {
                        listener.onDelete()
                        deleting = true
                        deletedCount = 0
                        handler.postDelayed(repeatDelete, 380)
                    }
                    Kind.CHAR, Kind.SPACE, Kind.ENTER, Kind.SETTINGS -> handler.postDelayed(
                        longPress,
                        when {
                            opensSettings(key) -> 450L
                            key.kind == Kind.CHAR -> 300L
                            else -> 550L
                        },
                    )
                    else -> Unit
                }
                invalidate()
            }
            MotionEvent.ACTION_MOVE -> {
                val i = event.actionIndex.coerceAtMost(event.pointerCount - 1)
                val x = event.getX(i)
                val y = event.getY(i)
                val key = pressed ?: return true
                val items = popup
                if (items != null) {
                    // Dedo parado: fica na primeira opção, bem acima da tecla.
                    if (abs(x - downX) > dp(8f) || abs(y - downY) > dp(8f)) {
                        popupIndex = popupIndexAt(x, y, items)
                        invalidate()
                    }
                } else if (key.kind == Kind.SPACE) {
                    // Deslizar no espaço move o cursor.
                    val steps = ((x - downX) / dp(14f)).toInt()
                    if (steps != spaceMoved) {
                        handler.removeCallbacks(longPress)
                        listener.onMoveCursor(steps - spaceMoved)
                        spaceMoved = steps
                    }
                } else if (key.kind == Kind.CHAR && abs(y - downY) > rowHeight) {
                    handler.removeCallbacks(longPress)
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> release(commit = true)
            MotionEvent.ACTION_CANCEL -> release(commit = false)
        }
        return true
    }

    private fun release(commit: Boolean) {
        handler.removeCallbacks(longPress)
        handler.removeCallbacks(repeatDelete)
        val key = pressed
        val items = popup
        pressed = null
        popup = null
        popupKey = null
        deleting = false
        handler.postDelayed(clearPreview, 60)
        if (commit && key != null) {
            if (items != null) {
                listener.onText(items[popupIndex])
            } else {
                activate(key)
            }
        }
        invalidate()
    }

    private fun activate(key: Key) {
        when (key.kind) {
            Kind.CHAR -> listener.onText(key.text)
            Kind.SPACE -> if (spaceMoved == 0) listener.onText(" ")
            Kind.ENTER -> listener.onEnter()
            Kind.SHIFT -> listener.onShift()
            Kind.TO_SYMBOLS -> page = Page.SYMBOLS
            Kind.TO_MORE -> page = Page.MORE
            Kind.TO_LETTERS -> page = Page.LETTERS
            Kind.HIDE -> listener.onHide()
            Kind.SETTINGS -> listener.onSettingsTap()
            Kind.EMOJI -> listener.onEmoji()
            Kind.GIF -> listener.onGif()
            Kind.PASTE -> listener.onPaste()
            Kind.MIC -> listener.onMic()
            Kind.SUGGESTION -> listener.onSuggestion(key.text)
            Kind.DELETE -> Unit // já apagou no toque
        }
    }

    override fun onDetachedFromWindow() {
        handler.removeCallbacksAndMessages(null)
        super.onDetachedFromWindow()
    }
}
