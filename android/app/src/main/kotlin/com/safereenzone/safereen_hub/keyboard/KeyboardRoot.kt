package com.safereenzone.safereen_hub.keyboard

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.view.WindowInsetsCompat
import androidx.emoji2.emojipicker.EmojiPickerView
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import androidx.recyclerview.widget.StaggeredGridLayoutManager
import com.safereenzone.safereen_hub.R
import com.safereenzone.safereen_hub.launcher.NavGestures
import java.util.Locale
import java.util.concurrent.Executors

/** Ícone de [KeyIcon] como Drawable, para os botões dos painéis. */
private class KeyIconDrawable(private val icon: KeyIcon, tint: Int, private val size: Int) : Drawable() {
    private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { color = tint }
    override fun draw(canvas: android.graphics.Canvas) {
        canvas.save()
        canvas.translate(bounds.left.toFloat(), bounds.top.toFloat())
        canvas.scale(bounds.width() / 24f, bounds.height() / 24f)
        canvas.drawPath(icon.path, paint)
        canvas.restore()
    }
    override fun getIntrinsicWidth() = size
    override fun getIntrinsicHeight() = size
    override fun setAlpha(alpha: Int) { paint.alpha = alpha }
    override fun setColorFilter(filter: android.graphics.ColorFilter?) { paint.colorFilter = filter }
    @Deprecated("Deprecated in Java")
    override fun getOpacity() = android.graphics.PixelFormat.TRANSLUCENT
}

/**
 * Raiz do teclado: as teclas ([KeyboardView]) e, no lugar delas, os painéis de
 * emojis e de GIFs. Na busca de GIFs as teclas ficam embaixo dos resultados.
 */
