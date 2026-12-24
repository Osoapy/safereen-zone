package com.safereenzone.safereen_hub.launcher

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Resources
import android.graphics.PixelFormat
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import androidx.core.content.ContextCompat
import kotlin.math.abs

/**
 * Gestos de navegação do próprio Safereen, sem root.
 *
 * Com o Safereen como tela inicial padrão, o HyperOS desliga os gestos da
 * Xiaomi e mostra 3 botões. Aqui o serviço de acessibilidade desenha faixas
 * finas e invisíveis nas bordas e transforma deslizes em ações do sistema:
 *
 * - Borda de baixo, deslizar rápido para cima: início.
 * - Borda de baixo, deslizar devagar (ou segurar): recentes.
 * - Bordas laterais, deslizar para dentro: voltar.
 *
 * Com WRITE_SECURE_SETTINGS (dada uma vez pelo ADB), os 3 botões somem.
 */
object NavGestures {
    // Arquivo próprio, lido do zero a cada vez (o serviço roda em outro processo).
    private const val PREFS = "safereen_gestures"
    private const val KEY = "ownGestures"
    private const val FSG = "force_fsg_nav_bar"
    private const val LINE = "hide_gesture_line"

    @Suppress("DEPRECATION")
    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_MULTI_PROCESS)

    fun isOn(context: Context): Boolean = prefs(context).getBoolean(KEY, false)

    fun set(context: Context, on: Boolean) {
        prefs(context).edit().putBoolean(KEY, on).commit()
        // Os gestos da Xiaomi (via chave) e os próprios não convivem.
        if (on) {
            context.getSharedPreferences("safereen_launcher", Context.MODE_PRIVATE)
                .edit().putBoolean("wantGestures", false).apply()
        }
        if (on && BankMode.isOn(context)) BankMode.set(context, false)
        BankMode.refresh(context)
        if (!LockService.send(context, "refresh") && !on) {
            hideSystemButtons(context, false)
        }
    }

    /** Esconde (ou devolve) os 3 botões do Xiaomi. Precisa de WRITE_SECURE_SETTINGS. */
    fun hideSystemButtons(context: Context, hide: Boolean): Boolean {
        if (!Xiaomi.isXiaomi() || !Xiaomi.canWrite(context)) return false
        return try {
            val resolver = context.contentResolver
            Settings.Global.putInt(resolver, FSG, if (hide) 1 else 0)
            Settings.Global.putInt(resolver, LINE, if (hide) 1 else 0)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    fun buttonsHidden(context: Context): Boolean =
        Settings.Global.getInt(context.contentResolver, FSG, 0) == 1

    /** Altura da faixa de baixo; o teclado deixa esse espaço livre. */
    fun bottomHeight(): Int {
        val res = Resources.getSystem()
        for (name in listOf("navigation_bar_gesture_height", "navigation_bar_frame_height", "navigation_bar_height")) {
            val id = res.getIdentifier(name, "dimen", "android")
            if (id != 0) {
                val value = res.getDimensionPixelSize(id)
                if (value > 0) return value.coerceIn(dp(18f).toInt(), dp(28f).toInt())
            }
        }
        return dp(20f).toInt()
    }

    fun dp(value: Float): Float = value * Resources.getSystem().displayMetrics.density
}

/** Faixas de gesto (invisíveis) postas pelo serviço de acessibilidade. */
class GestureOverlay(private val service: AccessibilityService) {
    private val windows = service.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val handler = Handler(Looper.getMainLooper())
    private var bottom: BottomStrip? = null
    private var left: EdgeStrip? = null
    private var right: EdgeStrip? = null
    private var receiverOn = false

    // Se o sistema religar os botões (ex.: ao trocar de tela inicial), esconde de novo.
    private val observer = object : android.database.ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) {
            handler.postDelayed({
                if (attached() && !NavGestures.buttonsHidden(service)) {
                    NavGestures.hideSystemButtons(service, true)
                }
            }, 300)
        }
    }

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = updateVisibility()
    }

    private fun attached() = bottom != null

    fun refresh() {
        if (NavGestures.isOn(service)) attach() else detach()
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun attach() {
        if (attached()) return
        val height = NavGestures.bottomHeight()
        val strip = BottomStrip(service, ::perform)
        windows.addView(strip, params(WindowManager.LayoutParams.MATCH_PARENT, height, Gravity.BOTTOM))
        bottom = strip

        val edgeWidth = NavGestures.dp(14f).toInt()
        val edgeHeight = (Resources.getSystem().displayMetrics.heightPixels * .72f).toInt()
        left = EdgeStrip(service, fromLeft = true, ::perform).also {
            windows.addView(it, params(edgeWidth, edgeHeight, Gravity.START or Gravity.CENTER_VERTICAL))
        }
        right = EdgeStrip(service, fromLeft = false, ::perform).also {
            windows.addView(it, params(edgeWidth, edgeHeight, Gravity.END or Gravity.CENTER_VERTICAL))
        }

        NavGestures.hideSystemButtons(service, true)
        service.contentResolver.registerContentObserver(Settings.Global.getUriFor("force_fsg_nav_bar"), false, observer)
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        ContextCompat.registerReceiver(service, screen, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
        receiverOn = true
        updateVisibility()
    }

    fun detach() {
        if (!attached()) return
        for (view in listOfNotNull(bottom, left, right)) {
            runCatching { windows.removeView(view) }
        }
        bottom = null
        left = null
        right = null
        runCatching { service.contentResolver.unregisterContentObserver(observer) }
        if (receiverOn) runCatching { service.unregisterReceiver(screen) }
        receiverOn = false
        NavGestures.hideSystemButtons(service, false)
    }

    /** Na tela de bloqueio as faixas somem (o deslizar para desbloquear é do sistema). */
    private fun updateVisibility() {
        val locked = (service.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
        val visibility = if (locked) View.GONE else View.VISIBLE
        for (view in listOfNotNull(bottom, left, right)) view.visibility = visibility
    }

    private fun perform(action: Int) {
        service.performGlobalAction(action)
    }

    private fun params(width: Int, height: Int, gravity: Int) = WindowManager.LayoutParams(
        width,
        height,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            WindowManager.LayoutParams.FLAG_SPLIT_TOUCH,
        PixelFormat.TRANSLUCENT,
    ).apply {
        this.gravity = gravity
        layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        title = "Safereen gestos"
    }
}

/** Faixa de baixo: deslize rápido = início; mais lento (ou segurar) = recentes. */
@SuppressLint("ViewConstructor")
internal class BottomStrip(context: Context, private val perform: (Int) -> Unit) : View(context) {
    private val armDistance = NavGestures.dp(32f)
    private val flickDistance = NavGestures.dp(10f)

    /** Velocidade ao soltar, por segundo, a partir da qual o deslize é "rápido". */
    private val fastSpeed = NavGestures.dp(600f)
    private var velocity: android.view.VelocityTracker? = null
    private val stillSlop = NavGestures.dp(10f)
    private val holdMs = 280L
    private var startY = 0f
    private var startX = 0f
    private var lastX = 0f
    private var lastY = 0f
    private var recents = false
    private val hold = Runnable {
        if (startY - lastY >= armDistance) {
            recents = true
            performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
                lastX = startX
                lastY = startY
                recents = false
                velocity?.recycle()
                velocity = android.view.VelocityTracker.obtain().also { it.addMovement(event) }
            }
            MotionEvent.ACTION_MOVE -> {
                velocity?.addMovement(event)
                val moved = abs(event.rawY - lastY) + abs(event.rawX - lastX)
                if (moved > stillSlop) {
                    lastX = event.rawX
                    lastY = event.rawY
                    // Mexeu de novo: recomeça a contar o "segurar".
                    if (!recents) {
                        removeCallbacks(hold)
                        postDelayed(hold, holdMs)
                    }
                }
            }
            MotionEvent.ACTION_UP -> {
                removeCallbacks(hold)
                val up = startY - event.rawY
                velocity?.addMovement(event)
                velocity?.computeCurrentVelocity(1000)
                val vy = velocity?.yVelocity ?: 0f
                velocity?.recycle()
                velocity = null
                val fast = !recents && vy <= -fastSpeed
                when {
                    // Rápido: basta um puxão curto, como no gesto do sistema.
                    fast && up >= flickDistance -> perform(AccessibilityService.GLOBAL_ACTION_HOME)
                    // Lento e curto (ou voltou para baixo): desistiu.
                    up >= armDistance -> perform(AccessibilityService.GLOBAL_ACTION_RECENTS)
                }
                recents = false
            }
            MotionEvent.ACTION_CANCEL -> {
                removeCallbacks(hold)
                velocity?.recycle()
                velocity = null
                recents = false
            }
        }
        return true
    }
}

/** Faixa lateral: deslizar para dentro = voltar. */
@SuppressLint("ViewConstructor")
private class EdgeStrip(
    context: Context,
    private val fromLeft: Boolean,
    private val perform: (Int) -> Unit,
) : View(context) {
    private val armDistance = NavGestures.dp(48f)
    private var startX = 0f
    private var startY = 0f
    private var armed = false

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
                armed = false
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = if (fromLeft) event.rawX - startX else startX - event.rawX
                val dy = abs(event.rawY - startY)
                val nowArmed = dx >= armDistance && dx > dy
                if (nowArmed != armed) {
                    armed = nowArmed
                    if (armed) performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                }
            }
            MotionEvent.ACTION_UP -> {
                if (armed) perform(AccessibilityService.GLOBAL_ACTION_BACK)
                armed = false
            }
            MotionEvent.ACTION_CANCEL -> armed = false
        }
        return true
    }
}
