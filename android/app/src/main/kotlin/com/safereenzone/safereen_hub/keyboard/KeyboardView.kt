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
import android.view.WindowInsets
import androidx.core.graphics.PathParser
import androidx.core.view.WindowInsetsCompat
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
    SPACE("M18,9v4H6V9H4v6h16V9z"),
    SETTINGS("M19.14,12.94c0.04,-0.3 0.06,-0.61 0.06,-0.94c0,-0.32 -0.02,-0.64 -0.07,-0.94l2.03,-1.58c0.18,-0.14 0.23,-0.41 0.12,-0.61l-1.92,-3.32c-0.12,-0.22 -0.37,-0.29 -0.59,-0.22l-2.39,0.96c-0.5,-0.38 -1.03,-0.7 -1.62,-0.94L14.4,2.81c-0.04,-0.24 -0.24,-0.41 -0.48,-0.41h-3.84c-0.24,0 -0.43,0.17 -0.47,0.41L9.25,5.35C8.66,5.59 8.12,5.92 7.63,6.29L5.24,5.33c-0.22,-0.08 -0.47,0 -0.59,0.22L2.74,8.87C2.62,9.08 2.66,9.34 2.86,9.48l2.03,1.58C4.84,11.36 4.8,11.69 4.8,12s0.02,0.64 0.07,0.94l-2.03,1.58c-0.18,0.14 -0.23,0.41 -0.12,0.61l1.92,3.32c0.12,0.22 0.37,0.29 0.59,0.22l2.39,-0.96c0.5,0.38 1.03,0.7 1.62,0.94l0.36,2.54c0.05,0.24 0.24,0.41 0.48,0.41h3.84c0.24,0 0.44,-0.17 0.47,-0.41l0.36,-2.54c0.59,-0.24 1.13,-0.56 1.62,-0.94l2.39,0.96c0.22,0.08 0.47,0 0.59,-0.22l1.92,-3.32c0.12,-0.22 0.07,-0.47 -0.12,-0.61L19.14,12.94zM12,15.6c-1.98,0 -3.6,-1.62 -3.6,-3.6s1.62,-3.6 3.6,-3.6s3.6,1.62 3.6,3.6S13.98,15.6 12,15.6z");

    val path: Path = PathParser.createPathFromPathData(data).apply {
        fillType = Path.FillType.EVEN_ODD
    }
}