@SuppressLint("ViewConstructor", "ClickableViewAccessibility")
class KeyboardRoot(
    context: Context,
    val keys: KeyboardView,
    private val listener: Listener,
) : LinearLayout(context) {
    interface Listener {
        fun onEmojiPicked(emoji: String)
        fun onGifPicked(gif: Gif)
        fun onPanelDelete()
        fun onGifKeyMissing()
        fun onClipPicked(text: String)
        fun onStopDictation()
        fun onKeyFeedback(kind: KeyFeedback)
    }

    enum class Mode { KEYS, EMOJI, GIF, GIF_SEARCH, CLIPBOARD, VOICE }

    var mode = Mode.KEYS
        private set
    var query = ""
        private set
    var language = "pt"

    /** Altura extra embaixo (faixa dos gestos do Safereen). */
    var extraBottom = 0
        set(value) {
            field = value
            applyBottom()
        }

    private val handler = Handler(Looper.getMainLooper())
    private val density = resources.displayMetrics.density
    private fun dp(v: Float) = (v * density).toInt()

    /** Tema e textos dos painéis no idioma do teclado. */
    private val panelContext get() = ContextThemeWrapper(
        context.createConfigurationContext(
            Configuration(resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) },
        ),
        if (keys.dark) R.style.KeyboardPanelDark else R.style.KeyboardPanelLight,
    )
    private var insetBottom = 0
    private var panel: View? = null
    private var gifs: RecyclerView? = null
    private var message: TextView? = null
    private var queryText: TextView? = null
    private var request = 0
    private var micButton: View? = null
    private val adapter = GifAdapter()

    init {
        orientation = VERTICAL
        setBackgroundColor(keys.background)
        addView(keys, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
    }

    // Reserva embaixo só o espaço que o sistema realmente ocupa.
    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        val compat = WindowInsetsCompat.toWindowInsetsCompat(insets, this)
        insetBottom = maxOf(
            compat.getInsets(WindowInsetsCompat.Type.systemBars()).bottom,
            compat.getInsets(WindowInsetsCompat.Type.tappableElement()).bottom,
            compat.getInsets(WindowInsetsCompat.Type.mandatorySystemGestures()).bottom,
        )
        applyBottom()
        return insets
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        requestApplyInsets()
    }

    private fun applyBottom() {
        val bottom = maxOf(insetBottom, extraBottom)
        if (bottom != paddingBottom) setPadding(0, 0, 0, bottom)
    }

    fun showKeys() {
        if (mode == Mode.KEYS) return
        clearPanel()
        mode = Mode.KEYS
        query = ""
        keys.showToolbar = true
        keys.visibility = VISIBLE
    }

    private fun clearPanel() {
        handler.removeCallbacks(runSearch)
        request++
        panel?.let { removeView(it) }
        panel = null
        gifs = null
        message = null
        queryText = null
        micButton = null
    }

    /** Painéis ocupam a mesma altura das teclas, para nada pular. */
    private fun panelHeight(): Int = keys.fullHeight()

    fun showEmoji() {
        val height = panelHeight()
        clearPanel()
        mode = Mode.EMOJI
        keys.visibility = GONE
        val box = LinearLayout(context).apply { orientation = VERTICAL }
        val picker = EmojiPickerView(panelContext).apply {
            emojiGridColumns = 9
            setOnEmojiPickedListener { listener.onEmojiPicked(it.emoji) }
        }
        box.addView(picker, LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
        box.addView(bottomBar(), LayoutParams(LayoutParams.MATCH_PARENT, dp(46f)))
        panel = box
        addView(box, 0, LayoutParams(LayoutParams.MATCH_PARENT, height))
    }

    fun showGif() {
        val height = panelHeight()
        clearPanel()
        mode = Mode.GIF
        keys.visibility = GONE
        val box = LinearLayout(context).apply { orientation = VERTICAL }
        box.addView(searchBar(), searchParams())
        box.addView(results(vertical = true), LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
        box.addView(bottomBar(), LayoutParams(LayoutParams.MATCH_PARENT, dp(46f)))
        panel = box
        addView(box, 0, LayoutParams(LayoutParams.MATCH_PARENT, height))
        load()
    }

    // Área de transferência

    fun showClipboard() {
        val height = panelHeight()
        clearPanel()
        mode = Mode.CLIPBOARD
        keys.visibility = GONE
        val box = LinearLayout(context).apply { orientation = VERTICAL }
        box.addView(
            TextView(context).apply {
                text = "Copiados (some em 1 dia, menos os fixados)"
                textSize = 13f
                setTextColor(keys.hintColor)
                setPadding(dp(14f), dp(10f), dp(14f), dp(6f))
            },
        )
        val clips = ClipHistory.all(context).sortedByDescending { it.pinned }
        val list = LinearLayout(context).apply {
            orientation = VERTICAL
            setPadding(dp(8f), 0, dp(8f), dp(8f))
        }
        for (clip in clips) list.addView(clipCard(clip), cardParams())
        if (clips.isEmpty()) {
            list.addView(
                TextView(context).apply {
                    text = "Nada copiado ainda."
                    gravity = Gravity.CENTER
                    setTextColor(keys.textColor)
                    setPadding(0, dp(48f), 0, 0)
                },
            )
        }
        box.addView(
            android.widget.ScrollView(context).apply { addView(list) },
            LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f),
        )
        box.addView(bottomBar(), LayoutParams(LayoutParams.MATCH_PARENT, dp(46f)))
        panel = box
        addView(box, 0, LayoutParams(LayoutParams.MATCH_PARENT, height))
    }

    private fun cardParams() = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT).apply {
        setMargins(0, dp(3f), 0, dp(3f))
    }

    private fun clipCard(clip: Clip): View {
        val card = LinearLayout(context).apply {
            gravity = Gravity.CENTER_VERTICAL
            background = GradientDrawable().apply {
                cornerRadius = dp(10f).toFloat()
                setColor(keys.keyColor)
            }
        }
        card.addView(
            TextView(context).apply {
                text = clip.text
                textSize = 15f
                maxLines = 3
                ellipsize = android.text.TextUtils.TruncateAt.END
                setTextColor(keys.textColor)
                setPadding(dp(12f), dp(10f), dp(4f), dp(10f))
                setOnClickListener {
                    listener.onKeyFeedback(KeyFeedback.KEY)
                    listener.onClipPicked(clip.text)
                }
            },
            LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f),
        )
        val pin = iconButton(KeyIcon.PIN, if (clip.pinned) "Desafixar" else "Fixar", 19f) {
            ClipHistory.togglePin(context, clip)
            showClipboard()
        }
        pin.alpha = if (clip.pinned) 1f else .4f
        card.addView(pin, LayoutParams(dp(40f), dp(40f)))
        card.addView(
            iconButton(KeyIcon.CLOSE, "Apagar do histórico", 19f) {
                ClipHistory.remove(context, clip)
                showClipboard()
            },
            LayoutParams(dp(40f), dp(40f)),
        )
        return card
    }

    // Ditado

    fun showVoice() {
        val height = panelHeight()
        clearPanel()
        mode = Mode.VOICE
        keys.visibility = GONE
        val box = LinearLayout(context).apply {
            orientation = VERTICAL
            gravity = Gravity.CENTER
        }
        fun line(value: String, size: Float, color: Int) = TextView(context).apply {
            text = value
            textSize = size
            gravity = Gravity.CENTER
            setTextColor(color)
            setPadding(dp(20f), dp(10f), dp(20f), dp(10f))
        }
        box.addView(line("Ouvindo…", 18f, keys.textColor))
        val mic = iconButton(KeyIcon.MIC, "Parar o ditado", 34f) { listener.onStopDictation() }.apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(keys.pressedColor)
            }
        }
        micButton = mic
        box.addView(mic, LayoutParams(dp(76f), dp(76f)))
        val hint = when (language) {
            "en" -> "Say “comma”, “period”, “question mark” or “new line”"
            "es" -> "Di “coma”, “punto final”, “signo de interrogación” o “nueva línea”"
            else -> "Diga “vírgula”, “ponto final”, “interrogação” ou “nova linha”"
        }
        box.addView(line("$hint\nToque no microfone para parar", 13f, keys.hintColor))
        panel = box
        addView(box, 0, LayoutParams(LayoutParams.MATCH_PARENT, height))
    }

    fun voiceLevel(level: Float) {
        micButton?.animate()?.scaleX(1f + level * .3f)?.scaleY(1f + level * .3f)?.setDuration(90)?.start()
    }

    private fun showGifSearch() {
        clearPanel()
        mode = Mode.GIF_SEARCH
        keys.showToolbar = false
        keys.page = Page.LETTERS
        keys.visibility = VISIBLE
        val box = LinearLayout(context).apply { orientation = VERTICAL }
        box.addView(searchBar(), searchParams())
        box.addView(results(vertical = false), LayoutParams(LayoutParams.MATCH_PARENT, dp(104f)))
        panel = box
        addView(box, 0, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        load()
    }

    // Texto digitado na busca de GIFs (não vai para o app aberto).

    fun typeQuery(text: String) = changeQuery((query + text).take(50))

    fun deleteQuery(word: Boolean) = changeQuery(
        if (word) query.trimEnd().substringBeforeLast(' ', "") else query.dropLast(1),
    )

    /** Enter na busca: mostra os resultados na tela cheia. */
    fun submitQuery() {
        keys.showToolbar = true
        showGif()
    }

    private fun changeQuery(value: String) {
        query = value
        showQuery()
        handler.removeCallbacks(runSearch)
        handler.postDelayed(runSearch, 400)
    }

    private val runSearch = Runnable { load() }

    private fun showQuery() {
        queryText?.apply {
            text = query.ifEmpty { "Pesquisar no GIPHY" }
            setTextColor(if (query.isEmpty()) keys.hintColor else keys.textColor)
        }
    }

    private fun searchParams() = LayoutParams(LayoutParams.MATCH_PARENT, dp(38f)).apply {
        setMargins(dp(8f), dp(6f), dp(8f), dp(6f))
    }

    private fun searchBar(): View {
        val bar = LinearLayout(context).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12f), 0, dp(4f), 0)
            background = GradientDrawable().apply {
                cornerRadius = dp(19f).toFloat()
                setColor(keys.keyColor)
            }
            contentDescription = "Pesquisar GIFs"
            setOnClickListener { if (mode == Mode.GIF) showGifSearch() }
        }
        bar.addView(ImageView(context).apply {
            setImageDrawable(KeyIconDrawable(KeyIcon.SEARCH, keys.hintColor, dp(20f)))
        })
        bar.addView(
            TextView(context).apply {
                textSize = 15f
                isSingleLine = true
                setPadding(dp(10f), 0, dp(8f), 0)
                queryText = this
            },
            LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f),
        )
        if (mode == Mode.GIF_SEARCH) {
            bar.addView(iconButton(KeyIcon.HIDE, "Fechar busca") { submitQuery() }, LayoutParams(dp(38f), LayoutParams.MATCH_PARENT))
        }
        showQuery()
        return bar
    }

    private fun results(vertical: Boolean): View {
        val frame = FrameLayout(context)
        adapter.vertical = vertical
        adapter.submit(emptyList())
        val list = RecyclerView(panelContext).apply {
            layoutManager = if (vertical) {
                StaggeredGridLayoutManager(3, StaggeredGridLayoutManager.VERTICAL)
            } else {
                LinearLayoutManager(context, LinearLayoutManager.HORIZONTAL, false)
            }
            itemAnimator = null
            adapter = this@KeyboardRoot.adapter
            setPadding(dp(6f), 0, dp(6f), 0)
            clipToPadding = false
        }
        gifs = list
        frame.addView(list, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val text = TextView(context).apply {
            gravity = Gravity.CENTER
            textSize = 14f
            setTextColor(keys.textColor)
            setPadding(dp(28f), 0, dp(28f), 0)
        }
        message = text
        frame.addView(text, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        return frame
    }

    private fun say(value: String?, onClick: (() -> Unit)? = null) {
        message?.apply {
            text = value.orEmpty()
            visibility = if (value == null) GONE else VISIBLE
            if (onClick == null) {
                setOnClickListener(null)
                isClickable = false
            } else {
                setOnClickListener { onClick() }
            }
        }
    }

    private fun load() {
        if (Giphy.key(context).isEmpty()) {
            say("Os GIFs precisam de uma chave grátis do GIPHY.\nToque aqui para configurar.") {
                listener.onGifKeyMissing()
            }
            return
        }
        val current = ++request
        val wanted = query
        if (adapter.itemCount == 0) say("Carregando…")
        executor.execute {
            val outcome = runCatching { Giphy.search(context, wanted, language) }
            handler.post {
                if (current != request) return@post
                outcome.fold(
                    {
                        adapter.submit(it)
                        gifs?.scrollToPosition(0)
                        say(if (it.isEmpty()) "Nenhum GIF encontrado." else null)
                    },
                    {
                        adapter.submit(emptyList())
                        if (it is Giphy.InvalidKey) {
                            say("O GIPHY recusou a chave.\nToque aqui para conferir.") { listener.onGifKeyMissing() }
                        } else {
                            say("Sem conexão com o GIPHY.\nToque para tentar de novo.") { load() }
                        }
                    },
                )
            }
        }
    }

    // Barra de baixo dos painéis: ABC, emojis, GIFs e apagar.
    private fun bottomBar(): View {
        val bar = LinearLayout(context).apply { gravity = Gravity.CENTER_VERTICAL }
        bar.addView(
            TextView(context).apply {
                text = "ABC"
                textSize = 15f
                gravity = Gravity.CENTER
                setTextColor(keys.textColor)
                contentDescription = "Voltar às letras"
                setOnClickListener {
                    listener.onKeyFeedback(KeyFeedback.KEY)
                    showKeys()
                }
            },
            LayoutParams(dp(64f), LayoutParams.MATCH_PARENT),
        )
        bar.addView(View(context), LayoutParams(0, 1, 1f))
        for ((target, icon, label) in listOf(
            Triple(Mode.EMOJI, KeyIcon.EMOJI, "Emojis"),
            Triple(Mode.GIF, KeyIcon.GIF, "GIFs"),
        ) + if (mode == Mode.CLIPBOARD) listOf(Triple(Mode.CLIPBOARD, KeyIcon.PASTE, "Copiados")) else emptyList(        )) {
            val button = iconButton(icon, label, if (icon == KeyIcon.GIF) 34f else 24f) {
                if (mode != target) if (target == Mode.EMOJI) showEmoji() else showGif()
            }
            if (mode == target) {
                button.background = GradientDrawable().apply {
                    cornerRadius = dp(18f).toFloat()
                    setColor(keys.pressedColor)
                }
            }
            bar.addView(button, LayoutParams(dp(60f), dp(36f)).apply { setMargins(dp(4f), 0, dp(4f), 0) })
        }
        bar.addView(View(context), LayoutParams(0, 1, 1f))
        val delete = iconButton(KeyIcon.BACKSPACE, "Apagar") {}
        val repeat = object : Runnable {
            override fun run() {
                listener.onPanelDelete()
                handler.postDelayed(this, 60)
            }
        }
        delete.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    listener.onKeyFeedback(KeyFeedback.DELETE)
                    listener.onPanelDelete()
                    handler.postDelayed(repeat, 380)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> handler.removeCallbacks(repeat)
            }
            true
        }
        bar.addView(delete, LayoutParams(dp(64f), LayoutParams.MATCH_PARENT))
        return bar
    }

    private fun iconButton(icon: KeyIcon, label: String, size: Float = 24f, onClick: () -> Unit) =
        ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER
            setImageDrawable(KeyIconDrawable(icon, keys.textColor, dp(size)))
            contentDescription = label
            setOnClickListener {
                listener.onKeyFeedback(KeyFeedback.KEY)
                onClick()
            }
        }

    override fun onDetachedFromWindow() {
        handler.removeCallbacksAndMessages(null)
        super.onDetachedFromWindow()
    }

    private inner class GifAdapter : RecyclerView.Adapter<GifHolder>() {
        var vertical = true
        private var items: List<Gif> = emptyList()

        @SuppressLint("NotifyDataSetChanged")
        fun submit(list: List<Gif>) {
            items = list
            notifyDataSetChanged()
        }

        override fun getItemCount() = items.size

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int) = GifHolder(
            ImageView(parent.context).apply {
                scaleType = ImageView.ScaleType.CENTER_CROP
                clipToOutline = true
                background = GradientDrawable().apply {
                    cornerRadius = dp(8f).toFloat()
                    setColor(keys.keyColor)
                }
            },
        )

        override fun onBindViewHolder(holder: GifHolder, position: Int) {
            val gif = items[position]
            val image = holder.image
            val width: Int
            val height: Int
            if (vertical) {
                width = (this@KeyboardRoot.width - dp(12f)) / 3 - dp(4f)
                height = (width / gif.ratio).toInt()
            } else {
                height = dp(96f)
                width = (height * gif.ratio).toInt()
            }
            image.layoutParams = RecyclerView.LayoutParams(width, height).let { base ->
                val params = if (vertical) StaggeredGridLayoutManager.LayoutParams(base) else base
                params.apply { setMargins(dp(2f), dp(2f), dp(2f), dp(2f)) }
            }
            image.contentDescription = gif.title
            image.setImageDrawable(null)
            image.tag = gif.id
            image.setOnClickListener {
                listener.onKeyFeedback(KeyFeedback.KEY)
                listener.onGifPicked(gif)
            }
            executor.execute {
                val drawable = runCatching { Giphy.drawable(context, Giphy.file(context, gif.preview)) }.getOrNull()
                handler.post {
                    if (image.tag == gif.id && drawable != null) {
                        image.setImageDrawable(drawable)
                        Giphy.play(drawable)
                    }
                }
            }
        }

        override fun onViewRecycled(holder: GifHolder) {
            holder.image.tag = null
            holder.image.setImageDrawable(null)
        }
    }

    private class GifHolder(val image: ImageView) : RecyclerView.ViewHolder(image)

    companion object {
        val executor = Executors.newFixedThreadPool(4)
    }
}
