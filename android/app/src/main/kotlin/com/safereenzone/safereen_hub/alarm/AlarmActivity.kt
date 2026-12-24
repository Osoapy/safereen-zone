package com.safereenzone.safereen_hub.alarm

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import com.safereenzone.safereen_hub.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Tela do alarme tocando. Roda numa tarefa própria (singleInstance), então
 * dispensar/adiar só fecha esta tela e você volta exatamente para o que
 * estava fazendo — no app ou em outro lugar.
 */
class AlarmActivity : Activity(), AlarmBus.Listener {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var timeView: TextView
    private lateinit var dateView: TextView
    private lateinit var titleView: TextView
    private lateinit var icon: View
    private lateinit var controls: LinearLayout
    private lateinit var alarm: StoredAlarm
    private var pulse: ObjectAnimator? = null

    private val clock = object : Runnable {
        override fun run() {
            val now = Date()
            timeView.text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(now)
            dateView.text = SimpleDateFormat("EEEE, d 'de' MMM", Locale("pt", "BR")).format(now)
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Voltar não fecha: é preciso dispensar ou adiar.
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            ) {}
        }
        setContentView(buildLayout())
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent) {
        show(AlarmRingingService.current ?: StoredAlarm.from(intent) ?: return finish())
        if (intent.getBooleanExtra(AlarmReceiver.EXTRA_FALLBACK, false) &&
            AlarmRingingService.current == null
        ) {
            // Veio do plano B: agora em primeiro plano, o serviço pode tocar.
            intent.removeExtra(AlarmReceiver.EXTRA_FALLBACK)
            try {
                ContextCompat.startForegroundService(
                    this,
                    alarm.putIn(
                        Intent(this, AlarmRingingService::class.java)
                            .setAction(AlarmRingingService.ACTION_RING),
                    ),
                )
                AlarmFallback.cancel(this)
            } catch (_: IllegalStateException) {
                // A notificação insistente continua tocando.
            }
        } else if (AlarmRingingService.current == null) {
            finish()
        }
    }

    override fun onStart() {
        super.onStart()
        AlarmBus.add(this)
        handler.post(clock)
        pulse?.start()
    }

    override fun onStop() {
        AlarmBus.remove(this)
        handler.removeCallbacks(clock)
        pulse?.cancel()
        super.onStop()
    }

    override fun onRinging(id: Int, title: String) {
        runOnUiThread { AlarmRingingService.current?.let(::show) }
    }

    override fun onStopped() {
        runOnUiThread { finish() }
    }

    private fun show(next: StoredAlarm) {
        // A conta em andamento continua se a mesma tela for chamada de novo.
        if (this::alarm.isInitialized && alarm == next) return
        alarm = next
        titleView.text = next.title
        showButtons()
    }

    private fun showButtons() {
        icon.visibility = View.VISIBLE
        controls.removeAllViews()
        controls.addView(
            pill("Dispensar", filled = true) { if (alarm.challenge) showChallenge(0) else dismiss() },
            fullWidth(),
        )
        if (alarm.snoozeMinutes > 0) {
            controls.addView(
                pill("Adiar ${alarm.snoozeMinutes} minutos", filled = false) { snooze() },
                fullWidth().apply { topMargin = dp(14f).toInt() },
            )
        }
    }

    /** Contas para desligar, com teclado próprio (funciona na tela bloqueada). */
    private fun showChallenge(solved: Int) {
        if (solved >= CHALLENGE_COUNT) return dismiss()
        icon.visibility = View.GONE
        controls.removeAllViews()
        val question = AlarmChallenge.next()
        var typed = ""
        controls.addView(
            text(16f, Color.argb(180, 255, 255, 255)).apply {
                text = "Conta ${solved + 1} de $CHALLENGE_COUNT para desligar"
            },
            fullWidth(),
        )
        val sum = text(38f, Color.WHITE, bold = true)
        fun refresh() {
            sum.text = "${question.text} = ${typed.ifEmpty { "?" }}"
        }
        refresh()
        controls.addView(sum, fullWidth())
        for (row in listOf("123", "456", "789", "⌫0✓")) {
            val line = LinearLayout(this)
            for (key in row) {
                line.addView(
                    pill(key.toString(), filled = key == '✓') {
                        when (key) {
                            '⌫' -> typed = typed.dropLast(1)
                            '✓' -> if (typed.toIntOrNull() == question.answer) {
                                return@pill showChallenge(solved + 1)
                            } else {
                                typed = ""
                            }
                            else -> if (typed.length < 4) typed += key
                        }
                        refresh()
                    }.apply {
                        val vertical = dp(12f).toInt()
                        setPadding(0, vertical, 0, vertical)
                        contentDescription = when (key) {
                            '⌫' -> "Apagar"
                            '✓' -> "Confirmar"
                            else -> null
                        }
                    },
                    LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                        val gap = dp(5f).toInt()
                        setMargins(gap, gap, gap, gap)
                    },
                )
            }
            controls.addView(line, fullWidth())
        }
    }

    private fun fullWidth() = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
    )

    private fun dismiss() {
        AlarmRingingService.dismiss(this)
        AlarmFallback.cancel(this)
        finish()
    }

    private fun snooze() {
        AlarmRingingService.snooze(this)
        finish()
    }

    // ---------- Layout (sem XML) ----------

    private fun dp(value: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics)

    private fun text(size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        setTextColor(color)
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }

    private fun pill(label: String, filled: Boolean, onClick: () -> Unit) = TextView(this).apply {
        text = label
        setTextSize(TypedValue.COMPLEX_UNIT_SP, if (filled) 20f else 17f)
        setTextColor(Color.WHITE)
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        gravity = Gravity.CENTER
        val vertical = dp(if (filled) 20f else 17f).toInt()
        setPadding(0, vertical, 0, vertical)
        background = GradientDrawable().apply {
            cornerRadius = dp(99f)
            if (filled) {
                setColor(ORANGE)
            } else {
                setColor(Color.TRANSPARENT)
                setStroke(dp(1.5f).toInt(), Color.argb(110, 255, 255, 255))
            }
        }
        isClickable = true
        isFocusable = true
        setOnClickListener { onClick() }
    }

    private fun buildLayout(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            val pad = dp(28f).toInt()
            setPadding(pad, dp(64f).toInt(), pad, dp(40f).toInt())
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(0xFF221F2B.toInt(), 0xFF31313D.toInt(), 0xFF4B3A5E.toInt()),
            )
        }
        dateView = text(18f, Color.argb(180, 255, 255, 255))
        timeView = text(84f, Color.WHITE, bold = true)
        root.addView(dateView)
        root.addView(timeView)
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))

        val size = dp(116f).toInt()
        icon = ImageView(this).apply {
            setImageResource(R.drawable.ic_stat_alarm)
            setColorFilter(Color.WHITE)
            val pad = dp(26f).toInt()
            setPadding(pad, pad, pad, pad)
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(ORANGE, 0xFFFDB34B.toInt()),
            ).apply { shape = GradientDrawable.OVAL }
            elevation = dp(12f)
        }
        root.addView(icon, LinearLayout.LayoutParams(size, size))
        pulse = ObjectAnimator.ofPropertyValuesHolder(
            icon,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 1f, 1.1f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 1f, 1.1f),
        ).apply {
            duration = 700
            repeatCount = ObjectAnimator.INFINITE
            repeatMode = ObjectAnimator.REVERSE
        }

        titleView = text(28f, Color.WHITE, bold = true).apply {
            maxLines = 2
            setPadding(0, dp(28f).toInt(), 0, 0)
        }
        root.addView(titleView)
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))

        controls = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(controls, fullWidth())
        return root
    }

    companion object {
        private const val ORANGE = 0xFFFA7B32.toInt()
        private const val CHALLENGE_COUNT = 2

        fun intent(context: Context, alarm: StoredAlarm, fallback: Boolean = false): Intent =
            alarm.putIn(Intent(context, AlarmActivity::class.java))
                .putExtra(AlarmReceiver.EXTRA_FALLBACK, fallback)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
