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
        val title = intent.getStringExtra(AlarmReceiver.EXTRA_TITLE)
            ?: AlarmRingingService.current?.second ?: "Alarme"
        titleView.text = title
        if (intent.getBooleanExtra(AlarmReceiver.EXTRA_FALLBACK, false) &&
            AlarmRingingService.current == null
        ) {
            // Veio do plano B: agora em primeiro plano, o serviço pode tocar.
            intent.removeExtra(AlarmReceiver.EXTRA_FALLBACK)
            try {
                ContextCompat.startForegroundService(
                    this,
                    Intent(this, AlarmRingingService::class.java)
                        .setAction(AlarmRingingService.ACTION_RING)
                        .putExtra(AlarmReceiver.EXTRA_ID, intent.getIntExtra(AlarmReceiver.EXTRA_ID, 0))
                        .putExtra(AlarmReceiver.EXTRA_TITLE, title),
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
        runOnUiThread { titleView.text = title }
    }

    override fun onStopped() {
        runOnUiThread { finish() }
    }

    private fun dismiss() {
        AlarmRingingService.dismiss(this)
        AlarmFallback.cancel(this)
        finish()
    }

    private fun snooze() {
        AlarmRingingService.snooze(this, 10)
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
        val icon = ImageView(this).apply {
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

        val full = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        )
        root.addView(pill("Dispensar", filled = true) { dismiss() }, full)
        root.addView(
            pill("Adiar 10 minutos", filled = false) { snooze() },
            LinearLayout.LayoutParams(full).apply { topMargin = dp(14f).toInt() },
        )
        return root
    }

    companion object {
        private const val ORANGE = 0xFFFA7B32.toInt()

        fun intent(context: Context, id: Int, title: String, fallback: Boolean = false): Intent =
            Intent(context, AlarmActivity::class.java)
                .putExtra(AlarmReceiver.EXTRA_ID, id)
                .putExtra(AlarmReceiver.EXTRA_TITLE, title)
                .putExtra(AlarmReceiver.EXTRA_FALLBACK, fallback)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