/** Tipo de tecla. */
private enum class Kind { CHAR, SHIFT, DELETE, SPACE, ENTER, TO_SYMBOLS, TO_MORE, TO_LETTERS, HIDE, SETTINGS }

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
    var emailKeys = false
        set(value) {
            if (field == value) return
            field = value
            build()
        }

    private val density = resources.displayMetrics.density
    private fun dp(v: Float) = v * density

    private val dark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
        Configuration.UI_MODE_NIGHT_YES
    val background = if (dark) 0xFF1C1B21.toInt() else 0xFFE9E5EE.toInt()
    private val keyColor = if (dark) 0xFF3A3842.toInt() else Color.WHITE
    private val specialColor = if (dark) 0xFF2B2A31.toInt() else 0xFFD3CDDB.toInt()
    private val pressedColor = if (dark) 0xFF55525F.toInt() else 0xFFC6BED2.toInt()
    private val accent = 0xFF8A67A6.toInt()
    private val textColor = if (dark) Color.WHITE else 0xFF31313D.toInt()
    private val hintColor = if (dark) 0x99FFFFFF.toInt() else 0x8831313D.toInt()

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
    private val topPad = dp(8f)
    private var bottomInset = 0

    private var rows: List<List<Key>> = emptyList()
    private val handler = Handler(Looper.getMainLooper())

    // Toque atual
    private var pressed: Key? = null
    private var downX = 0f
    private var downY = 0f
    private var spaceMoved = 0
    private var popup: List<String>? = null
    private var popupKey: Key? = null
    private var popupIndex = 0
    private val popupRect = RectF()
    private var deleting = false
    private var deletedCount = 0

    init {
        build()
    }

    // Reserva embaixo o espaço da barra do sistema (setinha de fechar e
    // troca de teclado), para ela não ficar por cima das teclas.
    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        val compat = WindowInsetsCompat.toWindowInsetsCompat(insets, this)
        val bottom = maxOf(
            compat.getInsets(WindowInsetsCompat.Type.navigationBars()).bottom,
            compat.getInsets(WindowInsetsCompat.Type.tappableElement()).bottom,
            compat.getInsets(WindowInsetsCompat.Type.systemBars()).bottom,
        )
        if (bottom != bottomInset) {
            bottomInset = bottom
            requestLayout()
        }
        return insets
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        requestApplyInsets()
    }

    // Layouts

    private fun build() {
        rows = when (page) {
            Page.LETTERS -> listOf(
                "qwertyuiop".map { Key(it.toString()) },
                when (language) {
                    "es" -> "asdfghjklñ"
                    "en" -> "asdfghjkl"
                    else -> "asdfghjklç"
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

    private fun bottomRow(modeLabel: String, mode: Kind) = listOf(
        Key(modeLabel, mode, 1.5f),
        Key("", Kind.SETTINGS),
        if (emailKeys) Key("@") else Key(","),
        Key("", Kind.SPACE, 4f, " "),
        Key("."),
        Key("", Kind.ENTER, 1.5f),
    )

    private val alternatives = mapOf(
        "a" to "áàâãäª", "e" to "éêèë€", "i" to "íîìï", "o" to "óôõòöº", "u" to "úûùü",
        "c" to "ç", "ç" to "c", "n" to "ñ", "s" to "ß$", "y" to "ý",
        "q" to "1", "w" to "2", "r" to "4", "t" to "5", "p" to "0",
        "." to ",?!:;…", "," to ";:'\"", "-" to "–—_", "0" to "°", "?" to "¿", "!" to "¡",
    )

    private fun options(key: Key): List<String>? {
        val base = key.text
        val digits = mapOf("q" to "1", "w" to "2", "e" to "3", "r" to "4", "t" to "5",
            "y" to "6", "u" to "7", "i" to "8", "o" to "9", "p" to "0")
        val list = mutableListOf<String>()
        if (page == Page.LETTERS) digits[base]?.let { list += it }
        alternatives[base]?.forEach { ch -> if (ch.toString() !in list) list += ch.toString() }
        if (list.isEmpty()) return null
        return list.map { if (shift != SafereenKeyboard.Shift.OFF) it.uppercase() else it }
    }

    // Medidas

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val height = (topPad + rows.size * rowHeight + gap + bottomInset).toInt()
        setMeasuredDimension(width, height)
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        layoutKeys()
    }

    private fun layoutKeys() {
        val width = width.toFloat()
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
                Kind.SETTINGS -> KeyIcon.SETTINGS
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

            // Número pequeno no canto (segurar para digitar).
            if (numberHints && page == Page.LETTERS && key.kind == Kind.CHAR) {
                val hint = options(key)?.firstOrNull()?.takeIf { it.first().isDigit() }
                if (hint != null) {
                    canvas.drawText(hint, key.rect.right - dp(7f), key.rect.top + dp(13f), hintPaint)
                }
            }
        }
        drawPopup(canvas)
    }

    private fun drawIcon(canvas: Canvas, icon: KeyIcon, cx: Float, cy: Float, size: Float) {
        canvas.save()
        canvas.translate(cx - size / 2, cy - size / 2)
        canvas.scale(size / 24f, size / 24f)
        canvas.drawPath(icon.path, iconPaint)
        canvas.restore()
    }

    private fun drawPopup(canvas: Canvas) {
        val items = popup ?: return
        val key = popupKey ?: return
        val cell = dp(40f)
        val h = dp(52f)
        val w = cell * items.size + dp(8f)
        var left = key.rect.centerX() - w / 2
        left = left.coerceIn(dp(2f), width - w - dp(2f))
        val top = max(dp(2f), key.rect.top - h - dp(4f))
        popupRect.set(left, top, left + w, top + h)
        keyPaint.color = keyColor
        canvas.drawRoundRect(popupRect.left, popupRect.top + dp(2f), popupRect.right, popupRect.bottom + dp(2f), dp(10f), dp(10f), shadowPaint)
        canvas.drawRoundRect(popupRect, dp(10f), dp(10f), keyPaint)
        textPaint.textSize = dp(22f)
        items.forEachIndexed { i, item ->
            val cx = left + dp(4f) + cell * i + cell / 2
            if (i == popupIndex) {
                keyPaint.color = accent
                canvas.drawRoundRect(cx - cell / 2 + dp(2f), top + dp(6f), cx + cell / 2 - dp(2f), top + h - dp(6f), dp(8f), dp(8f), keyPaint)
            }
            textPaint.color = if (i == popupIndex) Color.WHITE else textColor
            val cy = popupRect.centerY() - (textPaint.descent() + textPaint.ascent()) / 2
            canvas.drawText(item, cx, cy, textPaint)
        }
    }

    // Toque

    private fun keyAt(x: Float, y: Float): Key? {
        var best: Key? = null
        var bestDist = Float.MAX_VALUE
        for (row in rows) for (key in row) {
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
        when (key.kind) {
            Kind.CHAR -> options(key)?.let {
                popup = it
                popupKey = key
                popupIndex = 0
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
                    Kind.CHAR, Kind.SPACE, Kind.ENTER ->
                        handler.postDelayed(longPress, if (key.kind == Kind.CHAR) 320 else 550)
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
                    val cell = dp(40f)
                    popupIndex = ((x - popupRect.left - dp(4f)) / cell).toInt().coerceIn(0, items.size - 1)
                    invalidate()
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
        if (commit && key != null) {
            if (items != null) {
                listener.onText(items[popupIndex].lowercase().let {
                    if (shift != SafereenKeyboard.Shift.OFF) it.uppercase() else it
                })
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
            Kind.SETTINGS -> listener.onSettings()
            Kind.DELETE -> Unit // já apagou no toque
        }
    }

    override fun onDetachedFromWindow() {
        handler.removeCallbacksAndMessages(null)
        super.onDetachedFromWindow()
    }

    @Suppress("unused")
    private fun clamp(v: Float, lo: Float, hi: Float) = min(max(v, lo), hi)
}
